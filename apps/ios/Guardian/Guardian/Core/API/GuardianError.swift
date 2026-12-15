//
//  GuardianError.swift
//  Guardian
//
//  One error type for everything that can go wrong talking to a Guardian
//  server, with friendly copy for the UI.
//

import Foundation

nonisolated enum GuardianError: Error, Equatable, Sendable {
    /// The address could not be turned into an http(s) URL.
    case invalidURL
    /// The host can't be reached at all: wrong network, no route, DNS failure
    /// or a timeout. Usually means the phone is not on the home network.
    case unreachable
    /// The host answered but nothing is listening on that port.
    case connectionRefused
    /// Something answered, but it is not a Guardian server.
    case notGuardian
    /// App Transport Security refused plain HTTP to a non-local address.
    case insecureConnectionBlocked
    /// The live stream went silent for longer than the stall timeout.
    case stalled
    /// The server returned an error status, with its parsed message.
    case server(status: Int, code: String?, message: String)
    /// Any other transport failure.
    case transport(String)
    case cancelled

    // MARK: Mapping

    /// Maps any thrown error into a `GuardianError`.
    init(_ error: any Error) {
        if let error = error as? GuardianError {
            self = error
        } else if let urlError = error as? URLError {
            self = GuardianError(urlError: urlError)
        } else if error is CancellationError {
            self = .cancelled
        } else if error is DecodingError {
            self = .notGuardian
        } else {
            self = .transport(error.localizedDescription)
        }
    }

    init(urlError: URLError) {
        switch urlError.code {
        case .cancelled:
            self = .cancelled
        case .cannotConnectToHost:
            self = .connectionRefused
        case .timedOut, .notConnectedToInternet, .cannotFindHost, .dnsLookupFailed,
             .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff,
             .callIsActive, .secureConnectionFailed:
            self = .unreachable
        case .appTransportSecurityRequiresSecureConnection:
            self = .insecureConnectionBlocked
        case .badURL, .unsupportedURL:
            self = .invalidURL
        case .badServerResponse, .cannotParseResponse, .cannotDecodeContentData,
             .cannotDecodeRawData, .zeroByteResource, .httpTooManyRedirects,
             .redirectToNonExistentLocation:
            self = .notGuardian
        default:
            self = .transport(urlError.localizedDescription)
        }
    }

    /// Maps an HTTP error response. Understands both the current
    /// `{ "error": "message" }` body and the planned v1 envelope
    /// `{ "error": { "code": "...", "message": "..." } }`.
    static func fromResponse(status: Int, body: Data) -> GuardianError {
        if let envelope = try? JSONDecoder().decode(ErrorEnvelope.self, from: body),
           let message = envelope.message, !message.isEmpty {
            return .server(status: status, code: envelope.code, message: message)
        }
        if status == 404 {
            // Express's default 404 page or another web server: not Guardian.
            return .notGuardian
        }
        let fallback = HTTPURLResponse.localizedString(forStatusCode: status)
        return .server(status: status, code: nil, message: fallback.prefix(1).uppercased() + fallback.dropFirst())
    }

    // MARK: Copy

    var title: String {
        switch self {
        case .invalidURL: "That address doesn't look right"
        case .unreachable: "Can't reach the server"
        case .connectionRefused: "Connection refused"
        case .notGuardian: "Not a Guardian server"
        case .insecureConnectionBlocked: "Only local addresses are allowed"
        case .stalled: "The connection went quiet"
        case .server: "The server reported an error"
        case .transport: "Connection failed"
        case .cancelled: "Cancelled"
        }
    }

    var message: String {
        switch self {
        case .invalidURL:
            "Enter an address like 192.168.1.10:3001."
        case .unreachable:
            "Make sure this phone is on your home network and the server is powered on."
        case .connectionRefused:
            "The host is up but nothing answered on that port. Check the port number and that Guardian is running."
        case .notGuardian:
            "Something answered at this address, but it isn't Guardian. Check the address and port."
        case .insecureConnectionBlocked:
            "Guardian connects over plain HTTP, which is only allowed for addresses on your local network."
        case .stalled:
            "No data arrived for 45 seconds. Reconnecting."
        case let .server(status, _, message):
            "\(message) (HTTP \(status))"
        case let .transport(description):
            description
        case .cancelled:
            "The request was cancelled."
        }
    }
}

/// Decodes either `{error: "msg"}` or `{error: {code, message}}`.
private nonisolated struct ErrorEnvelope: Decodable {
    var code: String?
    var message: String?

    private enum CodingKeys: String, CodingKey { case error }
    private struct Detail: Decodable {
        var code: String?
        var message: String?
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let text = try? container.decode(String.self, forKey: .error) {
            message = text
        } else {
            let detail = try container.decode(Detail.self, forKey: .error)
            code = detail.code
            message = detail.message ?? detail.code
        }
    }
}
