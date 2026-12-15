# Guardian 2.0: Service + Clients Upgrade Plan

**Goal:** split Guardian into a **headless service** that runs on each homelab (Guardian Core) and **clients** that connect to it: the existing web UI, a new iOS app, and later widgets, Shortcuts, and possibly Android or a CLI.

**Basis:** this assessment comes from the code on `vineet-personal-guardian` (v1.1.0) and from a read-only survey of the reference deployment, **serverx** (Debian 13, 8 threads, 11 GiB RAM, 42 containers, 5 physical disks, 2 OpenWrt routers), taken on 2026-12-15.

## Decisions (2026-12-16)

| # | Question | Decision |
|---|---|---|
| D1 | Login? | **No login and no passwords.** Each person runs their own instance. |
| D2 | Protection model | **Reading is open; control requires pairing.** Anyone on the network can view telemetry, which never contains secrets. Container control, prune, settings and power need a **paired-device token**. |
| D3 | Where the iOS code lives | **This repo**, as `apps/ios` in the monorepo |
| D4 | Remote access | **LAN only for now.** Plain HTTP to the LAN address under `NSAllowsLocalNetworking`. Tailscale or HTTPS access is deferred. |
| D5 | Notifications | **Deferred.** Telegram and WhatsApp alerts stay as they are. The app ships on a free Apple ID (reinstall from Xcode every 7 days) until push is taken up. |
| D6 | Phase 0 hotfix release | **No separate 1.1.1.** The fixes are folded into 2.0: secret redaction and CORS in Phase 1, payload trimming in Phase 3. |

---

## 1. What serverx shows today

### 1.1 Deployment facts

| Observation | Evidence | Why it matters for the split |
|---|---|---|
| Image is built locally as `guardian:personal` from a checkout of this branch; it is not pulled from GHCR | `docker image ls`; `Projects/Guardian` at `6223833` | No release pipeline yet. A server–client contract needs versioned releases. |
| `network_mode: host`, `privileged: true`, Docker socket, `/`, `/dev`, `/proc` and `/sys` mounted | `docker inspect guardian` | Guardian is effectively **root on the host**. Note that mounting the socket `:ro` does not stop Docker API writes. |
| Listens on **`0.0.0.0:3001` with no authentication** | `ss -ltnp` | Any device on the LAN or tailnet can use the API, including IoT devices, guests and compromised containers. |
| `ENABLE_POWER_CONTROLS=true`, run through a helper container on the Docker socket | env, `power.ts` | The only safeguard on reboot or shutdown is typing the hostname, and the hostname is shown in the UI and returned by `/api/power`. |
| Also routed through Traefik as `guardian.<domain>` with **no auth middleware** and a **self-signed certificate**. The domain resolves to the LAN IP and the Cloudflare tunnel has been decommissioned. | `traefik/dynamic/services.yml`, `tls.yml`, `docker-compose.yml` | It isn't on the internet today. But the self-signed certificate will be rejected by iOS App Transport Security, so mobile access needs a real certificate. |
| Tailscale is running on serverx, and the tailnet already has iPhone and iPad nodes | `tailscale status` | Tailscale is a realistic remote-access path for the mobile clients. |
| Resource use is **1.7 % CPU and 34 MiB** RAM against a 0.5 CPU / 128 MiB limit, with 34 Docker stats streams | `docker stats` | The service is light. The split adds work in serialisation and auth, not collection, so there's headroom. |
| Sample interval is 15 s; the data directory is 568 KB (history 355 KB, disk trend 142 KB, logs 52 KB) | `/api/config`, `ls data/` | State is small and file-based, which is fine for a single-node service. |

### 1.2 Payload measurements (`GET /api/status`, the same frame `/api/live` pushes)

| Slice | Bytes | Note |
|---|---|---|
| **Total** | **108,189** | **Not compressed** (no `compression` middleware). Gzip brings it to 16,002 bytes. |
| `containers` (42) | 67,001 | **`healthLog` alone is 31,281 bytes**, which is 29 % of every frame, and only the detail view needs it |
| `host` | 19,499 | `physicalDisks` with full SMART tables is 14,554 bytes, but SMART data changes once a minute |
| `history` | 13,954 | 120 points, resent in full on every frame |
| `routers` + `router` | 6,435 | The primary router is sent twice |
| `config` | 2,820 | Static configuration, resent on every frame |

At 15 s intervals that is **≈ 26 MB per hour per connected client**. That's tolerable on a LAN browser, but **too much for a phone on cellular over Tailscale**, and impossible for a widget. Roughly 85 % of each frame is data that didn't change or that the screen doesn't display.

### 1.3 Security findings, confirmed live

1. **Integration API keys are sent to every client.** `containers[].integrationConfig.apiKey` is present in `/api/status` and in each SSE frame for **jellyfin, prowlarr, sonarr and radarr**. Anyone who can reach port 3001 can read the Sonarr, Radarr, Prowlarr and Jellyfin admin keys.
2. **Alert credentials aren't redacted either.** `GET /api/config` and `state.config.settings` would return `alertTelegramBotToken` and `alertWhatsappApiKey` once they're set (`store.ts` sanitises input but never redacts output). They aren't set on serverx today, so this is a latent leak.
3. **The unauthenticated control plane is root on the host:** container stop/start/update, Docker prune, and power through the Docker socket.
4. `cors()` allows **any origin**, so any web page open on a LAN browser can call the API through the browser (a drive-by request to `/api/containers/x/stop`).

### 1.4 Live problems Guardian is reporting on serverx right now

These are operational issues, not part of the upgrade, but **two are urgent**:

- **crit: `/` projected full in about 6 days** (85 % used). Investigate today.
- **crit:** the WhatsApp messenger container is unhealthy.
- warn: `/mnt/nas` at 90 %.
- warn: three `cms-pr*-proxy` preview containers are reported as "logging errors". This is **alert noise from short-lived PR environments**, so the plan includes per-container muting (§5, Phase 1).
- warn: "Jellyfin unreachable" while the container itself reports healthy. This is probably a wrong `integrationConfig.url` (a false positive).

---

## 2. Coupling in the current code

| Coupling | Where | Effect on the split |
|---|---|---|
| The server serves the web bundle and owns `*` routing | `index.ts` (`express.static`, `app.get('*')`) | Fine to keep as a convenience, but the API must not assume the web client exists |
| The web client uses **relative `/api/...` URLs** in 12 files (20 call sites besides the live hook) | `App.tsx`, `SettingsModal`, `PowerMenu`, `ProcessModal`, … | The web client can't be pointed at another Guardian. It needs a single typed API client with a base URL. |
| **Types are copied by hand** between `server/src/types.ts` and `client/src/types/dashboard.ts` | both files | A third client (Swift) would make three copies drift apart. The contract needs a single source. |
| **Business logic is split.** Problems are derived on the server (`problems.ts`, good), but the **verdict, fleet summary, memory breakdown and container issues are derived in the client** (`glance.ts`, `utils.ts → containerIssues`) | client lib | Every client would have to re-implement this. It belongs in Core so web and iOS can't disagree. |
| One endpoint returns everything, with no versioning and no `meta`/`version` endpoint | `/api/status`, `/api/live` | Clients can't detect capabilities or an outdated server |
| Errors are inconsistent: `{error}`, `{ok:false,error}`, or no body at all | various handlers | Every client has to special-case errors |
| The docs are out of date: AGENTS.md lists `apps.json` and `settings.json`, but the real store is `guardian.json` + `secrets.json`, and the Dockerfile uses Node 20, not 22 | AGENTS.md vs `data/`, Dockerfile | Fix as part of the restructure |

---

## 3. Target architecture

```
                ┌────────────────────── homelab host ──────────────────────┐
                │  Guardian Core (one container, headless-capable)          │
                │  ┌──────────────┐  ┌─────────────┐  ┌──────────────────┐  │
                │  │ Collectors   │→ │ State +     │→ │ API v1           │  │
                │  │ host, docker │  │ Derivations │  │ REST + SSE topics│  │
                │  │ smart, net…  │  │ (verdict,   │  │ control: paired  │  │
                │  └──────────────┘  │  problems,  │  │ OpenAPI contract │  │
                │  ┌──────────────┐  │  fleet…)    │  └────────┬─────────┘  │
                │  │ Actions      │← └─────────────┘           │            │
                │  │ (scoped,     │  ┌─────────────┐           │            │
                │  │  audited)    │  │ Alerts      │→ Telegram │            │
                │  └──────────────┘  │ (server)    │  WhatsApp │            │
                │                    └─────────────┘ APNs later│            │
                │  optional: bundled Web UI served at /         │            │
                └───────────────────────────────────────────────┼────────────┘
                                         LAN / Tailscale / proxy │ HTTPS
                       ┌──────────────────┬──────────────────────┼─────────┐
                       ▼                  ▼                      ▼         ▼
                   Web client        iOS app             iOS widgets   CLI / HA
                  (React, typed     (SwiftUI, generated   (summary     (future)
                   TS client)        Swift client)         topic only)
```

**Principles**
1. **Core is the product, and clients only present it.** Every judgement ("is this a problem?", "what's the verdict?", "is this container OK?") is computed once, in Core, and sent as data.
2. **The contract is versioned and generated.** Clients are built against an OpenAPI document, never against hand-copied types.
3. **Frictionless but safe.** No login: reading is open, control needs a paired-device token, and secrets are write-only.
4. **Clients pay only for what they show.** A summary topic for widgets and the home screen, separate detail topics, and compressed transport.
5. **Keep homelab ergonomics.** It's still one container and one compose file, and the web UI is still served by default.

---

## 4. Proposed repository layout

npm workspaces, the same tooling the repo already uses:

```
Guardian/
├── packages/
│   └── contract/          # zod schemas = single source of truth
│       ├── src/*.ts       #   → TS types (z.infer) for core + web
│       └── openapi.json   #   → generated; feeds the Swift generator
├── apps/
│   ├── core/              # today's server/ (collectors, store, alerts, API v1)
│   ├── web/               # today's client/ (uses a generated typed client)
│   └── ios/               # SwiftUI app (see iOSApp/PLAN.md); Swift models generated
│                          #   from openapi.json via swift-openapi-generator
├── router-telemetry/      # unchanged (Rust)
├── Dockerfile             # builds core (+ web bundle unless GUARDIAN_WEB=false)
└── docs/
```

Decided (D3): the iOS app lives in this monorepo as `apps/ios`, so it always builds against the same contract as Core.

---

## 5. Phased plan

Every phase ships on its own and leaves serverx working. Security fixes come first in Phase 1, before any new client increases exposure. There is no separate hotfix release (D6).

### Phase 1: Safe API v1 contract (about 1–1.5 weeks)

**1a. Security and hygiene. Do these first; they were the old Phase 0.**

| Change | Effect on serverx |
|---|---|
| **Redact secrets in every response.** Replace `integrationConfig.apiKey`, alert tokens and router passwords with `hasApiKey: true`-style flags, and keep the values in `secrets.json` (already used for routers). This is a requirement of D2: once reading is open, telemetry must never carry a credential. | The 4 exposed API keys drop to 0 |
| **Restrict CORS** to same-origin plus `GUARDIAN_ALLOWED_ORIGINS`. The native app isn't affected, because CORS only applies to browsers. | Closes the drive-by browser attack |
| Add **`compression`** middleware, flushing after each SSE frame | 108 KB → ~16 KB per frame |
| Fix the docs (AGENTS.md store names, Node version) | — |

**1b. The contract**
- Create `packages/contract` with **zod** schemas for every request and response, and generate `openapi.json` from them (`zod-to-openapi`). In dev and test, Core checks its own responses against the schemas.
- Mount the API at **`/api/v1/*`** and keep `/api/*` as an alias for one minor version.
- Add **`GET /api/v1/meta`**: `{ version, apiLevel, instanceId, hostname, capabilities: { docker, smart, gpu, routers, power, speedtest, reclaim }, sources }`.
- Use **one error envelope**: `{ error: { code, message, detail? } }`.
- **Move derivations into Core.** The verdict, fleet and storage summaries, memory breakdown and per-container `issues[]`/`severity` become fields of the state. This ports `client/src/lib/glance.ts` and `containerIssues` to `apps/core/src/derive/`.
- **Per-container alert controls:** a `guardian.alerts=off` label or a UI toggle, a "mute for 24 h" action, and **ephemeral** Compose project patterns (e.g. `cms-pr*`) that are shown but never alert.

### Phase 2: Control pairing, with no login (about 1 week)

**Model (D1, D2):** there are no accounts, passwords or login screen. **Reading is open:** every `GET`, plus the `summary` and live topics, needs no credentials. **Every state-changing endpoint needs a device token:** container start, stop, restart and update, prune, probe and SMART refresh, speedtest, WAN refresh, settings, routers, custom apps, and power.

| Piece | Design |
|---|---|
| **First pairing** | On first start Core prints a **one-time pairing code** (6 digits, valid 10 minutes, regenerated on demand) to the container log: `docker logs guardian`. Whoever has shell access to the host owns the instance, which is the natural trust anchor for a self-hosted tool. |
| **Pairing the browser** | When an unpaired web UI tries a control action, it shows a quiet "Unlock controls" prompt. Entering the code sets a **device token in an `httpOnly`, `SameSite=Strict` cookie**. Viewing never prompts. |
| **Pairing the iPhone** | A paired web UI → *Devices → Pair iPhone* shows a **QR code** (`guardian://pair?url=<lan-url>&code=<one-time code>`). The app scans it, swaps the code for a token and keeps it in the Keychain. Typing the code from the logs also works, as a fallback. |
| **Tokens** | Random 256-bit, stored as hashes in `secrets.json`. Each has a name, created time, last-seen time and last IP. They can be listed and revoked from *Devices*. |
| **Power** | Also needs the typed hostname confirmation as today, and Face ID on iOS. |
| **Audit** | Every control action is logged with the device name, IP and result, using the existing logger. |
| **Brute-force protection** | Pairing allows 5 attempts per minute per IP, and the code is invalidated after 10 failures. |
| **Escape hatch** | `GUARDIAN_CONTROL_AUTH=off` restores today's fully open behaviour. The web UI then shows a permanent "Controls unprotected" badge. |

### Phase 3: Efficient live transport (about 1 week)

- **Trim the payload:** take `healthLog` out of list payloads (keep the last probe's code and a 120-character summary; the full log moves to `GET /containers/:id`), and send `physicalDisks` only when the SMART cache refreshes. This saves 31 KB + 14 KB per frame.
- **Topic-based SSE:** `GET /api/v1/live?topics=summary,containers,host` with named events.
  - **`summary`** (target **under 3 KB**): verdict, problems, KPI numbers, fleet counts and sources, sent every tick.
  - **`containers`** sends **diffs** keyed by id, with a snapshot on connect or resync (`Last-Event-ID`).
  - `host`, `storage` (only when it changes), `network`, `routers`.
  - `history` is no longer pushed: clients fetch `/api/v1/history` once and append from `summary`.
- **`GET /api/v1/summary`** (with ETag) for widgets and Shortcuts.

### Phase 4: Repository restructure and web client migration (about 1 week)

- Move `server/` → `apps/core` and `client/` → `apps/web`, add `packages/contract`, and add **`apps/ios`** (D3).
- Give the web client **one generated, typed API client**, replacing the 20 scattered `fetch` calls. It uses the Phase 3 topics and the Phase 2 "Unlock controls" flow.
- Remove `glance.ts` and `containerIssues` from the web client.
- The Dockerfile builds `core` and bundles `web` by default. `GUARDIAN_WEB=false` gives a headless install.

### Phase 5: iOS app (`apps/ios`; screen and visual design in `iOSApp/PLAN.md`)

- **Onboarding:**
  - Scan the pairing QR code, or enter the LAN URL by hand.
  - Check `/api/v1/meta`, which shows the hostname, version and capabilities.
  - Store the token in the Keychain, shared with widgets through an App Group.
  - **Viewing works before pairing.** Controls show an "Unlock controls" prompt until a token exists.
- **Models are generated** from `openapi.json`, and **no derivation logic lives in Swift**.
- **Data:** live screens use the `summary` topic plus whatever topic the screen needs. Widgets use `/api/v1/summary`, which needs no token because reading is open.
- **`/meta` capabilities** decide which tabs and sections appear.
- **Network (D4):** LAN only. ATS allows plain HTTP only through `NSAllowsLocalNetworking`. `NSLocalNetworkUsageDescription` is required. Away from home, the app shows a clear "Not on your home network" state with the last data it received.
- **Signing (D5):** free Apple ID for now, so the app is reinstalled from Xcode every 7 days. Widgets need an App Group, which a free Personal Team can create.

### Phase 6 (deferred): Remote access

When it's needed: `tailscale serve` for a valid `*.ts.net` HTTPS address. Serverx already runs Tailscale, as do your iPhone and iPads. Alternatively a trusted DNS-01 certificate in Traefik. The app then gets a second URL per server, and picks whichever answers fastest.

### Phase 7 (deferred): Notifications

When it's needed (this requires the paid Apple Developer account): Core holds an Apple push key (`.p8`) and sends **directly to Apple's push service**, so no relay is needed for a personal app. Devices register their push tokens through the paired-device API. Problem diffing already exists in `alerts.ts`, so push becomes one more channel alongside Telegram and WhatsApp. Alerts arrive anywhere, even with the app LAN-only, because serverx only connects out to Apple.

### Phase 8: Releases and operations (alongside the other phases)

- **CI:** typecheck, test and contract-diff on PRs (a breaking API change without a version bump fails the build). A `v2.x` tag builds the multi-arch GHCR image and attaches `openapi.json`.
- **serverx moves from a local `guardian:personal` build to a pinned GHCR tag.**
- **Least privilege:** test `cap_add: [SYS_RAWIO]` plus specific devices instead of `privileged: true`. Offer a **read-only docker-socket-proxy** profile for telemetry-only installs.
- Compatibility: clients support the current `apiLevel` and the one before it.

---

## 6. Sequencing and effort

```
Phase 1  █████                  redact secrets, CORS, gzip → contract, /v1, /meta, derivations → core
Phase 2       ████              pairing tokens for control (read stays open)
Phase 3           ████          payload trim, topic SSE, diffs, /summary
Phase 4               ████      monorepo, web on typed client
Phase 5        ███████████      iOS (fixtures after Phase 1; controls after Phase 2)
Phase 6/7                    …  remote access, push (deferred)
Phase 8  ─────────────────────  CI and contract checks grow alongside
```

## 7. Success criteria, checked on serverx

| Metric | Today | Target |
|---|---|---|
| Secrets in any API response | 4 API keys | 0 |
| Control endpoints callable without a paired device | all of them | none (unless `GUARDIAN_CONTROL_AUTH=off`, with a visible badge) |
| Login or password prompts for viewing | 0 | 0 (it stays frictionless) |
| Bytes per tick, phone on Glance | 108 KB | under 3 KB |
| Bytes per tick, web full dashboard | 108 KB | under 15 KB |
| Type definitions maintained by hand | 2 copies | 0 (generated) |
| Clients re-implementing verdict/issues logic | web | none |
| Core CPU / RAM on serverx | 1.7 % / 34 MiB | ≤ 2.5 % / ≤ 60 MiB |
| Noise alerts from short-lived containers | 3 | 0 |

## 8. Still open

- **Paid Apple Developer account:** only needed for Phase 7 (push), or to stop reinstalling every 7 days.
- **Timing of remote access (Phase 6):** revisit once the LAN-only app is in daily use.
