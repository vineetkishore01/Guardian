//
//  GuardianAPI.swift
//  Guardian
//
//  GENERATED from packages/contract/openapi.json by
//  packages/contract/scripts/generate-swift.ts. Do not edit by hand:
//  run `npm run generate:swift -w @guardian/contract`.
//
//  Contract 1.1.0, API level 1.
//

import Foundation

/// Every type of the Guardian API v1 wire format.
nonisolated enum API {
    /// The API level this build was generated against. Compare with `Meta.apiLevel`.
    static let level = 1
}

/// A JSON value of any shape, for the few untyped fields (`ApiError.detail`).
nonisolated enum JSONValue: Codable, Sendable, Hashable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case array([JSONValue])
    case object([String: JSONValue])
    case null

    init(from decoder: any Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let v = try? c.decode(Bool.self) { self = .bool(v) }
        else if let v = try? c.decode(Double.self) { self = .number(v) }
        else if let v = try? c.decode(String.self) { self = .string(v) }
        else if let v = try? c.decode([JSONValue].self) { self = .array(v) }
        else { self = .object(try c.decode([String: JSONValue].self)) }
    }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let v): try c.encode(v)
        case .number(let v): try c.encode(v)
        case .bool(let v): try c.encode(v)
        case .array(let v): try c.encode(v)
        case .object(let v): try c.encode(v)
        case .null: try c.encodeNil()
        }
    }
}

/// A value the contract allows to be either text or a number (widget metrics).
nonisolated enum StringOrNumber: Codable, Sendable, Hashable {
    case string(String)
    case number(Double)

    init(from decoder: any Decoder) throws {
        let c = try decoder.singleValueContainer()
        if let v = try? c.decode(Double.self) { self = .number(v) } else { self = .string(try c.decode(String.self)) }
    }

    func encode(to encoder: any Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let v): try c.encode(v)
        case .number(let v): try c.encode(v)
        }
    }

    var text: String {
        switch self {
        case .string(let v): v
        case .number(let v): v.rounded() == v ? String(Int(v)) : String(v)
        }
    }
}

extension API {
    nonisolated enum AlertMinSeverity: Codable, Sendable, Hashable, CaseIterable {
        case warn
        case crit
        /// A value this build does not know yet. Never sent by the app.
        case unrecognized(String)

        static let allCases: [AlertMinSeverity] = [.warn, .crit]

        var rawValue: String {
            switch self {
            case .warn: "warn"
            case .crit: "crit"
            case .unrecognized(let raw): raw
            }
        }

        init(rawValue: String) {
            switch rawValue {
            case "warn": self = .warn
            case "crit": self = .crit
            default: self = .unrecognized(rawValue)
            }
        }

        init(from decoder: any Decoder) throws {
            self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
        }

        func encode(to encoder: any Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(rawValue)
        }
    }

    nonisolated struct ApiError: Codable, Sendable, Hashable {
        var error: ErrorInfo

        init(error: ErrorInfo) {
            self.error = error
        }

        nonisolated struct ErrorInfo: Codable, Sendable, Hashable {
            var code: String
            var detail: JSONValue?
            var message: String

            init(code: String, detail: JSONValue? = nil, message: String) {
                self.code = code
                self.detail = detail
                self.message = message
            }
        }
    }

    nonisolated struct AppWidgetData: Codable, Sendable, Hashable {
        var badge: String?
        var badgeColor: BadgeColor?
        var metrics: [AppWidgetMetric]?
        var statusText: String?
        var subtitle: String?
        var title: String?
        var type: AppWidgetType
        var updatedAt: Double

        init(badge: String? = nil, badgeColor: BadgeColor? = nil, metrics: [AppWidgetMetric]? = nil, statusText: String? = nil, subtitle: String? = nil, title: String? = nil, type: AppWidgetType, updatedAt: Double) {
            self.badge = badge
            self.badgeColor = badgeColor
            self.metrics = metrics
            self.statusText = statusText
            self.subtitle = subtitle
            self.title = title
            self.type = type
            self.updatedAt = updatedAt
        }

        nonisolated enum BadgeColor: Codable, Sendable, Hashable, CaseIterable {
            case ok
            case warn
            case crit
            case brand
            case muted
            /// A value this build does not know yet. Never sent by the app.
            case unrecognized(String)

            static let allCases: [BadgeColor] = [.ok, .warn, .crit, .brand, .muted]

            var rawValue: String {
                switch self {
                case .ok: "ok"
                case .warn: "warn"
                case .crit: "crit"
                case .brand: "brand"
                case .muted: "muted"
                case .unrecognized(let raw): raw
                }
            }

            init(rawValue: String) {
                switch rawValue {
                case "ok": self = .ok
                case "warn": self = .warn
                case "crit": self = .crit
                case "brand": self = .brand
                case "muted": self = .muted
                default: self = .unrecognized(rawValue)
                }
            }

            init(from decoder: any Decoder) throws {
                self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
            }

            func encode(to encoder: any Encoder) throws {
                var container = encoder.singleValueContainer()
                try container.encode(rawValue)
            }
        }
    }

    nonisolated struct AppWidgetMetric: Codable, Sendable, Hashable {
        var label: String
        var value: StringOrNumber

        init(label: String, value: StringOrNumber) {
            self.label = label
            self.value = value
        }
    }

    nonisolated enum AppWidgetType: Codable, Sendable, Hashable, CaseIterable {
        case media
        case downloads
        case dns
        case arr
        case custom
        /// A value this build does not know yet. Never sent by the app.
        case unrecognized(String)

        static let allCases: [AppWidgetType] = [.media, .downloads, .dns, .arr, .custom]

        var rawValue: String {
            switch self {
            case .media: "media"
            case .downloads: "downloads"
            case .dns: "dns"
            case .arr: "arr"
            case .custom: "custom"
            case .unrecognized(let raw): raw
            }
        }

        init(rawValue: String) {
            switch rawValue {
            case "media": self = .media
            case "downloads": self = .downloads
            case "dns": self = .dns
            case "arr": self = .arr
            case "custom": self = .custom
            default: self = .unrecognized(rawValue)
            }
        }

        init(from decoder: any Decoder) throws {
            self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
        }

        func encode(to encoder: any Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(rawValue)
        }
    }

    nonisolated struct BatteryTelemetry: Codable, Sendable, Hashable {
        var chargePercent: Double?
        var cycleCount: Double?
        var minutesRemaining: Double?
        var onMains: Bool
        var powerWatts: Double?
        var present: Bool
        var status: String?
        var technology: String?
        var voltageVolts: Double?

        init(chargePercent: Double? = nil, cycleCount: Double? = nil, minutesRemaining: Double? = nil, onMains: Bool, powerWatts: Double? = nil, present: Bool, status: String? = nil, technology: String? = nil, voltageVolts: Double? = nil) {
            self.chargePercent = chargePercent
            self.cycleCount = cycleCount
            self.minutesRemaining = minutesRemaining
            self.onMains = onMains
            self.powerWatts = powerWatts
            self.present = present
            self.status = status
            self.technology = technology
            self.voltageVolts = voltageVolts
        }
    }

    nonisolated struct Capabilities: Codable, Sendable, Hashable {
        var controlAuth: Bool
        var docker: Bool
        var gpu: Bool
        var power: Bool
        var reclaim: Bool
        var routers: Bool
        var smart: Bool
        var speedtest: Bool

        init(controlAuth: Bool, docker: Bool, gpu: Bool, power: Bool, reclaim: Bool, routers: Bool, smart: Bool, speedtest: Bool) {
            self.controlAuth = controlAuth
            self.docker = docker
            self.gpu = gpu
            self.power = power
            self.reclaim = reclaim
            self.routers = routers
            self.smart = smart
            self.speedtest = speedtest
        }
    }

    nonisolated struct ContainerActionResponse: Codable, Sendable, Hashable {
        var message: String
        var ok: Bool

        init(message: String, ok: Bool) {
            self.message = message
            self.ok = ok
        }
    }

    nonisolated struct ContainerAlertState: Codable, Sendable, Hashable {
        var muted: Bool
        var reason: Reason?
        var until: Double?

        init(muted: Bool, reason: Reason? = nil, until: Double? = nil) {
            self.muted = muted
            self.reason = reason
            self.until = until
        }

        nonisolated enum Reason: Codable, Sendable, Hashable, CaseIterable {
            case label
            case override
            case snooze
            case ephemeral
            /// A value this build does not know yet. Never sent by the app.
            case unrecognized(String)

            static let allCases: [Reason] = [.label, .override, .snooze, .ephemeral]

            var rawValue: String {
                switch self {
                case .label: "label"
                case .override: "override"
                case .snooze: "snooze"
                case .ephemeral: "ephemeral"
                case .unrecognized(let raw): raw
                }
            }

            init(rawValue: String) {
                switch rawValue {
                case "label": self = .label
                case "override": self = .override
                case "snooze": self = .snooze
                case "ephemeral": self = .ephemeral
                default: self = .unrecognized(rawValue)
                }
            }

            init(from decoder: any Decoder) throws {
                self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
            }

            func encode(to encoder: any Encoder) throws {
                var container = encoder.singleValueContainer()
                try container.encode(rawValue)
            }
        }
    }

    nonisolated enum ContainerHealth: Codable, Sendable, Hashable, CaseIterable {
        case healthy
        case unhealthy
        case starting
        case noValue
        /// A value this build does not know yet. Never sent by the app.
        case unrecognized(String)

        static let allCases: [ContainerHealth] = [.healthy, .unhealthy, .starting, .noValue]

        var rawValue: String {
            switch self {
            case .healthy: "healthy"
            case .unhealthy: "unhealthy"
            case .starting: "starting"
            case .noValue: "none"
            case .unrecognized(let raw): raw
            }
        }

        init(rawValue: String) {
            switch rawValue {
            case "healthy": self = .healthy
            case "unhealthy": self = .unhealthy
            case "starting": self = .starting
            case "none": self = .noValue
            default: self = .unrecognized(rawValue)
            }
        }

        init(from decoder: any Decoder) throws {
            self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
        }

        func encode(to encoder: any Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(rawValue)
        }
    }

    nonisolated struct ContainerIssue: Codable, Sendable, Hashable {
        var detail: String
        var label: String
        var severity: Severity

        init(detail: String, label: String, severity: Severity) {
            self.detail = detail
            self.label = label
            self.severity = severity
        }
    }

    nonisolated struct ContainerItem: Codable, Sendable, Hashable {
        var alerts: ContainerAlertState?
        var alertsLabelOff: Bool?
        var blockReadBytesPerSec: Double?
        var blockWriteBytesPerSec: Double?
        var category: String?
        var composeProject: String?
        var cpuLimitCores: Double?
        var cpuPercent: Double?
        var cpuPercentOfLimit: Double?
        var cpuThrottlingNow: Bool?
        var created: Double
        var customUrl: String?
        var displayName: String?
        var exitCode: Double?
        var finishedAt: Double?
        var health: ContainerHealth
        var healthLog: [HealthProbe]?
        var hidden: Bool?
        var iconUrl: String?
        var id: String
        var image: String
        var integration: String?
        var integrationConfig: IntegrationConfig?
        /// Secret integrationConfig keys that currently have a stored value.
        var integrationSecretsSet: [String]?
        var issues: [ContainerIssue]?
        var lastHealthCheck: HealthCheckSummary?
        var memoryBytes: Double?
        var memoryLimitBytes: Double?
        var memoryLimitIsExplicit: Bool?
        var name: String
        var networkMode: String?
        var networkParent: String?
        var networkRxBytesPerSec: Double?
        var networkTxBytesPerSec: Double?
        var oomKilled: Bool?
        var order: Double?
        var pinned: Bool?
        var ports: [ContainerPort]
        var quietlyStopped: Bool?
        var restartCount: Double?
        var severity: Severity?
        var startedAt: Double?
        var statAgeMs: Double?
        var state: ContainerState
        var stateError: String?
        var status: String
        var widget: AppWidgetData?

        init(alerts: ContainerAlertState? = nil, alertsLabelOff: Bool? = nil, blockReadBytesPerSec: Double? = nil, blockWriteBytesPerSec: Double? = nil, category: String? = nil, composeProject: String? = nil, cpuLimitCores: Double? = nil, cpuPercent: Double? = nil, cpuPercentOfLimit: Double? = nil, cpuThrottlingNow: Bool? = nil, created: Double, customUrl: String? = nil, displayName: String? = nil, exitCode: Double? = nil, finishedAt: Double? = nil, health: ContainerHealth, healthLog: [HealthProbe]? = nil, hidden: Bool? = nil, iconUrl: String? = nil, id: String, image: String, integration: String? = nil, integrationConfig: IntegrationConfig? = nil, integrationSecretsSet: [String]? = nil, issues: [ContainerIssue]? = nil, lastHealthCheck: HealthCheckSummary? = nil, memoryBytes: Double? = nil, memoryLimitBytes: Double? = nil, memoryLimitIsExplicit: Bool? = nil, name: String, networkMode: String? = nil, networkParent: String? = nil, networkRxBytesPerSec: Double? = nil, networkTxBytesPerSec: Double? = nil, oomKilled: Bool? = nil, order: Double? = nil, pinned: Bool? = nil, ports: [ContainerPort], quietlyStopped: Bool? = nil, restartCount: Double? = nil, severity: Severity? = nil, startedAt: Double? = nil, statAgeMs: Double? = nil, state: ContainerState, stateError: String? = nil, status: String, widget: AppWidgetData? = nil) {
            self.alerts = alerts
            self.alertsLabelOff = alertsLabelOff
            self.blockReadBytesPerSec = blockReadBytesPerSec
            self.blockWriteBytesPerSec = blockWriteBytesPerSec
            self.category = category
            self.composeProject = composeProject
            self.cpuLimitCores = cpuLimitCores
            self.cpuPercent = cpuPercent
            self.cpuPercentOfLimit = cpuPercentOfLimit
            self.cpuThrottlingNow = cpuThrottlingNow
            self.created = created
            self.customUrl = customUrl
            self.displayName = displayName
            self.exitCode = exitCode
            self.finishedAt = finishedAt
            self.health = health
            self.healthLog = healthLog
            self.hidden = hidden
            self.iconUrl = iconUrl
            self.id = id
            self.image = image
            self.integration = integration
            self.integrationConfig = integrationConfig
            self.integrationSecretsSet = integrationSecretsSet
            self.issues = issues
            self.lastHealthCheck = lastHealthCheck
            self.memoryBytes = memoryBytes
            self.memoryLimitBytes = memoryLimitBytes
            self.memoryLimitIsExplicit = memoryLimitIsExplicit
            self.name = name
            self.networkMode = networkMode
            self.networkParent = networkParent
            self.networkRxBytesPerSec = networkRxBytesPerSec
            self.networkTxBytesPerSec = networkTxBytesPerSec
            self.oomKilled = oomKilled
            self.order = order
            self.pinned = pinned
            self.ports = ports
            self.quietlyStopped = quietlyStopped
            self.restartCount = restartCount
            self.severity = severity
            self.startedAt = startedAt
            self.statAgeMs = statAgeMs
            self.state = state
            self.stateError = stateError
            self.status = status
            self.widget = widget
        }
    }

    nonisolated struct ContainerLogLine: Codable, Sendable, Hashable {
        var message: String
        var stream: Stream
        var timestamp: String?

        init(message: String, stream: Stream, timestamp: String? = nil) {
            self.message = message
            self.stream = stream
            self.timestamp = timestamp
        }

        nonisolated enum Stream: Codable, Sendable, Hashable, CaseIterable {
            case stdout
            case stderr
            /// A value this build does not know yet. Never sent by the app.
            case unrecognized(String)

            static let allCases: [Stream] = [.stdout, .stderr]

            var rawValue: String {
                switch self {
                case .stdout: "stdout"
                case .stderr: "stderr"
                case .unrecognized(let raw): raw
                }
            }

            init(rawValue: String) {
                switch rawValue {
                case "stdout": self = .stdout
                case "stderr": self = .stderr
                default: self = .unrecognized(rawValue)
                }
            }

            init(from decoder: any Decoder) throws {
                self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
            }

            func encode(to encoder: any Encoder) throws {
                var container = encoder.singleValueContainer()
                try container.encode(rawValue)
            }
        }
    }

    nonisolated struct ContainerLogSignal: Codable, Sendable, Hashable {
        var checkedAt: Double
        var consecutiveScans: Double
        var containerName: String
        var errorLines: Double
        var errorsPerMin: Double
        var name: String
        var sample: String?
        var stderrPerMin: Double
        var windowSec: Double

        init(checkedAt: Double, consecutiveScans: Double, containerName: String, errorLines: Double, errorsPerMin: Double, name: String, sample: String? = nil, stderrPerMin: Double, windowSec: Double) {
            self.checkedAt = checkedAt
            self.consecutiveScans = consecutiveScans
            self.containerName = containerName
            self.errorLines = errorLines
            self.errorsPerMin = errorsPerMin
            self.name = name
            self.sample = sample
            self.stderrPerMin = stderrPerMin
            self.windowSec = windowSec
        }
    }

    nonisolated struct ContainerLogsResponse: Codable, Sendable, Hashable {
        var lines: [ContainerLogLine]
        var tail: Double

        init(lines: [ContainerLogLine], tail: Double) {
            self.lines = lines
            self.tail = tail
        }
    }

    nonisolated struct ContainerOverride: Codable, Sendable, Hashable {
        var alertsOff: Bool?
        var category: String?
        var customUrl: String?
        var displayName: String?
        var hidden: Bool?
        var iconUrl: String?
        var integration: String?
        var integrationConfig: IntegrationConfig?
        /// Secret integrationConfig keys that currently have a stored value.
        var integrationSecretsSet: [String]?
        var mutedUntil: Double?
        var order: Double?
        var pinned: Bool?

        init(alertsOff: Bool? = nil, category: String? = nil, customUrl: String? = nil, displayName: String? = nil, hidden: Bool? = nil, iconUrl: String? = nil, integration: String? = nil, integrationConfig: IntegrationConfig? = nil, integrationSecretsSet: [String]? = nil, mutedUntil: Double? = nil, order: Double? = nil, pinned: Bool? = nil) {
            self.alertsOff = alertsOff
            self.category = category
            self.customUrl = customUrl
            self.displayName = displayName
            self.hidden = hidden
            self.iconUrl = iconUrl
            self.integration = integration
            self.integrationConfig = integrationConfig
            self.integrationSecretsSet = integrationSecretsSet
            self.mutedUntil = mutedUntil
            self.order = order
            self.pinned = pinned
        }
    }

    nonisolated struct ContainerOverrideUpdate: Codable, Sendable, Hashable {
        var alertsOff: Bool?
        var category: String?
        var customUrl: String?
        var displayName: String?
        var hidden: Bool?
        var iconUrl: String?
        var integration: String?
        var integrationConfig: IntegrationConfigUpdate?
        var mutedUntil: Double?
        var order: Double?
        var pinned: Bool?

        init(alertsOff: Bool? = nil, category: String? = nil, customUrl: String? = nil, displayName: String? = nil, hidden: Bool? = nil, iconUrl: String? = nil, integration: String? = nil, integrationConfig: IntegrationConfigUpdate? = nil, mutedUntil: Double? = nil, order: Double? = nil, pinned: Bool? = nil) {
            self.alertsOff = alertsOff
            self.category = category
            self.customUrl = customUrl
            self.displayName = displayName
            self.hidden = hidden
            self.iconUrl = iconUrl
            self.integration = integration
            self.integrationConfig = integrationConfig
            self.mutedUntil = mutedUntil
            self.order = order
            self.pinned = pinned
        }
    }

    nonisolated struct ContainerPort: Codable, Sendable, Hashable {
        var ip: String?
        var privatePort: Double
        var publicPort: Double?
        var type: String

        init(ip: String? = nil, privatePort: Double, publicPort: Double? = nil, type: String) {
            self.ip = ip
            self.privatePort = privatePort
            self.publicPort = publicPort
            self.type = type
        }
    }

    nonisolated enum ContainerState: Codable, Sendable, Hashable, CaseIterable {
        case running
        case exited
        case restarting
        case paused
        case dead
        case created
        /// A value this build does not know yet. Never sent by the app.
        case unrecognized(String)

        static let allCases: [ContainerState] = [.running, .exited, .restarting, .paused, .dead, .created]

        var rawValue: String {
            switch self {
            case .running: "running"
            case .exited: "exited"
            case .restarting: "restarting"
            case .paused: "paused"
            case .dead: "dead"
            case .created: "created"
            case .unrecognized(let raw): raw
            }
        }

        init(rawValue: String) {
            switch rawValue {
            case "running": self = .running
            case "exited": self = .exited
            case "restarting": self = .restarting
            case "paused": self = .paused
            case "dead": self = .dead
            case "created": self = .created
            default: self = .unrecognized(rawValue)
            }
        }

        init(from decoder: any Decoder) throws {
            self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
        }

        func encode(to encoder: any Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(rawValue)
        }
    }

    nonisolated struct ContainerUpdateResponse: Codable, Sendable, Hashable {
        var message: String
        var newId: String
        var ok: Bool

        init(message: String, newId: String, ok: Bool) {
            self.message = message
            self.newId = newId
            self.ok = ok
        }
    }

    nonisolated struct CpuInfo: Codable, Sendable, Hashable {
        var cores: [Double]
        var iowaitPercent: Double
        var loadAvg: [Double]
        var model: String
        var stealPercent: Double
        var usagePercent: Double

        init(cores: [Double], iowaitPercent: Double, loadAvg: [Double], model: String, stealPercent: Double, usagePercent: Double) {
            self.cores = cores
            self.iowaitPercent = iowaitPercent
            self.loadAvg = loadAvg
            self.model = model
            self.stealPercent = stealPercent
            self.usagePercent = usagePercent
        }
    }

    nonisolated struct CpuThrottle: Codable, Sendable, Hashable {
        var coreEvents: Double
        var coreTotalTimeMs: Double
        var currentMhz: Double?
        var maxMhz: Double?
        var packageEvents: Double
        var packageTotalTimeMs: Double
        var throttlingNow: Bool

        init(coreEvents: Double, coreTotalTimeMs: Double, currentMhz: Double? = nil, maxMhz: Double? = nil, packageEvents: Double, packageTotalTimeMs: Double, throttlingNow: Bool) {
            self.coreEvents = coreEvents
            self.coreTotalTimeMs = coreTotalTimeMs
            self.currentMhz = currentMhz
            self.maxMhz = maxMhz
            self.packageEvents = packageEvents
            self.packageTotalTimeMs = packageTotalTimeMs
            self.throttlingNow = throttlingNow
        }
    }

    nonisolated struct CustomAppBookmark: Codable, Sendable, Hashable {
        var category: String?
        var description: String?
        var iconUrl: String?
        var id: String
        var integration: String?
        var integrationConfig: IntegrationConfig?
        /// Secret integrationConfig keys that currently have a stored value.
        var integrationSecretsSet: [String]?
        var name: String
        var order: Double?
        var pinned: Bool?
        var url: String
        var widget: AppWidgetData?

        init(category: String? = nil, description: String? = nil, iconUrl: String? = nil, id: String, integration: String? = nil, integrationConfig: IntegrationConfig? = nil, integrationSecretsSet: [String]? = nil, name: String, order: Double? = nil, pinned: Bool? = nil, url: String, widget: AppWidgetData? = nil) {
            self.category = category
            self.description = description
            self.iconUrl = iconUrl
            self.id = id
            self.integration = integration
            self.integrationConfig = integrationConfig
            self.integrationSecretsSet = integrationSecretsSet
            self.name = name
            self.order = order
            self.pinned = pinned
            self.url = url
            self.widget = widget
        }
    }

    nonisolated struct CustomAppUpsertRequest: Codable, Sendable, Hashable {
        var category: String?
        var description: String?
        var iconUrl: String?
        var id: String?
        var integration: String?
        var integrationConfig: IntegrationConfigUpdate?
        var name: String
        var pinned: Bool?
        var url: String

        init(category: String? = nil, description: String? = nil, iconUrl: String? = nil, id: String? = nil, integration: String? = nil, integrationConfig: IntegrationConfigUpdate? = nil, name: String, pinned: Bool? = nil, url: String) {
            self.category = category
            self.description = description
            self.iconUrl = iconUrl
            self.id = id
            self.integration = integration
            self.integrationConfig = integrationConfig
            self.name = name
            self.pinned = pinned
            self.url = url
        }
    }

    nonisolated struct DashboardSettings: Codable, Sendable, Hashable {
        var alertCooldownMinutes: Double?
        var alertMinSeverity: AlertMinSeverity?
        var alertTelegramConfigured: Bool?
        var alertWhatsappConfigured: Bool?
        var customHostUrl: String?
        var defaultHostMode: HostMode
        var ephemeralProjectPatterns: [String]?
        var lanIp: String
        var refreshIntervalSec: Double
        var tailscaleIp: String
        var title: String

        init(alertCooldownMinutes: Double? = nil, alertMinSeverity: AlertMinSeverity? = nil, alertTelegramConfigured: Bool? = nil, alertWhatsappConfigured: Bool? = nil, customHostUrl: String? = nil, defaultHostMode: HostMode, ephemeralProjectPatterns: [String]? = nil, lanIp: String, refreshIntervalSec: Double, tailscaleIp: String, title: String) {
            self.alertCooldownMinutes = alertCooldownMinutes
            self.alertMinSeverity = alertMinSeverity
            self.alertTelegramConfigured = alertTelegramConfigured
            self.alertWhatsappConfigured = alertWhatsappConfigured
            self.customHostUrl = customHostUrl
            self.defaultHostMode = defaultHostMode
            self.ephemeralProjectPatterns = ephemeralProjectPatterns
            self.lanIp = lanIp
            self.refreshIntervalSec = refreshIntervalSec
            self.tailscaleIp = tailscaleIp
            self.title = title
        }
    }

    nonisolated struct DataSources: Codable, Sendable, Hashable {
        var docker: Docker
        var host: Host

        init(docker: Docker, host: Host) {
            self.docker = docker
            self.host = host
        }

        nonisolated enum Docker: Codable, Sendable, Hashable, CaseIterable {
            case live
            case synthetic
            /// A value this build does not know yet. Never sent by the app.
            case unrecognized(String)

            static let allCases: [Docker] = [.live, .synthetic]

            var rawValue: String {
                switch self {
                case .live: "live"
                case .synthetic: "synthetic"
                case .unrecognized(let raw): raw
                }
            }

            init(rawValue: String) {
                switch rawValue {
                case "live": self = .live
                case "synthetic": self = .synthetic
                default: self = .unrecognized(rawValue)
                }
            }

            init(from decoder: any Decoder) throws {
                self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
            }

            func encode(to encoder: any Encoder) throws {
                var container = encoder.singleValueContainer()
                try container.encode(rawValue)
            }
        }

        nonisolated enum Host: Codable, Sendable, Hashable, CaseIterable {
            case live
            case synthetic
            /// A value this build does not know yet. Never sent by the app.
            case unrecognized(String)

            static let allCases: [Host] = [.live, .synthetic]

            var rawValue: String {
                switch self {
                case .live: "live"
                case .synthetic: "synthetic"
                case .unrecognized(let raw): raw
                }
            }

            init(rawValue: String) {
                switch rawValue {
                case "live": self = .live
                case "synthetic": self = .synthetic
                default: self = .unrecognized(rawValue)
                }
            }

            init(from decoder: any Decoder) throws {
                self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
            }

            func encode(to encoder: any Encoder) throws {
                var container = encoder.singleValueContainer()
                try container.encode(rawValue)
            }
        }
    }

    nonisolated struct Device: Codable, Sendable, Hashable {
        var createdAt: Double
        var current: Bool
        var id: String
        var lastIp: String?
        var lastSeenAt: Double?
        var name: String

        init(createdAt: Double, current: Bool, id: String, lastIp: String? = nil, lastSeenAt: Double? = nil, name: String) {
            self.createdAt = createdAt
            self.current = current
            self.id = id
            self.lastIp = lastIp
            self.lastSeenAt = lastSeenAt
            self.name = name
        }
    }

    nonisolated struct DevicesResponse: Codable, Sendable, Hashable {
        var devices: [Device]

        init(devices: [Device]) {
            self.devices = devices
        }
    }

    nonisolated enum DiskHealthStatus: Codable, Sendable, Hashable, CaseIterable {
        case passed
        case warning
        case critical
        case unknown
        /// A value this build does not know yet. Never sent by the app.
        case unrecognized(String)

        static let allCases: [DiskHealthStatus] = [.passed, .warning, .critical, .unknown]

        var rawValue: String {
            switch self {
            case .passed: "passed"
            case .warning: "warning"
            case .critical: "critical"
            case .unknown: "unknown"
            case .unrecognized(let raw): raw
            }
        }

        init(rawValue: String) {
            switch rawValue {
            case "passed": self = .passed
            case "warning": self = .warning
            case "critical": self = .critical
            case "unknown": self = .unknown
            default: self = .unrecognized(rawValue)
            }
        }

        init(from decoder: any Decoder) throws {
            self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
        }

        func encode(to encoder: any Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(rawValue)
        }
    }

    nonisolated struct DiskIo: Codable, Sendable, Hashable {
        var device: String
        var readBytesPerSec: Double
        var readIopsPerSec: Double
        var utilPercent: Double
        var writeBytesPerSec: Double
        var writeIopsPerSec: Double

        init(device: String, readBytesPerSec: Double, readIopsPerSec: Double, utilPercent: Double, writeBytesPerSec: Double, writeIopsPerSec: Double) {
            self.device = device
            self.readBytesPerSec = readBytesPerSec
            self.readIopsPerSec = readIopsPerSec
            self.utilPercent = utilPercent
            self.writeBytesPerSec = writeBytesPerSec
            self.writeIopsPerSec = writeIopsPerSec
        }
    }

    nonisolated enum DiskMediaType: Codable, Sendable, Hashable, CaseIterable {
        case hdd
        case ssd
        case nvme
        /// A value this build does not know yet. Never sent by the app.
        case unrecognized(String)

        static let allCases: [DiskMediaType] = [.hdd, .ssd, .nvme]

        var rawValue: String {
            switch self {
            case .hdd: "hdd"
            case .ssd: "ssd"
            case .nvme: "nvme"
            case .unrecognized(let raw): raw
            }
        }

        init(rawValue: String) {
            switch rawValue {
            case "hdd": self = .hdd
            case "ssd": self = .ssd
            case "nvme": self = .nvme
            default: self = .unrecognized(rawValue)
            }
        }

        init(from decoder: any Decoder) throws {
            self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
        }

        func encode(to encoder: any Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(rawValue)
        }
    }

    nonisolated struct DiskMount: Codable, Sendable, Hashable {
        var device: String
        var freeBytes: Double
        var fsType: String
        var isCritical: Bool
        var isWarning: Bool
        var label: String
        var mountPoint: String
        var tempC: Double?
        var totalBytes: Double
        var usedBytes: Double
        var usedPercent: Double

        init(device: String, freeBytes: Double, fsType: String, isCritical: Bool, isWarning: Bool, label: String, mountPoint: String, tempC: Double? = nil, totalBytes: Double, usedBytes: Double, usedPercent: Double) {
            self.device = device
            self.freeBytes = freeBytes
            self.fsType = fsType
            self.isCritical = isCritical
            self.isWarning = isWarning
            self.label = label
            self.mountPoint = mountPoint
            self.tempC = tempC
            self.totalBytes = totalBytes
            self.usedBytes = usedBytes
            self.usedPercent = usedPercent
        }
    }

    nonisolated enum DiskProtocol: Codable, Sendable, Hashable, CaseIterable {
        case nvme
        case sata
        case sas
        case scsi
        case usb
        case virtual
        case unknown
        /// A value this build does not know yet. Never sent by the app.
        case unrecognized(String)

        static let allCases: [DiskProtocol] = [.nvme, .sata, .sas, .scsi, .usb, .virtual, .unknown]

        var rawValue: String {
            switch self {
            case .nvme: "nvme"
            case .sata: "sata"
            case .sas: "sas"
            case .scsi: "scsi"
            case .usb: "usb"
            case .virtual: "virtual"
            case .unknown: "unknown"
            case .unrecognized(let raw): raw
            }
        }

        init(rawValue: String) {
            switch rawValue {
            case "nvme": self = .nvme
            case "sata": self = .sata
            case "sas": self = .sas
            case "scsi": self = .scsi
            case "usb": self = .usb
            case "virtual": self = .virtual
            case "unknown": self = .unknown
            default: self = .unrecognized(rawValue)
            }
        }

        init(from decoder: any Decoder) throws {
            self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
        }

        func encode(to encoder: any Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(rawValue)
        }
    }

    nonisolated struct DiskTrend: Codable, Sendable, Hashable {
        var bytesPerDay: Double
        var daysUntilFull: Double?
        var direction: Direction
        var mountPoint: String
        var sampleCount: Double
        var spanHours: Double

        init(bytesPerDay: Double, daysUntilFull: Double? = nil, direction: Direction, mountPoint: String, sampleCount: Double, spanHours: Double) {
            self.bytesPerDay = bytesPerDay
            self.daysUntilFull = daysUntilFull
            self.direction = direction
            self.mountPoint = mountPoint
            self.sampleCount = sampleCount
            self.spanHours = spanHours
        }

        nonisolated enum Direction: Codable, Sendable, Hashable, CaseIterable {
            case filling
            case draining
            case stable
            /// A value this build does not know yet. Never sent by the app.
            case unrecognized(String)

            static let allCases: [Direction] = [.filling, .draining, .stable]

            var rawValue: String {
                switch self {
                case .filling: "filling"
                case .draining: "draining"
                case .stable: "stable"
                case .unrecognized(let raw): raw
                }
            }

            init(rawValue: String) {
                switch rawValue {
                case "filling": self = .filling
                case "draining": self = .draining
                case "stable": self = .stable
                default: self = .unrecognized(rawValue)
                }
            }

            init(from decoder: any Decoder) throws {
                self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
            }

            func encode(to encoder: any Encoder) throws {
                var container = encoder.singleValueContainer()
                try container.encode(rawValue)
            }
        }
    }

    nonisolated struct DockerSystemDf: Codable, Sendable, Hashable {
        var containersActive: Double
        var containersSize: Double
        var containersTotal: Double
        var danglingBytes: Double
        var danglingCount: Double
        var imagesActive: Double
        var imagesReclaimable: Double
        var imagesSize: Double
        var imagesTotal: Double
        var reclaimableFormatted: String
        var reclaimableTotalBytes: Double
        var unusedTaggedBytes: Double
        var unusedTaggedCount: Double
        var volumesReclaimable: Double
        var volumesSize: Double
        var volumesTotal: Double

        init(containersActive: Double, containersSize: Double, containersTotal: Double, danglingBytes: Double, danglingCount: Double, imagesActive: Double, imagesReclaimable: Double, imagesSize: Double, imagesTotal: Double, reclaimableFormatted: String, reclaimableTotalBytes: Double, unusedTaggedBytes: Double, unusedTaggedCount: Double, volumesReclaimable: Double, volumesSize: Double, volumesTotal: Double) {
            self.containersActive = containersActive
            self.containersSize = containersSize
            self.containersTotal = containersTotal
            self.danglingBytes = danglingBytes
            self.danglingCount = danglingCount
            self.imagesActive = imagesActive
            self.imagesReclaimable = imagesReclaimable
            self.imagesSize = imagesSize
            self.imagesTotal = imagesTotal
            self.reclaimableFormatted = reclaimableFormatted
            self.reclaimableTotalBytes = reclaimableTotalBytes
            self.unusedTaggedBytes = unusedTaggedBytes
            self.unusedTaggedCount = unusedTaggedCount
            self.volumesReclaimable = volumesReclaimable
            self.volumesSize = volumesSize
            self.volumesTotal = volumesTotal
        }
    }

    nonisolated struct FanSensor: Codable, Sendable, Hashable {
        var label: String
        var name: String
        var rpm: Double

        init(label: String, name: String, rpm: Double) {
            self.label = label
            self.name = name
            self.rpm = rpm
        }
    }

    nonisolated struct FleetSummary: Codable, Sendable, Hashable {
        var flagged: Double
        var restarting: Double
        var running: Double
        var stopped: Double
        var total: Double
        var unhealthy: Double

        init(flagged: Double, restarting: Double, running: Double, stopped: Double, total: Double, unhealthy: Double) {
            self.flagged = flagged
            self.restarting = restarting
            self.running = running
            self.stopped = stopped
            self.total = total
            self.unhealthy = unhealthy
        }
    }

    nonisolated struct FullDashboardState: Codable, Sendable, Hashable {
        var config: UserConfigStore
        var containers: [ContainerItem]
        var diskTrends: [DiskTrend]?
        var dockerDf: DockerSystemDf?
        var glance: Glance?
        var history: [HistoryPoint]
        var host: HostTelemetry
        var logSignals: [ContainerLogSignal]?
        var probes: [ServiceProbeResult]
        var problems: [Problem]?
        var reclaim: ReclaimReport?
        var router: RouterTelemetry?
        var routers: RouterFleet?
        var serviceHealth: [ServiceHealthReport]?
        var sources: DataSources

        init(config: UserConfigStore, containers: [ContainerItem], diskTrends: [DiskTrend]? = nil, dockerDf: DockerSystemDf? = nil, glance: Glance? = nil, history: [HistoryPoint], host: HostTelemetry, logSignals: [ContainerLogSignal]? = nil, probes: [ServiceProbeResult], problems: [Problem]? = nil, reclaim: ReclaimReport? = nil, router: RouterTelemetry? = nil, routers: RouterFleet? = nil, serviceHealth: [ServiceHealthReport]? = nil, sources: DataSources) {
            self.config = config
            self.containers = containers
            self.diskTrends = diskTrends
            self.dockerDf = dockerDf
            self.glance = glance
            self.history = history
            self.host = host
            self.logSignals = logSignals
            self.probes = probes
            self.problems = problems
            self.reclaim = reclaim
            self.router = router
            self.routers = routers
            self.serviceHealth = serviceHealth
            self.sources = sources
        }
    }

    nonisolated struct Glance: Codable, Sendable, Hashable {
        var cpuTempC: Double?
        var fleet: FleetSummary
        var hottestDrive: HottestDrive?
        var load: LoadSummary
        var memory: MemoryBreakdown
        var pruneWorthwhile: Bool
        var rebootRequired: Bool
        var storage: StorageSummary?
        var verdict: Verdict

        init(cpuTempC: Double? = nil, fleet: FleetSummary, hottestDrive: HottestDrive? = nil, load: LoadSummary, memory: MemoryBreakdown, pruneWorthwhile: Bool, rebootRequired: Bool, storage: StorageSummary? = nil, verdict: Verdict) {
            self.cpuTempC = cpuTempC
            self.fleet = fleet
            self.hottestDrive = hottestDrive
            self.load = load
            self.memory = memory
            self.pruneWorthwhile = pruneWorthwhile
            self.rebootRequired = rebootRequired
            self.storage = storage
            self.verdict = verdict
        }
    }

    nonisolated struct GpuTelemetry: Codable, Sendable, Hashable {
        var clockMaxMhz: Double?
        var clockMhz: Double?
        var driver: String?
        var fanSpeedPercent: Double?
        var id: String
        var memoryPercent: Double
        var memoryTotalBytes: Double
        var memoryUsedBytes: Double
        var name: String
        var powerWatts: Double?
        var sharedMemory: Bool?
        var temperatureC: Double?
        var utilizationPercent: Double

        init(clockMaxMhz: Double? = nil, clockMhz: Double? = nil, driver: String? = nil, fanSpeedPercent: Double? = nil, id: String, memoryPercent: Double, memoryTotalBytes: Double, memoryUsedBytes: Double, name: String, powerWatts: Double? = nil, sharedMemory: Bool? = nil, temperatureC: Double? = nil, utilizationPercent: Double) {
            self.clockMaxMhz = clockMaxMhz
            self.clockMhz = clockMhz
            self.driver = driver
            self.fanSpeedPercent = fanSpeedPercent
            self.id = id
            self.memoryPercent = memoryPercent
            self.memoryTotalBytes = memoryTotalBytes
            self.memoryUsedBytes = memoryUsedBytes
            self.name = name
            self.powerWatts = powerWatts
            self.sharedMemory = sharedMemory
            self.temperatureC = temperatureC
            self.utilizationPercent = utilizationPercent
        }
    }

    nonisolated struct HealthCheckSummary: Codable, Sendable, Hashable {
        var exitCode: Double
        var output: String
        var start: Double

        init(exitCode: Double, output: String, start: Double) {
            self.exitCode = exitCode
            self.output = output
            self.start = start
        }
    }

    nonisolated struct HealthProbe: Codable, Sendable, Hashable {
        var exitCode: Double
        var output: String
        var start: Double

        init(exitCode: Double, output: String, start: Double) {
            self.exitCode = exitCode
            self.output = output
            self.start = start
        }
    }

    nonisolated struct HealthResponse: Codable, Sendable, Hashable {
        var containerStatStreams: Double
        var lastSampleAt: Double?
        var ok: Bool
        var sseClients: Double
        var uptimeSeconds: Double

        init(containerStatStreams: Double, lastSampleAt: Double? = nil, ok: Bool, sseClients: Double, uptimeSeconds: Double) {
            self.containerStatStreams = containerStatStreams
            self.lastSampleAt = lastSampleAt
            self.ok = ok
            self.sseClients = sseClients
            self.uptimeSeconds = uptimeSeconds
        }
    }

    nonisolated struct HistoryCoverage: Codable, Sendable, Hashable {
        var newest: Double?
        var oldest: Double?
        var totalPoints: Double

        init(newest: Double? = nil, oldest: Double? = nil, totalPoints: Double) {
            self.newest = newest
            self.oldest = oldest
            self.totalPoints = totalPoints
        }
    }

    nonisolated struct HistoryMultiResponse: Codable, Sendable, Hashable {
        var coverage: HistoryCoverage
        var range: HistoryRange
        var series: [HistorySeries]

        init(coverage: HistoryCoverage, range: HistoryRange, series: [HistorySeries]) {
            self.coverage = coverage
            self.range = range
            self.series = series
        }
    }

    nonisolated struct HistoryPoint: Codable, Sendable, Hashable {
        var battery: Double?
        var cpu: Double
        var netRx: Double
        var netTx: Double
        var ram: Double
        var temp: Double
        var timestamp: Double

        init(battery: Double? = nil, cpu: Double, netRx: Double, netTx: Double, ram: Double, temp: Double, timestamp: Double) {
            self.battery = battery
            self.cpu = cpu
            self.netRx = netRx
            self.netTx = netTx
            self.ram = ram
            self.temp = temp
            self.timestamp = timestamp
        }
    }

    nonisolated struct HistoryPointValue: Codable, Sendable, Hashable {
        var t: Double
        var v: Double

        init(t: Double, v: Double) {
            self.t = t
            self.v = v
        }
    }

    nonisolated enum HistoryRange: Codable, Sendable, Hashable, CaseIterable {
        case v1h
        case v6h
        case v24h
        case v7d
        case v30d
        /// A value this build does not know yet. Never sent by the app.
        case unrecognized(String)

        static let allCases: [HistoryRange] = [.v1h, .v6h, .v24h, .v7d, .v30d]

        var rawValue: String {
            switch self {
            case .v1h: "1h"
            case .v6h: "6h"
            case .v24h: "24h"
            case .v7d: "7d"
            case .v30d: "30d"
            case .unrecognized(let raw): raw
            }
        }

        init(rawValue: String) {
            switch rawValue {
            case "1h": self = .v1h
            case "6h": self = .v6h
            case "24h": self = .v24h
            case "7d": self = .v7d
            case "30d": self = .v30d
            default: self = .unrecognized(rawValue)
            }
        }

        init(from decoder: any Decoder) throws {
            self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
        }

        func encode(to encoder: any Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(rawValue)
        }
    }

    nonisolated struct HistorySeries: Codable, Sendable, Hashable {
        var bucketMs: Double
        var metric: MetricKey
        var points: [HistoryPointValue]
        var range: HistoryRange
        var resolution: Resolution
        var stats: HistoryStats?

        init(bucketMs: Double, metric: MetricKey, points: [HistoryPointValue], range: HistoryRange, resolution: Resolution, stats: HistoryStats? = nil) {
            self.bucketMs = bucketMs
            self.metric = metric
            self.points = points
            self.range = range
            self.resolution = resolution
            self.stats = stats
        }

        nonisolated enum Resolution: Codable, Sendable, Hashable, CaseIterable {
            case fine
            case medium
            case coarse
            /// A value this build does not know yet. Never sent by the app.
            case unrecognized(String)

            static let allCases: [Resolution] = [.fine, .medium, .coarse]

            var rawValue: String {
                switch self {
                case .fine: "fine"
                case .medium: "medium"
                case .coarse: "coarse"
                case .unrecognized(let raw): raw
                }
            }

            init(rawValue: String) {
                switch rawValue {
                case "fine": self = .fine
                case "medium": self = .medium
                case "coarse": self = .coarse
                default: self = .unrecognized(rawValue)
                }
            }

            init(from decoder: any Decoder) throws {
                self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
            }

            func encode(to encoder: any Encoder) throws {
                var container = encoder.singleValueContainer()
                try container.encode(rawValue)
            }
        }
    }

    nonisolated struct HistorySeriesResponse: Codable, Sendable, Hashable {
        var bucketMs: Double
        var metric: MetricKey
        var points: [HistoryPointValue]
        var range: HistoryRange
        var resolution: Resolution
        var stats: HistoryStats?
        var coverage: HistoryCoverage

        init(bucketMs: Double, metric: MetricKey, points: [HistoryPointValue], range: HistoryRange, resolution: Resolution, stats: HistoryStats? = nil, coverage: HistoryCoverage) {
            self.bucketMs = bucketMs
            self.metric = metric
            self.points = points
            self.range = range
            self.resolution = resolution
            self.stats = stats
            self.coverage = coverage
        }

        nonisolated enum Resolution: Codable, Sendable, Hashable, CaseIterable {
            case fine
            case medium
            case coarse
            /// A value this build does not know yet. Never sent by the app.
            case unrecognized(String)

            static let allCases: [Resolution] = [.fine, .medium, .coarse]

            var rawValue: String {
                switch self {
                case .fine: "fine"
                case .medium: "medium"
                case .coarse: "coarse"
                case .unrecognized(let raw): raw
                }
            }

            init(rawValue: String) {
                switch rawValue {
                case "fine": self = .fine
                case "medium": self = .medium
                case "coarse": self = .coarse
                default: self = .unrecognized(rawValue)
                }
            }

            init(from decoder: any Decoder) throws {
                self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
            }

            func encode(to encoder: any Encoder) throws {
                var container = encoder.singleValueContainer()
                try container.encode(rawValue)
            }
        }
    }

    nonisolated struct HistoryStats: Codable, Sendable, Hashable {
        var avg: Double
        var count: Double
        var latest: Double
        var max: Double
        var min: Double

        init(avg: Double, count: Double, latest: Double, max: Double, min: Double) {
            self.avg = avg
            self.count = count
            self.latest = latest
            self.max = max
            self.min = min
        }
    }

    nonisolated enum HostMode: Codable, Sendable, Hashable, CaseIterable {
        case auto
        case lan
        case tailscale
        case custom
        /// A value this build does not know yet. Never sent by the app.
        case unrecognized(String)

        static let allCases: [HostMode] = [.auto, .lan, .tailscale, .custom]

        var rawValue: String {
            switch self {
            case .auto: "auto"
            case .lan: "lan"
            case .tailscale: "tailscale"
            case .custom: "custom"
            case .unrecognized(let raw): raw
            }
        }

        init(rawValue: String) {
            switch rawValue {
            case "auto": self = .auto
            case "lan": self = .lan
            case "tailscale": self = .tailscale
            case "custom": self = .custom
            default: self = .unrecognized(rawValue)
            }
        }

        init(from decoder: any Decoder) throws {
            self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
        }

        func encode(to encoder: any Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(rawValue)
        }
    }

    nonisolated struct HostTelemetry: Codable, Sendable, Hashable {
        var battery: BatteryTelemetry?
        var cpu: CpuInfo
        var diskIo: [DiskIo]?
        var disks: [DiskMount]
        var fans: [FanSensor]?
        var gpu: [GpuTelemetry]?
        var hostname: String
        var kernel: String
        var memory: MemoryInfo
        var network: [NetworkInterface]
        var os: String
        var packageTempC: Double?
        var physicalDisks: [PhysicalDisk]?
        var pressure: PressureInfo?
        var rebootRequired: Bool?
        var rebootRequiredPackages: [String]?
        var thermals: [ThermalSensor]
        var throttle: CpuThrottle?
        var timestamp: Double
        var uptimeFormatted: String
        var uptimeInfo: UptimeInfo?
        var uptimeSeconds: Double
        var wan: WanTelemetry?

        init(battery: BatteryTelemetry? = nil, cpu: CpuInfo, diskIo: [DiskIo]? = nil, disks: [DiskMount], fans: [FanSensor]? = nil, gpu: [GpuTelemetry]? = nil, hostname: String, kernel: String, memory: MemoryInfo, network: [NetworkInterface], os: String, packageTempC: Double? = nil, physicalDisks: [PhysicalDisk]? = nil, pressure: PressureInfo? = nil, rebootRequired: Bool? = nil, rebootRequiredPackages: [String]? = nil, thermals: [ThermalSensor], throttle: CpuThrottle? = nil, timestamp: Double, uptimeFormatted: String, uptimeInfo: UptimeInfo? = nil, uptimeSeconds: Double, wan: WanTelemetry? = nil) {
            self.battery = battery
            self.cpu = cpu
            self.diskIo = diskIo
            self.disks = disks
            self.fans = fans
            self.gpu = gpu
            self.hostname = hostname
            self.kernel = kernel
            self.memory = memory
            self.network = network
            self.os = os
            self.packageTempC = packageTempC
            self.physicalDisks = physicalDisks
            self.pressure = pressure
            self.rebootRequired = rebootRequired
            self.rebootRequiredPackages = rebootRequiredPackages
            self.thermals = thermals
            self.throttle = throttle
            self.timestamp = timestamp
            self.uptimeFormatted = uptimeFormatted
            self.uptimeInfo = uptimeInfo
            self.uptimeSeconds = uptimeSeconds
            self.wan = wan
        }
    }

    nonisolated struct HottestDrive: Codable, Sendable, Hashable {
        var model: String
        var name: String
        var tempC: Double

        init(model: String, name: String, tempC: Double) {
            self.model = model
            self.name = name
            self.tempC = tempC
        }
    }

    /// Non-secret integration settings (e.g. `url`). Keys matching /(api[-_]?key|token|password|secret)/i are never present; see `integrationSecretsSet`.
    typealias IntegrationConfig = [String: String]

    /// Integration settings to store. For secret keys: absent or "" keeps the stored value, null clears it.
    typealias IntegrationConfigUpdate = [String: String?]

    nonisolated struct LiveContainersDiff: Codable, Sendable, Hashable {
        var baseSeq: Int
        var customApps: [CustomAppBookmark]?
        var kind: String
        var logSignals: [ContainerLogSignal]?
        var removed: [String]
        var seq: Int
        var serviceHealth: [ServiceHealthReport]?
        var upserts: [ContainerItem]

        init(baseSeq: Int, customApps: [CustomAppBookmark]? = nil, kind: String, logSignals: [ContainerLogSignal]? = nil, removed: [String], seq: Int, serviceHealth: [ServiceHealthReport]? = nil, upserts: [ContainerItem]) {
            self.baseSeq = baseSeq
            self.customApps = customApps
            self.kind = kind
            self.logSignals = logSignals
            self.removed = removed
            self.seq = seq
            self.serviceHealth = serviceHealth
            self.upserts = upserts
        }
    }

    nonisolated struct LiveContainersSnapshot: Codable, Sendable, Hashable {
        var containers: [ContainerItem]
        var customApps: [CustomAppBookmark]
        var kind: String
        var logSignals: [ContainerLogSignal]
        var seq: Int
        var serviceHealth: [ServiceHealthReport]

        init(containers: [ContainerItem], customApps: [CustomAppBookmark], kind: String, logSignals: [ContainerLogSignal], seq: Int, serviceHealth: [ServiceHealthReport]) {
            self.containers = containers
            self.customApps = customApps
            self.kind = kind
            self.logSignals = logSignals
            self.seq = seq
            self.serviceHealth = serviceHealth
        }
    }

    nonisolated struct LiveHost: Codable, Sendable, Hashable {
        var battery: BatteryTelemetry?
        var cpu: CpuInfo
        var diskIo: [DiskIo]?
        var fans: [FanSensor]?
        var gpu: [GpuTelemetry]?
        var hostname: String
        var kernel: String
        var memory: MemoryInfo
        var os: String
        var packageTempC: Double?
        var pressure: PressureInfo?
        var rebootRequired: Bool?
        var rebootRequiredPackages: [String]?
        var seq: Int
        var thermals: [ThermalSensor]
        var throttle: CpuThrottle?
        var timestamp: Double
        var uptimeFormatted: String
        var uptimeInfo: UptimeInfo?
        var uptimeSeconds: Double

        init(battery: BatteryTelemetry? = nil, cpu: CpuInfo, diskIo: [DiskIo]? = nil, fans: [FanSensor]? = nil, gpu: [GpuTelemetry]? = nil, hostname: String, kernel: String, memory: MemoryInfo, os: String, packageTempC: Double? = nil, pressure: PressureInfo? = nil, rebootRequired: Bool? = nil, rebootRequiredPackages: [String]? = nil, seq: Int, thermals: [ThermalSensor], throttle: CpuThrottle? = nil, timestamp: Double, uptimeFormatted: String, uptimeInfo: UptimeInfo? = nil, uptimeSeconds: Double) {
            self.battery = battery
            self.cpu = cpu
            self.diskIo = diskIo
            self.fans = fans
            self.gpu = gpu
            self.hostname = hostname
            self.kernel = kernel
            self.memory = memory
            self.os = os
            self.packageTempC = packageTempC
            self.pressure = pressure
            self.rebootRequired = rebootRequired
            self.rebootRequiredPackages = rebootRequiredPackages
            self.seq = seq
            self.thermals = thermals
            self.throttle = throttle
            self.timestamp = timestamp
            self.uptimeFormatted = uptimeFormatted
            self.uptimeInfo = uptimeInfo
            self.uptimeSeconds = uptimeSeconds
        }
    }

    nonisolated struct LiveNetwork: Codable, Sendable, Hashable {
        var interfaces: [NetworkInterface]
        var probes: [ServiceProbeResult]
        var seq: Int
        var wan: WanTelemetry?

        init(interfaces: [NetworkInterface], probes: [ServiceProbeResult], seq: Int, wan: WanTelemetry? = nil) {
            self.interfaces = interfaces
            self.probes = probes
            self.seq = seq
            self.wan = wan
        }
    }

    nonisolated struct LiveProblems: Codable, Sendable, Hashable {
        var problems: [Problem]
        var seq: Int

        init(problems: [Problem], seq: Int) {
            self.problems = problems
            self.seq = seq
        }
    }

    nonisolated struct LiveRouters: Codable, Sendable, Hashable {
        var router: RouterTelemetry?
        var routers: RouterFleet?
        var seq: Int

        init(router: RouterTelemetry? = nil, routers: RouterFleet? = nil, seq: Int) {
            self.router = router
            self.routers = routers
            self.seq = seq
        }
    }

    nonisolated struct LiveStorage: Codable, Sendable, Hashable {
        var diskTrends: [DiskTrend]
        var disks: [DiskMount]
        var dockerDf: DockerSystemDf?
        var physicalDisks: [PhysicalDisk]
        var reclaim: ReclaimReport?
        var seq: Int

        init(diskTrends: [DiskTrend], disks: [DiskMount], dockerDf: DockerSystemDf? = nil, physicalDisks: [PhysicalDisk], reclaim: ReclaimReport? = nil, seq: Int) {
            self.diskTrends = diskTrends
            self.disks = disks
            self.dockerDf = dockerDf
            self.physicalDisks = physicalDisks
            self.reclaim = reclaim
            self.seq = seq
        }
    }

    nonisolated struct LiveSummary: Codable, Sendable, Hashable {
        var glance: Glance
        var hostname: String
        var kpi: SummaryKpi
        var os: String
        var point: HistoryPoint
        var problemCount: Int
        var problems: [Problem]
        var seq: Int
        var sources: DataSources
        var timestamp: Double
        var uptimeSeconds: Double

        init(glance: Glance, hostname: String, kpi: SummaryKpi, os: String, point: HistoryPoint, problemCount: Int, problems: [Problem], seq: Int, sources: DataSources, timestamp: Double, uptimeSeconds: Double) {
            self.glance = glance
            self.hostname = hostname
            self.kpi = kpi
            self.os = os
            self.point = point
            self.problemCount = problemCount
            self.problems = problems
            self.seq = seq
            self.sources = sources
            self.timestamp = timestamp
            self.uptimeSeconds = uptimeSeconds
        }
    }

    nonisolated struct LoadSummary: Codable, Sendable, Hashable {
        var load1: Double
        var perThread: Double
        var severity: Severity
        var threads: Double

        init(load1: Double, perThread: Double, severity: Severity, threads: Double) {
            self.load1 = load1
            self.perThread = perThread
            self.severity = severity
            self.threads = threads
        }
    }

    nonisolated struct LogEntry: Codable, Sendable, Hashable {
        var detail: JSONValue?
        var id: Double
        var level: LogLevel
        var message: String
        var scope: String
        var t: Double

        init(detail: JSONValue? = nil, id: Double, level: LogLevel, message: String, scope: String, t: Double) {
            self.detail = detail
            self.id = id
            self.level = level
            self.message = message
            self.scope = scope
            self.t = t
        }
    }

    nonisolated enum LogLevel: Codable, Sendable, Hashable, CaseIterable {
        case debug
        case info
        case warn
        case error
        /// A value this build does not know yet. Never sent by the app.
        case unrecognized(String)

        static let allCases: [LogLevel] = [.debug, .info, .warn, .error]

        var rawValue: String {
            switch self {
            case .debug: "debug"
            case .info: "info"
            case .warn: "warn"
            case .error: "error"
            case .unrecognized(let raw): raw
            }
        }

        init(rawValue: String) {
            switch rawValue {
            case "debug": self = .debug
            case "info": self = .info
            case "warn": self = .warn
            case "error": self = .error
            default: self = .unrecognized(rawValue)
            }
        }

        init(from decoder: any Decoder) throws {
            self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
        }

        func encode(to encoder: any Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(rawValue)
        }
    }

    nonisolated struct LogLevelCounts: Codable, Sendable, Hashable {
        var debug: Double
        var error: Double
        var info: Double
        var warn: Double

        init(debug: Double, error: Double, info: Double, warn: Double) {
            self.debug = debug
            self.error = error
            self.info = info
            self.warn = warn
        }
    }

    nonisolated struct LogsResponse: Codable, Sendable, Hashable {
        var counts: LogLevelCounts
        var entries: [LogEntry]
        var scopes: [String]
        var total: Double

        init(counts: LogLevelCounts, entries: [LogEntry], scopes: [String], total: Double) {
            self.counts = counts
            self.entries = entries
            self.scopes = scopes
            self.total = total
        }
    }

    nonisolated struct MemoryBreakdown: Codable, Sendable, Hashable {
        var appBytes: Double
        var cacheBytes: Double
        var detailed: Bool
        var freeBytes: Double
        var otherBytes: Double
        var totalBytes: Double

        init(appBytes: Double, cacheBytes: Double, detailed: Bool, freeBytes: Double, otherBytes: Double, totalBytes: Double) {
            self.appBytes = appBytes
            self.cacheBytes = cacheBytes
            self.detailed = detailed
            self.freeBytes = freeBytes
            self.otherBytes = otherBytes
            self.totalBytes = totalBytes
        }
    }

    nonisolated struct MemoryInfo: Codable, Sendable, Hashable {
        var activeAnonBytes: Double?
        var availableBytes: Double
        var buffersBytes: Double
        var cachedBytes: Double
        var freeBytes: Double
        var inactiveAnonBytes: Double?
        var pageCacheBytes: Double?
        var swapInBytesPerSec: Double?
        var swapOutBytesPerSec: Double?
        var swapPercent: Double
        var swapTotalBytes: Double
        var swapUsedBytes: Double
        var totalBytes: Double
        var usedBytes: Double
        var usedPercent: Double

        init(activeAnonBytes: Double? = nil, availableBytes: Double, buffersBytes: Double, cachedBytes: Double, freeBytes: Double, inactiveAnonBytes: Double? = nil, pageCacheBytes: Double? = nil, swapInBytesPerSec: Double? = nil, swapOutBytesPerSec: Double? = nil, swapPercent: Double, swapTotalBytes: Double, swapUsedBytes: Double, totalBytes: Double, usedBytes: Double, usedPercent: Double) {
            self.activeAnonBytes = activeAnonBytes
            self.availableBytes = availableBytes
            self.buffersBytes = buffersBytes
            self.cachedBytes = cachedBytes
            self.freeBytes = freeBytes
            self.inactiveAnonBytes = inactiveAnonBytes
            self.pageCacheBytes = pageCacheBytes
            self.swapInBytesPerSec = swapInBytesPerSec
            self.swapOutBytesPerSec = swapOutBytesPerSec
            self.swapPercent = swapPercent
            self.swapTotalBytes = swapTotalBytes
            self.swapUsedBytes = swapUsedBytes
            self.totalBytes = totalBytes
            self.usedBytes = usedBytes
            self.usedPercent = usedPercent
        }
    }

    nonisolated struct Meta: Codable, Sendable, Hashable {
        var apiLevel: Int
        var capabilities: Capabilities
        var hostname: String
        var instanceId: String
        var sources: DataSources
        var version: String

        init(apiLevel: Int, capabilities: Capabilities, hostname: String, instanceId: String, sources: DataSources, version: String) {
            self.apiLevel = apiLevel
            self.capabilities = capabilities
            self.hostname = hostname
            self.instanceId = instanceId
            self.sources = sources
            self.version = version
        }
    }

    nonisolated enum MetricKey: Codable, Sendable, Hashable, CaseIterable {
        case cpu
        case ram
        case swap
        case temp
        case netRx
        case netTx
        case disk
        case battery
        /// A value this build does not know yet. Never sent by the app.
        case unrecognized(String)

        static let allCases: [MetricKey] = [.cpu, .ram, .swap, .temp, .netRx, .netTx, .disk, .battery]

        var rawValue: String {
            switch self {
            case .cpu: "cpu"
            case .ram: "ram"
            case .swap: "swap"
            case .temp: "temp"
            case .netRx: "netRx"
            case .netTx: "netTx"
            case .disk: "disk"
            case .battery: "battery"
            case .unrecognized(let raw): raw
            }
        }

        init(rawValue: String) {
            switch rawValue {
            case "cpu": self = .cpu
            case "ram": self = .ram
            case "swap": self = .swap
            case "temp": self = .temp
            case "netRx": self = .netRx
            case "netTx": self = .netTx
            case "disk": self = .disk
            case "battery": self = .battery
            default: self = .unrecognized(rawValue)
            }
        }

        init(from decoder: any Decoder) throws {
            self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
        }

        func encode(to encoder: any Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(rawValue)
        }
    }

    nonisolated struct NetworkInterface: Codable, Sendable, Hashable {
        var name: String
        var rxBytesPerSec: Double
        var rxTotalBytes: Double
        var txBytesPerSec: Double
        var txTotalBytes: Double

        init(name: String, rxBytesPerSec: Double, rxTotalBytes: Double, txBytesPerSec: Double, txTotalBytes: Double) {
            self.name = name
            self.rxBytesPerSec = rxBytesPerSec
            self.rxTotalBytes = rxTotalBytes
            self.txBytesPerSec = txBytesPerSec
            self.txTotalBytes = txTotalBytes
        }
    }

    nonisolated struct OkResponse: Codable, Sendable, Hashable {
        var ok: Bool

        init(ok: Bool) {
            self.ok = ok
        }
    }

    nonisolated struct PairRequest: Codable, Sendable, Hashable {
        var client: Client?
        /// Six digits, from the Guardian log or a paired device
        var code: String
        /// Shown in Devices, e.g. "iPhone"
        var name: String?

        init(client: Client? = nil, code: String, name: String? = nil) {
            self.client = client
            self.code = code
            self.name = name
        }

        nonisolated enum Client: Codable, Sendable, Hashable, CaseIterable {
            case web
            case native
            /// A value this build does not know yet. Never sent by the app.
            case unrecognized(String)

            static let allCases: [Client] = [.web, .native]

            var rawValue: String {
                switch self {
                case .web: "web"
                case .native: "native"
                case .unrecognized(let raw): raw
                }
            }

            init(rawValue: String) {
                switch rawValue {
                case "web": self = .web
                case "native": self = .native
                default: self = .unrecognized(rawValue)
                }
            }

            init(from decoder: any Decoder) throws {
                self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
            }

            func encode(to encoder: any Encoder) throws {
                var container = encoder.singleValueContainer()
                try container.encode(rawValue)
            }
        }
    }

    nonisolated struct PairResponse: Codable, Sendable, Hashable {
        var device: Device
        var token: String?

        init(device: Device, token: String? = nil) {
            self.device = device
            self.token = token
        }
    }

    nonisolated struct PairingCode: Codable, Sendable, Hashable {
        var code: String
        var expiresAt: Double

        init(code: String, expiresAt: Double) {
            self.code = code
            self.expiresAt = expiresAt
        }
    }

    nonisolated struct PhysicalDisk: Codable, Sendable, Hashable {
        var crcErrors: Double?
        var criticalWarnings: Double?
        var device: String
        var failureReasons: [String]?
        var firmware: String?
        var health: DiskHealthStatus
        var healthMessage: String?
        var healthPercent: Double?
        var isSynthetic: Bool?
        var mediaErrors: Double?
        var mediaType: DiskMediaType
        var model: String
        var name: String
        var partitions: [PhysicalDiskPartition]
        var pendingSectors: Double?
        var powerCycles: Double?
        var powerOnHours: Double?
        var `protocol`: DiskProtocol
        var reallocatedSectors: Double?
        var rotationRate: Double?
        var rotational: Bool
        var serial: String?
        var sizeBytes: Double
        var smartAttributes: [SmartAttribute]?
        var smartEnabled: Bool?
        var tbr: Double?
        var tbw: Double?
        var tempC: Double?
        var uncorrectableSectors: Double?
        var unsafeShutdowns: Double?
        var vendor: String?
        var wearoutPercent: Double?

        init(crcErrors: Double? = nil, criticalWarnings: Double? = nil, device: String, failureReasons: [String]? = nil, firmware: String? = nil, health: DiskHealthStatus, healthMessage: String? = nil, healthPercent: Double? = nil, isSynthetic: Bool? = nil, mediaErrors: Double? = nil, mediaType: DiskMediaType, model: String, name: String, partitions: [PhysicalDiskPartition], pendingSectors: Double? = nil, powerCycles: Double? = nil, powerOnHours: Double? = nil, protocol: DiskProtocol, reallocatedSectors: Double? = nil, rotationRate: Double? = nil, rotational: Bool, serial: String? = nil, sizeBytes: Double, smartAttributes: [SmartAttribute]? = nil, smartEnabled: Bool? = nil, tbr: Double? = nil, tbw: Double? = nil, tempC: Double? = nil, uncorrectableSectors: Double? = nil, unsafeShutdowns: Double? = nil, vendor: String? = nil, wearoutPercent: Double? = nil) {
            self.crcErrors = crcErrors
            self.criticalWarnings = criticalWarnings
            self.device = device
            self.failureReasons = failureReasons
            self.firmware = firmware
            self.health = health
            self.healthMessage = healthMessage
            self.healthPercent = healthPercent
            self.isSynthetic = isSynthetic
            self.mediaErrors = mediaErrors
            self.mediaType = mediaType
            self.model = model
            self.name = name
            self.partitions = partitions
            self.pendingSectors = pendingSectors
            self.powerCycles = powerCycles
            self.powerOnHours = powerOnHours
            self.protocol = `protocol`
            self.reallocatedSectors = reallocatedSectors
            self.rotationRate = rotationRate
            self.rotational = rotational
            self.serial = serial
            self.sizeBytes = sizeBytes
            self.smartAttributes = smartAttributes
            self.smartEnabled = smartEnabled
            self.tbr = tbr
            self.tbw = tbw
            self.tempC = tempC
            self.uncorrectableSectors = uncorrectableSectors
            self.unsafeShutdowns = unsafeShutdowns
            self.vendor = vendor
            self.wearoutPercent = wearoutPercent
        }
    }

    nonisolated struct PhysicalDiskPartition: Codable, Sendable, Hashable {
        var device: String
        var freeBytes: Double?
        var fsType: String?
        var label: String?
        var mountPoint: String?
        var name: String
        var sizeBytes: Double?
        var usedBytes: Double?
        var usedPercent: Double?

        init(device: String, freeBytes: Double? = nil, fsType: String? = nil, label: String? = nil, mountPoint: String? = nil, name: String, sizeBytes: Double? = nil, usedBytes: Double? = nil, usedPercent: Double? = nil) {
            self.device = device
            self.freeBytes = freeBytes
            self.fsType = fsType
            self.label = label
            self.mountPoint = mountPoint
            self.name = name
            self.sizeBytes = sizeBytes
            self.usedBytes = usedBytes
            self.usedPercent = usedPercent
        }
    }

    nonisolated enum PowerAction: Codable, Sendable, Hashable, CaseIterable {
        case shutdown
        case reboot
        /// A value this build does not know yet. Never sent by the app.
        case unrecognized(String)

        static let allCases: [PowerAction] = [.shutdown, .reboot]

        var rawValue: String {
            switch self {
            case .shutdown: "shutdown"
            case .reboot: "reboot"
            case .unrecognized(let raw): raw
            }
        }

        init(rawValue: String) {
            switch rawValue {
            case "shutdown": self = .shutdown
            case "reboot": self = .reboot
            default: self = .unrecognized(rawValue)
            }
        }

        init(from decoder: any Decoder) throws {
            self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
        }

        func encode(to encoder: any Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(rawValue)
        }
    }

    nonisolated struct PowerActionRequest: Codable, Sendable, Hashable {
        var confirmation: String

        init(confirmation: String) {
            self.confirmation = confirmation
        }
    }

    nonisolated struct PowerActionResponse: Codable, Sendable, Hashable {
        var action: PowerAction
        var mechanism: String
        var ok: Bool
        var scheduledInMs: Double

        init(action: PowerAction, mechanism: String, ok: Bool, scheduledInMs: Double) {
            self.action = action
            self.mechanism = mechanism
            self.ok = ok
            self.scheduledInMs = scheduledInMs
        }
    }

    nonisolated struct PowerCapability: Codable, Sendable, Hashable {
        var confirmationPhrase: String
        var description: String?
        var enabled: Bool
        var inContainer: Bool
        var mechanism: String?
        var reason: String?

        init(confirmationPhrase: String, description: String? = nil, enabled: Bool, inContainer: Bool, mechanism: String? = nil, reason: String? = nil) {
            self.confirmationPhrase = confirmationPhrase
            self.description = description
            self.enabled = enabled
            self.inContainer = inContainer
            self.mechanism = mechanism
            self.reason = reason
        }
    }

    nonisolated struct PressureInfo: Codable, Sendable, Hashable {
        var cpu: PressureMetric?
        var io: PressureMetric?
        var memory: PressureMetric?

        init(cpu: PressureMetric? = nil, io: PressureMetric? = nil, memory: PressureMetric? = nil) {
            self.cpu = cpu
            self.io = io
            self.memory = memory
        }
    }

    nonisolated struct PressureMetric: Codable, Sendable, Hashable {
        var full10: Double
        var full60: Double
        var some10: Double
        var some60: Double

        init(full10: Double, full60: Double, some10: Double, some60: Double) {
            self.full10 = full10
            self.full60 = full60
            self.some10 = some10
            self.some60 = some60
        }
    }

    nonisolated struct Problem: Codable, Sendable, Hashable {
        var container: String?
        var detail: String
        var id: String
        var label: String
        var muted: Bool?
        var scope: Scope
        var severity: Severity

        init(container: String? = nil, detail: String, id: String, label: String, muted: Bool? = nil, scope: Scope, severity: Severity) {
            self.container = container
            self.detail = detail
            self.id = id
            self.label = label
            self.muted = muted
            self.scope = scope
            self.severity = severity
        }

        nonisolated enum Scope: Codable, Sendable, Hashable, CaseIterable {
            case host
            case disk
            case container
            case probe
            /// A value this build does not know yet. Never sent by the app.
            case unrecognized(String)

            static let allCases: [Scope] = [.host, .disk, .container, .probe]

            var rawValue: String {
                switch self {
                case .host: "host"
                case .disk: "disk"
                case .container: "container"
                case .probe: "probe"
                case .unrecognized(let raw): raw
                }
            }

            init(rawValue: String) {
                switch rawValue {
                case "host": self = .host
                case "disk": self = .disk
                case "container": self = .container
                case "probe": self = .probe
                default: self = .unrecognized(rawValue)
                }
            }

            init(from decoder: any Decoder) throws {
                self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
            }

            func encode(to encoder: any Encoder) throws {
                var container = encoder.singleValueContainer()
                try container.encode(rawValue)
            }
        }
    }

    nonisolated struct ProcessItem: Codable, Sendable, Hashable {
        var cmd: String
        var cpuPercent: Double
        var memBytes: Double
        var memPercent: Double
        var name: String
        var netRxBytesPerSec: Double?
        var netTxBytesPerSec: Double?
        var pid: Double
        var ppid: Double?
        var user: String

        init(cmd: String, cpuPercent: Double, memBytes: Double, memPercent: Double, name: String, netRxBytesPerSec: Double? = nil, netTxBytesPerSec: Double? = nil, pid: Double, ppid: Double? = nil, user: String) {
            self.cmd = cmd
            self.cpuPercent = cpuPercent
            self.memBytes = memBytes
            self.memPercent = memPercent
            self.name = name
            self.netRxBytesPerSec = netRxBytesPerSec
            self.netTxBytesPerSec = netTxBytesPerSec
            self.pid = pid
            self.ppid = ppid
            self.user = user
        }
    }

    nonisolated enum ProcessSort: Codable, Sendable, Hashable, CaseIterable {
        case cpu
        case mem
        case net
        /// A value this build does not know yet. Never sent by the app.
        case unrecognized(String)

        static let allCases: [ProcessSort] = [.cpu, .mem, .net]

        var rawValue: String {
            switch self {
            case .cpu: "cpu"
            case .mem: "mem"
            case .net: "net"
            case .unrecognized(let raw): raw
            }
        }

        init(rawValue: String) {
            switch rawValue {
            case "cpu": self = .cpu
            case "mem": self = .mem
            case "net": self = .net
            default: self = .unrecognized(rawValue)
            }
        }

        init(from decoder: any Decoder) throws {
            self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
        }

        func encode(to encoder: any Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(rawValue)
        }
    }

    nonisolated struct ProcessesResponse: Codable, Sendable, Hashable {
        var count: Double
        var processes: [ProcessItem]
        var sortBy: ProcessSort

        init(count: Double, processes: [ProcessItem], sortBy: ProcessSort) {
            self.count = count
            self.processes = processes
            self.sortBy = sortBy
        }
    }

    nonisolated struct PruneRequest: Codable, Sendable, Hashable {
        var scope: PruneScope?

        init(scope: PruneScope? = nil) {
            self.scope = scope
        }
    }

    nonisolated struct PruneResponse: Codable, Sendable, Hashable {
        var scope: PruneScope
        var spaceReclaimedBytes: Double
        var success: Bool

        init(scope: PruneScope, spaceReclaimedBytes: Double, success: Bool) {
            self.scope = scope
            self.spaceReclaimedBytes = spaceReclaimedBytes
            self.success = success
        }
    }

    nonisolated enum PruneScope: Codable, Sendable, Hashable, CaseIterable {
        case dangling
        case all
        /// A value this build does not know yet. Never sent by the app.
        case unrecognized(String)

        static let allCases: [PruneScope] = [.dangling, .all]

        var rawValue: String {
            switch self {
            case .dangling: "dangling"
            case .all: "all"
            case .unrecognized(let raw): raw
            }
        }

        init(rawValue: String) {
            switch rawValue {
            case "dangling": self = .dangling
            case "all": self = .all
            default: self = .unrecognized(rawValue)
            }
        }

        init(from decoder: any Decoder) throws {
            self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
        }

        func encode(to encoder: any Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(rawValue)
        }
    }

    nonisolated enum PulseLevel: Codable, Sendable, Hashable, CaseIterable {
        case ok
        case warn
        case crit
        case sample
        /// A value this build does not know yet. Never sent by the app.
        case unrecognized(String)

        static let allCases: [PulseLevel] = [.ok, .warn, .crit, .sample]

        var rawValue: String {
            switch self {
            case .ok: "ok"
            case .warn: "warn"
            case .crit: "crit"
            case .sample: "sample"
            case .unrecognized(let raw): raw
            }
        }

        init(rawValue: String) {
            switch rawValue {
            case "ok": self = .ok
            case "warn": self = .warn
            case "crit": self = .crit
            case "sample": self = .sample
            default: self = .unrecognized(rawValue)
            }
        }

        init(from decoder: any Decoder) throws {
            self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
        }

        func encode(to encoder: any Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(rawValue)
        }
    }

    nonisolated struct RecentHistoryResponse: Codable, Sendable, Hashable {
        var points: [HistoryPoint]

        init(points: [HistoryPoint]) {
            self.points = points
        }
    }

    nonisolated struct ReclaimEntry: Codable, Sendable, Hashable {
        var bytes: Double
        var fileCount: Double
        var isActive: Bool
        var isSeeding: Bool
        var linkedBytes: Double
        var linkedFiles: Double
        var name: String
        var path: String
        var reclaimable: Bool
        var torrentState: String?

        init(bytes: Double, fileCount: Double, isActive: Bool, isSeeding: Bool, linkedBytes: Double, linkedFiles: Double, name: String, path: String, reclaimable: Bool, torrentState: String? = nil) {
            self.bytes = bytes
            self.fileCount = fileCount
            self.isActive = isActive
            self.isSeeding = isSeeding
            self.linkedBytes = linkedBytes
            self.linkedFiles = linkedFiles
            self.name = name
            self.path = path
            self.reclaimable = reclaimable
            self.torrentState = torrentState
        }
    }

    nonisolated struct ReclaimReport: Codable, Sendable, Hashable {
        var entries: [ReclaimEntry]
        var finishedFiles: Double
        var finishedLinkedFiles: Double
        var finishedUnlinkedBytes: Double
        var generatedAt: Double
        var linkedFiles: Double
        var reclaimableBytes: Double
        var reclaimableCount: Double
        var roots: [String]
        var scannedRoots: Double
        var source: String
        var totalBytes: Double
        var totalFiles: Double

        init(entries: [ReclaimEntry], finishedFiles: Double, finishedLinkedFiles: Double, finishedUnlinkedBytes: Double, generatedAt: Double, linkedFiles: Double, reclaimableBytes: Double, reclaimableCount: Double, roots: [String], scannedRoots: Double, source: String, totalBytes: Double, totalFiles: Double) {
            self.entries = entries
            self.finishedFiles = finishedFiles
            self.finishedLinkedFiles = finishedLinkedFiles
            self.finishedUnlinkedBytes = finishedUnlinkedBytes
            self.generatedAt = generatedAt
            self.linkedFiles = linkedFiles
            self.reclaimableBytes = reclaimableBytes
            self.reclaimableCount = reclaimableCount
            self.roots = roots
            self.scannedRoots = scannedRoots
            self.source = source
            self.totalBytes = totalBytes
            self.totalFiles = totalFiles
        }
    }

    nonisolated struct RouterAdGuard: Codable, Sendable, Hashable {
        var dnsResponding: Bool
        var port53Tcp: Bool
        var port53Udp: Bool

        enum CodingKeys: String, CodingKey {
            case dnsResponding = "dns_responding"
            case port53Tcp = "port53_tcp"
            case port53Udp = "port53_udp"
        }

        init(dnsResponding: Bool, port53Tcp: Bool, port53Udp: Bool) {
            self.dnsResponding = dnsResponding
            self.port53Tcp = port53Tcp
            self.port53Udp = port53Udp
        }
    }

    nonisolated struct RouterApInfo: Codable, Sendable, Hashable {
        var bridgeDev: String
        var upstreamIp: String
        var upstreamLatencyMs: Double?
        var upstreamReachable: Bool

        enum CodingKeys: String, CodingKey {
            case bridgeDev = "bridge_dev"
            case upstreamIp = "upstream_ip"
            case upstreamLatencyMs = "upstream_latency_ms"
            case upstreamReachable = "upstream_reachable"
        }

        init(bridgeDev: String, upstreamIp: String, upstreamLatencyMs: Double? = nil, upstreamReachable: Bool) {
            self.bridgeDev = bridgeDev
            self.upstreamIp = upstreamIp
            self.upstreamLatencyMs = upstreamLatencyMs
            self.upstreamReachable = upstreamReachable
        }
    }

    nonisolated struct RouterConfig: Codable, Sendable, Hashable {
        var enabled: Bool
        var hasPassword: Bool?
        var host: String
        var id: String
        var label: String
        var port: Double?
        var role: RouterRole
        var ssl: Bool?
        var username: String

        init(enabled: Bool, hasPassword: Bool? = nil, host: String, id: String, label: String, port: Double? = nil, role: RouterRole, ssl: Bool? = nil, username: String) {
            self.enabled = enabled
            self.hasPassword = hasPassword
            self.host = host
            self.id = id
            self.label = label
            self.port = port
            self.role = role
            self.ssl = ssl
            self.username = username
        }
    }

    nonisolated struct RouterConnectedClient: Codable, Sendable, Hashable {
        var connectionType: String
        var hostname: String
        var ip: String
        var mac: String
        var signalDbm: Double?
        var txRateMbps: Double?

        enum CodingKeys: String, CodingKey {
            case connectionType = "connection_type"
            case hostname
            case ip
            case mac
            case signalDbm = "signal_dbm"
            case txRateMbps = "tx_rate_mbps"
        }

        init(connectionType: String, hostname: String, ip: String, mac: String, signalDbm: Double? = nil, txRateMbps: Double? = nil) {
            self.connectionType = connectionType
            self.hostname = hostname
            self.ip = ip
            self.mac = mac
            self.signalDbm = signalDbm
            self.txRateMbps = txRateMbps
        }
    }

    nonisolated struct RouterFleet: Codable, Sendable, Hashable {
        var nodes: [RouterTelemetry]
        var summary: RouterFleetSummary

        init(nodes: [RouterTelemetry], summary: RouterFleetSummary) {
            self.nodes = nodes
            self.summary = summary
        }
    }

    nonisolated struct RouterFleetSummary: Codable, Sendable, Hashable {
        var live: Double
        var offline: Double
        var stale: Double
        var total: Double
        var totalClients: Double

        init(live: Double, offline: Double, stale: Double, total: Double, totalClients: Double) {
            self.live = live
            self.offline = offline
            self.stale = stale
            self.total = total
            self.totalClients = totalClients
        }
    }

    nonisolated struct RouterIspBandwidth: Codable, Sendable, Hashable {
        var interface: String
        var label: String
        var monthRxBytes: Double
        var monthTxBytes: Double
        var role: RouterWanRole
        var todayRxBytes: Double
        var todayTxBytes: Double

        enum CodingKeys: String, CodingKey {
            case interface
            case label
            case monthRxBytes = "month_rx_bytes"
            case monthTxBytes = "month_tx_bytes"
            case role
            case todayRxBytes = "today_rx_bytes"
            case todayTxBytes = "today_tx_bytes"
        }

        init(interface: String, label: String, monthRxBytes: Double, monthTxBytes: Double, role: RouterWanRole, todayRxBytes: Double, todayTxBytes: Double) {
            self.interface = interface
            self.label = label
            self.monthRxBytes = monthRxBytes
            self.monthTxBytes = monthTxBytes
            self.role = role
            self.todayRxBytes = todayRxBytes
            self.todayTxBytes = todayTxBytes
        }
    }

    nonisolated struct RouterMemory: Codable, Sendable, Hashable {
        var availableBytes: Double
        var swapFreeBytes: Double
        var swapTotalBytes: Double
        var swapUsedPercent: Double
        var totalBytes: Double
        var usedBytes: Double
        var usedPercent: Double

        enum CodingKeys: String, CodingKey {
            case availableBytes = "available_bytes"
            case swapFreeBytes = "swap_free_bytes"
            case swapTotalBytes = "swap_total_bytes"
            case swapUsedPercent = "swap_used_percent"
            case totalBytes = "total_bytes"
            case usedBytes = "used_bytes"
            case usedPercent = "used_percent"
        }

        init(availableBytes: Double, swapFreeBytes: Double, swapTotalBytes: Double, swapUsedPercent: Double, totalBytes: Double, usedBytes: Double, usedPercent: Double) {
            self.availableBytes = availableBytes
            self.swapFreeBytes = swapFreeBytes
            self.swapTotalBytes = swapTotalBytes
            self.swapUsedPercent = swapUsedPercent
            self.totalBytes = totalBytes
            self.usedBytes = usedBytes
            self.usedPercent = usedPercent
        }
    }

    nonisolated struct RouterMultiWan: Codable, Sendable, Hashable {
        var active: String?
        var failover: Bool
        var interfaces: [RouterWanInterface]
        var source: Source

        init(active: String? = nil, failover: Bool, interfaces: [RouterWanInterface], source: Source) {
            self.active = active
            self.failover = failover
            self.interfaces = interfaces
            self.source = source
        }

        nonisolated enum Source: Codable, Sendable, Hashable, CaseIterable {
            case mwan3
            case sysfs
            /// A value this build does not know yet. Never sent by the app.
            case unrecognized(String)

            static let allCases: [Source] = [.mwan3, .sysfs]

            var rawValue: String {
                switch self {
                case .mwan3: "mwan3"
                case .sysfs: "sysfs"
                case .unrecognized(let raw): raw
                }
            }

            init(rawValue: String) {
                switch rawValue {
                case "mwan3": self = .mwan3
                case "sysfs": self = .sysfs
                default: self = .unrecognized(rawValue)
                }
            }

            init(from decoder: any Decoder) throws {
                self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
            }

            func encode(to encoder: any Encoder) throws {
                var container = encoder.singleValueContainer()
                try container.encode(rawValue)
            }
        }
    }

    nonisolated struct RouterProbeRequest: Codable, Sendable, Hashable {
        var host: String
        var password: String?
        var port: Double?
        var role: RouterRole?
        var ssl: Bool?
        var username: String?

        init(host: String, password: String? = nil, port: Double? = nil, role: RouterRole? = nil, ssl: Bool? = nil, username: String? = nil) {
            self.host = host
            self.password = password
            self.port = port
            self.role = role
            self.ssl = ssl
            self.username = username
        }
    }

    nonisolated struct RouterProbeResponse: Codable, Sendable, Hashable {
        var error: String?
        var hostname: String?
        var kernel: String?
        var model: String?
        var ok: Bool
        var release: String?

        init(error: String? = nil, hostname: String? = nil, kernel: String? = nil, model: String? = nil, ok: Bool, release: String? = nil) {
            self.error = error
            self.hostname = hostname
            self.kernel = kernel
            self.model = model
            self.ok = ok
            self.release = release
        }
    }

    nonisolated enum RouterRole: Codable, Sendable, Hashable, CaseIterable {
        case gateway
        case ap
        /// A value this build does not know yet. Never sent by the app.
        case unrecognized(String)

        static let allCases: [RouterRole] = [.gateway, .ap]

        var rawValue: String {
            switch self {
            case .gateway: "gateway"
            case .ap: "ap"
            case .unrecognized(let raw): raw
            }
        }

        init(rawValue: String) {
            switch rawValue {
            case "gateway": self = .gateway
            case "ap": self = .ap
            default: self = .unrecognized(rawValue)
            }
        }

        init(from decoder: any Decoder) throws {
            self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
        }

        func encode(to encoder: any Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(rawValue)
        }
    }

    nonisolated struct RouterStorage: Codable, Sendable, Hashable {
        var freeBytes: Double
        var mount: String
        var totalBytes: Double
        var usedBytes: Double
        var usedPercent: Double

        enum CodingKeys: String, CodingKey {
            case freeBytes = "free_bytes"
            case mount
            case totalBytes = "total_bytes"
            case usedBytes = "used_bytes"
            case usedPercent = "used_percent"
        }

        init(freeBytes: Double, mount: String, totalBytes: Double, usedBytes: Double, usedPercent: Double) {
            self.freeBytes = freeBytes
            self.mount = mount
            self.totalBytes = totalBytes
            self.usedBytes = usedBytes
            self.usedPercent = usedPercent
        }
    }

    nonisolated struct RouterSystem: Codable, Sendable, Hashable {
        var cpuCount: Double
        var cpuUsagePercent: Double
        var hostname: String
        var kernel: String
        var loadAverage: [Double]
        var memory: RouterMemory
        var model: String
        var uptimeSecs: Double
        var usbStorage: RouterStorage?

        enum CodingKeys: String, CodingKey {
            case cpuCount = "cpu_count"
            case cpuUsagePercent = "cpu_usage_percent"
            case hostname
            case kernel
            case loadAverage = "load_average"
            case memory
            case model
            case uptimeSecs = "uptime_secs"
            case usbStorage = "usb_storage"
        }

        init(cpuCount: Double, cpuUsagePercent: Double, hostname: String, kernel: String, loadAverage: [Double], memory: RouterMemory, model: String, uptimeSecs: Double, usbStorage: RouterStorage? = nil) {
            self.cpuCount = cpuCount
            self.cpuUsagePercent = cpuUsagePercent
            self.hostname = hostname
            self.kernel = kernel
            self.loadAverage = loadAverage
            self.memory = memory
            self.model = model
            self.uptimeSecs = uptimeSecs
            self.usbStorage = usbStorage
        }
    }

    nonisolated struct RouterTelemetry: Codable, Sendable, Hashable {
        var data: RouterTelemetryPayload?
        var endpoint: String
        var error: String?
        var fetchedAt: Double?
        var id: String?
        var label: String?
        var role: RouterRole?
        var status: Status

        init(data: RouterTelemetryPayload? = nil, endpoint: String, error: String? = nil, fetchedAt: Double? = nil, id: String? = nil, label: String? = nil, role: RouterRole? = nil, status: Status) {
            self.data = data
            self.endpoint = endpoint
            self.error = error
            self.fetchedAt = fetchedAt
            self.id = id
            self.label = label
            self.role = role
            self.status = status
        }

        nonisolated enum Status: Codable, Sendable, Hashable, CaseIterable {
            case live
            case stale
            case offline
            /// A value this build does not know yet. Never sent by the app.
            case unrecognized(String)

            static let allCases: [Status] = [.live, .stale, .offline]

            var rawValue: String {
                switch self {
                case .live: "live"
                case .stale: "stale"
                case .offline: "offline"
                case .unrecognized(let raw): raw
                }
            }

            init(rawValue: String) {
                switch rawValue {
                case "live": self = .live
                case "stale": self = .stale
                case "offline": self = .offline
                default: self = .unrecognized(rawValue)
                }
            }

            init(from decoder: any Decoder) throws {
                self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
            }

            func encode(to encoder: any Encoder) throws {
                var container = encoder.singleValueContainer()
                try container.encode(rawValue)
            }
        }
    }

    nonisolated struct RouterTelemetryPayload: Codable, Sendable, Hashable {
        var adguard: RouterAdGuard?
        var ap: RouterApInfo?
        var ispBandwidth: [RouterIspBandwidth]?
        var multiWan: RouterMultiWan?
        var role: RouterRole?
        var system: RouterSystem
        var timestamp: Double
        var version: String
        var wifi: RouterWifi?

        enum CodingKeys: String, CodingKey {
            case adguard
            case ap
            case ispBandwidth = "isp_bandwidth"
            case multiWan = "multi_wan"
            case role
            case system
            case timestamp
            case version
            case wifi
        }

        init(adguard: RouterAdGuard? = nil, ap: RouterApInfo? = nil, ispBandwidth: [RouterIspBandwidth]? = nil, multiWan: RouterMultiWan? = nil, role: RouterRole? = nil, system: RouterSystem, timestamp: Double, version: String, wifi: RouterWifi? = nil) {
            self.adguard = adguard
            self.ap = ap
            self.ispBandwidth = ispBandwidth
            self.multiWan = multiWan
            self.role = role
            self.system = system
            self.timestamp = timestamp
            self.version = version
            self.wifi = wifi
        }
    }

    nonisolated struct RouterUpsertRequest: Codable, Sendable, Hashable {
        var enabled: Bool?
        var host: String
        var id: String
        var label: String
        var password: String?
        var port: Double?
        var role: RouterRole?
        var ssl: Bool?
        var username: String?

        init(enabled: Bool? = nil, host: String, id: String, label: String, password: String? = nil, port: Double? = nil, role: RouterRole? = nil, ssl: Bool? = nil, username: String? = nil) {
            self.enabled = enabled
            self.host = host
            self.id = id
            self.label = label
            self.password = password
            self.port = port
            self.role = role
            self.ssl = ssl
            self.username = username
        }
    }

    nonisolated struct RouterWanInterface: Codable, Sendable, Hashable {
        var device: String
        var label: String
        var latencyMs: Double?
        var name: String
        var online: Bool
        var role: RouterWanRole
        var rxRateMbps: Double?
        var status: String
        var txRateMbps: Double?
        var uptime: String?

        enum CodingKeys: String, CodingKey {
            case device
            case label
            case latencyMs = "latency_ms"
            case name
            case online
            case role
            case rxRateMbps = "rx_rate_mbps"
            case status
            case txRateMbps = "tx_rate_mbps"
            case uptime
        }

        init(device: String, label: String, latencyMs: Double? = nil, name: String, online: Bool, role: RouterWanRole, rxRateMbps: Double? = nil, status: String, txRateMbps: Double? = nil, uptime: String? = nil) {
            self.device = device
            self.label = label
            self.latencyMs = latencyMs
            self.name = name
            self.online = online
            self.role = role
            self.rxRateMbps = rxRateMbps
            self.status = status
            self.txRateMbps = txRateMbps
            self.uptime = uptime
        }
    }

    nonisolated enum RouterWanRole: Codable, Sendable, Hashable, CaseIterable {
        case primary
        case backup
        /// A value this build does not know yet. Never sent by the app.
        case unrecognized(String)

        static let allCases: [RouterWanRole] = [.primary, .backup]

        var rawValue: String {
            switch self {
            case .primary: "primary"
            case .backup: "backup"
            case .unrecognized(let raw): raw
            }
        }

        init(rawValue: String) {
            switch rawValue {
            case "primary": self = .primary
            case "backup": self = .backup
            default: self = .unrecognized(rawValue)
            }
        }

        init(from decoder: any Decoder) throws {
            self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
        }

        func encode(to encoder: any Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(rawValue)
        }
    }

    nonisolated struct RouterWifi: Codable, Sendable, Hashable {
        var clients: [RouterConnectedClient]?
        var radios: [RouterWifiRadio]
        var totalClients: Double

        enum CodingKeys: String, CodingKey {
            case clients
            case radios
            case totalClients = "total_clients"
        }

        init(clients: [RouterConnectedClient]? = nil, radios: [RouterWifiRadio], totalClients: Double) {
            self.clients = clients
            self.radios = radios
            self.totalClients = totalClients
        }
    }

    nonisolated struct RouterWifiRadio: Codable, Sendable, Hashable {
        var channel: Double?
        var clients: Double
        var device: String
        var frequencyGhz: Double?
        var mode: String
        var ssid: String

        enum CodingKeys: String, CodingKey {
            case channel
            case clients
            case device
            case frequencyGhz = "frequency_ghz"
            case mode
            case ssid
        }

        init(channel: Double? = nil, clients: Double, device: String, frequencyGhz: Double? = nil, mode: String, ssid: String) {
            self.channel = channel
            self.clients = clients
            self.device = device
            self.frequencyGhz = frequencyGhz
            self.mode = mode
            self.ssid = ssid
        }
    }

    nonisolated struct RoutersResponse: Codable, Sendable, Hashable {
        var configs: [RouterConfig]
        var fleet: RouterFleet

        init(configs: [RouterConfig], fleet: RouterFleet) {
            self.configs = configs
            self.fleet = fleet
        }
    }

    nonisolated struct ServiceHealthIssue: Codable, Sendable, Hashable {
        var message: String
        var source: String
        var type: TypeInfo

        init(message: String, source: String, type: TypeInfo) {
            self.message = message
            self.source = source
            self.type = type
        }

        nonisolated enum TypeInfo: Codable, Sendable, Hashable, CaseIterable {
            case warning
            case error
            /// A value this build does not know yet. Never sent by the app.
            case unrecognized(String)

            static let allCases: [TypeInfo] = [.warning, .error]

            var rawValue: String {
                switch self {
                case .warning: "warning"
                case .error: "error"
                case .unrecognized(let raw): raw
                }
            }

            init(rawValue: String) {
                switch rawValue {
                case "warning": self = .warning
                case "error": self = .error
                default: self = .unrecognized(rawValue)
                }
            }

            init(from decoder: any Decoder) throws {
                self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
            }

            func encode(to encoder: any Encoder) throws {
                var container = encoder.singleValueContainer()
                try container.encode(rawValue)
            }
        }
    }

    nonisolated struct ServiceHealthReport: Codable, Sendable, Hashable {
        var checkedAt: Double
        var failureWindowHours: Double
        var issues: [ServiceHealthIssue]
        var name: String
        var recentFailures: Double?
        var service: String
        var unreachable: String?

        init(checkedAt: Double, failureWindowHours: Double, issues: [ServiceHealthIssue], name: String, recentFailures: Double? = nil, service: String, unreachable: String? = nil) {
            self.checkedAt = checkedAt
            self.failureWindowHours = failureWindowHours
            self.issues = issues
            self.name = name
            self.recentFailures = recentFailures
            self.service = service
            self.unreachable = unreachable
        }
    }

    nonisolated struct ServiceProbeResult: Codable, Sendable, Hashable {
        var lastChecked: Double
        var latencyMs: Double
        var name: String
        var notes: String?
        var port: Double
        var status: Status
        var statusCode: Double?
        var url: String

        init(lastChecked: Double, latencyMs: Double, name: String, notes: String? = nil, port: Double, status: Status, statusCode: Double? = nil, url: String) {
            self.lastChecked = lastChecked
            self.latencyMs = latencyMs
            self.name = name
            self.notes = notes
            self.port = port
            self.status = status
            self.statusCode = statusCode
            self.url = url
        }

        nonisolated enum Status: Codable, Sendable, Hashable, CaseIterable {
            case up
            case down
            case unauthorized
            case redirect
            /// A value this build does not know yet. Never sent by the app.
            case unrecognized(String)

            static let allCases: [Status] = [.up, .down, .unauthorized, .redirect]

            var rawValue: String {
                switch self {
                case .up: "up"
                case .down: "down"
                case .unauthorized: "unauthorized"
                case .redirect: "redirect"
                case .unrecognized(let raw): raw
                }
            }

            init(rawValue: String) {
                switch rawValue {
                case "up": self = .up
                case "down": self = .down
                case "unauthorized": self = .unauthorized
                case "redirect": self = .redirect
                default: self = .unrecognized(rawValue)
                }
            }

            init(from decoder: any Decoder) throws {
                self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
            }

            func encode(to encoder: any Encoder) throws {
                var container = encoder.singleValueContainer()
                try container.encode(rawValue)
            }
        }
    }

    nonisolated struct Session: Codable, Sendable, Hashable {
        var controlAuth: Bool
        var device: Device?
        var paired: Bool

        init(controlAuth: Bool, device: Device? = nil, paired: Bool) {
            self.controlAuth = controlAuth
            self.device = device
            self.paired = paired
        }
    }

    nonisolated struct SettingsUpdateRequest: Codable, Sendable, Hashable {
        var alertCooldownMinutes: Double?
        var alertMinSeverity: AlertMinSeverity?
        var alertTelegramBotToken: String?
        var alertTelegramChatId: String?
        var alertWhatsappApiKey: String?
        var alertWhatsappPhone: String?
        var customHostUrl: String?
        var defaultHostMode: HostMode?
        var ephemeralProjectPatterns: [String]?
        var lanIp: String?
        var refreshIntervalSec: Double?
        var tailscaleIp: String?
        var title: String?

        init(alertCooldownMinutes: Double? = nil, alertMinSeverity: AlertMinSeverity? = nil, alertTelegramBotToken: String? = nil, alertTelegramChatId: String? = nil, alertWhatsappApiKey: String? = nil, alertWhatsappPhone: String? = nil, customHostUrl: String? = nil, defaultHostMode: HostMode? = nil, ephemeralProjectPatterns: [String]? = nil, lanIp: String? = nil, refreshIntervalSec: Double? = nil, tailscaleIp: String? = nil, title: String? = nil) {
            self.alertCooldownMinutes = alertCooldownMinutes
            self.alertMinSeverity = alertMinSeverity
            self.alertTelegramBotToken = alertTelegramBotToken
            self.alertTelegramChatId = alertTelegramChatId
            self.alertWhatsappApiKey = alertWhatsappApiKey
            self.alertWhatsappPhone = alertWhatsappPhone
            self.customHostUrl = customHostUrl
            self.defaultHostMode = defaultHostMode
            self.ephemeralProjectPatterns = ephemeralProjectPatterns
            self.lanIp = lanIp
            self.refreshIntervalSec = refreshIntervalSec
            self.tailscaleIp = tailscaleIp
            self.title = title
        }
    }

    nonisolated enum Severity: Codable, Sendable, Hashable, CaseIterable {
        case ok
        case warn
        case crit
        /// A value this build does not know yet. Never sent by the app.
        case unrecognized(String)

        static let allCases: [Severity] = [.ok, .warn, .crit]

        var rawValue: String {
            switch self {
            case .ok: "ok"
            case .warn: "warn"
            case .crit: "crit"
            case .unrecognized(let raw): raw
            }
        }

        init(rawValue: String) {
            switch rawValue {
            case "ok": self = .ok
            case "warn": self = .warn
            case "crit": self = .crit
            default: self = .unrecognized(rawValue)
            }
        }

        init(from decoder: any Decoder) throws {
            self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
        }

        func encode(to encoder: any Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(rawValue)
        }
    }

    nonisolated struct SmartAttribute: Codable, Sendable, Hashable {
        var description: String?
        var id: Double
        var name: String
        var rawFormatted: String
        var rawValue: Double
        var status: Status
        var threshold: Double
        var value: Double
        var worst: Double

        init(description: String? = nil, id: Double, name: String, rawFormatted: String, rawValue: Double, status: Status, threshold: Double, value: Double, worst: Double) {
            self.description = description
            self.id = id
            self.name = name
            self.rawFormatted = rawFormatted
            self.rawValue = rawValue
            self.status = status
            self.threshold = threshold
            self.value = value
            self.worst = worst
        }

        nonisolated enum Status: Codable, Sendable, Hashable, CaseIterable {
            case ok
            case warn
            case crit
            /// A value this build does not know yet. Never sent by the app.
            case unrecognized(String)

            static let allCases: [Status] = [.ok, .warn, .crit]

            var rawValue: String {
                switch self {
                case .ok: "ok"
                case .warn: "warn"
                case .crit: "crit"
                case .unrecognized(let raw): raw
                }
            }

            init(rawValue: String) {
                switch rawValue {
                case "ok": self = .ok
                case "warn": self = .warn
                case "crit": self = .crit
                default: self = .unrecognized(rawValue)
                }
            }

            init(from decoder: any Decoder) throws {
                self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
            }

            func encode(to encoder: any Encoder) throws {
                var container = encoder.singleValueContainer()
                try container.encode(rawValue)
            }
        }
    }

    nonisolated struct SmartDisksResponse: Codable, Sendable, Hashable {
        var count: Double
        var physicalDisks: [PhysicalDisk]

        init(count: Double, physicalDisks: [PhysicalDisk]) {
            self.count = count
            self.physicalDisks = physicalDisks
        }
    }

    nonisolated struct SmartRefreshResponse: Codable, Sendable, Hashable {
        var count: Double
        var physicalDisks: [PhysicalDisk]
        var success: Bool

        init(count: Double, physicalDisks: [PhysicalDisk], success: Bool) {
            self.count = count
            self.physicalDisks = physicalDisks
            self.success = success
        }
    }

    nonisolated struct SpeedtestHistoryResponse: Codable, Sendable, Hashable {
        var history: [SpeedtestResult]
        var progress: SpeedtestProgress?

        init(history: [SpeedtestResult], progress: SpeedtestProgress? = nil) {
            self.history = history
            self.progress = progress
        }
    }

    nonisolated struct SpeedtestProgress: Codable, Sendable, Hashable {
        var currentMbps: Double
        var downloadMbps: Double?
        var error: String?
        var phase: Phase
        var pingMs: Double?
        var progressPercent: Double
        var uploadMbps: Double?

        init(currentMbps: Double, downloadMbps: Double? = nil, error: String? = nil, phase: Phase, pingMs: Double? = nil, progressPercent: Double, uploadMbps: Double? = nil) {
            self.currentMbps = currentMbps
            self.downloadMbps = downloadMbps
            self.error = error
            self.phase = phase
            self.pingMs = pingMs
            self.progressPercent = progressPercent
            self.uploadMbps = uploadMbps
        }

        nonisolated enum Phase: Codable, Sendable, Hashable, CaseIterable {
            case idle
            case ping
            case download
            case upload
            case complete
            case error
            /// A value this build does not know yet. Never sent by the app.
            case unrecognized(String)

            static let allCases: [Phase] = [.idle, .ping, .download, .upload, .complete, .error]

            var rawValue: String {
                switch self {
                case .idle: "idle"
                case .ping: "ping"
                case .download: "download"
                case .upload: "upload"
                case .complete: "complete"
                case .error: "error"
                case .unrecognized(let raw): raw
                }
            }

            init(rawValue: String) {
                switch rawValue {
                case "idle": self = .idle
                case "ping": self = .ping
                case "download": self = .download
                case "upload": self = .upload
                case "complete": self = .complete
                case "error": self = .error
                default: self = .unrecognized(rawValue)
                }
            }

            init(from decoder: any Decoder) throws {
                self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
            }

            func encode(to encoder: any Encoder) throws {
                var container = encoder.singleValueContainer()
                try container.encode(rawValue)
            }
        }
    }

    nonisolated struct SpeedtestProgressResponse: Codable, Sendable, Hashable {
        var progress: SpeedtestProgress?

        init(progress: SpeedtestProgress? = nil) {
            self.progress = progress
        }
    }

    nonisolated struct SpeedtestResult: Codable, Sendable, Hashable {
        var downloadMbps: Double
        var id: String
        var jitterMs: Double?
        var pingMs: Double
        var server: String?
        var timestamp: Double
        var uploadMbps: Double

        init(downloadMbps: Double, id: String, jitterMs: Double? = nil, pingMs: Double, server: String? = nil, timestamp: Double, uploadMbps: Double) {
            self.downloadMbps = downloadMbps
            self.id = id
            self.jitterMs = jitterMs
            self.pingMs = pingMs
            self.server = server
            self.timestamp = timestamp
            self.uploadMbps = uploadMbps
        }
    }

    nonisolated struct SpeedtestRunResponse: Codable, Sendable, Hashable {
        var ok: Bool
        var result: SpeedtestResult

        init(ok: Bool, result: SpeedtestResult) {
            self.ok = ok
            self.result = result
        }
    }

    nonisolated struct StorageSummary: Codable, Sendable, Hashable {
        var freeBytes: Double
        var tightestMount: String
        var tightestPercent: Double
        var totalBytes: Double
        var usedBytes: Double
        var usedPercent: Double
        var volumeCount: Double

        init(freeBytes: Double, tightestMount: String, tightestPercent: Double, totalBytes: Double, usedBytes: Double, usedPercent: Double, volumeCount: Double) {
            self.freeBytes = freeBytes
            self.tightestMount = tightestMount
            self.tightestPercent = tightestPercent
            self.totalBytes = totalBytes
            self.usedBytes = usedBytes
            self.usedPercent = usedPercent
            self.volumeCount = volumeCount
        }
    }

    nonisolated struct SummaryKpi: Codable, Sendable, Hashable {
        var cpuPercent: Double
        var iowaitPercent: Double
        var memoryPercent: Double
        var netRxBytesPerSec: Double
        var netTxBytesPerSec: Double
        var swapPercent: Double?
        var tempC: Double?

        init(cpuPercent: Double, iowaitPercent: Double, memoryPercent: Double, netRxBytesPerSec: Double, netTxBytesPerSec: Double, swapPercent: Double? = nil, tempC: Double? = nil) {
            self.cpuPercent = cpuPercent
            self.iowaitPercent = iowaitPercent
            self.memoryPercent = memoryPercent
            self.netRxBytesPerSec = netRxBytesPerSec
            self.netTxBytesPerSec = netTxBytesPerSec
            self.swapPercent = swapPercent
            self.tempC = tempC
        }
    }

    nonisolated struct ThermalSensor: Codable, Sendable, Hashable {
        var isCritical: Bool
        var label: String
        var name: String
        var tempC: Double

        init(isCritical: Bool, label: String, name: String, tempC: Double) {
            self.isCritical = isCritical
            self.label = label
            self.name = name
            self.tempC = tempC
        }
    }

    nonisolated struct UptimeInfo: Codable, Sendable, Hashable {
        var bootFormatted: String
        var bootTime: Double
        var days: Double
        var formatted: String
        var hours: Double
        var lifetimeActivePercent: Double?
        var lifetimeIdlePercent: Double?
        var minutes: Double
        var seconds: Double
        var status: Status

        init(bootFormatted: String, bootTime: Double, days: Double, formatted: String, hours: Double, lifetimeActivePercent: Double? = nil, lifetimeIdlePercent: Double? = nil, minutes: Double, seconds: Double, status: Status) {
            self.bootFormatted = bootFormatted
            self.bootTime = bootTime
            self.days = days
            self.formatted = formatted
            self.hours = hours
            self.lifetimeActivePercent = lifetimeActivePercent
            self.lifetimeIdlePercent = lifetimeIdlePercent
            self.minutes = minutes
            self.seconds = seconds
            self.status = status
        }

        nonisolated enum Status: Codable, Sendable, Hashable, CaseIterable {
            case stable
            case freshBoot
            case longRunning
            /// A value this build does not know yet. Never sent by the app.
            case unrecognized(String)

            static let allCases: [Status] = [.stable, .freshBoot, .longRunning]

            var rawValue: String {
                switch self {
                case .stable: "stable"
                case .freshBoot: "fresh_boot"
                case .longRunning: "long_running"
                case .unrecognized(let raw): raw
                }
            }

            init(rawValue: String) {
                switch rawValue {
                case "stable": self = .stable
                case "fresh_boot": self = .freshBoot
                case "long_running": self = .longRunning
                default: self = .unrecognized(rawValue)
                }
            }

            init(from decoder: any Decoder) throws {
                self.init(rawValue: try decoder.singleValueContainer().decode(String.self))
            }

            func encode(to encoder: any Encoder) throws {
                var container = encoder.singleValueContainer()
                try container.encode(rawValue)
            }
        }
    }

    nonisolated struct UserConfigStore: Codable, Sendable, Hashable {
        var containers: [String: ContainerOverride]
        var customApps: [CustomAppBookmark]
        var routers: [RouterConfig]?
        var settings: DashboardSettings

        init(containers: [String: ContainerOverride], customApps: [CustomAppBookmark], routers: [RouterConfig]? = nil, settings: DashboardSettings) {
            self.containers = containers
            self.customApps = customApps
            self.routers = routers
            self.settings = settings
        }
    }

    nonisolated struct Verdict: Codable, Sendable, Hashable {
        var body: String
        var lead: String
        var level: PulseLevel
        var text: String

        init(body: String, lead: String, level: PulseLevel, text: String) {
            self.body = body
            self.lead = lead
            self.level = level
            self.text = text
        }
    }

    nonisolated struct WanRefreshResponse: Codable, Sendable, Hashable {
        var ok: Bool
        var wan: WanTelemetry

        init(ok: Bool, wan: WanTelemetry) {
            self.ok = ok
            self.wan = wan
        }
    }

    nonisolated struct WanTelemetry: Codable, Sendable, Hashable {
        var city: String?
        var country: String?
        var countryCode: String?
        var isp: String?
        var lastChecked: Double?
        var pingMs: Double?
        var publicIp: String?

        init(city: String? = nil, country: String? = nil, countryCode: String? = nil, isp: String? = nil, lastChecked: Double? = nil, pingMs: Double? = nil, publicIp: String? = nil) {
            self.city = city
            self.country = country
            self.countryCode = countryCode
            self.isp = isp
            self.lastChecked = lastChecked
            self.pingMs = pingMs
            self.publicIp = publicIp
        }
    }

}
