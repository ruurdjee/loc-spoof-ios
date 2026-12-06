import XCTest
@testable import LocSpoofCore

final class SettingsAndPlanTests: XCTestCase {
    func testIPv4Validation() {
        XCTAssertTrue(ConnectionSettings.isValidIPv4("10.7.0.1"))
        XCTAssertTrue(ConnectionSettings.isValidIPv4("255.255.255.255"))
        XCTAssertFalse(ConnectionSettings.isValidIPv4("10.7.0"))
        XCTAssertFalse(ConnectionSettings.isValidIPv4("10.7.0.256"))
        XCTAssertFalse(ConnectionSettings.isValidIPv4("10.07.0.1"))
        XCTAssertFalse(ConnectionSettings.isValidIPv4("10.7.0.1 "))
        XCTAssertFalse(ConnectionSettings.isValidIPv4("a.b.c.d"))
        XCTAssertFalse(ConnectionSettings.isValidIPv4("10..0.1"))
    }

    func testPortParsing() {
        XCTAssertEqual(try ConnectionSettings.parsePort("").get(), nil)
        XCTAssertEqual(try ConnectionSettings.parsePort(" 49152 ").get(), 49152)
        XCTAssertEqual(ConnectionSettings.parsePort("0"), .failure(.outOfRange))
        XCTAssertEqual(ConnectionSettings.parsePort("70000"), .failure(.outOfRange))
        XCTAssertEqual(ConnectionSettings.parsePort("12a"), .failure(.notANumber))
        XCTAssertEqual(ConnectionSettings.parsePort("-1"), .failure(.notANumber))
    }

    func testMountMethodByVersion() {
        XCTAssertEqual(DDIMountMethod.preferred(majorVersion: 17, minorVersion: 0), .personalized)
        XCTAssertEqual(DDIMountMethod.preferred(majorVersion: 26, minorVersion: 3), .personalized)
        XCTAssertEqual(DDIMountMethod.preferred(majorVersion: 26, minorVersion: 4), .cryptex)
        XCTAssertEqual(DDIMountMethod.preferred(majorVersion: 27, minorVersion: 0), .cryptex)
        XCTAssertEqual(DDIMountMethod.attemptOrder(majorVersion: 26, minorVersion: 1), [.personalized, .cryptex])
        XCTAssertEqual(DDIMountMethod.attemptOrder(majorVersion: 26, minorVersion: 5), [.cryptex, .personalized])
    }

    func testDDIFilesAndURLs() {
        XCTAssertEqual(DDIMountMethod.personalized.fileNames.count, 3)
        XCTAssertEqual(DDIMountMethod.cryptex.fileNames.count, 5)
        XCTAssertEqual(
            DDIMountMethod.cryptex.remoteURL(for: "Image.dmg").absoluteString,
            "https://github.com/doronz88/DeveloperDiskImage/raw/refs/heads/main/PersonalizedImages/Xcode_iOS_DDI_Cryptex/Image.dmg")
    }

    func testPairingFileCheck() throws {
        func plist(_ dict: [String: Any]) throws -> Data {
            try PropertyListSerialization.data(fromPropertyList: dict, format: .xml, options: 0)
        }
        let good = try plist([
            "public_key": Data(repeating: 1, count: 32),
            "private_key": Data(repeating: 2, count: 32),
            "identifier": "abc",
            "HostCertificate": Data([1]),
        ])
        XCTAssertNil(PairingFileCheck.validate(good))

        let lockdown = try plist(["HostCertificate": Data([1]), "DeviceCertificate": Data([2])])
        XCTAssertEqual(PairingFileCheck.validate(lockdown), .lockdownOnly)

        let partial = try plist(["public_key": Data(repeating: 1, count: 32), "identifier": "x"])
        XCTAssertEqual(PairingFileCheck.validate(partial), .missingKeys(["private_key"]))

        XCTAssertEqual(PairingFileCheck.validate(Data("hallo".utf8)), .notAPropertyList)
    }

    func testErrorAdvice() {
        let vpn = ErrorAdvisor.advice(stage: .tunnel, message: "Failed to create tunnel: connect: Connection refused (os error 61)")
        XCTAssertEqual(vpn.title, "Geen verbinding met je iPhone via de VPN")
        XCTAssertFalse(vpn.steps.isEmpty)

        let pairing = ErrorAdvisor.advice(stage: .tunnel, message: "pair verify failed")
        XCTAssertEqual(pairing.title, "Je iPhone accepteert het pairing-bestand niet")

        let mount = ErrorAdvisor.advice(stage: .ddiMount, message: "x")
        XCTAssertTrue(mount.steps.contains { $0.contains("Ontwikkelaarsmodus") })
        XCTAssertEqual(mount.technical, "x")
    }
}
