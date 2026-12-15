import { useState, useEffect, useCallback, useRef } from 'react';
import {
  FullDashboardState,
  ContainerItem,
  ContainerOverridePatch,
  CustomAppInput,
  SettingsPatch,
  ServiceProbeResult,
  SpeedtestResult,
  UserConfigStore,
  HistoryPoint,
  LiveSummary,
  LiveProblems,
  LiveContainersSnapshot,
  LiveContainersDiff,
  LiveHost,
  LiveStorage,
  LiveNetwork,
  LiveRouters,
} from '../types/dashboard';
import { api, call, errorMessage } from '../api/client';

/** Fallback poll cadence when the SSE stream is unavailable. */
const FALLBACK_POLL_MS = 15000;
/** Matches the server's ring buffer (apps/core/src/ringbuffer.ts). */
const HISTORY_CAP = 120;
/** Topic events of one tick arrive back to back; render once per burst. */
const FLUSH_DELAY_MS = 30;

const TOPICS = 'summary,problems,containers,host,storage,network,routers';

/** The latest payload of every topic, plus what the stream does not carry. */
interface Parts {
  summary?: LiveSummary;
  problems?: LiveProblems;
  containers?: Map<string, ContainerItem>;
  containersSeq?: number;
  side?: Pick<LiveContainersSnapshot, 'customApps' | 'serviceHealth' | 'logSignals'>;
  host?: LiveHost;
  storage?: LiveStorage;
  network?: LiveNetwork;
  routers?: LiveRouters;
  config?: UserConfigStore;
  history: HistoryPoint[];
}

/**
 * Rebuilds the whole-dashboard shape the components render from the topic
 * payloads. Returns null until every topic the dashboard needs has arrived.
 */
function assemble(p: Parts): FullDashboardState | null {
  if (!p.summary || !p.host || !p.storage || !p.network || !p.containers || !p.config || !p.side) return null;
  const { seq: _h, ...host } = p.host;
  return {
    host: {
      ...host,
      disks: p.storage.disks,
      physicalDisks: p.storage.physicalDisks.length > 0 ? p.storage.physicalDisks : undefined,
      network: p.network.interfaces,
      wan: p.network.wan,
    },
    containers: [...p.containers.values()],
    dockerDf: p.storage.dockerDf,
    probes: p.network.probes,
    problems: p.problems?.problems ?? p.summary.problems,
    diskTrends: p.storage.diskTrends,
    reclaim: p.storage.reclaim,
    serviceHealth: p.side.serviceHealth,
    logSignals: p.side.logSignals,
    router: p.routers?.router,
    routers: p.routers?.routers,
    glance: p.summary.glance,
    config: { ...p.config, customApps: p.side.customApps },
    history: p.history,
    sources: p.summary.sources,
  };
}

export function useLiveTelemetry() {
  const [data, setData] = useState<FullDashboardState | null>(null);
  const [loading, setLoading] = useState<boolean>(true);
  const [connected, setConnected] = useState<boolean>(false);
  const [error, setError] = useState<string | null>(null);
  /** Browser clock time of the last frame applied. Client-side on purpose: the
   *  server's timestamp would make "synced 3s ago" wrong whenever the two clocks drift. */
  const [lastSyncAt, setLastSyncAt] = useState<number | null>(null);

  const connectedRef = useRef<boolean>(false);
  connectedRef.current = connected;

  const parts = useRef<Parts>({ history: [] });
  const flushTimer = useRef<number | null>(null);
  /** Reopens the stream; set by the effect below. */
  const reconnect = useRef<() => void>(() => undefined);

  const flush = useCallback(() => {
    flushTimer.current = null;
    const state = assemble(parts.current);
    if (!state) return;
    setData(state);
    setLastSyncAt(Date.now());
    setLoading(false);
  }, []);

  const scheduleFlush = useCallback(() => {
    if (flushTimer.current === null) flushTimer.current = window.setTimeout(flush, FLUSH_DELAY_MS);
  }, [flush]);

  const loadConfig = useCallback(async () => {
    parts.current.config = (await call(() => api.GET('/api/v1/config'))) as UserConfigStore;
    scheduleFlush();
  }, [scheduleFlush]);

  /** Whole-state fetch: first paint fallback and the poll used while the stream is down. */
  const fetchStatus = useCallback(async (): Promise<boolean> => {
    try {
      const state = (await call(() => api.GET('/api/v1/status'))) as FullDashboardState;
      if (!connectedRef.current) {
        setData(state);
        setLastSyncAt(Date.now());
      }
      setError(null);
      setLoading(false);
      return true;
    } catch (err) {
      setError(errorMessage(err));
      setLoading(false);
      return false;
    }
  }, []);

  useEffect(() => {
    let es: EventSource | null = null;
    let cancelled = false;

    loadConfig().catch((err) => setError(errorMessage(err)));
    call(() => api.GET('/api/v1/history/recent'))
      .then((body) => {
        // Points that already arrived on the stream are newer; keep them.
        const streamed = parts.current.history;
        const since = streamed[0]?.timestamp ?? Infinity;
        parts.current.history = [...body.points.filter((p) => p.timestamp < since), ...streamed].slice(-HISTORY_CAP);
        scheduleFlush();
      })
      .catch(() => undefined);

    const on = <T,>(name: string, apply: (payload: T) => void) => {
      es?.addEventListener(name, (event) => {
        if (cancelled) return;
        try {
          apply(JSON.parse((event as MessageEvent).data) as T);
          setConnected(true);
          setError(null);
          scheduleFlush();
        } catch (err) {
          console.error(`[Guardian] Malformed ${name} event:`, err);
        }
      });
    };

    const open = () => {
      es?.close();
      es = new EventSource(`/api/v1/live?topics=${TOPICS}`);
      es.onopen = () => {
        if (!cancelled) setConnected(true);
      };
      es.onerror = () => {
        if (cancelled) return;
        // EventSource reconnects on its own; surface the gap and let the
        // poll below keep data flowing meanwhile.
        setConnected(false);
        setError((prev) => prev ?? 'stream disconnected');
      };

      on<LiveSummary>('summary', (s) => {
        const p = parts.current;
        p.summary = s;
        const last = p.history[p.history.length - 1];
        if (!last || s.point.timestamp > last.timestamp) {
          p.history = [...p.history, s.point].slice(-HISTORY_CAP);
        }
      });
      on<LiveProblems>('problems', (x) => {
        parts.current.problems = x;
      });
      on<LiveContainersSnapshot | LiveContainersDiff>('containers', (x) => {
        const p = parts.current;
        if (x.kind === 'snapshot') {
          p.containers = new Map(x.containers.map((c) => [c.id, c]));
          p.side = { customApps: x.customApps, serviceHealth: x.serviceHealth, logSignals: x.logSignals };
          p.containersSeq = x.seq;
          return;
        }
        // A diff for a state we do not hold means we missed one: resync.
        if (!p.containers || !p.side || x.baseSeq !== p.containersSeq) {
          reconnect.current();
          return;
        }
        for (const id of x.removed) p.containers.delete(id);
        for (const c of x.upserts) p.containers.set(c.id, c);
        p.side = {
          customApps: x.customApps ?? p.side.customApps,
          serviceHealth: x.serviceHealth ?? p.side.serviceHealth,
          logSignals: x.logSignals ?? p.side.logSignals,
        };
        p.containersSeq = x.seq;
      });
      on<LiveHost>('host', (x) => {
        parts.current.host = x;
      });
      on<LiveStorage>('storage', (x) => {
        parts.current.storage = x;
      });
      on<LiveNetwork>('network', (x) => {
        parts.current.network = x;
      });
      on<LiveRouters>('routers', (x) => {
        parts.current.routers = x;
      });
    };

    reconnect.current = () => {
      if (!cancelled) open();
    };

    try {
      open();
    } catch (err) {
      console.warn('[Guardian] SSE unavailable, falling back to polling:', err);
      setError('stream unavailable');
      fetchStatus();
    }

    const interval = window.setInterval(() => {
      // Skip work while the tab is hidden or the stream is healthy.
      if (document.visibilityState === 'hidden') return;
      if (!connectedRef.current) fetchStatus();
    }, FALLBACK_POLL_MS);

    return () => {
      cancelled = true;
      window.clearInterval(interval);
      if (flushTimer.current !== null) window.clearTimeout(flushTimer.current);
      es?.close();
    };
  }, [fetchStatus, loadConfig, scheduleFlush]);

  /** Runs a write and reports failure; the stream delivers the resulting state. */
  const mutate = useCallback(async <T,>(run: () => Promise<T>, failureMessage: string): Promise<T> => {
    try {
      return await run();
    } catch (err) {
      const msg = `${failureMessage}: ${errorMessage(err)}`;
      setError(msg);
      throw new Error(msg);
    }
  }, []);

  /** Writes that return the config apply it at once rather than waiting for a tick. */
  const applyConfig = useCallback(
    (config: UserConfigStore) => {
      parts.current.config = config;
      if (parts.current.side) parts.current.side = { ...parts.current.side, customApps: config.customApps };
      scheduleFlush();
      return true;
    },
    [scheduleFlush]
  );

  const updateContainer = useCallback(
    (name: string, updates: ContainerOverridePatch) =>
      mutate(
        () =>
          call(() =>
            api.POST('/api/v1/containers/{name}/custom', { params: { path: { name } }, body: updates })
          ).then((c) => applyConfig(c as UserConfigStore)),
        'Failed to update container'
      ),
    [mutate, applyConfig]
  );

  const restartContainer = useCallback(
    (id: string) =>
      mutate(
        () => call(() => api.POST('/api/v1/containers/{id}/restart', { params: { path: { id } } })).then(() => true),
        'Failed to restart container'
      ),
    [mutate]
  );

  const updateContainerImage = useCallback(
    (id: string) =>
      mutate(
        () => call(() => api.POST('/api/v1/containers/{id}/update', { params: { path: { id } } })).then(() => true),
        'Failed to update and restart container image'
      ),
    [mutate]
  );

  const addCustomApp = useCallback(
    (app: CustomAppInput) =>
      mutate(
        () => call(() => api.POST('/api/v1/custom-apps', { body: app })).then((c) => applyConfig(c as UserConfigStore)),
        'Failed to save bookmark'
      ),
    [mutate, applyConfig]
  );

  const deleteCustomApp = useCallback(
    (id: string) =>
      mutate(
        () =>
          call(() => api.DELETE('/api/v1/custom-apps/{id}', { params: { path: { id } } })).then((c) =>
            applyConfig(c as UserConfigStore)
          ),
        'Failed to delete bookmark'
      ),
    [mutate, applyConfig]
  );

  const updateSettings = useCallback(
    (settings: SettingsPatch) =>
      mutate(
        () => call(() => api.POST('/api/v1/config/settings', { body: settings })).then((c) => applyConfig(c as UserConfigStore)),
        'Failed to update settings'
      ),
    [mutate, applyConfig]
  );

  const pruneDocker = useCallback(
    async (scope: 'dangling' | 'all' = 'dangling'): Promise<{ spaceReclaimedBytes: number } | null> => {
      try {
        return await call(() => api.POST('/api/v1/docker/prune', { body: { scope } }));
      } catch (err) {
        setError(`Failed to prune images: ${errorMessage(err)}`);
        return null;
      }
    },
    []
  );

  const refreshProbes = useCallback(async (): Promise<ServiceProbeResult[]> => {
    try {
      const probes = await call(() => api.POST('/api/v1/probes/refresh'));
      if (parts.current.network) {
        parts.current.network = { ...parts.current.network, probes };
        scheduleFlush();
      }
      return probes;
    } catch (err) {
      setError(`Failed to refresh probes: ${errorMessage(err)}`);
      return [];
    }
  }, [scheduleFlush]);

  const [speedtestHistory, setSpeedtestHistory] = useState<SpeedtestResult[]>([]);

  useEffect(() => {
    call(() => api.GET('/api/v1/speedtest/history'))
      .then((body) => setSpeedtestHistory(body.history))
      .catch(() => undefined);
  }, []);

  const runSpeedtest = useCallback(async (): Promise<SpeedtestResult> => {
    const { result } = await call(() => api.POST('/api/v1/speedtest/run'));
    setSpeedtestHistory((prev) => [result, ...prev.filter((r) => r.id !== result.id)]);
    return result;
  }, []);

  const refreshWan = useCallback(async () => {
    const { wan } = await call(() => api.POST('/api/v1/network/wan/refresh'));
    if (parts.current.network && wan) {
      parts.current.network = { ...parts.current.network, wan };
      scheduleFlush();
    }
  }, [scheduleFlush]);

  /** Manual refresh: resubscribe for fresh snapshots of every topic. */
  const refetch = useCallback(async () => {
    reconnect.current();
    await loadConfig().catch(() => undefined);
    return true;
  }, [loadConfig]);

  return {
    data,
    loading,
    connected,
    lastSyncAt,
    error,
    speedtestHistory,
    refetch,
    updateContainer,
    restartContainer,
    updateContainerImage,
    addCustomApp,
    deleteCustomApp,
    updateSettings,
    pruneDocker,
    refreshProbes,
    runSpeedtest,
    refreshWan,
  };
}
