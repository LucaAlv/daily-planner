import CryptoKit
import Foundation

extension UUID {
    /// The same id for the same `name` on every device, for a row two devices
    /// may both add (`Block.carryID`, `Goal.continuationID`). Never change how
    /// it's derived: devices on two builds would stop agreeing.
    nonisolated init(derivedFrom name: String) {
        var bytes = Array(SHA256.hash(data: Data(name.utf8)).prefix(16))
        bytes[6] = (bytes[6] & 0x0F) | 0x50 // version 5 style: name-based
        bytes[8] = (bytes[8] & 0x3F) | 0x80 // RFC 4122 variant
        self.init(uuid: (
            bytes[0], bytes[1], bytes[2], bytes[3], bytes[4], bytes[5], bytes[6], bytes[7],
            bytes[8], bytes[9], bytes[10], bytes[11], bytes[12], bytes[13], bytes[14], bytes[15]
        ))
    }
}
