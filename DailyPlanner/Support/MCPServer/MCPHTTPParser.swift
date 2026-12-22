#if os(macOS)
import Foundation

/// A request's line and header fields, as sent: a repeated field stays
/// several.
nonisolated struct MCPRequestHead: Sendable, Equatable {
    struct Field: Sendable, Equatable {
        var name: String
        var value: String
    }

    var method: String
    /// The target without its query, not percent-decoded.
    var path: String
    var fields: [Field]

    /// The values of every field with this name, in any case.
    func values(_ name: String) -> [String] {
        let name = name.lowercased()
        return fields.filter { $0.name.lowercased() == name }.map(\.value)
    }

    /// Whether the client waits for `100 Continue` before it sends the body.
    var expectsContinue: Bool {
        values("Expect").contains { $0.lowercased() == "100-continue" }
    }
}

/// Reads one HTTP/1.1 request from the bytes of a connection as they come.
///
/// The head comes apart from the body, so a request can be refused before its
/// body is read. Strict on purpose: a request two readers could read
/// differently (a repeated length, a folded line, a bare line feed) is
/// refused, not repaired. Whatever follows the body is ignored: a connection
/// carries one request.
nonisolated struct MCPHTTPParser: Sendable {
    enum Failure: Error, Equatable {
        case malformed
        /// A `Transfer-Encoding`: the body's length has to be given.
        case lengthRequired
        case bodyTooLarge
        case headTooLarge

        var status: Int {
            switch self {
            case .malformed: 400
            case .lengthRequired: 411
            case .bodyTooLarge: 413
            case .headTooLarge: 431
            }
        }
    }

    static let longestHead = 16 * 1024
    static let longestBody = 1024 * 1024

    private enum BodyLength {
        case bytes(Int)
        case refused(Failure)
    }

    private var bytes: [UInt8] = []
    /// How far `head()` has looked for the head's end.
    private var scanned = 0
    private var parsed: (head: MCPRequestHead, end: Int, length: BodyLength)?

    mutating func append(_ data: Data) {
        bytes.append(contentsOf: data)
    }

    /// The head, once it's complete; nil until then.
    mutating func head() throws(Failure) -> MCPRequestHead? {
        if let parsed { return parsed.head }
        guard let end = try endOfHead() else { return nil }
        // Without the blank line and the last field's line end.
        let lines = Self.lines(bytes[..<(end - 4)])
        guard let first = lines.first else { throw .malformed }
        let (method, path) = try Self.requestLine(first)
        var fields: [MCPRequestHead.Field] = []
        for line in lines.dropFirst() { fields.append(try Self.field(line)) }
        let head = MCPRequestHead(method: method, path: path, fields: fields)
        parsed = (head, end, try Self.bodyLength(head))
        return head
    }

    /// The body, once it's complete; nil until then, or before the head is.
    mutating func body() throws(Failure) -> Data? {
        guard let parsed else { return nil }
        switch parsed.length {
        case .refused(let failure): throw failure
        case .bytes(let count):
            guard bytes.count - parsed.end >= count else { return nil }
            return Data(bytes[parsed.end..<(parsed.end + count)])
        }
    }

    // MARK: Head

    /// Just past the blank line. A line feed or carriage return on its own is
    /// refused as soon as it comes.
    private mutating func endOfHead() throws(Failure) -> Int? {
        while scanned < bytes.count {
            guard scanned < Self.longestHead else { throw .headTooLarge }
            let previous = scanned > 0 ? bytes[scanned - 1] : 0
            guard (bytes[scanned] == .lineFeed) == (previous == .carriageReturn) else { throw .malformed }
            scanned += 1
            if scanned >= 4, bytes[scanned - 1] == .lineFeed, bytes[scanned - 3] == .lineFeed { return scanned }
        }
        return nil
    }

    /// The lines of a head whose line ends are all CR LF.
    private static func lines(_ head: ArraySlice<UInt8>) -> [ArraySlice<UInt8>] {
        head.split(separator: .lineFeed, omittingEmptySubsequences: false).map {
            $0.last == .carriageReturn ? $0.dropLast() : $0
        }
    }

    private static func requestLine(_ line: ArraySlice<UInt8>) throws(Failure) -> (method: String, path: String) {
        let parts = line.split(separator: .space, omittingEmptySubsequences: false)
        guard parts.count == 3, isToken(parts[0]), parts[1].first == UInt8(ascii: "/"),
              parts[1].allSatisfy({ (0x21...0x7e).contains($0) }), parts[2].elementsEqual("HTTP/1.1".utf8)
        else { throw .malformed }
        let path = parts[1].prefix { $0 != UInt8(ascii: "?") }
        return (String(decoding: parts[0], as: UTF8.self), String(decoding: path, as: UTF8.self))
    }

    private static func field(_ line: ArraySlice<UInt8>) throws(Failure) -> MCPRequestHead.Field {
        // A folded line starts with a space, and a space before the colon
        // ends the name, so neither has a token for a name.
        guard let colon = line.firstIndex(of: UInt8(ascii: ":")), isToken(line[..<colon]) else { throw .malformed }
        let padded = line[(colon + 1)...]
        guard padded.allSatisfy({ $0 == .tab || ($0 >= 0x20 && $0 != 0x7f) }) else { throw .malformed }
        let trimmed = padded.drop { $0 == .space || $0 == .tab }
        let end = trimmed.lastIndex { $0 != .space && $0 != .tab }.map { $0 + 1 } ?? trimmed.startIndex
        guard let value = String(bytes: trimmed[..<end], encoding: .utf8) else { throw .malformed }
        return MCPRequestHead.Field(name: String(decoding: line[..<colon], as: UTF8.self), value: value)
    }

    /// RFC 9110's `token`: a method or a field name.
    private static func isToken(_ bytes: ArraySlice<UInt8>) -> Bool {
        !bytes.isEmpty && bytes.allSatisfy { byte in
            switch byte {
            case UInt8(ascii: "a")...UInt8(ascii: "z"), UInt8(ascii: "A")...UInt8(ascii: "Z"),
                 UInt8(ascii: "0")...UInt8(ascii: "9"): true
            default: "!#$%&'*+-.^_`|~".utf8.contains(byte)
            }
        }
    }

    // MARK: Body

    private static func bodyLength(_ head: MCPRequestHead) throws(Failure) -> BodyLength {
        let lengths = head.values("Content-Length")
        guard lengths.count <= 1 else { throw .malformed }
        if let length = lengths.first {
            guard !length.isEmpty, length.utf8.allSatisfy({ (UInt8(ascii: "0")...UInt8(ascii: "9")).contains($0) })
            else { throw .malformed }
        }
        if !head.values("Transfer-Encoding").isEmpty { return .refused(.lengthRequired) }
        guard let length = lengths.first else { return .bytes(0) }
        // Nil when it doesn't fit an `Int`.
        guard let count = Int(length), count <= longestBody else { return .refused(.bodyTooLarge) }
        return .bytes(count)
    }
}

nonisolated private extension UInt8 {
    static let tab: UInt8 = 0x09
    static let lineFeed: UInt8 = 0x0a
    static let carriageReturn: UInt8 = 0x0d
    static let space: UInt8 = 0x20
}
#endif
