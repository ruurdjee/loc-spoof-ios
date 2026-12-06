import Foundation

/// A validated WGS-84 coordinate.
public struct Coordinate: Codable, Equatable, Hashable, Sendable {
    public let latitude: Double
    public let longitude: Double

    /// Returns nil when the values are not a valid coordinate.
    public init?(latitude: Double, longitude: Double) {
        guard Coordinate.isValid(latitude: latitude, longitude: longitude) else { return nil }
        self.latitude = latitude
        self.longitude = longitude
    }

    public static func isValid(latitude: Double, longitude: Double) -> Bool {
        latitude.isFinite && longitude.isFinite
            && (-90.0...90.0).contains(latitude)
            && (-180.0...180.0).contains(longitude)
    }

    /// "52.370216, 4.895168" (always a dot as decimal separator).
    public var formatted: String {
        String(format: "%.6f, %.6f", locale: Locale(identifier: "en_US_POSIX"), latitude, longitude)
    }

    /// Parses user input such as "52.37, 4.89", "52.37,4.89", "52.37 4.89",
    /// "52,37 4,89" (Dutch decimal comma) or "52.37; 4.89".
    public static func parse(_ text: String) -> Coordinate? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        let parts: [String]
        let commaCount = trimmed.filter { $0 == "," }.count
        let hasWhitespace = trimmed.contains { $0.isWhitespace }

        if trimmed.contains(";") {
            parts = trimmed.split(separator: ";").map(String.init)
        } else if commaCount == 1 && !hasWhitespace {
            parts = trimmed.split(separator: ",").map(String.init)
        } else {
            parts = trimmed.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        }

        let numbers = parts
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .map { $0.hasSuffix(",") ? String($0.dropLast()) : $0 }
            .filter { !$0.isEmpty }
            .map { $0.replacingOccurrences(of: ",", with: ".") }

        guard numbers.count == 2,
              let lat = Double(numbers[0]),
              let lon = Double(numbers[1]) else { return nil }
        return Coordinate(latitude: lat, longitude: lon)
    }

    // MARK: Codable with validation

    private enum CodingKeys: String, CodingKey { case latitude, longitude }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let lat = try container.decode(Double.self, forKey: .latitude)
        let lon = try container.decode(Double.self, forKey: .longitude)
        guard Coordinate.isValid(latitude: lat, longitude: lon) else {
            throw DecodingError.dataCorruptedError(
                forKey: .latitude, in: container,
                debugDescription: "Ongeldige coördinaat \(lat), \(lon)")
        }
        latitude = lat
        longitude = lon
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(latitude, forKey: .latitude)
        try container.encode(longitude, forKey: .longitude)
    }
}
