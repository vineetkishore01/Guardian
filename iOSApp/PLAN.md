# Guardian for iOS: Build Plan

> **Revised by [`docs/UPGRADE-PLAN.md`](../docs/UPGRADE-PLAN.md) (Guardian 2.0).** Where the two disagree, the upgrade plan wins:
> - **decisions (D1–D6):** no login; viewing is open and controls need a paired-device token; the code moves to `apps/ios` in this repo; LAN only (no Tailscale or HTTPS yet); no push notifications yet; free Apple ID
> - onboarding: enter the LAN URL and view straight away; scan the pairing QR code to unlock controls. Face ID and the §6 server profile still apply, without the Tailscale URL for now. §8 push stays out of scope.
> - Swift models are generated from `openapi.json`
> - the verdict, issues and severity come from Core, and are **not** ported to Swift
> - live data uses the `summary` and per-screen SSE topics; widgets use `/api/v1/summary`
> - `/api/v1/meta` capabilities decide which sections appear
>
> The screen designs, visual system and milestones below still apply.

A native SwiftUI client for a self-hosted Guardian server, built for personal use. It is a viewer and remote control for data the server already collects. Guardian's server needs **no changes** for v1.

---

## 1. Principles carried over from the web app

Guardian's web client has a deliberate design language. The iOS app keeps these rules and adapts them to a phone:

| Web rule (source) | iOS translation |
|---|---|
| **One verdict sentence first** (`lib/glance.ts → buildVerdict`) | The first thing on screen is a single status sentence, *"All systems nominal: 21 containers running, CPU load 0.60 on 8 cores…"* or *"Attention required: /mnt/nas 87%…"* |
| **Colour means state, never decoration** (`index.css` tokens) | Green, amber and red only appear when a threshold was crossed. Blue only marks something you can tap. Cyan only marks bytes moving right now. |
| **AMOLED dark theme**: true `#000` page, 4%/6% surfaces, bright hairline borders | The default theme is pure black, so the OLED pixels are off. Light mode follows the system setting. |
| **Never present sample data as real** (`sources.host/docker == 'synthetic'`) | A permanent "Sample data" capsule appears whenever a source is synthetic, and the verdict refuses to say "nominal". |
| **A number must explain itself**: memory split into app/cache/free, load per thread, `% of limit` only when a limit is explicit | These derivations are ported to Swift *as-is* and unit-tested against the TypeScript behaviour. |
| **The server is authoritative for problems** (`problems.ts`) | The app never invents its own alert list. It renders `state.problems`. |

---

## 2. What Guardian exposes (the data contract)

Everything comes from the existing Express API (`server/src/index.ts`). There is no authentication, and CORS is open.

| Need | Endpoint | Notes |
|---|---|---|
| Full snapshot | `GET /api/status` | `FullDashboardState`: host, containers, dockerDf, probes, problems, reclaim, serviceHealth, logSignals, diskTrends, router(s), config, `history` (last 120 samples ≈ 30 min), sources |
| Live stream | `GET /api/live` | SSE. Sends the **full state** each sample (default every 5 s, `refreshIntervalSec`), plus a `: ping` heartbeat every 20 s |
| Metric history | `GET /api/history/:metric?range=1h\|6h\|24h\|7d\|30d` | `HistorySeries` with min/max/avg/latest stats. `metric` ∈ cpu, ram, swap, temp, netRx, netTx, disk, battery |
| Multi-metric | `GET /api/history?metrics=cpu,ram&range=24h` | For comparison overlays |
| Processes | `GET /api/processes?sort=cpu\|mem\|net&limit=&search=` | Top N |
| Container control | `POST /api/containers/:id/{restart,stop,start,update}` | `update` pulls the image and recreates the container. The server re-broadcasts SSE right after. |
| Container logs | `GET /api/containers/:id/logs?tail=200` | `{ lines }` |
| Container metadata | `POST /api/containers/:name/custom` | displayName, icon, URL, pinned, hidden |
| SMART | `GET /api/disks/smart`, `POST /api/disks/smart/refresh` | 60 s TTL on the server |
| Docker prune | `POST /api/docker/prune {scope: dangling\|all}` | |
| Service probes | `POST /api/probes/refresh` | |
| Speedtest | `POST /api/speedtest/run`, `GET /api/speedtest/progress`, `GET /api/speedtest/history` | Poll progress about every 400 ms while a test runs |
| WAN | `POST /api/network/wan/refresh` | |
| Routers | `GET /api/routers` | Payload uses **snake_case** (`uptime_secs`, `used_percent`), so it needs `CodingKeys` |
| Guardian's own logs | `GET /api/logs?level=&scope=&limit=` | `detail: unknown`, so it needs a `JSONValue` type |
| Power | `GET /api/power`, `POST /api/power/{reboot,shutdown} {confirmation}` | Confirmation must equal the **hostname** (`confirmationPhrase`) |
| Settings | `GET /api/config`, `POST /api/config/settings` | |
| Liveness | `GET /api/health` | Cheap. Used for the connection test and for widgets. |

**Implications**
- One SSE connection drives the whole UI. Tapping into a screen never triggers a fetch, except for history, processes, logs and SMART refresh.
- Each SSE frame is a full state, so decoding must happen **off the main actor** and only changed sub-trees should be published, to avoid re-rendering every list each tick (see §4.3).
- `history` in the frame gives about 30 min of sparkline data for free. Longer ranges use `/api/history`.

---

## 3. Information architecture

A `TabView` with five tabs. On iOS 26 it uses the Liquid Glass tab bar automatically. Each tab is a `NavigationStack`.

```
┌──────────┬────────────┬──────────┬──────────┬──────────┐
│ Glance   │ Containers │ Storage  │ Network  │ More     │
│ gauge    │ shippingbox│ internal │ globe    │ ellipsis │
│          │            │ drive    │          │          │
└──────────┴────────────┴──────────┴──────────┴──────────┘
```

- **Glance** is the home screen, answering "is everything OK?" in one second.
- **Containers** replaces the web *Container Fleet* and *App launcher*.
- **Storage** covers volumes, fill trends, physical disks with SMART, and reclaim.
- **Network** covers WAN, speedtest, service probes and the router fleet.
- **More** holds processes, Guardian logs, servers, settings and power.

Badges are taken from the web `SectionNav`: Glance shows the problem count in the worst severity's colour, Containers shows the flagged count, and Network shows the number of services down.

---

## 4. Screen-by-screen design

### 4.1 Glance (home)

```
┌───────────────────────────────────────┐
│ serverx                       ● Live  │  ← large title = hostname
│ Debian 13 · up 10d 4h                 │     status dot pulses gently on each frame
├───────────────────────────────────────┤
│ ▲ Attention required                  │  ← Verdict card, tinted warn-soft
│ /host/mnt/nas 87%, reboot required.   │     tap → Problems sheet
│ ┌─────────────┐ ┌──────────────┐      │
│ │ ⛁ nas 87%   │ │ ↻ Reboot req │  ›   │  ← problem chips, horizontal scroll
│ └─────────────┘ └──────────────┘      │
├───────────────────────────────────────┤
│ ┌───────────────┐ ┌───────────────┐   │
│ │ CPU        ●  │ │ Memory     ●  │   │  ← 2×2 Hero KPIs
│ │ 5.6 %         │ │ 73.5 %        │   │     big rounded mono digits
│ │ ╱╲__╱‾╲_ spark│ │ ▇▇▇▇▅░░ split │   │     CPU: sparkline + load/thread
│ │ load 0.60 · 8t│ │ app·cache·free│   │     Mem: stacked app/cache/free bar
│ └───────────────┘ └───────────────┘   │
│ ┌───────────────┐ ┌───────────────┐   │
│ │ Storage    ●  │ │ Fleet      ●  │   │     Storage: aggregate + tightest
│ │ 554 GB free   │ │ 21 / 23       │   │     Fleet: running/total + flagged
│ │ nas 87% ▲     │ │ 1 unhealthy   │   │
│ └───────────────┘ └───────────────┘   │
├───────────────────────────────────────┤
│ SYSTEM                                │  ← quiet section label
│ Temp 47°C ╱‾╲  · Net ↓61 KB/s ↑8.9 MB/s│
│ Pressure  io 2% · mem 0% · cpu 1%     │  ← PSI, only shown if present
│ Power: Mains 100% · Throttle: Clear   │
│ GPU: Intel UHD 0% · 300/1100 MHz      │  ← rows appear only if data exists
├───────────────────────────────────────┤
│ Housekeeping                          │
│ 1.2 GB dangling images   [Prune]      │  ← only when ≥ 512 MB (PRUNE_THRESHOLD)
└───────────────────────────────────────┘
```

- **Tapping a KPI** opens **Metric Detail** (§4.6).
- **Tapping Fleet** switches to the Containers tab with the "Needs attention" filter on.
- **Pull to refresh** forces `/api/status`. A haptic fires when new data lands.
- A **"synced 3 s ago"** caption is computed on the client clock, as the web app does, because server and phone clocks drift.
- **When disconnected**, the data stays on screen but desaturates to 60% opacity, and a capsule appears: *"Reconnecting… last data 2 min ago"*. Stale numbers are never shown as if they were live.

### 4.2 Problems sheet

A `.sheet` with medium and large detents. Problems are grouped by `scope` (host, disk, container, probe), worst first. Each row has an SF Symbol, label and detail, and a contextual action where one exists:
- container: *Restart* or *View logs*
- disk: *Open disk*
- probe: *Open URL*

### 4.3 Containers

```
┌───────────────────────────────────────┐
│ Containers           [Search]  [⋯]    │
│ [All 23] [Attention 2] [Running] [Stopped]│ ← segmented filter chips
├───────────────────────────────────────┤
│ NEEDS ATTENTION                       │
│ ⬤ sonarr        Unhealthy        ›    │  ← red dot + issue label
│   Healthcheck failing: curl … 503     │
│ ⬤ qbittorrent   CPU throttled    ›    │
├───────────────────────────────────────┤
│ MEDIA  (compose project / category)   │
│ [icon] Jellyfin   0.4% · 512 MB  ⇣⇡   │  ← cyan arrows only when net I/O > 0
│ [icon] Radarr     0.1% · 210 MB       │
│ …                                     │
├───────────────────────────────────────┤
│ ▸ 4 stopped cleanly                   │  ← collapsed (isQuietlyStopped)
└───────────────────────────────────────┘
```

- **Grouping:** "Needs attention" is pinned to the top, then groups by `category`, falling back to `composeProject`, then "Other". Containers marked `hidden` are excluded and `pinned` ones go first. This matches `summarizeFleet` and `isQuietlyStopped`.
- **Icons:** loaded from `iconUrl` with an `AsyncImage` cache, falling back to a coloured monogram.
- **Swipe actions:** leading swipe opens the app URL. Trailing swipes are *Restart* and *Logs*.
- **Context menu (long press):** Open · Restart · Stop/Start · Update image · Logs · Copy URL · Pin/Hide.
- **Destructive confirmation:** *Stop* and *Update* ask for confirmation through a `confirmationDialog` and, if enabled, Face ID. *Restart* is one tap with a haptic and a toast that offers to undo by starting the container again if it stopped.

**Container detail** is pushed onto the stack:
- A header with icon, name, image tag, state capsule and health capsule.
- Gauges: **CPU** as a percentage of its limit when capped (otherwise of the host) and **Memory**, showing "% of limit" *only when `memoryLimitIsExplicit`*.
- Live net and block I/O.
- Diagnostics: restartCount, exitCode, `oomKilled`, `stateError`, and the last 5 health probes as a timeline.
- Network mode (`host` / `container:gluetun → parent`), ports, and a launch button that resolves the URL the same way as the web `resolveContainerUrl`.
- Arr service health issues and log-error signals (`logSignals`) when present.
- A **Logs** button.

**Logs viewer:** monospaced text that follows the tail with auto-scroll, a search field, line highlighting for `error|warn`, and share and copy actions. A **Live** toggle re-polls `tail=200` every 3 s.

### 4.4 Storage

- **Volume cards**, one per mount (excluding `/boot` and `/efi` as the web does):
  - Name and mount point with fs type, a large "87.2 % used", a capacity bar, and free of total.
  - A trend line from `diskTrends`: *"Filling 2.7 GB/day · full in ~41 days"*, *"Freeing…"* or *"Stable"*. `daysUntilFull` is shown **only when the server provides it**.
- **Drive bay:** a grid of physical disks drawn as drive tiles (HDD, SSD or NVMe glyph), each with a health dot and temperature. Tapping one opens **Disk detail**:
  - Model, serial, firmware and power-on time as days.
  - Critical counters (reallocated, pending, uncorrectable, CRC, media errors) are highlighted only when non-zero. Wear % and TBW are shown on SSDs.
  - The full SMART attribute table, collapsed by default.
  - Partitions mapped to their mount points.
  - A "Refresh SMART" button with a warning that it may spin up sleeping disks.
- **Reclaim** (when `reclaim` exists): reclaimable bytes, plus a list of stale download folders with the linked versus copied ratio. This is report-only, as on the server.
- **Docker footprint:** dangling versus unused-tagged images, each with its own prune button. *Prune all* requires confirmation.

### 4.5 Network

- **WAN card:** public IP (tap to copy or reveal, masked by default), ISP and city, ping, and a refresh button.
- **Speedtest:** a large circular gauge driven by `/api/speedtest/progress`. It shows each phase (ping → download → upload) with the live Mbps, and the result lands with a success haptic. Below it is a history chart drawn with Swift Charts, with download and upload lines using viz-1 and viz-2.
- **Services:** probe list with status, latency and HTTP code. `unauthorized` is shown amber rather than red, as the web does. Tapping a row opens the URL in Safari. Pull to refresh calls `/api/probes/refresh`.
- **Router fleet** (when present): one card per node showing role (gateway or AP), live/stale/offline, CPU, memory and uptime, the multi-WAN state with the active link and failover flag, and today's and this month's ISP bandwidth. Router detail adds Wi-Fi radios and a connected-client list with a signal-strength glyph.

### 4.6 Metric detail (from any KPI)

- A large Swift Charts `LineMark` + `AreaMark`, with a gradient fill limited to the series colour.
- A range picker for 1h · 6h · 24h · 7d · 30d, plus min, avg, max and latest stat tiles.
- **Scrubbing:** dragging the chart shows a `RuleMark` with a value callout, and a selection haptic ticks at each bucket.
- The companion series overlay is ported from `MetricDetailPage` `COMPANION` (for example, netRx paired with netTx).
- Thresholds are drawn as dashed amber and red `RuleMark`s, so it's clear why something is coloured.
- CPU detail adds a per-core strip, iowait, steal and a **Top processes** list. Memory detail adds the app/cache/free/other breakdown and swap traffic.

### 4.7 More

- **Processes:** a searchable list sortable by CPU, MEM or NET. It auto-refreshes every 5 s while visible.
- **Guardian logs:** filter by level and scope.
- **Servers:** manage server profiles (§6).
- **Settings:** server-side settings (title, refresh interval, alert severity and cooldown). Telegram and WhatsApp secrets are write-only fields and are never displayed. App settings cover theme, Face ID for actions, and haptics.
- **Power:** reboot and shutdown appear only if `/api/power` reports `enabled`. The flow is a sheet → type the hostname (the server's confirmation phrase) → Face ID → POST. The button is a full-width red slider ("Slide to reboot serverx") so it can't be triggered by accident.

---

## 5. Visual design system

Tokens are taken directly from `client/src/index.css`, so both clients look like one product.

| Token | Dark (default) | Light | Use |
|---|---|---|---|
| background | `#000000` | `hsl(220 20% 97%)` | Page |
| card | `hsl(0 0% 4%)` | `#FFFFFF` | Surfaces |
| elevated | `hsl(0 0% 6%)` | `#FFFFFF` + shadow | Sheets, menus |
| border | `hsl(0 0% 17%)` | `hsl(220 15% 89%)` | Hairline, 0.5 pt. Carries all separation on black. |
| muted text | `hsl(0 0% 63%)` | `hsl(220 9% 46%)` | Labels |
| brand | `hsl(217 91% 62%)` | `hsl(222 84% 55%)` | Tappable only, also the app tint |
| ok / warn / crit | `158 64% 48%` / `38 92% 58%` / `351 83% 63%` | light variants | State only |
| *-soft | 10–11% L tints | 95–96% L tints | Problem card fills |
| io | `hsl(189 78% 55%)` | `hsl(192 82% 34%)` | Live throughput only |
| viz-1…4 | `#2f6fe4 #c96a2a #8b5cf6 #12a37b` | same | Chart series in fixed order |

- These are implemented as a `Theme` asset catalog of named colours with Any/Dark appearances, plus a `Color.guardian.ok` style extension.
- **Typography:**
  - Labels use SF Pro.
  - Hero numbers use **SF Pro Rounded, `.monospacedDigit()`**, weight semibold, size 34–40. Units are rendered smaller, as in the web `Readout`/`splitUnit`.
  - Technical strings (mounts, devices, images) use SF Mono `.footnote`.
  - Everything respects **Dynamic Type**. At accessibility sizes the KPI grid collapses to one column.
- **Shape:** 16 pt continuous corner radius on cards, 12 pt on chips, and an 8 pt spacing grid.
- **Motion:**
  - Numbers animate with `.contentTransition(.numericText())` on every frame, so values roll instead of jumping.
  - Sparklines append points with a 300 ms ease.
  - The status dot does a short `.symbolEffect(.pulse)` on each frame.
  - A problem appearing triggers `.bounce` on the verdict icon and a *warning* haptic. Nothing else animates continuously.
  - All of it is disabled under Reduce Motion.
- **Haptics:** `.selection` on chart scrubbing, `.success` when an action completes, `.warning` when a new crit problem appears while the app is open, and `.impact(.rigid)` at the power-slider threshold.
- **Icons:** SF Symbols throughout: `cpu`, `memorychip`, `internaldrive`, `thermometer.medium`, `network`, `shippingbox`, `bolt.fill`, `exclamationmark.triangle.fill`, and so on. Container icons come from the server's `iconUrl`.
- **Accessibility:** every gauge has an `accessibilityValue` written as a sentence (*"Memory 73 percent, 2.7 of 3.7 gigabytes"*). Status is never conveyed by colour alone: there is always a symbol or word too.

---

## 6. Connectivity, security and server profiles

- **Server profile:** name, LAN URL, Tailscale URL, optional custom URL, and an *Auto* mode, mirroring the web `defaultHostMode`. Auto races `GET /api/health` on each URL with a 1.5 s timeout and uses the first to answer. It re-races when `NWPathMonitor` reports a network change. Multiple profiles are supported, so it scales to more than one host later.
- **First run:** an onboarding screen ("Add your Guardian") with a URL field, a *Test connection* button that shows hostname and version from `/api/status`, and Bonjour discovery as a stretch goal.
- **ATS:** Guardian is plain HTTP, so the app sets `NSAllowsLocalNetworking` plus explicit exception domains for the Tailscale address. **No global `NSAllowsArbitraryLoads`.** `NSLocalNetworkUsageDescription` is required for LAN access.
- **Remote access:** via Tailscale only. The app shows a one-line hint when neither URL is reachable and you're on cellular.
- **Face ID gate** (`LocalAuthentication`) for stop, update, prune-all and power. It can be turned off in Settings.
- **Secrets:** v1 stores none, because Guardian has no auth. If an API token is added to the server later, it goes in the Keychain with `kSecAttrAccessibleAfterFirstUnlock` so widgets can read it.

---

## 7. App architecture

```
iOSApp/
├── Guardian.xcodeproj
├── Guardian/                     # app target
│   ├── App/                      GuardianApp.swift, RootView (TabView), AppEnvironment
│   ├── Core/
│   │   ├── Models/               Codable mirrors of server/src/types.ts (one file per domain)
│   │   ├── API/                  GuardianClient (async REST), LiveStream (SSE), Endpoint enum
│   │   ├── Store/                TelemetryStore (@Observable, @MainActor), ServerStore
│   │   └── Derive/               Glance.swift (verdict, fleet, storage, memory),
│   │                             ContainerIssues.swift, Formatting.swift. Pure ports of the TS
│   ├── DesignSystem/             Theme, Readout, StatusDot, Capsule, Card, Sparkline, Gauge
│   ├── Features/
│   │   ├── Glance/  Containers/  Storage/  Network/  More/  MetricDetail/  Problems/
│   │   └── Onboarding/  Power/
│   └── Resources/                Assets.xcassets (Theme colours), Info.plist
├── GuardianKit/                  # local Swift package shared by the app and the widget
│   └── (Models, API, Derive, Snapshot cache)
├── GuardianWidgets/              # WidgetKit + Live Activity + Control extension
└── GuardianTests/                # decoding fixtures + derivation parity tests
```

- **`LiveStream`:** an `actor` reading `URLSession.bytes(for:)` from `/api/live`. It parses `data:` lines, ignores `:` heartbeats, and decodes with `JSONDecoder` off the main actor. It yields `AsyncStream<FullDashboardState>`. It reconnects with backoff (1 → 2 → 5 → 10 s). A watchdog marks the stream stale if no byte arrives for 45 s, which is the 20 s heartbeat × 2 plus slack.
- **`TelemetryStore`:** `@Observable @MainActor`. Holds `state`, `connection` (`.live`, `.reconnecting(since:)`, `.offline`) and `lastSyncAt`. It runs derivations once per frame into cached properties such as `verdict`, `fleet` and `storage`, so views never recompute them, matching the web's "derived in one place" rule.
- **Lifecycle:** on `scenePhase == .background` the stream closes, because iOS would kill it anyway and it wastes the server's resources. On `.active` it does `/api/status` immediately and then reopens SSE.
- **Mutations:** `GuardianClient` performs the POST and parses `{error}` bodies into user-facing messages. The server re-broadcasts SSE after each action, so the UI updates itself. A temporary "Restarting…" state is shown on the row until the next frame arrives.
- **Shared snapshot:** after each frame the store writes a slim `WidgetSnapshot` (verdict, KPIs, top 3 problems, fleet counts, 30-pt CPU series) into the **App Group** container and calls `WidgetCenter.reloadTimelines` at most once every 5 minutes.
- **Dependencies:** none. URLSession, Swift Charts, WidgetKit, ActivityKit, AppIntents and LocalAuthentication are all first-party.

**Decoding robustness.** The server adds optional fields over time, so every model field that is optional in TS is optional in Swift. Enums decode with an `unknown` fallback, so a new container `state` never crashes the app. Router payloads use explicit `CodingKeys`.

---

## 8. System integrations

| Feature | What it shows / does | Phase |
|---|---|---|
| **Home Screen widget** (small) | Status dot plus a one-word verdict ("Nominal" or "2 issues"), with CPU and memory | v1 |
| **Home Screen widget** (medium) | Verdict sentence, 4 mini KPIs, and a CPU sparkline | v1 |
| **Lock Screen widgets** | Circular gauge for CPU or storage, and an inline "serverx · 2 issues" | v1.1 |
| **Interactive widget** | "Restart" button on a container chosen in widget config (an AppIntent) | v1.1 |
| **Live Activity / Dynamic Island** | Speedtest in progress (phase and Mbps), and container update in progress | v1.1 |
| **App Intents / Shortcuts / Siri** | "Guardian status", "Restart *container*", "Run speedtest", "Free disk space on serverx" | v1.1 |
| **Control Center control** | Toggle-style button: run speedtest, or open Guardian | v1.2 |
| **Spotlight** | Containers indexed so typing "jellyfin" opens its detail page | v1.2 |

**Widget data freshness.** Widgets fetch `/api/status` themselves in `getTimeline`, with the App Group snapshot as a fallback. iOS gives widgets about 40–70 refreshes a day, so they show "as of 14:32" and **grey out** when the snapshot is older than 30 minutes.

**Push notifications are not in v1.** Real-time alerts need APNs, which requires the paid developer account and a server-side change to send pushes. Guardian already alerts through **Telegram and WhatsApp** (`alerts.ts`), which reach the phone today. If you want native pushes later, the cheapest path is adding an `ntfy` channel to `alerts.ts`, with no app change. True APNs is Phase 4.

---

## 9. Testing and verification

- **Fixture decoding:** capture real `/api/status`, `/api/history/cpu`, `/api/routers` and `/api/disks/smart` JSON from serverx into `GuardianTests/Fixtures/`. Every model must decode them. Fixtures are scrubbed of public IPs and serials before committing.
- **Derivation parity:** table tests porting the cases behind `buildVerdict`, `containerIssues`, `breakdownMemory`, `summarizeStorage` and `loadSeverity`, so the iOS and web clients give the same verdict on the same frame.
- **SSE parser:** tests for split chunks, multi-line `data:`, heartbeats and malformed frames.
- **Previews:** every feature view gets previews driven by fixtures (healthy, warning, critical, synthetic and offline), checked with `RenderPreview` in light, dark and large Dynamic Type.
- **On device:** run against serverx on LAN, then over Tailscale on cellular. Kill the server mid-stream to check the reconnect and stale UI.

---

## 10. Milestones

| # | Milestone | Outcome |
|---|---|---|
| **M0** | Skeleton | Xcode project (iOS 18+, Swift 6, strict concurrency), GuardianKit package, Theme, App Group, ATS config, onboarding and server profile |
| **M1** | Data layer | Models + fixtures + decoding tests, `GuardianClient`, `LiveStream`, `TelemetryStore`, derivation ports + parity tests |
| **M2** | Glance | Verdict card, problems sheet, Hero KPIs, system rows, housekeeping, connection states |
| **M3** | Containers | Grouped list, filters, search, swipe and context actions, detail, logs, Face ID gate |
| **M4** | Storage | Volumes and trends, drive bay, disk SMART detail, reclaim, prune |
| **M5** | Network | WAN, speedtest gauge and history, services, router fleet and detail |
| **M6** | Metric detail + More | Charts with ranges and scrubbing, processes, Guardian logs, settings, power flow |
| **M7** | Widgets | Small and medium Home Screen widgets backed by the App Group snapshot |
| **M8** | Polish | Haptics, motion, accessibility audit, app icon (shield glyph on black), on-device testing over LAN and Tailscale |
| **v1.1+** | Extras | Lock Screen widgets, Live Activities, App Intents/Siri, interactive widget, Control Center, Spotlight |

M0–M3 alone give a useful app ("is it OK, and restart the broken thing"). Each milestone is a buildable, runnable checkpoint.

---

## 11. Decisions to confirm

1. **Minimum iOS:** iOS 18 (recommended: Swift Charts scrubbing APIs and the modern widget APIs) or iOS 26 only (full Liquid Glass, simpler code)?
2. **Signing:** free Apple ID (reinstall every 7 days) or paid account (1-year installs, TestFlight, and a path to APNs)?
3. **Repo placement:** keep `iOSApp/` on this branch in the Guardian repo, or move it to its own private repo? The public `main` is meant to stay clean, as with the website.
4. **iPad:** v1 is iPhone-only. iPad would get a `NavigationSplitView` sidebar layout later.
