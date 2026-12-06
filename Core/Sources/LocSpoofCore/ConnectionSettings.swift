import Foundation

/// Where the device's own Remote Pairing service is reached through the loopback VPN.
public struct ConnectionSettings: Equatable, Sendable {
    /// Address LocalDevVPN routes to the iPhone itself.
    public static let defaultTargetIP = "10.7.0.1"
    /// Port used when Bonjour discovery of `_remotepairing._tcp` finds nothing.
    public static let fallbackPort: UInt16 = 49152

    public var targetIP: String
    /// Manual port; nil means "discover via Bonjour, then fall back".
    public var portOverride: UInt16?

    public init(targetIP: String = ConnectionSettings.defaultTargetIP, portOverride: UInt16? = nil) {
        self.targetIP = targetIP
        self.portOverride = portOverride
    }

    /// Strict dotted-quad IPv4 check (no leading zeros, every octet 0...255).
    public static func isValidIPv4(_ text: String) -> Bool {
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return false }
        for part in parts {
            guard !part.isEmpty, part.count <= 3, part.allSatisfy({ $0.isASCII && $0.isNumber }) else { return false }
            if part.count > 1 && part.first == "0" { return false }
            guard let value = Int(part), (0...255).contains(value) else { return false }
        }
        return true
    }

    /// Parses a manual port field. Empty input means "no override" and returns `.success(nil)`.
    public static func parsePort(_ text: String) -> Result<UInt16?, PortError> {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return .success(nil) }
        guard trimmed.allSatisfy({ $0.isASCII && $0.isNumber }), let value = Int(trimmed) else {
            return .failure(.notANumber)
        }
        guard (1...65535).contains(value) else { return .failure(.outOfRange) }
        return .success(UInt16(value))
    }

    public enum PortError: LocalizedError, Equatable {
        case notANumber
        case outOfRange

        public var errorDescription: String? {
            switch self {
            case .notANumber: return "De poort moet een getal zijn."
            case .outOfRange: return "De poort moet tussen 1 en 65535 liggen."
            }
        }
    }
}
