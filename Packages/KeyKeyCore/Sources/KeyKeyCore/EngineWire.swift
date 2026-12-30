import Foundation
import KeyKeyEngineFFI

// The engine returns every result as a little-endian byte buffer (`KkBytes`) that the
// caller must release. The layout decoded here mirrors `encode_snapshot` in upstream
// `EngineRust/src/ffi.rs` and `KeyKeyWireDecoder.swift` in KeyKeyMac (MIT, Keith Li).

/// Owns one `KkBytes` buffer and reads it front to back.
final class WireReader {
    private let raw: KkBytes
    private var position = 0

    init(_ bytes: KkBytes) {
        raw = bytes
    }

    deinit { kk_bytes_free(raw) }

    func u8() -> UInt8? {
        guard let pointer = raw.ptr, position < raw.len else { return nil }
        defer { position += 1 }
        return pointer[position]
    }

    func bool() -> Bool? {
        u8().map { $0 != 0 }
    }

    func u32() -> UInt32? {
        guard let pointer = raw.ptr, raw.len - position >= 4 else { return nil }
        defer { position += 4 }
        return UInt32(pointer[position])
            | UInt32(pointer[position + 1]) << 8
            | UInt32(pointer[position + 2]) << 16
            | UInt32(pointer[position + 3]) << 24
    }

    func int() -> Int? {
        u32().map(Int.init)
    }

    func string() -> String? {
        guard let length = int(), raw.len - position >= length else { return nil }
        guard length > 0, let pointer = raw.ptr else { return length == 0 ? "" : nil }
        defer { position += length }
        return String(decoding: UnsafeBufferPointer(start: pointer + position, count: length), as: UTF8.self)
    }

    func strings() -> [String]? {
        guard let count = int() else { return nil }
        var result: [String] = []
        result.reserveCapacity(count)
        for _ in 0 ..< count {
            guard let item = string() else { return result }
            result.append(item)
        }
        return result
    }
}

func consumeString(_ raw: KkBytes) -> String {
    defer { kk_bytes_free(raw) }
    guard let pointer = raw.ptr, raw.len > 0 else { return "" }
    return String(decoding: UnsafeBufferPointer(start: pointer, count: raw.len), as: UTF8.self)
}

extension String {
    /// Calls `body` with the string's UTF-8 bytes. The engine takes pointer + length
    /// pairs and never needs NUL termination.
    func withEngineBytes<R>(_ body: (UnsafePointer<UInt8>?, Int) -> R) -> R {
        var copy = self
        return copy.withUTF8 { body($0.baseAddress, $0.count) }
    }
}

/// What the engine wants shown after one step (a key, a candidate pick, a commit).
public struct EngineSnapshot: Equatable, Sendable {
    /// `false` means the engine did not consume the key and the host should apply it itself.
    public var handled = false
    public var stateChanged = false
    /// The key was rejected (no such code, nothing to delete, …).
    public var beep = false
    /// Text to insert into the document now.
    public var committedText = ""
    /// The in-progress composition (marked text). Empty when idle.
    public var composingText = ""
    public var cursorIndexUTF16 = 0
    public var candidatesVisible = false
    /// Every candidate across all pages, best first.
    public var candidates: [String] = []
    /// Index into ``candidates`` of the highlighted entry.
    public var highlightedIndex = 0
    public var candidatesPerPage = 10
    /// Short hint from the engine (reverse-lookup readings, mode notices).
    public var toolTip = ""
    /// Optional per-candidate annotation, parallel to the current page.
    public var annotations: [String] = []

    public init() {}

    static func decode(_ raw: KkBytes) -> EngineSnapshot {
        var snapshot = EngineSnapshot()
        let reader = WireReader(raw)
        guard let handled = reader.bool(), let stateChanged = reader.bool(), let beep = reader.bool(),
              let committed = reader.string(), let composing = reader.string(),
              let cursor = reader.int(), let highlightCount = reader.int()
        else { return snapshot }
        snapshot.handled = handled
        snapshot.stateChanged = stateChanged
        snapshot.beep = beep
        snapshot.committedText = committed
        snapshot.composingText = composing
        snapshot.cursorIndexUTF16 = cursor
        for _ in 0 ..< highlightCount {
            guard reader.u32() != nil, reader.u32() != nil else { return snapshot }
        }

        guard let visible = reader.bool(), reader.bool() != nil /* horizontal */,
              let highlighted = reader.int(), let page = reader.int(),
              reader.int() != nil /* page count */, let perPage = reader.int(),
              let pageCandidates = reader.strings(), let allCandidates = reader.strings()
        else { return snapshot }
        snapshot.candidatesVisible = visible
        snapshot.candidatesPerPage = max(perPage, 1)
        snapshot.candidates = allCandidates.isEmpty ? pageCandidates : allCandidates
        snapshot.highlightedIndex = page * snapshot.candidatesPerPage + highlighted

        _ = reader.string() // selection keys: meaningless without a hardware keyboard
        snapshot.toolTip = reader.string() ?? ""
        _ = reader.u32(); _ = reader.u32() // reading range
        _ = reader.bool() // candidate in control
        _ = reader.string() // candidate header
        snapshot.annotations = reader.strings() ?? []
        return snapshot
    }
}

/// An input method the engine offers.
public struct EngineInputMethod: Equatable, Identifiable, Sendable {
    public let id: String
    public let name: String
    public let isSuppressed: Bool

    static func decodeList(_ raw: KkBytes) -> [EngineInputMethod] {
        let reader = WireReader(raw)
        guard let count = reader.int() else { return [] }
        var result: [EngineInputMethod] = []
        for _ in 0 ..< count {
            guard let id = reader.string(), let name = reader.string(), let suppressed = reader.bool() else { break }
            result.append(EngineInputMethod(id: id, name: name, isSuppressed: suppressed))
        }
        return result
    }
}
