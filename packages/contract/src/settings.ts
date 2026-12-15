import { z } from './zod.js';
import { ContainerOverride, CustomAppBookmark } from './containers.js';
import { RouterConfig } from './routers.js';

export const HostMode = z.enum(['auto', 'lan', 'tailscale', 'custom']).openapi('HostMode');
export const AlertMinSeverity = z.enum(['warn', 'crit']).openapi('AlertMinSeverity');

/**
 * Settings as served. The alert credentials (Telegram bot token and chat id,
 * WhatsApp phone and API key) are write-only and never appear here; the
 * `*Configured` flags say whether a channel has both of its fields.
 */
export const DashboardSettings = z
  .object({
    defaultHostMode: HostMode,
    lanIp: z.string(),
    tailscaleIp: z.string(),
    customHostUrl: z.string().optional(),
    refreshIntervalSec: z.number(),
    title: z.string(),
    /** Only notify at or above this severity. Defaults to warn. */
    alertMinSeverity: AlertMinSeverity.optional(),
    /** How long before an unresolved problem is mentioned again. */
    alertCooldownMinutes: z.number().optional(),
    /** Compose project globs (`*` wildcard) whose containers are shown but never alert, e.g. `cms-pr*`. */
    ephemeralProjectPatterns: z.array(z.string()).optional(),
    alertTelegramConfigured: z.boolean().optional(),
    alertWhatsappConfigured: z.boolean().optional(),
  })
  .openapi('DashboardSettings');
export type DashboardSettings = z.infer<typeof DashboardSettings>;

/**
 * `POST /config/settings`. A partial patch. For the four alert credential
 * fields: absent or `""` keeps the stored value, `null` clears it.
 */
export const SettingsUpdateRequest = z
  .object({
    defaultHostMode: HostMode.optional(),
    lanIp: z.string().optional(),
    tailscaleIp: z.string().optional(),
    customHostUrl: z.string().optional(),
    /** Clamped to 2..300 by the server. */
    refreshIntervalSec: z.number().optional(),
    title: z.string().optional(),
    alertMinSeverity: AlertMinSeverity.optional(),
    /** Clamped to 1..1440 by the server. */
    alertCooldownMinutes: z.number().optional(),
    /** Replaces the whole list. At most 20 globs of `[A-Za-z0-9_.*-]`. */
    ephemeralProjectPatterns: z.array(z.string()).optional(),
    alertTelegramBotToken: z.string().nullable().optional(),
    alertTelegramChatId: z.string().nullable().optional(),
    /** WhatsApp via CallMeBot. Number includes the country code. */
    alertWhatsappPhone: z.string().nullable().optional(),
    alertWhatsappApiKey: z.string().nullable().optional(),
  })
  .openapi('SettingsUpdateRequest');

/** The persisted user configuration, with every secret removed. */
export const UserConfigStore = z
  .object({
    settings: DashboardSettings,
    containers: z.record(z.string(), ContainerOverride),
    customApps: z.array(CustomAppBookmark),
    routers: z.array(RouterConfig).optional(),
  })
  .openapi('UserConfigStore');
export type UserConfigStore = z.infer<typeof UserConfigStore>;
