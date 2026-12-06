import Foundation

/// Checks that a file is an RPPairing file before it is handed to idevice.
///
/// idevice's `RpPairingFile` needs `public_key` (32 bytes), `private_key` (32 bytes)
/// and `identifier` (string). Files exported by iloader also contain classic lockdown
/// keys; those extra keys are fine.
public enum PairingFileCheck {
    public enum Problem: LocalizedError, Equatable {
        case notAPropertyList
        case lockdownOnly
        case missingKeys([String])

        public var errorDescription: String? {
            switch self {
            case .notAPropertyList:
                return "Dit bestand is geen pairing-bestand (geen geldige plist)."
            case .lockdownOnly:
                return "Dit is een ouder (lockdown-)pairing-bestand zonder Remote Pairing-sleutels. Maak een nieuw bestand met iloader (Export) of met idevice-tools \"rppairing pair\"."
            case .missingKeys(let keys):
                return "Het pairing-bestand mist: \(keys.joined(separator: ", ")). Maak het bestand opnieuw aan."
            }
        }
    }

    public static func validate(_ data: Data) -> Problem? {
        guard let object = try? PropertyListSerialization.propertyList(from: data, options: [], format: nil),
              let dict = object as? [String: Any] else {
            return .notAPropertyList
        }

        var missing: [String] = []
        if (dict["public_key"] as? Data)?.count != 32 { missing.append("public_key") }
        if (dict["private_key"] as? Data)?.count != 32 { missing.append("private_key") }
        if (dict["identifier"] as? String)?.isEmpty ?? true { missing.append("identifier") }

        if missing.isEmpty { return nil }
        let looksLikeLockdown = dict["HostCertificate"] != nil || dict["DeviceCertificate"] != nil
        if looksLikeLockdown && missing.count == 3 { return .lockdownOnly }
        return .missingKeys(missing)
    }
}
