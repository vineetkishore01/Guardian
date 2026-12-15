import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import type { FullDashboardState } from './types.js';
import { getInstanceId } from './secrets.js';
import { getPowerCapability } from './power.js';
import { routerFleetManager } from './collectors/routerFleet.js';
import { isDockerLive } from './collectors/docker.js';
import { isHostDataLive } from './collectors/host.js';
import { isControlAuthEnabled } from './auth.js';

/*
 * `GET /meta`: who this server is and what it can do. Clients read it once on
 * connect to tell two servers apart (instanceId), to refuse a server that is
 * too old (apiLevel), and to hide sections the host cannot serve.
 */

/** Bumped on any contract change a deployed client cannot tolerate. Mirrors API_LEVEL in @guardian/contract. */
export const API_LEVEL = 1;

function readVersion(): string {
  // src/meta.ts under tsx and dist/meta.js in the image both sit one level below package.json.
  const here = path.dirname(fileURLToPath(import.meta.url));
  try {
    const pkg = JSON.parse(fs.readFileSync(path.join(here, '..', 'package.json'), 'utf8')) as { version?: string };
    return pkg.version ?? '0.0.0';
  } catch {
    return '0.0.0';
  }
}

export const GUARDIAN_VERSION = readVersion();

export interface Meta {
  version: string;
  apiLevel: number;
  instanceId: string;
  hostname: string;
  capabilities: {
    docker: boolean;
    smart: boolean;
    gpu: boolean;
    routers: boolean;
    power: boolean;
    speedtest: boolean;
    reclaim: boolean;
    controlAuth: boolean;
  };
  sources: { host: 'live' | 'synthetic'; docker: 'live' | 'synthetic' };
}

export function buildMeta(state: FullDashboardState | null): Meta {
  const dockerLive = isDockerLive();
  return {
    version: GUARDIAN_VERSION,
    apiLevel: API_LEVEL,
    instanceId: getInstanceId(),
    hostname: state?.host.hostname ?? 'unknown',
    capabilities: {
      docker: dockerLive,
      smart: (state?.host.physicalDisks?.length ?? 0) > 0,
      gpu: (state?.host.gpu?.length ?? 0) > 0,
      routers: routerFleetManager.getRouterConfigs().length > 0,
      power: getPowerCapability().enabled,
      speedtest: true,
      reclaim: dockerLive,
      controlAuth: isControlAuthEnabled(),
    },
    sources: {
      host: isHostDataLive() ? 'live' : 'synthetic',
      docker: dockerLive ? 'live' : 'synthetic',
    },
  };
}
