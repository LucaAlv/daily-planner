#if os(macOS)
import CryptoKit
import Foundation
import Security

/// The secret an agent sends with every request. Prints as "MCPToken", so a
/// log line or a failed test can't show it.
nonisolated struct MCPToken: Sendable, Equatable, CustomStringConvertible, CustomDebugStringConvertible, CustomReflectable {
    let value: String

    /// 32 random bytes as base64url, which needs no quoting in a shell or a
    /// header.
    static func random() -> MCPToken {
        let bytes = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
        return MCPToken(
            value: bytes.base64EncodedString()
                .replacing("+", with: "-").replacing("/", with: "_").replacing("=", with: "")
        )
    }

    /// Compares the SHA-256 digests, which CryptoKit does in constant time,
    /// so how long it takes says nothing about how much of a guess is right.
    func matches(_ candidate: String) -> Bool {
        SHA256.hash(data: Data(value.utf8)) == SHA256.hash(data: Data(candidate.utf8))
    }

    var description: String { "MCPToken" }
    var debugDescription: String { description }
    var customMirror: Mirror { Mirror(self, children: []) }
}

/// Where the token is kept: the Keychain in the app, memory in tests, which
/// are unsigned and can't use it.
protocol MCPTokenStore {
    /// Nil when there is none yet. Any other trouble reading throws, so a
    /// token in use is never replaced because it couldn't be read.
    func read() throws(MCPTokenStoreError) -> MCPToken?
    func save(_ token: MCPToken) throws(MCPTokenStoreError)
}

nonisolated enum MCPTokenStoreError: Error, Equatable {
    /// An unsigned build has no keychain of its own.
    case unsigned
    case failed(OSStatus)

    init(_ status: OSStatus) {
        self = status == errSecMissingEntitlement ? .unsigned : .failed(status)
    }
}

/// The token in the data protection keychain, readable once the Mac has been
/// unlocked, on this Mac only (never in iCloud Keychain or a backup restored
/// elsewhere).
struct MCPKeychainTokenStore: MCPTokenStore {
    /// `MCPServerBuild.keychainService`: Debug and Release share a bundle ID,
    /// and with it a keychain.
    let service: String

    private var item: [CFString: Any] {
        [
            kSecClass: kSecClassGenericPassword, kSecAttrService: service, kSecAttrAccount: "token",
            kSecUseDataProtectionKeychain: true,
        ]
    }

    func read() throws(MCPTokenStoreError) -> MCPToken? {
        var query = item
        query[kSecReturnData] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecItemNotFound { return nil }
        guard status == errSecSuccess else { throw MCPTokenStoreError(status) }
        guard let data = result as? Data, let value = String(data: data, encoding: .utf8), !value.isEmpty else {
            throw .failed(errSecDecode)
        }
        return MCPToken(value: value)
    }

    func save(_ token: MCPToken) throws(MCPTokenStoreError) {
        let attributes: [CFString: Any] = [
            kSecValueData: Data(token.value.utf8), kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        var status = SecItemUpdate(item as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            status = SecItemAdd(item.merging(attributes) { $1 } as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw MCPTokenStoreError(status) }
    }
}
#endif
