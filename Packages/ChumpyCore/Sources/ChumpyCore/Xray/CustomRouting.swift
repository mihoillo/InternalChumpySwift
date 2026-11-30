import Foundation

/// One stage of the custom routing chain. Ported from the Android client's
/// `CustomRouteStage`.
public enum CustomRouteStage: String, Codable, CaseIterable, Sendable {
    case blocked
    case direct
    case proxy
}

/// A standalone routing policy: its ordered stages replace all preset and
/// panel routing when enabled. Ported from the Android client's
/// `CustomRouting`; the imported-database half (a user file riding the
/// session in place of the downloaded one) stayed on Android — the URL
/// sources below cover the same need through the download path.
public struct CustomRouting: Equatable, Codable, Sendable {

    /// Whether the stages below own the session's entire rule chain.
    public var enabled = false
    /// The entries each stage carries: the core's own spellings
    /// (`geosite:`, `geoip:`, `domain:`, `full:`, `ext:`), a bare value
    /// read as a domain unless it is an address.
    public var blocked: [String] = []
    public var direct: [String] = []
    public var proxy: [String] = []
    /// The databases the rules' `geosite:` / `geoip:` references resolve
    /// against, downloaded from these URLs instead of the bundled ones.
    public var geositeUrl = ""
    public var geoipUrl = ""
    /// The stages' order; the fall-through behind them always rides the VPN.
    public var stageOrder: [CustomRouteStage] = CustomRouteStage.allCases

    public init(
        enabled: Bool = false,
        blocked: [String] = [],
        direct: [String] = [],
        proxy: [String] = [],
        geositeUrl: String = "",
        geoipUrl: String = "",
        stageOrder: [CustomRouteStage] = CustomRouteStage.allCases
    ) {
        self.enabled = enabled
        self.blocked = blocked
        self.direct = direct
        self.proxy = proxy
        self.geositeUrl = geositeUrl
        self.geoipUrl = geoipUrl
        self.stageOrder = stageOrder
    }

    public var entryCount: Int {
        blocked.count + direct.count + proxy.count
    }

    /// The custom databases' download URLs, keyed by the file they
    /// replace; empty while the policy is off.
    public var geodataSources: [String: String] {
        guard enabled else { return [:] }
        var sources: [String: String] = [:]
        let geosite = geositeUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        if !geosite.isEmpty { sources["geosite.dat"] = geosite }
        let geoip = geoipUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        if !geoip.isEmpty { sources["geoip.dat"] = geoip }
        return sources
    }
}
