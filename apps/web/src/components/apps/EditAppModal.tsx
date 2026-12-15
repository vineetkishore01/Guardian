import React, { useState, useEffect, useMemo } from 'react';
import { Search, Image as ImageIcon, AlertCircle, RotateCcw, Loader2, ArrowDownToLine, Radio } from 'lucide-react';
import { Dialog } from '../ui/Dialog';
import { Button } from '../ui/Button';
import { Input, Field, Select } from '../ui/Input';
import {
  ContainerItem,
  CustomAppBookmark,
  ContainerOverridePatch,
  CustomAppInput,
  IntegrationConfigInput,
} from '../../types/dashboard';
import { SecretInput, SecretState, initialSecretState, secretWriteValue } from '../ui/SecretInput';
import { ICON_PRESETS, IconPreset } from '../../lib/iconPresets';
import { cn } from '../../lib/utils';

interface EditAppModalProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  item: ContainerItem | CustomAppBookmark | null;
  isCustomBookmark?: boolean;
  onSaveContainer: (name: string, updates: ContainerOverridePatch) => Promise<boolean>;
  onSaveBookmark: (bookmark: CustomAppInput) => Promise<boolean>;
  onRestartContainer?: (container: ContainerItem) => Promise<boolean | void>;
  onUpdateContainer?: (container: ContainerItem) => Promise<boolean | void>;
}

const CATEGORIES = [
  'Media',
  'Downloads',
  'Automation',
  'Productivity',
  'Development',
  'AI & Tools',
  'System',
  'Utilities',
];

const SNOOZE_MS = 24 * 60 * 60 * 1000;

/** The override fields for an alert mode. A snooze already running keeps its end time. */
function alertWrite(container: ContainerItem, mode: 'on' | 'off' | 'snooze'): ContainerOverridePatch {
  if (mode === 'off') return { alertsOff: true, mutedUntil: null };
  if (mode === 'snooze') {
    const running = container.alerts?.reason === 'snooze' ? container.alerts.until : undefined;
    return { alertsOff: false, mutedUntil: running ?? Date.now() + SNOOZE_MS };
  }
  return { alertsOff: false, mutedUntil: null };
}

function alertHint(container: ContainerItem): string {
  const a = container.alerts;
  if (a?.reason === 'label') return 'Silenced by the guardian.alerts=off label on the container; that wins over this setting.';
  if (a?.reason === 'ephemeral') return 'Silenced because its Compose project matches an ephemeral pattern in Settings.';
  if (a?.reason === 'snooze' && a.until) return `Muted until ${new Date(a.until).toLocaleString()}. Problems stay listed but never notify.`;
  return 'Muted or off: problems stay listed on the dashboard but never send a Telegram or WhatsApp alert.';
}

export function EditAppModal({
  open,
  onOpenChange,
  item,
  isCustomBookmark = false,
  onSaveContainer,
  onSaveBookmark,
  onRestartContainer,
  onUpdateContainer,
}: EditAppModalProps) {
  const [displayName, setDisplayName] = useState('');
  const [iconUrl, setIconUrl] = useState('');
  const [customUrl, setCustomUrl] = useState('');
  const [category, setCategory] = useState('Media');
  const [pinned, setPinned] = useState(false);
  const [hidden, setHidden] = useState(false);
  /** Per-container alerts: on, off, or snoozed for 24 h. */
  const [alertMode, setAlertMode] = useState<'on' | 'off' | 'snooze'>('on');
  const [description, setDescription] = useState('');
  const [integration, setIntegration] = useState('');
  const [integrationUrl, setIntegrationUrl] = useState('');
  // The server never returns the key, only whether one is stored.
  const [integrationApiKey, setIntegrationApiKey] = useState<SecretState>(initialSecretState(false));

  const [searchPreset, setSearchPreset] = useState('');
  const [saving, setSaving] = useState(false);
  const [restarting, setRestarting] = useState(false);
  const [updating, setUpdating] = useState(false);
  const [saveError, setSaveError] = useState<string | null>(null);
  const [tab, setTab] = useState<'details' | 'icon' | 'integration'>('details');
  const [previewFailed, setPreviewFailed] = useState(false);

  useEffect(() => {
    if (!item) return;
    const container = !isCustomBookmark ? (item as ContainerItem) : null;
    const bookmark = isCustomBookmark ? (item as CustomAppBookmark) : null;

    setDisplayName(container?.displayName || item.name || '');
    setIconUrl(item.iconUrl || '');
    setCustomUrl(container?.customUrl || bookmark?.url || '');
    setCategory(item.category || 'Media');
    setPinned(item.pinned ?? false);
    setHidden(container?.hidden ?? false);
    setAlertMode(
      container?.alerts?.reason === 'override' ? 'off' : container?.alerts?.reason === 'snooze' ? 'snooze' : 'on'
    );
    setDescription(bookmark?.description || '');
    setIntegration(item.integration || '');
    setIntegrationUrl(item.integrationConfig?.url || '');
    setIntegrationApiKey(initialSecretState(item.integrationSecretsSet?.includes('apiKey') ?? false));
    setSearchPreset('');
    setSaveError(null);
    setPreviewFailed(false);
    setTab('details');
  }, [item, isCustomBookmark]);

  useEffect(() => setPreviewFailed(false), [iconUrl]);

  const filteredPresets = useMemo(() => {
    const q = searchPreset.toLowerCase().trim();
    if (!q) return ICON_PRESETS;
    return ICON_PRESETS.filter(
      (p) =>
        p.name.toLowerCase().includes(q) ||
        p.category.toLowerCase().includes(q) ||
        p.keywords.some((k) => k.toLowerCase().includes(q))
    );
  }, [searchPreset]);

  if (!item) return null;

  const applyPreset = (preset: IconPreset) => {
    setIconUrl(preset.iconUrl);
    setCategory(preset.category);
    if (!displayName || displayName === item.name) setDisplayName(preset.name);
    setTab('details');
  };

  const handleSave = async () => {
    setSaving(true);
    setSaveError(null);
    /*
     * Other non-secret keys the form does not edit (e.g. a username) are
     * passed back unchanged. The url is sent as-is ("" clears it). The key is sent only when the user
     * typed a new one or pressed Clear (null); omitted, the server keeps the
     * stored key, so re-saving this form can never wipe it.
     */
    const integrationConfig: IntegrationConfigInput = {
      ...item.integrationConfig,
      url: integrationUrl.trim(),
    };
    const apiKeyWrite = secretWriteValue(integrationApiKey);
    if (apiKeyWrite !== undefined) integrationConfig.apiKey = apiKeyWrite;

    try {
      const ok = isCustomBookmark
        ? await onSaveBookmark({
            id: (item as CustomAppBookmark).id,
            name: displayName.trim() || item.name,
            url: customUrl.trim(),
            iconUrl: iconUrl.trim() || undefined,
            category,
            pinned,
            description: description.trim() || undefined,
            integration: integration || undefined,
            integrationConfig,
          })
        : await onSaveContainer(item.name, {
            displayName: displayName.trim() || item.name,
            iconUrl: iconUrl.trim() || undefined,
            customUrl: customUrl.trim() || undefined,
            category,
            pinned,
            hidden,
            integration: integration || undefined,
            integrationConfig,
            ...alertWrite(item as ContainerItem, alertMode),
          });

      // Only dismiss once the write actually succeeded, so a failed save can
      // no longer look identical to a successful one.
      if (ok) {
        onOpenChange(false);
      } else {
        setSaveError('Could not save changes. The server rejected the request.');
      }
    } catch (err) {
      setSaveError((err as Error).message || 'Could not save changes.');
    } finally {
      setSaving(false);
    }
  };

  return (
    <Dialog
      open={open}
      onOpenChange={onOpenChange}
      title={displayName || item.name}
      description={isCustomBookmark ? 'Bookmark settings' : `Container · ${item.name}`}
      maxWidth="lg"
      footer={
        <>
          <div className="mr-auto flex flex-wrap items-center gap-2">
          {!isCustomBookmark && onUpdateContainer && (
            <Button
              variant="outline"
              size="sm"
              disabled={updating || restarting || saving}
              onClick={async () => {
                setUpdating(true);
                setSaveError(null);
                try {
                  await onUpdateContainer(item as ContainerItem);
                  onOpenChange(false);
                } catch (err) {
                  setSaveError((err as Error).message || 'Failed to update container image');
                } finally {
                  setUpdating(false);
                }
              }}
              className="text-xs"
              title="Pull latest image and recreate container"
            >
              {updating ? (
                <>
                  <Loader2 className="h-3.5 w-3.5 animate-spin text-brand" />
                  Updating Image…
                </>
              ) : (
                <>
                  <ArrowDownToLine className="h-3.5 w-3.5" />
                  Update Image
                </>
              )}
            </Button>
          )}

          {!isCustomBookmark && onRestartContainer && (
            <Button
              variant="outline"
              size="sm"
              disabled={restarting || updating || saving}
              onClick={async () => {
                setRestarting(true);
                setSaveError(null);
                try {
                  await onRestartContainer(item as ContainerItem);
                  onOpenChange(false);
                } catch (err) {
                  setSaveError((err as Error).message || 'Failed to restart container');
                } finally {
                  setRestarting(false);
                }
              }}
              className="text-xs"
            >
              {restarting ? (
                <>
                  <Loader2 className="h-3.5 w-3.5 animate-spin" />
                  Restarting…
                </>
              ) : (
                <>
                  <RotateCcw className="h-3.5 w-3.5" />
                  Restart
                </>
              )}
            </Button>
          )}
        </div>
          {saveError && (
            <span className="mr-auto flex items-center gap-1.5 text-2xs text-crit" role="alert">
              <AlertCircle className="h-3 w-3 shrink-0" aria-hidden="true" />
              {saveError}
            </span>
          )}
          <Button variant="outline" size="sm" onClick={() => onOpenChange(false)}>
            Cancel
          </Button>
          <Button variant="brand" size="sm" onClick={handleSave} disabled={saving || restarting}>
            {saving ? 'Saving…' : 'Save'}
          </Button>
        </>
      }
    >
      <div className="mb-4 inline-flex items-center gap-0.5 rounded-lg border border-border bg-muted/60 p-0.5">
        {(['details', 'icon', 'integration'] as const).map((t) => (
          <button
            key={t}
            type="button"
            onClick={() => setTab(t)}
            aria-pressed={tab === t}
            className={cn(
              'rounded-md px-2.5 py-1 text-xs font-medium capitalize transition-colors',
              tab === t ? 'bg-card text-foreground shadow-sm' : 'text-muted-foreground hover:text-foreground'
            )}
          >
            {t === 'integration' ? 'Widget / API' : t}
          </button>
        ))}
      </div>

      {tab === 'details' ? (
        <div className="space-y-4">
          <div className="flex items-center gap-3 rounded-lg border border-border bg-muted/40 p-3">
            <div className="flex h-11 w-11 shrink-0 items-center justify-center overflow-hidden rounded-lg border border-border bg-card p-1.5">
              {iconUrl && !previewFailed ? (
                <img
                  src={iconUrl}
                  alt=""
                  className="h-full w-full object-contain"
                  onError={() => setPreviewFailed(true)}
                />
              ) : (
                <ImageIcon className="h-4 w-4 text-muted-foreground" aria-hidden="true" />
              )}
            </div>
            <div className="min-w-0 flex-1">
              <p className="text-xs font-medium text-foreground">
                {previewFailed ? 'Icon failed to load' : iconUrl ? 'Custom icon' : 'No icon set'}
              </p>
              <p className="truncate text-2xs text-muted-foreground">
                {previewFailed ? 'Check the URL is a direct image link.' : 'Pick one from the Icon tab.'}
              </p>
            </div>
            <Button variant="outline" size="xs" onClick={() => setTab('icon')}>
              Choose
            </Button>
          </div>

          <Field label="Display name">
            <Input
              value={displayName}
              onChange={(e) => setDisplayName(e.target.value)}
              placeholder={item.name}
            />
          </Field>

          <Field
            label={isCustomBookmark ? 'Target URL' : 'Custom launch URL'}
            hint={
              isCustomBookmark
                ? 'Where this tile should open.'
                : 'Leave blank to use the published port on the active host.'
            }
            aside={
              <span className="font-mono text-2xs text-muted-foreground">
                {'{host}'} {'{lan}'} {'{tailscale}'}
              </span>
            }
          >
            <Input
              value={customUrl}
              onChange={(e) => setCustomUrl(e.target.value)}
              placeholder="http://{host}:8096"
            />
          </Field>

          <Field label="Category">
            <div className="flex flex-wrap gap-1">
              {CATEGORIES.map((cat) => (
                <button
                  key={cat}
                  type="button"
                  onClick={() => setCategory(cat)}
                  aria-pressed={category === cat}
                  className={cn(
                    'rounded-md border px-2 py-1 text-2xs font-medium transition-colors',
                    category === cat
                      ? 'border-brand bg-brand-soft text-brand'
                      : 'border-border bg-card text-muted-foreground hover:text-foreground'
                  )}
                >
                  {cat}
                </button>
              ))}
            </div>
          </Field>

          {isCustomBookmark && (
            <Field label="Description">
              <Input
                value={description}
                onChange={(e) => setDescription(e.target.value)}
                placeholder="Optional"
              />
            </Field>
          )}

          <div className="space-y-2.5 border-t border-border pt-3.5">
            <label className="flex cursor-pointer select-none items-center gap-2.5 text-xs text-foreground">
              <input
                type="checkbox"
                checked={pinned}
                onChange={(e) => setPinned(e.target.checked)}
                className="h-3.5 w-3.5 rounded border-input accent-brand"
              />
              Pin to the top of the grid
            </label>

            {!isCustomBookmark && (
              <label className="flex cursor-pointer select-none items-center gap-2.5 text-xs text-foreground">
                <input
                  type="checkbox"
                  checked={hidden}
                  onChange={(e) => setHidden(e.target.checked)}
                  className="h-3.5 w-3.5 rounded border-input accent-brand"
                />
                Hide from the dashboard
              </label>
            )}
          </div>

          {!isCustomBookmark && (
            <Field
              label="Alerts"
              htmlFor="container-alerts"
              hint={alertHint(item as ContainerItem)}
            >
              <Select
                id="container-alerts"
                value={alertMode}
                onChange={(e) => setAlertMode(e.target.value as 'on' | 'off' | 'snooze')}
                className="h-9 w-full"
              >
                <option value="on">On</option>
                <option value="snooze">Mute for 24 hours</option>
                <option value="off">Off</option>
              </Select>
            </Field>
          )}
        </div>
      ) : tab === 'icon' ? (
        <div className="space-y-3">
          <div className="relative">
            <Search
              className="pointer-events-none absolute left-2.5 top-1/2 h-3.5 w-3.5 -translate-y-1/2 text-muted-foreground"
              aria-hidden="true"
            />
            <Input
              value={searchPreset}
              onChange={(e) => setSearchPreset(e.target.value)}
              placeholder={`Search ${ICON_PRESETS.length} presets`}
              className="pl-8"
              autoFocus
            />
          </div>

          <Field label="Or paste a direct image URL">
            <Input
              value={iconUrl}
              onChange={(e) => setIconUrl(e.target.value)}
              placeholder="https://…/icon.svg"
            />
          </Field>

          {filteredPresets.length > 0 ? (
            <div className="grid max-h-[300px] grid-cols-2 gap-1.5 overflow-y-auto pr-1 sm:grid-cols-3">
              {filteredPresets.map((preset) => (
                <button
                  key={preset.id}
                  type="button"
                  onClick={() => applyPreset(preset)}
                  className={cn(
                    'flex items-center gap-2 rounded-lg border p-2 text-left transition-colors',
                    iconUrl === preset.iconUrl
                      ? 'border-brand bg-brand-soft'
                      : 'border-border bg-card hover:bg-accent'
                  )}
                >
                  <img
                    src={preset.iconUrl}
                    alt=""
                    className="h-6 w-6 shrink-0 object-contain"
                    loading="lazy"
                  />
                  <span className="min-w-0 flex-1">
                    <span className="block truncate text-xs font-medium text-foreground">
                      {preset.name}
                    </span>
                    <span className="block truncate text-2xs text-muted-foreground">
                      {preset.category}
                    </span>
                  </span>
                </button>
              ))}
            </div>
          ) : (
            <p className="py-8 text-center text-xs text-muted-foreground">
              No presets match “{searchPreset}”.
            </p>
          )}
        </div>
      ) : (
        <div className="space-y-4">
          <div className="rounded-lg border border-border bg-muted/40 p-3 text-xs text-muted-foreground">
            <p className="font-medium text-foreground">In-Tile Live Widget</p>
            <p className="mt-0.5 text-2xs">
              Configure app integration to display live media streams, torrent queues, or DNS stats directly on this tile.
            </p>
          </div>

          <Field label="Integration Type" hint="Auto-detect matches known apps (Plex, qBit, Pi-hole, Jellyfin, etc.) automatically.">
            <Select
              value={integration}
              onChange={(e) => setIntegration(e.target.value)}
              className="w-full h-9"
            >
              <option value="">⚡ Auto-Detect (by name / image)</option>
              <option value="plex">Plex Media Server</option>
              <option value="jellyfin">Jellyfin Media Server</option>
              <option value="qbittorrent">qBittorrent</option>
              {/* These were supported by the server but missing from this list,
                  so the only way to configure one was to hope auto-detect
                  matched the container name. */}
              <option value="radarr">Radarr</option>
              <option value="sonarr">Sonarr</option>
              <option value="bazarr">Bazarr</option>
              <option value="pihole">Pi-hole DNS</option>
              <option value="adguard">AdGuard Home</option>
              <option value="none">None (Disable Widget)</option>
            </Select>
          </Field>

          <Field
            label="Base API URL"
            hint="Leave blank to use the container's published port automatically."
          >
            <Input
              value={integrationUrl}
              onChange={(e) => setIntegrationUrl(e.target.value)}
              placeholder="http://127.0.0.1:8080"
            />
          </Field>

          <Field
            label="API Key / Token"
            hint="Required for Plex (X-Plex-Token), Jellyfin (API key), and Pi-hole (Web password/token)."
          >
            <SecretInput
              isSet={item.integrationSecretsSet?.includes('apiKey') ?? false}
              state={integrationApiKey}
              onStateChange={setIntegrationApiKey}
              placeholder="Optional or required depending on service"
            />
          </Field>
        </div>
      )}
    </Dialog>
  );
}
