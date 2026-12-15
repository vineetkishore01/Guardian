//
//  SSEParserTests.swift
//  GuardianTests
//

import Foundation
import Testing
@testable import Guardian

@Suite("SSEParser")
struct SSEParserTests {
    private func parse(_ text: String) -> [SSEEvent] {
        var parser = SSEParser()
        return parser.feed(Array(text.utf8))
    }

    /// Feeds `bytes` split into chunks at every given offset.
    private func parse(_ bytes: [UInt8], splitAt offsets: [Int]) -> [SSEEvent] {
        var parser = SSEParser()
        var events: [SSEEvent] = []
        var start = 0
        for offset in offsets.sorted() where offset > start && offset < bytes.count {
            events += parser.feed(bytes[start..<offset])
            start = offset
        }
        events += parser.feed(bytes[start...])
        return events
    }

    // MARK: Basics

    @Test func singleEvent() {
        #expect(parse("data: hello\n\n") == [SSEEvent(data: "hello")])
    }

    @Test func noSpaceAfterColon() {
        #expect(parse("data:hello\n\n") == [SSEEvent(data: "hello")])
    }

    @Test func onlyOneLeadingSpaceIsStripped() {
        #expect(parse("data:  two spaces\n\n") == [SSEEvent(data: " two spaces")])
    }

    @Test func colonsInValueArePreserved() {
        #expect(parse("data: {\"a\":1,\"b\":\"x:y\"}\n\n") == [SSEEvent(data: "{\"a\":1,\"b\":\"x:y\"}")])
    }

    @Test func multipleEventsInOneChunk() {
        let events = parse("data: one\n\ndata: two\n\ndata: three\n\n")
        #expect(events.map(\.data) == ["one", "two", "three"])
    }

    // MARK: Multi-line data

    @Test func multiLineDataIsJoinedWithNewline() {
        #expect(parse("data: line 1\ndata: line 2\ndata: line 3\n\n") == [SSEEvent(data: "line 1\nline 2\nline 3")])
    }

    @Test func emptyDataLineDispatchesEmptyString() {
        #expect(parse("data\n\n") == [SSEEvent(data: "")])
        #expect(parse("data:\n\n") == [SSEEvent(data: "")])
    }

    @Test func twoEmptyDataLinesProduceSingleNewline() {
        #expect(parse("data\ndata\n\n") == [SSEEvent(data: "\n")])
    }

    // MARK: Comments and heartbeats

    @Test func commentsAreIgnored() {
        #expect(parse(": ping\n\n").isEmpty)
        #expect(parse(":\n\n").isEmpty)
    }

    @Test func heartbeatsBetweenFramesDoNotDisturbThem() {
        let events = parse(": ping\n\ndata: a\n: interleaved comment\ndata: b\n\n: ping\n\n")
        #expect(events == [SSEEvent(data: "a\nb")])
    }

    @Test func blankLinesWithoutDataDispatchNothing() {
        #expect(parse("\n\n\n\n").isEmpty)
        #expect(parse("event: update\n\n").isEmpty)
    }

    // MARK: id / event / retry

    @Test func eventTypeIsSetAndResetAfterDispatch() {
        let events = parse("event: summary\ndata: x\n\ndata: y\n\n")
        #expect(events == [SSEEvent(event: "summary", data: "x"), SSEEvent(event: "message", data: "y")])
    }

    @Test func idPersistsAcrossEvents() {
        let events = parse("id: 7\ndata: a\n\ndata: b\n\n")
        #expect(events.map(\.id) == ["7", "7"])
    }

    @Test func emptyIdClearsTheLastEventID() {
        let events = parse("id: 7\ndata: a\n\nid\ndata: b\n\n")
        #expect(events.map(\.id) == ["7", nil])
    }

    @Test func idContainingNullIsIgnored() {
        var parser = SSEParser()
        let events = parser.feed(Array("id: 1\ndata: a\n\nid: 2\u{0}3\ndata: b\n\n".utf8))
        #expect(events.map(\.id) == ["1", "1"])
        #expect(parser.lastEventID == "1")
    }

    @Test func idAloneDoesNotDispatchButIsRemembered() {
        var parser = SSEParser()
        #expect(parser.feed(Array("id: 42\n\n".utf8)).isEmpty)
        #expect(parser.lastEventID == "42")
    }

    @Test func retryAcceptsOnlyDigits() {
        var parser = SSEParser()
        _ = parser.feed(Array("retry: 3000\n".utf8))
        #expect(parser.retryMilliseconds == 3000)
        _ = parser.feed(Array("retry: 12a\nretry: -1\nretry:\n".utf8))
        #expect(parser.retryMilliseconds == 3000)
    }

    @Test func unknownFieldsAreIgnored() {
        #expect(parse("foo: bar\ndata: ok\nDATA: no\nData: nope\n\n") == [SSEEvent(data: "ok")])
    }

    @Test func fieldNamesAreCaseSensitiveAndNotTrimmed() {
        #expect(parse(" data: leading space\n\n").isEmpty)
    }

    // MARK: Line endings

    @Test func crlfLineEndings() {
        #expect(parse("event: e\r\ndata: a\r\ndata: b\r\n\r\n") == [SSEEvent(event: "e", data: "a\nb")])
    }

    @Test func bareCRLineEndings() {
        #expect(parse("data: a\rdata: b\r\r") == [SSEEvent(data: "a\nb")])
    }

    @Test func mixedLineEndings() {
        #expect(parse("data: a\r\ndata: b\rdata: c\n\r\n") == [SSEEvent(data: "a\nb\nc")])
    }

    @Test func leadingBOMIsStripped() {
        #expect(parse("\u{FEFF}data: x\n\n") == [SSEEvent(data: "x")])
    }

    // MARK: Chunk splits

    @Test func splitAtEveryPossibleOffset() {
        let bytes = Array("id: 9\r\nevent: frame\r\ndata: {\"host\":\"h\"}\r\ndata: tail\r\n\r\n: ping\r\n\r\n".utf8)
        let expected = [SSEEvent(id: "9", event: "frame", data: "{\"host\":\"h\"}\ntail")]
        for offset in 0...bytes.count {
            #expect(parse(bytes, splitAt: [offset]) == expected, "split at \(offset)")
        }
    }

    @Test func byteByByteFeeding() {
        let bytes = Array("data: a\r\n\r\ndata: b\n\n".utf8)
        var parser = SSEParser()
        var events: [SSEEvent] = []
        for byte in bytes {
            if let event = parser.feed(byte: byte) { events.append(event) }
        }
        #expect(events.map(\.data) == ["a", "b"])
    }

    @Test func crlfSplitBetweenCRAndLFIsOneLineBreak() {
        let bytes = Array("data: a\r\n\r\n".utf8)
        // Split after each CR: the following LF must not create an extra blank line.
        #expect(parse(bytes, splitAt: [8, 10]) == [SSEEvent(data: "a")])
        // "data: a\r" + "\n\r" + "\n": exactly one event, no duplicates.
        #expect(parse(Array("data: a\r\n\r\ndata: b\r\n\r\n".utf8), splitAt: [8, 9, 10, 11]).map(\.data) == ["a", "b"])
    }

    @Test func multiByteUTF8SplitAcrossChunks() {
        let bytes = Array("data: héllo · 🛡️\n\n".utf8)
        for offset in 0...bytes.count {
            #expect(parse(bytes, splitAt: [offset]) == [SSEEvent(data: "héllo · 🛡️")])
        }
    }

    @Test func randomChunkingMatchesWholeFeed() {
        let text = (0..<50).map { "id: \($0)\ndata: frame \($0)\ndata: more\n\n: ping\n\n" }.joined()
        let bytes = Array(text.utf8)
        let whole = parse(text)
        #expect(whole.count == 50)
        var generator = SeededGenerator(seed: 0xC0FFEE)
        for _ in 0..<25 {
            let cuts = (0..<12).map { _ in Int.random(in: 0..<bytes.count, using: &generator) }
            #expect(parse(bytes, splitAt: cuts) == whole)
        }
    }

    // MARK: Partial and malformed input

    @Test func trailingPartialEventIsNotEmittedUntilBlankLine() {
        var parser = SSEParser()
        #expect(parser.feed(Array("data: first\n\ndata: second".utf8)) == [SSEEvent(data: "first")])
        #expect(parser.feed(Array("\n".utf8)).isEmpty)
        #expect(parser.feed(Array("data: more\n".utf8)).isEmpty)
        #expect(parser.feed(Array("\n".utf8)) == [SSEEvent(data: "second\nmore")])
    }

    @Test func finishDiscardsIncompleteEvent() {
        var parser = SSEParser()
        _ = parser.feed(Array("id: 3\ndata: half".utf8))
        parser.finish()
        #expect(parser.feed(Array("\n\n".utf8)).isEmpty)
        #expect(parser.lastEventID == "3")
        #expect(parser.feed(Array("data: whole\n\n".utf8)) == [SSEEvent(id: "3", data: "whole")])
    }

    @Test func malformedFrameDoesNotBreakTheStream() {
        // Garbage, invalid UTF-8, a field-less colon line and a truncated JSON
        // frame, followed by a good frame.
        var bytes: [UInt8] = Array("data: {\"host\": {\"hostname\": \"h\"\n\n".utf8)
        bytes += [0xFF, 0xFE, 0x0A]               // invalid UTF-8 as a field name
        bytes += Array(":::\nevent\ndata: ok\n\n".utf8)
        var parser = SSEParser()
        let events = parser.feed(bytes)
        #expect(events.count == 2)
        #expect(events[0].data == "{\"host\": {\"hostname\": \"h\"")
        #expect(events[1] == SSEEvent(data: "ok"))
    }

    @Test func invalidUTF8InDataIsReplacedNotDropped() {
        var parser = SSEParser()
        let events = parser.feed(Array("data: a".utf8) + [0xC3] + Array("b\n\n".utf8))
        #expect(events.count == 1)
        #expect(events[0].data.hasPrefix("a"))
        #expect(events[0].data.hasSuffix("b"))
    }

    // MARK: Line input

    @Test func lineInput() {
        var parser = SSEParser()
        #expect(parser.feed(line: "event: summary") == nil)
        #expect(parser.feed(line: "data: x") == nil)
        #expect(parser.feed(line: ": ping") == nil)
        #expect(parser.feed(line: "") == SSEEvent(event: "summary", data: "x"))
    }

    @Test func largeFrame() {
        let payload = String(repeating: "x", count: 150_000)
        #expect(parse("data: \(payload)\n\n").first?.data.count == 150_000)
    }
}

/// Deterministic generator so the random-chunking test is reproducible.
private struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
