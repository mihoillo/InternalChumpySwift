import XCTest
@testable import ChumpyCore

/// The Happ/INCI spoof: the random identifiers' shape, the fingerprint's
/// blank-field defaults, the headers a fetch dresses up in, and the
/// once-and-kept identity the shared defaults carry. Ported alongside the
/// Android client's `HappSpoof`.
final class HappSpoofTests: XCTestCase {

    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUp() {
        super.setUp()
        suiteName = "test.happ.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        super.tearDown()
    }

    // MARK: - Randoms

    func testRandomUserIdIsTwentyDigitsWithoutALeadingZero() {
        let id = HappSpoof.randomUserId()
        XCTAssertEqual(20, id.count)
        XCTAssertTrue(id.allSatisfy(\.isNumber))
        XCTAssertNotEqual("0", String(id.first!))
        XCTAssertNotEqual(HappSpoof.randomUserId(), id)
    }

    func testRandomHwidIsSixteenLowercaseHexChars() {
        let hwid = HappSpoof.randomHwid()
        XCTAssertEqual(16, hwid.count)
        XCTAssertTrue(hwid.allSatisfy(\.isHexDigit))
        XCTAssertEqual(hwid, hwid.lowercased())
        XCTAssertNotEqual(HappSpoof.randomHwid(), hwid)
    }

    // MARK: - Fingerprint

    func testFingerprintOffIsNil() {
        XCTAssertNil(HappSpoof.fingerprint(mode: .off))
    }

    func testFingerprintHappFillsBlanksWithDefaults() throws {
        let fingerprint = try XCTUnwrap(HappSpoof.fingerprint(mode: .happ))
        XCTAssertEqual(HappSpoof.defaultAppVersion, fingerprint.appVersion)
        XCTAssertEqual(HappSpoof.defaultOS, fingerprint.os)
        XCTAssertEqual(HappSpoof.defaultLocale, fingerprint.locale)
        XCTAssertFalse(fingerprint.incy)
        XCTAssertTrue(fingerprint.sendHwid)
        XCTAssertEqual(20, fingerprint.userId.count)
        XCTAssertEqual(16, fingerprint.hwid.count)
    }

    func testFingerprintIncyClaimsTheIncyClient() throws {
        let fingerprint = try XCTUnwrap(HappSpoof.fingerprint(mode: .incy))
        XCTAssertEqual(HappSpoof.defaultIncyAppVersion, fingerprint.appVersion)
        XCTAssertTrue(fingerprint.incy)
    }

    func testFingerprintKeepsTheGivenStrings() throws {
        let fingerprint = try XCTUnwrap(HappSpoof.fingerprint(
            mode: .happ,
            appVersion: "9.9.9",
            os: "Android",
            osVersion: "16",
            deviceModel: "Pixel 7 Pro",
            locale: "ru",
            userId: "123",
            hwid: "abc",
            sendHwid: false
        ))
        XCTAssertEqual("9.9.9", fingerprint.appVersion)
        XCTAssertEqual("Android", fingerprint.os)
        XCTAssertEqual("16", fingerprint.osVersion)
        XCTAssertEqual("Pixel 7 Pro", fingerprint.deviceModel)
        XCTAssertEqual("ru", fingerprint.locale)
        XCTAssertEqual("123", fingerprint.userId)
        XCTAssertEqual("abc", fingerprint.hwid)
        XCTAssertFalse(fingerprint.sendHwid)
    }

    // MARK: - Headers

    func testHappHeaders() {
        let fingerprint = HappSpoof.Fingerprint(
            appVersion: "4.11.2",
            os: "iOS",
            osVersion: "16.1",
            deviceModel: "iPhone12,5",
            locale: "en",
            userId: "12345678901234567890",
            hwid: "0123456789abcdef"
        )
        let headers = HappSpoof.headers(fingerprint)
        XCTAssertEqual(
            "Happ/4.11.2/iOS/Chumpy/\(HappSpoof.appBuildVersion)/12345678901234567890",
            headers["User-Agent"]
        )
        XCTAssertEqual("en", headers["x-device-locale"])
        XCTAssertEqual("iOS", headers["x-device-os"])
        XCTAssertEqual("16.1", headers["x-ver-os"])
        XCTAssertEqual("iPhone12,5", headers["x-device-model"])
        XCTAssertEqual("gzip", headers["accept-encoding"])
        XCTAssertEqual("0123456789abcdef", headers["x-hwid"])
        XCTAssertNil(headers["X-Device-ID"])
    }

    func testIncyHeadersCarryTheDeviceIdUnderBothNames() {
        let fingerprint = HappSpoof.Fingerprint(
            appVersion: "4.0.1",
            os: "iOS",
            osVersion: "16.1",
            deviceModel: "iPhone12,5",
            locale: "en",
            userId: "12345678901234567890",
            hwid: "0123456789abcdef",
            incy: true
        )
        let headers = HappSpoof.headers(fingerprint)
        XCTAssertTrue(
            headers["User-Agent"]?.hasPrefix("INCY/4.0.1/") == true,
            "the INCY client names itself first: \(headers["User-Agent"] ?? "")"
        )
        XCTAssertEqual("0123456789abcdef", headers["x-hwid"])
        XCTAssertEqual("0123456789abcdef", headers["X-Device-ID"])
    }

    func testHeadersWithoutHwidCarryNoHardwareId() {
        let fingerprint = HappSpoof.Fingerprint(
            appVersion: "4.11.2",
            os: "iOS",
            osVersion: "16.1",
            deviceModel: "iPhone12,5",
            locale: "en",
            userId: "12345678901234567890",
            hwid: "0123456789abcdef",
            incy: true,
            sendHwid: false
        )
        let headers = HappSpoof.headers(fingerprint)
        XCTAssertNil(headers["x-hwid"])
        XCTAssertNil(headers["X-Device-ID"])
    }

    // MARK: - The shared defaults

    func testDefaultsModeIsHappWhenNeverWritten() throws {
        let fingerprint = try XCTUnwrap(HappSpoof.fingerprintFromDefaults(defaults))
        XCTAssertEqual(HappSpoof.defaultAppVersion, fingerprint.appVersion)
        XCTAssertFalse(fingerprint.incy)
    }

    func testIdentityIsGeneratedOnceAndKept() throws {
        let first = try XCTUnwrap(HappSpoof.fingerprintFromDefaults(defaults))
        let second = try XCTUnwrap(HappSpoof.fingerprintFromDefaults(defaults))
        XCTAssertEqual(first.userId, second.userId)
        XCTAssertEqual(first.hwid, second.hwid)
        XCTAssertEqual(
            first.userId, defaults.string(forKey: ChumpyConstant.Keys.happUserId)
        )
        XCTAssertEqual(
            first.hwid, defaults.string(forKey: ChumpyConstant.Keys.happHwid)
        )
    }

    func testOffModeSparesTheFetch() {
        defaults.set(SpoofMode.off.rawValue, forKey: ChumpyConstant.Keys.spoofMode)
        XCTAssertNil(HappSpoof.fingerprintFromDefaults(defaults))
    }

    func testIncyModeWithCustomVersion() throws {
        defaults.set(SpoofMode.incy.rawValue, forKey: ChumpyConstant.Keys.spoofMode)
        defaults.set("9.9.9", forKey: ChumpyConstant.Keys.incyAppVersion)
        let fingerprint = try XCTUnwrap(HappSpoof.fingerprintFromDefaults(defaults))
        XCTAssertEqual("9.9.9", fingerprint.appVersion)
        XCTAssertTrue(fingerprint.incy)
    }
}
