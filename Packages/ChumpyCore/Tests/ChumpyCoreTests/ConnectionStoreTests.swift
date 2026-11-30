import XCTest
@testable import ChumpyCore

/// The connection settings store: round-trip and defaults.
final class ConnectionStoreTests: XCTestCase {

    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUp() {
        super.setUp()
        suiteName = "test.connection.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        super.tearDown()
    }

    func testCurrentIsDefaultWhenNeverWritten() {
        let settings = ConnectionStore.current(defaults: defaults)
        XCTAssertNil(settings.selectedSubscriptionID)
        XCTAssertNil(settings.selectedProfileID)
        XCTAssertEqual(RoutingMode.global, settings.routingMode)
        XCTAssertEqual(XrayConfigBuilder.defaultTestURL, settings.testURL)
    }

    func testRoundTripKeepsEveryField() {
        var settings = ConnectionSettings()
        settings.selectedSubscriptionID = "sub-1"
        settings.selectedProfileID = "profile-1"
        settings.routingMode = .ru
        settings.testURL = "https://example.com/204"
        ConnectionStore.update(settings, defaults: defaults)

        let read = ConnectionStore.current(defaults: defaults)
        XCTAssertEqual("sub-1", read.selectedSubscriptionID)
        XCTAssertEqual("profile-1", read.selectedProfileID)
        XCTAssertEqual(RoutingMode.ru, read.routingMode)
        XCTAssertEqual("https://example.com/204", read.testURL)
    }

    /// The custom routing policy rides the snapshot with the rest; a
    /// snapshot written before it existed decodes the policy as off.
    func testCustomRoutingRoundTripsAndDefaultsCold() {
        var settings = ConnectionSettings()
        settings.routingMode = .disabled
        settings.customRouting.enabled = true
        settings.customRouting.blocked = ["ads.example"]
        settings.customRouting.direct = ["geoip:ru"]
        settings.customRouting.geositeUrl = "https://example.com/geosite.dat"
        settings.customRouting.stageOrder = [.proxy, .direct, .blocked]
        ConnectionStore.update(settings, defaults: defaults)

        let read = ConnectionStore.current(defaults: defaults)
        XCTAssertEqual(RoutingMode.disabled, read.routingMode)
        XCTAssertTrue(read.customRouting.enabled)
        XCTAssertEqual(["ads.example"], read.customRouting.blocked)
        XCTAssertEqual(["geoip:ru"], read.customRouting.direct)
        XCTAssertEqual(
            "https://example.com/geosite.dat", read.customRouting.geositeUrl
        )
        XCTAssertEqual([.proxy, .direct, .blocked], read.customRouting.stageOrder)

        // An old snapshot, written before the policy existed: off, cold.
        let snapshot = """
        {"selectedSubscriptionID":"s","selectedProfileID":"p",
         "routingMode":"global","testURL":"https://example.com/204"}
        """
        defaults.set(Data(snapshot.utf8), forKey: "chumpy.connection.settings")
        let cold = ConnectionStore.current(defaults: defaults)
        XCTAssertFalse(cold.customRouting.enabled)
        XCTAssertEqual(CustomRouteStage.allCases, cold.customRouting.stageOrder)
    }

    func testEmptyTestURLFallsBackToDefault() {
        var settings = ConnectionSettings()
        settings.testURL = ""
        ConnectionStore.update(settings, defaults: defaults)
        XCTAssertEqual(
            XrayConfigBuilder.defaultTestURL,
            ConnectionStore.current(defaults: defaults).testURL
        )
    }

    func testUpdateTransformAppliesAndPersists() {
        ConnectionStore.update(defaults: defaults) { $0.selectedProfileID = "p-9" }
        XCTAssertEqual("p-9", ConnectionStore.current(defaults: defaults).selectedProfileID)
    }

    func testSortRoundTripsAndOldSnapshotsDecode() {
        var settings = ConnectionSettings()
        settings.serversSort = .lastUsed
        ConnectionStore.update(settings, defaults: defaults)
        XCTAssertEqual(ServersSort.lastUsed, ConnectionStore.current(defaults: defaults).serversSort)

        // A snapshot written before the sort existed carries no key: the
        // default order stands.
        let legacy = """
        {"selectedSubscriptionID":"s","selectedProfileID":null,
         "routingMode":"global","testURL":"https://example.com"}
        """
        defaults.set(Data(legacy.utf8), forKey: "chumpy.connection.settings")
        XCTAssertEqual(ServersSort.default, ConnectionStore.current(defaults: defaults).serversSort)
    }
}
