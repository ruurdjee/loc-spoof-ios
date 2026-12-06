import XCTest
@testable import LocSpoofCore

final class FavoritesStoreTests: XCTestCase {
    private var directory: URL!
    private var fileURL: URL { directory.appendingPathComponent("favorites.json") }
    private let amsterdam = Coordinate(latitude: 52.3676, longitude: 4.9041)!
    private let paris = Coordinate(latitude: 48.8566, longitude: 2.3522)!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testStartsEmptyWithoutFile() {
        XCTAssertTrue(FavoritesStore(fileURL: fileURL).favorites.isEmpty)
    }

    func testAddPersistsAndReloads() throws {
        let store = FavoritesStore(fileURL: fileURL)
        try store.add(name: "  Thuis  ", coordinate: amsterdam, date: Date(timeIntervalSince1970: 10))
        try store.add(name: "Parijs", coordinate: paris, date: Date(timeIntervalSince1970: 20))

        let reloaded = FavoritesStore(fileURL: fileURL)
        XCTAssertEqual(reloaded.favorites.map(\.name), ["Thuis", "Parijs"])
        XCTAssertEqual(reloaded.favorites.first?.coordinate, amsterdam)
    }

    func testRemove() throws {
        let store = FavoritesStore(fileURL: fileURL)
        let home = try store.add(name: "Thuis", coordinate: amsterdam)
        try store.add(name: "Parijs", coordinate: paris)
        try store.remove(id: home.id)

        XCTAssertEqual(store.favorites.map(\.name), ["Parijs"])
        XCTAssertEqual(FavoritesStore(fileURL: fileURL).favorites.map(\.name), ["Parijs"])
        XCTAssertNil(store.favorite(id: home.id))
    }

    func testRejectsEmptyName() {
        let store = FavoritesStore(fileURL: fileURL)
        XCTAssertThrowsError(try store.add(name: "   ", coordinate: amsterdam)) { error in
            XCTAssertEqual(error as? FavoritesError, .emptyName)
        }
    }

    func testRejectsTooLongName() {
        let store = FavoritesStore(fileURL: fileURL)
        let name = String(repeating: "a", count: FavoritesStore.maxNameLength + 1)
        XCTAssertThrowsError(try store.add(name: name, coordinate: amsterdam)) { error in
            XCTAssertEqual(error as? FavoritesError, .nameTooLong(max: FavoritesStore.maxNameLength))
        }
    }

    func testRejectsDuplicateNameCaseInsensitive() throws {
        let store = FavoritesStore(fileURL: fileURL)
        try store.add(name: "Thuis", coordinate: amsterdam)
        XCTAssertThrowsError(try store.add(name: "thuis", coordinate: paris)) { error in
            XCTAssertEqual(error as? FavoritesError, .duplicateName("thuis"))
        }
        XCTAssertEqual(store.favorites.count, 1)
    }

    func testCorruptFileIsMovedAside() throws {
        try Data("geen json".utf8).write(to: fileURL)
        let store = FavoritesStore(fileURL: fileURL)
        XCTAssertTrue(store.favorites.isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: fileURL.appendingPathExtension("corrupt").path))
    }
}
