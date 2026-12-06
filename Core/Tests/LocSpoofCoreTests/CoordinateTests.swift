import XCTest
@testable import LocSpoofCore

final class CoordinateTests: XCTestCase {
    func testValidRanges() {
        XCTAssertTrue(Coordinate.isValid(latitude: 0, longitude: 0))
        XCTAssertTrue(Coordinate.isValid(latitude: 90, longitude: 180))
        XCTAssertTrue(Coordinate.isValid(latitude: -90, longitude: -180))
        XCTAssertFalse(Coordinate.isValid(latitude: 90.0001, longitude: 0))
        XCTAssertFalse(Coordinate.isValid(latitude: 0, longitude: -180.0001))
        XCTAssertFalse(Coordinate.isValid(latitude: .nan, longitude: 0))
        XCTAssertFalse(Coordinate.isValid(latitude: 0, longitude: .infinity))
    }

    func testFailableInit() {
        XCTAssertNotNil(Coordinate(latitude: 52.37, longitude: 4.89))
        XCTAssertNil(Coordinate(latitude: 120, longitude: 4.89))
    }

    func testParseVariants() {
        let expected = Coordinate(latitude: 52.37, longitude: 4.89)!
        XCTAssertEqual(Coordinate.parse("52.37, 4.89"), expected)
        XCTAssertEqual(Coordinate.parse("52.37,4.89"), expected)
        XCTAssertEqual(Coordinate.parse("52.37 4.89"), expected)
        XCTAssertEqual(Coordinate.parse("  52.37 ;  4.89 "), expected)
        XCTAssertEqual(Coordinate.parse("52,37 4,89"), expected)
        XCTAssertEqual(Coordinate.parse("-33.8688, 151.2093"), Coordinate(latitude: -33.8688, longitude: 151.2093))
    }

    func testParseRejectsGarbage() {
        XCTAssertNil(Coordinate.parse(""))
        XCTAssertNil(Coordinate.parse("Amsterdam"))
        XCTAssertNil(Coordinate.parse("52.37"))
        XCTAssertNil(Coordinate.parse("1, 2, 3"))
        XCTAssertNil(Coordinate.parse("95, 4"))
        XCTAssertNil(Coordinate.parse("52.37, 200"))
    }

    func testFormattedUsesDot() {
        XCTAssertEqual(Coordinate(latitude: 52.370216, longitude: 4.895168)!.formatted, "52.370216, 4.895168")
    }

    func testDecodingRejectsInvalid() {
        let bad = #"{"latitude": 100, "longitude": 4}"#.data(using: .utf8)!
        XCTAssertThrowsError(try JSONDecoder().decode(Coordinate.self, from: bad))
        let good = #"{"latitude": 52.5, "longitude": 4}"#.data(using: .utf8)!
        XCTAssertEqual(try JSONDecoder().decode(Coordinate.self, from: good), Coordinate(latitude: 52.5, longitude: 4))
    }
}
