import { useCallback, useEffect, useState } from 'react';
import QRCode from 'qrcode';
import { Loader2, QrCode, Smartphone, Trash2, ShieldOff } from 'lucide-react';
import { Button } from '../ui/Button';
import { Input, Field } from '../ui/Input';
import { api, call, errorMessage } from '../../api/client';
import type { Device } from '../../types/dashboard';
import { formatAgo } from '../../lib/utils';

/*
 * Settings → Devices. Lists paired devices, revokes them, and pairs an iPhone:
 * a one-time code rendered as a QR code the app scans,
 *   guardian://pair?url=<server url>&code=<code>
 */

interface PairCode {
  code: string;
  expiresAt: number;
  qr: string;
}

function pairUrl(serverUrl: string, code: string): string {
  return `guardian://pair?url=${encodeURIComponent(serverUrl)}&code=${code}`;
}

export function DevicesPanel({ controlAuth }: { controlAuth: boolean }) {
  const [devices, setDevices] = useState<Device[] | null>(null);
  const [error, setError] = useState<string | null>(null);
  const [pair, setPair] = useState<PairCode | null>(null);
  const [serverUrl, setServerUrl] = useState(() => window.location.origin);
  const [busy, setBusy] = useState(false);
  const [now, setNow] = useState(Date.now());

  const load = useCallback(async () => {
    try {
      setDevices((await call(() => api.GET('/api/v1/devices'))).devices);
      setError(null);
    } catch (err) {
      setError(errorMessage(err));
    }
  }, []);

  useEffect(() => {
    if (controlAuth) load();
  }, [controlAuth, load]);

  // Countdown for the code, and drop it when it expires.
  useEffect(() => {
    if (!pair) return;
    const id = window.setInterval(() => {
      setNow(Date.now());
      if (Date.now() >= pair.expiresAt) setPair(null);
    }, 1000);
    return () => window.clearInterval(id);
  }, [pair]);

  // Re-render the QR when the URL is edited.
  useEffect(() => {
    if (!pair) return;
    QRCode.toDataURL(pairUrl(serverUrl, pair.code), { margin: 1, width: 220 })
      .then((qr) => setPair((p) => (p && p.code === pair.code ? { ...p, qr } : p)))
      .catch(() => undefined);
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [serverUrl, pair?.code]);

  const startPairing = async () => {
    setBusy(true);
    setError(null);
    try {
      const { code, expiresAt } = await call(() => api.POST('/api/v1/pairing-code'));
      const qr = await QRCode.toDataURL(pairUrl(serverUrl, code), { margin: 1, width: 220 });
      setPair({ code, expiresAt, qr });
      setNow(Date.now());
    } catch (err) {
      setError(errorMessage(err));
    } finally {
      setBusy(false);
    }
  };

  const revoke = async (device: Device) => {
    const prompt = device.current
      ? 'Unpair this browser? Controls will ask for a code again.'
      : `Revoke "${device.name}"? It will need to pair again to use controls.`;
    if (!window.confirm(prompt)) return;
    try {
      await call(() => api.DELETE('/api/v1/devices/{id}', { params: { path: { id: device.id } } }));
      if (device.current) setDevices([]);
      else await load();
    } catch (err) {
      setError(errorMessage(err));
    }
  };

  if (!controlAuth) {
    return (
      <div className="flex items-start gap-2 rounded-md border border-warn/40 bg-warn/10 p-3 text-xs">
        <ShieldOff className="mt-0.5 h-3.5 w-3.5 shrink-0 text-warn" aria-hidden="true" />
        <p className="text-muted-foreground">
          <span className="font-medium text-foreground">Controls are unprotected.</span> This server runs with{' '}
          <code className="font-mono">GUARDIAN_CONTROL_AUTH=off</code>, so anyone who can reach it can restart containers, change
          settings and power the host off. Remove that variable to require pairing.
        </p>
      </div>
    );
  }

  const secondsLeft = pair ? Math.max(0, Math.round((pair.expiresAt - now) / 1000)) : 0;

  return (
    <div className="space-y-3">
      {devices === null && !error && <Loader2 className="h-4 w-4 animate-spin text-muted-foreground" aria-label="Loading devices" />}
      {devices && devices.length === 0 && <p className="text-xs text-muted-foreground">No devices are paired.</p>}
      {devices && devices.length > 0 && (
        <ul className="divide-y divide-border rounded-md border border-border">
          {devices.map((d) => (
            <li key={d.id} className="flex items-center justify-between gap-3 px-3 py-2 text-xs">
              <div className="min-w-0">
                <p className="truncate font-medium text-foreground">
                  {d.name}
                  {d.current && <span className="ml-2 text-muted-foreground">(this browser)</span>}
                </p>
                <p className="text-muted-foreground">
                  paired {formatAgo(d.createdAt)}
                  {d.lastSeenAt ? ` · last used ${formatAgo(d.lastSeenAt)}` : ''}
                  {d.lastIp ? ` · ${d.lastIp}` : ''}
                </p>
              </div>
              <Button variant="ghost" size="icon-sm" onClick={() => revoke(d)} aria-label={`Revoke ${d.name}`}>
                <Trash2 className="h-3.5 w-3.5" aria-hidden="true" />
              </Button>
            </li>
          ))}
        </ul>
      )}

      {!pair ? (
        <Button variant="outline" size="sm" onClick={startPairing} disabled={busy}>
          {busy ? <Loader2 className="h-3.5 w-3.5 animate-spin" aria-hidden="true" /> : <Smartphone className="h-3.5 w-3.5" aria-hidden="true" />}
          Pair iPhone
        </Button>
      ) : (
        <div className="flex flex-col gap-3 rounded-md border border-border p-3 sm:flex-row sm:items-start">
          <img src={pair.qr} alt="Pairing QR code" width={220} height={220} className="rounded bg-white p-1" />
          <div className="min-w-0 flex-1 space-y-3 text-xs">
            <p className="flex items-center gap-1.5 font-medium text-foreground">
              <QrCode className="h-3.5 w-3.5" aria-hidden="true" />
              Scan with the Guardian app
            </p>
            <p className="text-muted-foreground">
              Or type the code <span className="font-mono text-base tracking-widest text-foreground">{pair.code}</span> in the app.
              It works once and expires in {Math.floor(secondsLeft / 60)}:{String(secondsLeft % 60).padStart(2, '0')}.
            </p>
            <Field
              label="Server address in the code"
              hint="The phone connects to this. Use the LAN address (e.g. http://192.168.1.10:3000), not a name only this computer resolves."
              htmlFor="pair-url"
            >
              <Input id="pair-url" value={serverUrl} onChange={(e) => setServerUrl(e.target.value.trim())} className="font-mono" />
            </Field>
            <Button variant="ghost" size="xs" onClick={() => setPair(null)}>
              Done
            </Button>
          </div>
        </div>
      )}
      {error && <p className="text-xs text-crit" role="alert">{error}</p>}
    </div>
  );
}
