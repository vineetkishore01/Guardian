//
//  SSEParser.swift
//  Guardian
//
//  A pure, incremental Server-Sent Events parser that follows the WHATWG
//  "event stream interpretation" rules:
//  https://html.spec.whatwg.org/multipage/server-sent-events.html#event-stream-interpretation
//
//  - Lines end with CRLF, LF or a lone CR, and a chunk may split anywhere,
//    including between the CR and LF of one CRLF pair or inside a multi-byte
//    UTF-8 sequence.
//  - Lines starting with ":" are comments (Guardian's 20 s ": ping" heartbeat).
//  - "data" lines are joined with "\n"; an event is dispatched only on a blank
//    line, so a trailing partial event is never emitted.
//  - "id" persists across events (it is the stream's last event ID) and is
//    ignored when it contains NULL; "retry" only accepts ASCII digits.
//

import Foundation

/// One dispatched server-sent event.
nonisolated struct SSEEvent: Equatable, Sendable {
    /// The stream's last event ID at dispatch time, or `nil` if none was set.
    var id: String?
    /// The event type. Defaults to `"message"` when no `event:` field was sent.
    var event: String
    /// The `data:` lines joined with `"\n"`.
    var data: String

    init(id: String? = nil, event: String = "message", data: String) {
        self.id = id
        self.event = event
        self.data = data
    }
}

nonisolated struct SSEParser: Sendable {
    /// The last event ID buffer. Persists across events, per the spec.
    private(set) var lastEventID: String = ""
    /// The most recent valid `retry:` value, in milliseconds.
    private(set) var retryMilliseconds: Int?

    private var lineBuffer: [UInt8] = []
    private var dataBuffer: String = ""
    private var hasData = false
    private var eventType: String = ""
    private var lastByteWasCR = false
    private var isFirstLine = true

    init() {
        lineBuffer.reserveCapacity(4096)
    }

    // MARK: Byte input

    /// Feeds a chunk of bytes and returns every event it completes, in order.
    mutating func feed<Bytes: Sequence>(_ bytes: Bytes) -> [SSEEvent] where Bytes.Element == UInt8 {
        var events: [SSEEvent] = []
        for byte in bytes {
            if let event = feed(byte: byte) {
                events.append(event)
            }
        }
        return events
    }

    /// Feeds a single byte. Returns an event when this byte completes one.
    mutating func feed(byte: UInt8) -> SSEEvent? {
        switch byte {
        case 0x0A: // LF
            if lastByteWasCR {
                // Second half of a CRLF pair: the line already ended at the CR.
                lastByteWasCR = false
                return nil
            }
            return endLine()
        case 0x0D: // CR
            lastByteWasCR = true
            return endLine()
        default:
            lastByteWasCR = false
            lineBuffer.append(byte)
            return nil
        }
    }

    // MARK: Line input

    /// Feeds one complete line, without its terminator.
    mutating func feed(line: some StringProtocol) -> SSEEvent? {
        process(line: String(line))
    }

    /// Ends the stream. Per the spec, an incomplete event is discarded.
    /// The parser is reset for reuse on a new connection, keeping the last
    /// event ID so a reconnect can send it as `Last-Event-ID`.
    mutating func finish() {
        lineBuffer.removeAll(keepingCapacity: true)
        dataBuffer = ""
        hasData = false
        eventType = ""
        lastByteWasCR = false
        isFirstLine = true
    }

    // MARK: Private

    private mutating func endLine() -> SSEEvent? {
        let line = String(decoding: lineBuffer, as: UTF8.self)
        lineBuffer.removeAll(keepingCapacity: true)
        return process(line: line)
    }

    private mutating func process(line rawLine: String) -> SSEEvent? {
        var line = Substring(rawLine)
        if isFirstLine {
            isFirstLine = false
            if line.first == "\u{FEFF}" { line = line.dropFirst() }
        }

        if line.isEmpty {
            return dispatch()
        }
        if line.first == ":" {
            return nil // comment / heartbeat
        }

        let field: Substring
        var value: Substring
        if let colon = line.firstIndex(of: ":") {
            field = line[..<colon]
            value = line[line.index(after: colon)...]
            if value.first == " " { value = value.dropFirst() }
        } else {
            field = line
            value = ""
        }

        switch field {
        case "event":
            eventType = String(value)
        case "data":
            if hasData { dataBuffer.append("\n") }
            dataBuffer.append(contentsOf: value)
            hasData = true
        case "id":
            if !value.contains("\u{0}") { lastEventID = String(value) }
        case "retry":
            if !value.isEmpty, value.allSatisfy({ $0.isASCII && $0.isNumber }), let ms = Int(value) {
                retryMilliseconds = ms
            }
        default:
            break // unknown fields are ignored
        }
        return nil
    }

    private mutating func dispatch() -> SSEEvent? {
        defer {
            dataBuffer = ""
            hasData = false
            eventType = ""
        }
        guard hasData else { return nil }
        return SSEEvent(
            id: lastEventID.isEmpty ? nil : lastEventID,
            event: eventType.isEmpty ? "message" : eventType,
            data: dataBuffer
        )
    }
}
