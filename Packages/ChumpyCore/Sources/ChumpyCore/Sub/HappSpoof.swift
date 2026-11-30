import Foundation

/// The spoof's mode: which client a fetch dresses up as — Happ, INCY, or
/// nobody. Default is Happ, like the Android client's. Ported from the
/// Android client's `SpoofMode`.
public enum SpoofMode: String, CaseIterable, Identifiable {
    case happ
    case incy
    case off

    public var id: String { rawValue }

    /// Key used to localize the display name (en: "Spoof as Happ" …).
    public var localizationKey: String {
        switch self {
        case .happ: return "spoof.as.happ"
        case .incy: return "spoof.as.incy"
        case .off: return "spoof.off"
        }
    }
}

/// The Happ panel's client fingerprint, one for the whole app. Some panels
/// serve (or even admit) only the official Happ app: the client identifies
/// itself with the "Happ" user agent and a set of x- headers — a device
/// model, its OS, and the two identifiers the panel binds the account to,
/// the user id and the HWID. Both are random: nothing about the real device
/// leaks into them, and they are generated once and kept, so the panel
/// keeps seeing the same "device" across fetches and restarts.
///
/// Ported from the Android client's `HappSpoof` (itself a cut of
/// BetterExclave's), honest iOS defaults where the Android one reads the
/// real Android device: Happ and INCY are both cross-platform, so an
/// iPhone claiming "iOS" and its own model is a fingerprint the official
/// client could have sent too. The per-subscription overrides the Android
/// client layers over this one did not survive the port — the iOS
/// subscription carries no request settings of its own.
public enum HappSpoof {

    /// The Happ version the spoof claims; pinned, like a real client's would be.
    public static let defaultAppVersion = "4.11.2"
    public static let defaultIncyAppVersion = "4.0.1"

    /// The honest defaults of a fresh fingerprint on this device.
    public static let defaultOS = "iOS"
    public static let defaultLocale = "en"
    static let userIDDigits = 20
    static let hwidDigits = 16

    // MARK: - Fingerprint

    /// The fingerprint as a value: what a fetch dresses up as. The
    /// fetcher's `happSpoof` callback returns nil — and the fetch goes
    /// out with the app's own UA and no x- headers — when the spoof is
    /// off.
    public struct Fingerprint: Equatable, Sendable {
        public var appVersion: String
        public var os: String
        public var osVersion: String
        public var deviceModel: String
        public var locale: String
        public var userId: String
        public var hwid: String
        public var incy: Bool
        public var sendHwid: Bool

        public init(
            appVersion: String,
            os: String,
            osVersion: String,
            deviceModel: String,
            locale: String,
            userId: String,
            hwid: String,
            incy: Bool = false,
            sendHwid: Bool = true
        ) {
            self.appVersion = appVersion
            self.os = os
            self.osVersion = osVersion
            self.deviceModel = deviceModel
            self.locale = locale
            self.userId = userId
            self.hwid = hwid
            self.incy = incy
            self.sendHwid = sendHwid
        }
    }

    // MARK: - Randoms

    /// A 20-digit user id, the shape Happ's own ids carry. The default
    /// `SystemRandomNumberGenerator` backs these — the system's own
    /// cryptographically secure source, SecureRandom's counterpart.
    public static func randomUserId() -> String {
        var digits = [UInt8](repeating: 0, count: userIDDigits)
        digits[0] = UInt8.random(in: 1...9)
        for index in 1..<userIDDigits {
            digits[index] = UInt8.random(in: 0...9)
        }
        return digits.map(String.init).joined()
    }

    /// A 16-hex-character HWID.
    public static func randomHwid() -> String {
        let hex = Array("0123456789abcdef")
        return (0..<hwidDigits).map { _ in String(hex[Int.random(in: 0..<16)]) }.joined()
    }

    // MARK: - Honest defaults

    /// The device's own OS version and model — the honest defaults of a
    /// fresh fingerprint, where the Android client reads `Build.*`.
    public static func defaultOsVersion() -> String {
        let version = ProcessInfo.processInfo.operatingSystemVersion
        return "\(version.majorVersion).\(version.minorVersion)"
    }

    public static func defaultDeviceModel() -> String {
        var system = utsname()
        uname(&system)
        let mirror = Mirror(reflecting: system.machine)
        let model = mirror.children.reduce(into: "") { result, child in
            guard let value = child.value as? Int8, value != 0 else { return }
            result.append(Character(UnicodeScalar(UInt8(bitPattern: value))))
        }
        return model.isEmpty ? "iPhone" : model
    }

    public static func defaultLocaleCode() -> String {
        let code = Locale.current.languageCode ?? ""
        return code.isEmpty ? defaultLocale : String(code.prefix(2))
    }

    // MARK: - The fingerprint a fetch carries

    /// The fingerprint a fetch carries, or nil when the spoof is off.
    /// Blank fields fall back to their defaults — the pinned version, the
    /// device's honest OS and model, the pinned locale, and freshly
    /// minted identifiers.
    public static func fingerprint(
        mode: SpoofMode,
        appVersion: String = "",
        incyAppVersion: String = "",
        os: String = "",
        osVersion: String = "",
        deviceModel: String = "",
        locale: String = "",
        userId: String = "",
        hwid: String = "",
        sendHwid: Bool = true
    ) -> Fingerprint? {
        if mode == .off { return nil }
        let incy = mode == .incy
        return Fingerprint(
            appVersion: incy
                ? nonBlank(incyAppVersion, defaultIncyAppVersion)
                : nonBlank(appVersion, defaultAppVersion),
            os: nonBlank(os, defaultOS),
            osVersion: nonBlank(osVersion, defaultOsVersion()),
            deviceModel: nonBlank(deviceModel, defaultDeviceModel()),
            locale: nonBlank(locale, defaultLocale),
            userId: nonBlank(userId, randomUserId()),
            hwid: nonBlank(hwid, randomHwid()),
            incy: incy,
            sendHwid: sendHwid
        )
    }

    /// The fingerprint the settings carry, straight off the shared
    /// defaults: every fetch's `happSpoof` callback funnels into this one.
    /// A blank user id or HWID is minted on this read and written back —
    /// the identity is generated once and kept, so the panel keeps seeing
    /// the same "device" across fetches and restarts, and no two call
    /// sites can each mint their own.
    public static func fingerprintFromDefaults(
        _ defaults: UserDefaults = ChumpyConstant.sharedDefaults
    ) -> Fingerprint? {
        let mode = SpoofMode(
            rawValue: defaults.string(forKey: ChumpyConstant.Keys.spoofMode) ?? ""
        ) ?? .happ
        let userIdKey = ChumpyConstant.Keys.happUserId
        let hwidKey = ChumpyConstant.Keys.happHwid
        guard let fingerprint = fingerprint(
            mode: mode,
            appVersion: defaults.string(forKey: ChumpyConstant.Keys.happAppVersion) ?? "",
            incyAppVersion: defaults.string(forKey: ChumpyConstant.Keys.incyAppVersion) ?? "",
            os: defaults.string(forKey: ChumpyConstant.Keys.happOs) ?? "",
            osVersion: defaults.string(forKey: ChumpyConstant.Keys.happOsVersion) ?? "",
            deviceModel: defaults.string(forKey: ChumpyConstant.Keys.happDeviceModel) ?? "",
            locale: defaults.string(forKey: ChumpyConstant.Keys.happLocale) ?? "",
            userId: defaults.string(forKey: userIdKey) ?? "",
            hwid: defaults.string(forKey: hwidKey) ?? "",
            sendHwid: defaults.object(forKey: ChumpyConstant.Keys.happSendHwid) as? Bool ?? true
        ) else { return nil }
        if (defaults.string(forKey: userIdKey) ?? "").isEmpty {
            defaults.set(fingerprint.userId, forKey: userIdKey)
        }
        if (defaults.string(forKey: hwidKey) ?? "").isEmpty {
            defaults.set(fingerprint.hwid, forKey: hwidKey)
        }
        return fingerprint
    }

    // MARK: - Headers

    /// Keeps the configured client and version in the User-Agent,
    /// identifies Chumpy and its build version, and ends with the client
    /// identifier the panel binds the account to. INCY carries its device
    /// id under both headers, Happ only the one.
    public static func headers(_ fingerprint: Fingerprint) -> [String: String] {
        var headers = [
            "User-Agent": (
                fingerprint.incy ? "INCY" : "Happ"
            ) + "/\(fingerprint.appVersion)/\(fingerprint.os)"
                + "/Chumpy/\(appBuildVersion)/\(fingerprint.userId)",
            "x-device-locale": fingerprint.locale,
            "x-device-os": fingerprint.os,
            "x-ver-os": fingerprint.osVersion,
            "x-device-model": fingerprint.deviceModel,
            "accept-encoding": "gzip",
        ]
        if fingerprint.sendHwid {
            headers["x-hwid"] = fingerprint.hwid
            if fingerprint.incy {
                headers["X-Device-ID"] = fingerprint.hwid
            }
        }
        return headers
    }

    /// The app's own marketing version — the "Chumpy/<build>" segment of
    /// the UA, where the Android client carries `BuildConfig.VERSION_NAME`.
    static var appBuildVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString")
            as? String ?? "1.0"
    }

    private static func nonBlank(_ value: String, _ fallback: String) -> String {
        value.isEmpty ? fallback : value
    }
}
