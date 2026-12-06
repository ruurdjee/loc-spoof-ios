import Foundation

/// How the Developer Disk Image is put on the device.
///
/// - `personalized`: classic personalized image via the image mounter (iOS 17 – 26.3).
/// - `cryptex`: Cryptex1 DDI via cryptexd (iOS 26.4 and later).
///
/// The 26.4 boundary follows what current tooling uses; the app always tries the
/// other method as a fallback when the preferred one fails.
public enum DDIMountMethod: String, CaseIterable, Sendable {
    case personalized
    case cryptex

    public static func preferred(majorVersion: Int, minorVersion: Int) -> DDIMountMethod {
        if majorVersion > 26 || (majorVersion == 26 && minorVersion >= 4) {
            return .cryptex
        }
        return .personalized
    }

    public var fallback: DDIMountMethod {
        self == .cryptex ? .personalized : .cryptex
    }

    /// Order in which mount methods are tried for a given OS version.
    public static func attemptOrder(majorVersion: Int, minorVersion: Int) -> [DDIMountMethod] {
        let first = preferred(majorVersion: majorVersion, minorVersion: minorVersion)
        return [first, first.fallback]
    }

    /// Subdirectory (inside the app's DDI folder) that holds this method's files.
    public var directoryName: String { rawValue }

    public var displayName: String {
        switch self {
        case .personalized: return "Personalized DDI"
        case .cryptex: return "Cryptex DDI"
        }
    }

    /// Public mirror of Apple's Xcode developer disk images.
    public static let baseURL = URL(string: "https://github.com/doronz88/DeveloperDiskImage/raw/refs/heads/main/PersonalizedImages/")!

    private var remoteFolder: String {
        switch self {
        case .personalized: return "Xcode_iOS_DDI_Personalized"
        case .cryptex: return "Xcode_iOS_DDI_Cryptex"
        }
    }

    /// File names this method needs. They are stored flat in `directoryName`.
    public var fileNames: [String] {
        switch self {
        case .personalized:
            return ["BuildManifest.plist", "Image.dmg", "Image.dmg.trustcache"]
        case .cryptex:
            return ["BuildManifest.plist", "Image.dmg", "Image.dmg.trustcache",
                    "Image.dmg.cryptex_info", "Image.dmg.root_hash"]
        }
    }

    public func remoteURL(for fileName: String) -> URL {
        Self.baseURL
            .appendingPathComponent(remoteFolder, isDirectory: true)
            .appendingPathComponent(fileName)
    }
}
