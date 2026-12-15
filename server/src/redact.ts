/*
 * Public view of internal state.
 *
 * Every response that can carry a credential goes through one of these
 * functions at the serialisation boundary, and only there: the in-memory state
 * keeps the real values because the prober, the service health scanner, the
 * widget integrations and alert delivery read them. All functions are pure and
 * return new objects; the input is never mutated.
 */
import {
  SECRET_KEY_PATTERN,
  WRITE_ONLY_SETTINGS_KEYS,
  ContainerItem,
  ContainerOverride,
  CustomAppBookmark,
  DashboardSettings,
  FullDashboardState,
  IntegrationSecretsFlag,
  PublicContainerItem,
  PublicContainerOverride,
  PublicCustomAppBookmark,
  PublicDashboardSettings,
  PublicDashboardState,
  PublicUserConfigStore,
  UserConfigStore,
} from './types.js';

export function isSecretKey(key: string): boolean {
  return SECRET_KEY_PATTERN.test(key);
}

function hasValue(value: unknown): boolean {
  return typeof value === 'string' && value.trim() !== '';
}

/** Strips secret keys from an integrationConfig and names the ones that were set. */
export function redactIntegrationConfig(
  config: Record<string, string> | undefined
): { integrationConfig?: Record<string, string> } & IntegrationSecretsFlag {
  if (!config || typeof config !== 'object') return {};

  const integrationConfig: Record<string, string> = {};
  const integrationSecretsSet: string[] = [];
  for (const [key, value] of Object.entries(config)) {
    if (isSecretKey(key)) {
      if (hasValue(value)) integrationSecretsSet.push(key);
    } else {
      integrationConfig[key] = value;
    }
  }
  return { integrationConfig, integrationSecretsSet };
}

/** Applies redactIntegrationConfig to anything that carries an integrationConfig. */
function withRedactedIntegration<T extends { integrationConfig?: Record<string, string> }>(
  item: T
): T & IntegrationSecretsFlag {
  const { integrationConfig, ...rest } = item;
  if (integrationConfig === undefined) return { ...rest } as T & IntegrationSecretsFlag;
  return { ...rest, ...redactIntegrationConfig(integrationConfig) } as T & IntegrationSecretsFlag;
}

export function redactContainer(container: ContainerItem): PublicContainerItem {
  return withRedactedIntegration(container);
}

export function redactCustomApp(app: CustomAppBookmark): PublicCustomAppBookmark {
  return withRedactedIntegration(app);
}

export function redactContainerOverride(override: ContainerOverride): PublicContainerOverride {
  return withRedactedIntegration(override);
}

export function redactSettings(settings: DashboardSettings): PublicDashboardSettings {
  const pub: Record<string, unknown> = { ...settings };
  for (const key of WRITE_ONLY_SETTINGS_KEYS) delete pub[key];

  const out = pub as PublicDashboardSettings;
  out.alertTelegramConfigured =
    hasValue(settings.alertTelegramBotToken) && hasValue(settings.alertTelegramChatId);
  out.alertWhatsappConfigured =
    hasValue(settings.alertWhatsappPhone) && hasValue(settings.alertWhatsappApiKey);
  return out;
}

/**
 * Drops secret-looking keys from a plain record, e.g. a router entry. Boolean
 * values are kept: `hasPassword: true` is a flag, not a credential.
 */
function stripSecretKeys<T>(entry: T): T {
  if (!entry || typeof entry !== 'object' || Array.isArray(entry)) return entry;
  return Object.fromEntries(
    Object.entries(entry).filter(([key, value]) => typeof value === 'boolean' || !isSecretKey(key))
  ) as T;
}

/** Router configs carry `hasPassword`; the password itself lives in secrets.json. */
export function redactRouterConfig<T extends object>(router: T): T {
  return stripSecretKeys(router);
}

export function redactConfig(config: UserConfigStore): PublicUserConfigStore {
  const containers: Record<string, PublicContainerOverride> = {};
  for (const [name, override] of Object.entries(config.containers || {})) {
    containers[name] = redactContainerOverride(override);
  }

  const pub: PublicUserConfigStore & Record<string, unknown> = {
    ...config,
    settings: redactSettings(config.settings),
    containers,
    customApps: (config.customApps || []).map(redactCustomApp),
  };

  // Defence in depth for config sections added later (router entries, for
  // one): whatever they hold, no key that looks like a credential leaves.
  for (const [key, value] of Object.entries(pub)) {
    if (key === 'settings' || key === 'containers' || key === 'customApps') continue;
    if (isSecretKey(key)) delete pub[key];
    else if (Array.isArray(value)) pub[key] = value.map(stripSecretKeys);
  }
  return pub;
}

export function redactState(state: FullDashboardState): PublicDashboardState {
  return {
    ...state,
    containers: state.containers.map(redactContainer),
    config: redactConfig(state.config),
  };
}
