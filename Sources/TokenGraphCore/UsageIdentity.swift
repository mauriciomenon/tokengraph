import CryptoKit
import Foundation

/// Identidade do consumo preservada quando a origem ganha metadata.
enum UsageIdentity {
    private static let hexDigits = Array("0123456789abcdef".utf8)

    static func hasMessageIdentity(_ event: TokenEvent) -> Bool {
        guard let session = event.metadata?.sessionID, !session.isEmpty, let identity = event.sourceEventID else {
            return false
        }
        let prefix = session + ":message:"
        return identity.hasPrefix(prefix) && identity.count > prefix.count
    }

    static func rolloutID(_ path: String?) -> String? {
        guard let path else { return nil }
        let file = URL(fileURLWithPath: path)
        let name = file.deletingPathExtension().lastPathComponent
        guard file.pathExtension.lowercased() == "jsonl", name.hasPrefix("rollout-"),
            let id = UUID(uuidString: String(name.suffix(36)))
        else { return nil }
        return id.uuidString.lowercased()
    }

    static func fingerprint(_ event: TokenEvent, normalizedModel: String? = nil) throws -> String {
        guard event.date.timeIntervalSinceReferenceDate.isFinite else {
            throw LoaderError.message("Data invalida na identidade do consumo.")
        }
        var payload = Data()
        payload.reserveCapacity(128)
        let numbers = [
            event.date.timeIntervalSinceReferenceDate.bitPattern,
            UInt64(bitPattern: Int64(event.input)), UInt64(bitPattern: Int64(event.output)),
            UInt64(bitPattern: Int64(event.cache)), UInt64(bitPattern: Int64(event.total))
        ]
        for number in numbers {
            var littleEndian = number.littleEndian
            withUnsafeBytes(of: &littleEndian) { payload.append(contentsOf: $0) }
        }
        for value in [event.tool.rawValue, normalizedModel ?? Aggregation.normalizedModel(event.model)] {
            var length = UInt64(value.utf8.count).littleEndian
            withUnsafeBytes(of: &length) { payload.append(contentsOf: $0) }
            payload.append(contentsOf: value.utf8)
        }
        let digest = SHA256.hash(data: payload)
        var hex: [UInt8] = []
        hex.reserveCapacity(64)
        for byte in digest {
            hex.append(hexDigits[Int(byte >> 4)])
            hex.append(hexDigits[Int(byte & 15)])
        }
        guard let fingerprint = String(bytes: hex, encoding: .utf8) else {
            throw UsageArchive.Failure.invalidEvent
        }
        return fingerprint
    }
}
