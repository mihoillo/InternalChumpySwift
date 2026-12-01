import SwiftUI
import UIKit
import ChumpyCore
import SwiftyXrayKit

/// The Connection settings page — the settings deck's middle leaf, the
/// one the old single settings screen was: the connection card, the
/// subscriptions card, the tunnel card, 28dp tonal cards in the Chumpy
/// card language, the connection section writing straight to the shared
/// defaults the tunnel reads on the next connect. The page's own title
/// in the header already says "Connection", so the connection card
/// doesn't repeat it — the card speaks its rows alone.
struct SettingsView: View {
    @EnvironmentObject private var appState: AppState
    /// The routing mode, held from the connection store the connect flow
    /// reads — the tile strip writes through it, so a pick is live on the
    /// very next connect. (The old menu here wrote a defaults key nothing
    /// ever read; the strip replaces it.)
    @State private var routingMode: RoutingMode = .global
    /// Whether the selected profile carries the panel's own routing — a
    /// "follow subscription" pick without rules to follow shows as the
    /// plain everything mode, the config builder falls back the same way.
    @State private var subscriptionAvailable = false
    @State private var showCustomRouting = false
    @State private var showSpoofEditor = false
    @AppStorage(
        ChumpyConstant.Keys.testURL,
        store: ChumpyConstant.sharedDefaults
    ) private var testURL: String = "https://www.gstatic.com/generate_204"
    // The spoof's mode stays on the card; the strings live in their own
    // sheet. The identity's two identifiers stay too — the minting below
    // reads and writes them straight.
    @AppStorage(
        ChumpyConstant.Keys.spoofMode,
        store: ChumpyConstant.sharedDefaults
    ) private var spoofModeRaw = SpoofMode.happ.rawValue
    @AppStorage(
        ChumpyConstant.Keys.happUserId,
        store: ChumpyConstant.sharedDefaults
    ) private var happUserId = ""
    @AppStorage(
        ChumpyConstant.Keys.happHwid,
        store: ChumpyConstant.sharedDefaults
    ) private var happHwid = ""
    /// The subscriptions' own word, re-read from the store on every
    /// appear — the auto-update card's rows.
    @State private var subscriptions: [SubscriptionEntity] = []

    /// The store the subscriptions live in — file-backed, the same one
    /// the servers screen writes through.
    private let store = ProfileStore()

    var body: some View {
        EdgeScrollView(tag: "connection") {
            VStack(spacing: 12) {
                connectionCard
                spoofCard
                if !subscriptions.isEmpty {
                    subscriptionsCard
                }
                tunnelCard
            }
            .padding(.horizontal, 16)
            .padding(.top, chumpyContentTopPadding)
            .padding(.bottom, 104)
        }
        .onAppear {
            subscriptions = store.subscriptions().sorted { $0.createdAt < $1.createdAt }
            // The routing state, re-read from the store every appear: the
            // connect flow reads the same one, a pick elsewhere lands here.
            let settings = ConnectionStore.current()
            routingMode = settings.routingMode
            subscriptionAvailable = settings.selectedProfileID
                .flatMap { store.profile(byID: $0) }
                .map { !$0.routingRules.isEmpty } ?? false
            // The spoof's identity is generated once and kept: a blank
            // user id or HWID is minted right here, so no fetch can mint
            // a second one.
            if happUserId.isEmpty { happUserId = HappSpoof.randomUserId() }
            if happHwid.isEmpty { happHwid = HappSpoof.randomHwid() }
        }
        .sheet(isPresented: $showSpoofEditor) {
            SpoofEditorSheet()
        }
        .sheet(isPresented: $showCustomRouting) {
            CustomRoutingSheet()
        }
    }

    // MARK: - Subscriptions

    /// The auto-update law, per subscription — where the original
    /// client keeps it: in the settings, not in the groups' chooser.
    private var subscriptionsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            ChartHeader(icon: "arrow.triangle.2.circlepath", title: "settings.subscriptions")

            ForEach(subscriptions) { sub in
                Toggle(isOn: autoUpdateBinding(sub)) {
                    Text(sub.name.isEmpty ? sub.url : sub.name)
                        .font(.system(size: 15))
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .tint(Chumpy.accent)
            }
        }
        .padding(16)
        .chumpyCard()
    }

    /// The toggle's own write: the store answers, the background
    /// schedule re-arms itself with the new set of due dates, and the
    /// rows re-read what the store now says.
    private func autoUpdateBinding(_ sub: SubscriptionEntity) -> Binding<Bool> {
        Binding(
            get: { sub.autoUpdate },
            set: { enabled in
                Haptics.poke()
                store.setSubscriptionAutoUpdate(id: sub.id, enabled: enabled)
                SubscriptionAutoUpdate.schedule()
                subscriptions = store.subscriptions().sorted { $0.createdAt < $1.createdAt }
            }
        )
    }

    // MARK: - Connection

    /// The connection card — no header of its own: the page's title in
    /// the header strip already speaks the word, and the card's rows
    /// carry the rest. The routing strip leads (ported from the Android
    /// client's RoutingRow: the app-level modes, the custom rules'
    /// doorway, then the regions under a divider), its hint beneath it,
    /// the delay-test URL last.
    private var connectionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            routingStrip
            routingHint
                .font(.system(size: 12))
                .foregroundStyle(Color.secondary)

            VStack(alignment: .leading, spacing: 6) {
                Text("settings.testURL")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.secondary)
                TextField("https://…", text: $testURL)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.system(size: 15))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Chumpy.surfaceContainerLow)
                    )
            }
        }
        .padding(16)
        .chumpyCard()
    }

    // MARK: - Routing strip

    /// The routing modes as plain glyph squares, picked right in the
    /// row the way the Android client's own strip does: the app-level
    /// modes lead — the plain everything mode, the subscription's own
    /// rules —, then the custom rules' doorway, a thin divider, then
    /// the regions, each its own flag. The squares wear the color
    /// swatches' own anatomy — the accent row's edge-to-edge law, so
    /// a half square at the card's rounded end shows the row
    /// continues instead of cutting the strip short.
    private var routingStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                routingTile(
                    label: "routing.disabled",
                    icon: "slash.circle",
                    selected: !customRoutingEnabled && effectiveMode == .disabled
                ) {
                    pick(.disabled)
                }
                routingTile(
                    label: "routing.subscription",
                    icon: "arrow.triangle.branch",
                    selected: !customRoutingEnabled && effectiveMode == .global,
                    enabled: subscriptionAvailable
                ) {
                    pick(.global)
                }
                // The custom rules' tile is a doorway, not a toggle: it
                // leads to their sheet and only wears the accent while
                // the rules are on.
                routingTile(
                    label: "routing.custom",
                    icon: "slider.horizontal.3",
                    selected: customRoutingEnabled
                ) {
                    showCustomRouting = true
                }
                stripDivider
                ForEach(RoutingMode.allCases.filter { $0.region != nil }) { mode in
                    routingTile(
                        label: LocalizedStringKey("region.\(mode.rawValue)"),
                        region: mode.region,
                        selected: !customRoutingEnabled && effectiveMode == mode
                    ) {
                        pick(mode)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
        }
        .padding(.horizontal, -16)
    }

    /// One routing tile: the mode's glyph (a flag for the regions) in
    /// its own square, the accent's own fill while it stands — no
    /// label, the strip's a11y word riding the accessibility label
    /// instead, the color swatches' own 48-in-60 square anatomy.
    private func routingTile(
        label: LocalizedStringKey,
        icon: String? = nil,
        region: String? = nil,
        selected: Bool,
        enabled: Bool = true,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            Haptics.poke()
            action()
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(selected ? Chumpy.accent.opacity(0.16) : Chumpy.surfaceContainerLow)
                if let region {
                    FlagView(flag: Self.flagEmoji(region), fontSize: 22)
                } else {
                    Image(systemName: icon ?? "questionmark")
                        .font(.system(size: 20))
                }
            }
            .frame(width: 48, height: 48)
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(selected ? Chumpy.accent : Color.clear, lineWidth: 1)
            )
            .foregroundStyle(selected ? Chumpy.accent : Color.primary)
            .opacity(enabled ? 1 : 0.45)
            .accessibilityLabel(Text(label))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }

    /// The strip's own divider: the app-level modes on one side, the
    /// regions' presets on the other.
    private var stripDivider: some View {
        Rectangle()
            .fill(Color.secondary.opacity(0.25))
            .frame(width: 1, height: 36)
    }

    /// The selected mode's story — the strip's own caption, the way the
    /// Android client's RoutingRow runs its hint under the tiles.
    private var routingHint: Text {
        if customRoutingEnabled {
            return Text("routing.hint.custom")
        }
        switch effectiveMode {
        case .disabled:
            return Text("routing.hint.disabled")
        case .global:
            return Text("routing.hint.subscription")
        default:
            let name = NSLocalizedString("region.\(effectiveMode.rawValue)", comment: "")
            return Text(
                String(format: NSLocalizedString("routing.hint.dontRoute", comment: ""), name)
            )
        }
    }

    private var customRoutingEnabled: Bool {
        ConnectionStore.current().customRouting.enabled
    }

    /// A "follow the subscription" pick without rules to follow is the
    /// plain everything mode — the config builder falls back the same way.
    private var effectiveMode: RoutingMode {
        (routingMode == .global && !subscriptionAvailable) ? .disabled : routingMode
    }

    /// The strip's one write: the store answers, the connect flow reads
    /// it fresh on the very next connect.
    private func pick(_ mode: RoutingMode) {
        routingMode = mode
        ConnectionStore.update { $0.routingMode = mode }
    }

    /// The two-letter region code as its own flag emoji, the regional
    /// indicators' own arithmetic.
    private static func flagEmoji(_ region: String) -> String {
        let scalars = region.uppercased().unicodeScalars.map {
            Unicode.Scalar(0x1F1E6 + ($0.value - 65))!
        }
        return String(String.UnicodeScalarView(scalars))
    }

    // MARK: - Spoof

    /// The spoof card, the connection card's own downstairs neighbour —
    /// where the Android client keeps the block too. The mode picker
    /// leads; the strings and the identity live beneath it, hidden while
    /// the spoof is off. Ported from the Android client's spoof block in
    /// `SettingsScreens.kt`.
    private var spoofCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            ChartHeader(icon: "theatermasks", title: "settings.spoof")

            Menu {
                ForEach(SpoofMode.allCases) { mode in
                    Button {
                        Haptics.poke()
                        spoofModeRaw = mode.rawValue
                    } label: {
                        if mode.rawValue == spoofModeRaw {
                            Label(
                                LocalizedStringKey(mode.localizationKey),
                                systemImage: "checkmark"
                            )
                        } else {
                            Text(LocalizedStringKey(mode.localizationKey))
                        }
                    }
                }
            } label: {
                rowLabel(
                    title: LocalizedStringKey(spoofMode.localizationKey),
                    subtitle: "spoof.client"
                )
            }

            if spoofMode != .off {
                // The strings' own doorway: the sheet below carries the
                // fields, the HWID toggle, and the identity's regenerate.
                // A whole-width tonal button — the app's own button
                // anatomy, the reinstall profile's twin — instead of a
                // bare list row, which read as a stray against the
                // picker above.
                Button {
                    Haptics.poke()
                    showSpoofEditor = true
                } label: {
                    Label("spoof.edit", systemImage: "square.and.pencil")
                        .font(.system(size: 14, weight: .medium))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Chumpy.surfaceContainerLow)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16)
        .chumpyCard()
    }

    private var spoofMode: SpoofMode {
        SpoofMode(rawValue: spoofModeRaw) ?? .happ
    }

    // MARK: - Tunnel

    private var tunnelCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            ChartHeader(icon: "shield.lefthalf.filled", title: "settings.tunnel")

            HStack {
                Text("settings.status")
                Spacer()
                Text(statusText)
                    .foregroundStyle(.secondary)
            }
            .font(.system(size: 15))

            Button(role: .destructive) {
                Haptics.poke()
                Task {
                    try? await appState.removeFromPreferences()
                    await appState.reload()
                }
            } label: {
                Label("settings.reinstallProfile", systemImage: "trash")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(Color.red)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color.red.opacity(0.10))
                    )
            }
            .buttonStyle(.plain)
        }
        .padding(16)
        .chumpyCard()
    }

    private func rowLabel(title: LocalizedStringKey, subtitle: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(subtitle)
                .font(.system(size: 12))
                .foregroundStyle(Color.secondary)
            HStack(spacing: 6) {
                Text(title)
                    .font(.system(size: 15))
                Spacer()
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Color.secondary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Chumpy.surfaceContainerLow)
        )
        .contentShape(Rectangle())
    }

    private var statusText: String {
        switch appState.status {
        case .connected: return NSLocalizedString("home.state.up", bundle: .main, comment: "")
        case .connecting, .reasserting:
            return NSLocalizedString("home.state.connecting", bundle: .main, comment: "")
        case .disconnecting:
            return NSLocalizedString("home.state.disconnecting", bundle: .main, comment: "")
        default: return NSLocalizedString("home.state.down", bundle: .main, comment: "")
        }
    }
}

/// The Interface settings page — the settings deck's first leaf, the
/// one the gear's corridor opens on: the colors card (the theme tiles,
/// the accent row with its hidden rainbow), the app icon row, the flag
/// style's toggle, and the haptic gate.
struct InterfaceView: View {
    /// The app's theme word, the ChumpyApp root reads it and hands the
    /// platform its color scheme: 0 — the system's own, 1 — always
    /// light, 2 — always dark.
    @AppStorage("themeMode") private var themeMode: Int = 0
    /// The accent's own word — the hex the root reads and the whole
    /// app wears. The picker writes it; the root's environment pick
    /// makes every `Color.accentColor` follow live.
    @AppStorage("accentHex") private var accentHex: String = ChumpyAccent.defaultHex
    /// Fixed/monochrome/rainbow; the rainbow is mono's long-press secret,
    /// exactly as the original client hides it.
    @AppStorage("accentKind") private var accentKind = ChumpyAccent.Kind.fixed.rawValue
    /// Twemoji's bundled flag faces rather than the platform's emoji font.
    @AppStorage("twemojiFlags") private var twemojiFlags = true
    /// A name's leading emoji riding its region icon as outlined
    /// stickers rather than staying title text.
    @AppStorage("emojiStickers") private var emojiStickers = true
    @Environment(\.colorScheme) private var colorScheme
    /// The haptic gate — every poke in the app answers to it.
    @AppStorage("hapticFeedback") private var hapticFeedback: Bool = true
    /// The icon the home screen wears now — the platform's own word,
    /// mirrored here so the picker's ring lands the moment the swap
    /// does. Nil is the icon the app was born with.
    @State private var currentIcon: String?
    /// The word the platform says when a swap refuses — kept here so
    /// the failure stops dying in silence: the ring must not move for a
    /// swap that never happened, and the reason deserves to be read.
    @State private var iconSwapError: String?
    /// The custom accent's own picking sheet — the swatch's tap opens
    /// it, the pick writes the accent.
    @State private var showCustomAccent = false

    /// The error alert's own presence — true while a refusal is being
    /// shown, clearing the word as the alert folds away.
    private var iconSwapErrorShown: Binding<Bool> {
        Binding(
            get: { iconSwapError != nil },
            set: { if !$0 { iconSwapError = nil } }
        )
    }

    var body: some View {
        EdgeScrollView(tag: "interface") {
            VStack(spacing: 12) {
                themeCard
                iconCard
                flagStyleCard
                stickerCard
                hapticsCard
            }
            .padding(.horizontal, 16)
            .padding(.top, chumpyContentTopPadding)
            .padding(.bottom, 104)
        }
        .onAppear {
            currentIcon = UIApplication.shared.alternateIconName
        }
        .alert(isPresented: iconSwapErrorShown) {
            Alert(
                title: Text("settings.icon.errorTitle"),
                message: Text(iconSwapError ?? "")
            )
        }
        .sheet(isPresented: $showCustomAccent) {
            CustomAccentSheet(accentHex: $accentHex, accentKind: $accentKind)
        }
    }

    // MARK: - Theme

    /// The theme card: three tiles — system, light, dark — the picked
    /// one wearing the accent, and the accent row under them — the
    /// original client's own Colors group, one pick under the other.
    private var themeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            ChartHeader(icon: "paintpalette", title: "settings.colors")

            HStack(spacing: 8) {
                themeTile(0, icon: "circle.lefthalf.filled", title: "settings.theme.system")
                themeTile(1, icon: "sun.max.fill", title: "settings.theme.light")
                themeTile(2, icon: "moon.fill", title: "settings.theme.dark")
            }

            accentRow
        }
        .padding(16)
        .chumpyCard()
        // The accent row bleeds to the card's own edges; the card's shape
        // owns the clip, so a half-scrolled swatch ends at the rounded
        // corner, not at a square seam inside it.
        .clipShape(ChumpyCardShape())
    }

    /// One theme tile: the icon over the word, the picked one wearing
    /// the accent's own tint and fill, the rest the quiet surface.
    private func themeTile(
        _ mode: Int,
        icon: String,
        title: LocalizedStringKey
    ) -> some View {
        let isPicked = themeMode == mode

        return Button {
            Haptics.poke()
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                themeMode = mode
            }
        } label: {
            VStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 17, weight: .medium))
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(isPicked ? Chumpy.accent : Color.secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(isPicked ? Chumpy.accent.opacity(0.12) : Chumpy.surfaceContainerLow)
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Accent

    /// The accent row, ported from the Android client's `AccentRow`: a
    /// run of round swatches — the seven rainbow hues plus the born sky —
    /// then the theme's own monochrome ink, and the custom one at the
    /// end, the paint roller over it. The pick's mark is the accent's own
    /// ring, a breath off the color; the custom swatch opens its own
    /// picking sheet, and a long press on monochrome selects the hidden
    /// rainbow, which no swatch ever marks.
    private var accentRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                ForEach(AccentPreset.allCases) { preset in
                    accentSwatch(
                        color: preset.color,
                        label: preset.titleKey,
                        isSelected: accentKind == ChumpyAccent.Kind.fixed.rawValue
                            && accentHex.caseInsensitiveCompare(preset.hex) == .orderedSame
                    ) {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                            accentHex = preset.hex
                            accentKind = ChumpyAccent.Kind.fixed.rawValue
                        }
                    }
                }
                // Monochrome is the theme's own ink — black in light,
                // white in dark. The rainbow has no visible swatch: a long
                // press here selects it, and no swatch wears a ring while it
                // runs — the Android client's hidden-Accent contract.
                accentSwatch(
                    color: colorScheme == .dark ? .white : .black,
                    label: "settings.accent.mono",
                    isSelected: accentKind == ChumpyAccent.Kind.mono.rawValue
                ) {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        accentKind = ChumpyAccent.Kind.mono.rawValue
                    }
                }
                .highPriorityGesture(
                    LongPressGesture(minimumDuration: 0.5).onEnded { _ in
                        Haptics.poke()
                        accentKind = ChumpyAccent.Kind.rainbow.rawValue
                    }
                )
                accentSwatch(
                    color: ChumpyAccent.color(hex: accentHex),
                    label: "settings.accent.custom",
                    isSelected: accentKind == ChumpyAccent.Kind.fixed.rawValue
                        && !AccentPreset.allCases.contains { preset in
                            accentHex.caseInsensitiveCompare(preset.hex) == .orderedSame
                        },
                    marksCustom: true
                ) {
                    showCustomAccent = true
                }
            }
            // The card's own 16pt insets ride as content padding: the row
            // itself spans the card edge to edge, so swatches run under the
            // card's rounded ends and only there get clipped — the half
            // swatch at the edge shows the row continues.
            .padding(.horizontal, 16)
            .padding(.vertical, 6)
        }
        .padding(.horizontal, -16)
    }

    /// One swatch: the 48pt color in a 60pt wrapper, the pick's ring a
    /// breath off it — never touching — while the color itself yields a
    /// little under the ring, so the marked swatch reads no bigger than
    /// its neighbors. The custom one wears the paint roller over its
    /// color, in the color's own opposite.
    private func accentSwatch(
        color: Color,
        label: LocalizedStringKey,
        isSelected: Bool,
        marksCustom: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button {
            Haptics.poke()
            action()
        } label: {
            ZStack {
                Circle()
                    .fill(color)
                    .frame(width: 48, height: 48)
                    .scaleEffect(isSelected ? 0.85 : 1)
                if marksCustom {
                    Image(systemName: "paintbrush.pointed.fill")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(ChumpyAccent.isLight(color) ? Color.black : Color.white)
                }
                if isSelected {
                    Circle()
                        .stroke(Chumpy.accent, lineWidth: 3)
                        .frame(width: 54, height: 54)
                }
            }
            .frame(width: 60, height: 60)
            .animation(.spring(response: 0.3, dampingFraction: 0.8), value: isSelected)
            .accessibilityLabel(Text(label))
        }
        .buttonStyle(.plain)
    }

    // MARK: - App icon

    /// The app icon card, the original client's own picker: the setting's
    /// header on top, the two faces the app wears on the home screen
    /// spread across the card's width beneath it, each named under its
    /// own preview — the Android client's own layout. A pick asks the
    /// platform to swap the icon; the platform answers with its own
    /// confirmation dialog, the one word iOS never lets an app skip.
    private var iconCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            ChartHeader(icon: "square.grid.2x2", title: "settings.appIcon")

            HStack(spacing: 12) {
                iconPreview(
                    name: nil,
                    preview: "icon-preview-chumpy",
                    title: "settings.icon.chumpy"
                )
                iconPreview(
                    name: "AppIconInverted",
                    preview: "icon-preview-inverted",
                    title: "settings.icon.inverted"
                )
            }
        }
        .padding(16)
        .chumpyCard()
    }

    /// One icon preview: the face cut to the home screen's own corner
    /// radius — a fifth of the side, the continuous curve the mask
    /// itself wears — the picked one ringed in the accent, its name
    /// spoken underneath. The platform does the swap; nil rides back to
    /// the icon the app was born with.
    private func iconPreview(name: String?, preview: String, title: LocalizedStringKey) -> some View {
        let isPicked = currentIcon == name
        let radius = 56 * 0.2237

        return Button {
            Haptics.poke()
            UIApplication.shared.setAlternateIconName(name) { error in
                // A refusal keeps the ring where it was and speaks its
                // reason instead — the old way swallowed the error and
                // moved the ring anyway, wearing a face the home screen
                // never put on.
                if let error {
                    iconSwapError = error.localizedDescription
                    return
                }
                withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                    currentIcon = UIApplication.shared.alternateIconName
                }
            }
        } label: {
            VStack(spacing: 8) {
                ZStack {
                    Image(preview)
                        .resizable()
                        .frame(width: 56, height: 56)
                        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
                        .scaleEffect(isPicked ? 0.9 : 1)
                        .shadow(color: .black.opacity(0.15), radius: 4, y: 2)
                    if isPicked {
                        RoundedRectangle(cornerRadius: radius + 3, style: .continuous)
                            .stroke(Chumpy.accent, lineWidth: 2)
                            .frame(width: 62, height: 62)
                    }
                }
                .frame(width: 64, height: 64)
                Text(title)
                    .font(.system(size: 12, weight: .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                    .foregroundStyle(isPicked ? Chumpy.accent : Color.secondary)
            }
            .frame(maxWidth: .infinity)
            .animation(.spring(response: 0.3, dampingFraction: 0.8), value: isPicked)
            .accessibilityLabel(Text(title))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Flag style

    /// The flag style's own card: no separate block header — the
    /// toggle's own name, the flag glyph beside it, speaks for the
    /// whole card the way the haptic gate's does. The one toggle
    /// trades Twemoji's bundled faces against the platform's own
    /// emoji font; no globe option rides along, the globe stays the
    /// fallback for names without a flag.
    private var flagStyleCard: some View {
        Toggle(isOn: Binding(
            get: { twemojiFlags },
            set: { enabled in
                Haptics.poke()
                twemojiFlags = enabled
            }
        )) {
            HStack(spacing: 6) {
                FlagView(flag: "🇯🇵", fontSize: 14)
                Text("settings.flagStyle.twemoji")
                    .font(.system(size: 14, weight: .medium))
            }
        }
        .tint(Chumpy.accent)
        .padding(16)
        .chumpyCard()
    }

    // MARK: - Emoji stickers

    /// The stickers' own card, the flag style's sibling: the one toggle
    /// decides whether a name's leading emoji ride its region icon as
    /// outlined stickers or stay plain title text. Ported from the
    /// Android client's own toggle, its hint and all.
    private var stickerCard: some View {
        Toggle(isOn: Binding(
            get: { emojiStickers },
            set: { enabled in
                Haptics.poke()
                emojiStickers = enabled
            }
        )) {
            VStack(alignment: .leading, spacing: 2) {
                Text("settings.emojiStickers")
                    .font(.system(size: 14, weight: .medium))
                Text("settings.emojiStickers.hint")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.secondary)
            }
        }
        .tint(Chumpy.accent)
        .padding(16)
        .chumpyCard()
    }

    // MARK: - Haptics

    /// The haptic gate's own card — the original client's own block,
    /// right under the interface's other words. The toggle's own name
    /// is the card's whole header — the icon beside the title word,
    /// the hint under it, cut exactly like the headed cards' own
    /// titles — no separate block header above.
    private var hapticsCard: some View {
        Toggle(isOn: Binding(
            get: { hapticFeedback },
            set: { enabled in
                // The poke runs before the gate flips: turning off
                // still feels the last poke, turning on stays silent.
                Haptics.poke()
                hapticFeedback = enabled
            }
        )) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Image(systemName: "hand.tap")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Color.accentColor)
                    Text("settings.haptics")
                        .font(.system(size: 14, weight: .medium))
                }
                Text("settings.haptics.hint")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.secondary)
            }
        }
        .tint(Chumpy.accent)
        .padding(16)
        .chumpyCard()
    }
}

/// The fixed accents, the Android client's own rainbow hues — the sky
/// among them, the app's born one. Monochrome and the hidden rainbow
/// live in the picker's own logic, not in this list.
private enum AccentPreset: String, CaseIterable, Identifiable {
    case red, orange, yellow, green, sky, blue, indigo, violet

    var id: String { rawValue }

    var hex: String {
        switch self {
        case .red: return "#D8625A"
        case .orange: return "#D8995A"
        case .yellow: return "#D8C75A"
        case .green: return "#5AD88E"
        case .sky: return "#6FACED"
        case .blue: return "#5A8AD8"
        case .indigo: return "#6B5AD8"
        case .violet: return "#B95AD8"
        }
    }

    var color: Color {
        ChumpyAccent.color(hex: hex)
    }

    /// The swatch's own name, spoken to accessibility — the Android
    /// client's content description.
    var titleKey: LocalizedStringKey {
        switch self {
        case .red: return "settings.accent.red"
        case .orange: return "settings.accent.orange"
        case .yellow: return "settings.accent.yellow"
        case .green: return "settings.accent.green"
        case .sky: return "settings.accent.sky"
        case .blue: return "settings.accent.blue"
        case .indigo: return "settings.accent.indigo"
        case .violet: return "settings.accent.violet"
        }
    }
}

/// The custom accent's own sheet: the platform's color picker over a
/// hex field — the wheel and the word, the Android dialog's two halves.
/// The pick writes the accent; cancel leaves everything as it was.
private struct CustomAccentSheet: View {
    @Binding var accentHex: String
    @Binding var accentKind: String
    @Environment(\.dismiss) private var dismiss
    @Environment(\.chumpyAccentInk) private var onAccent

    @State private var color: Color
    @State private var hexText: String

    init(accentHex: Binding<String>, accentKind: Binding<String>) {
        _accentHex = accentHex
        _accentKind = accentKind
        let initial = ChumpyAccent.color(hex: accentHex.wrappedValue)
        _color = State(initialValue: initial)
        _hexText = State(initialValue: initial.hexString)
    }

    var body: some View {
        VStack(spacing: 14) {
            Text("settings.accent.customTitle")
                .font(.system(size: 16, weight: .semibold))

            ColorPicker("", selection: $color, supportsOpacity: false)
                .labelsHidden()
                .frame(height: 44)

            VStack(alignment: .leading, spacing: 6) {
                Text("settings.accent.customHex")
                    .font(.system(size: 12))
                    .foregroundStyle(Color.secondary)
                TextField("#6FACED", text: $hexText)
                    .font(.system(size: 15, design: .monospaced))
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Chumpy.surfaceContainerLow)
                    )
            }

            HStack(spacing: 8) {
                Button {
                    Haptics.poke()
                    dismiss()
                } label: {
                    Text("common.cancel")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.primary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 40)
                        .background(Capsule().fill(Chumpy.secondaryContainer))
                }
                .buttonStyle(.plain)

                Button {
                    Haptics.poke()
                    accentHex = color.hexString
                    accentKind = ChumpyAccent.Kind.fixed.rawValue
                    dismiss()
                } label: {
                    Text("settings.accent.customPick")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(onAccent)
                        .frame(maxWidth: .infinity)
                        .frame(height: 40)
                        .background(Capsule().fill(Chumpy.accent))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(20)
        .onChange(of: color) { hexText = $0.hexString }
        .onChange(of: hexText) { text in
            if let picked = Color(hex: text) { color = picked }
        }
    }
}

/// The About page — the settings deck's last leaf, and the one the
/// gear lands on: the original client's own welcome hero turned
/// upright — the app's icon big at the top, its name under it, the
/// tagline under that — then the build's own numbers and the
/// project's two homes.
struct AboutView: View {
    var body: some View {
        EdgeScrollView(tag: "about") {
            VStack(alignment: .leading, spacing: 16) {
                hero
                    .padding(.bottom, 8)
                versionsCard
                linksCard
            }
            .padding(.horizontal, 16)
            // The hero's own sky: the mark stands well clear of the top
            // edge, the original client's own About spacing — the shell
            // hides this page's header title, so no title-sized pad.
            .padding(.top, chumpyHeaderHeight + 128)
            .padding(.bottom, 104)
        }
    }

    // MARK: - Hero

    /// The mark, the name, the one-liner — bare on the page, the way
    /// the original client's hero stands.
    private var hero: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(currentIconPreview)
                .resizable()
                .frame(width: 96, height: 96)
                .clipShape(RoundedRectangle(cornerRadius: 96 * 0.2237, style: .continuous))
                .shadow(color: .black.opacity(0.15), radius: 8, y: 4)
                .padding(.bottom, 12)
            Text("Chumpy")
                .font(.system(size: 34, weight: .bold))
            Text("settings.about.tagline")
                .font(.system(size: 16))
                .foregroundStyle(.secondary)
        }
    }

    /// The hero wears the icon the home screen currently wears.
    private var currentIconPreview: String {
        UIApplication.shared.alternateIconName == "AppIconInverted"
            ? "icon-preview-inverted"
            : "icon-preview-chumpy"
    }

    // MARK: - Versions

    /// The card's own hairline between rows — the M3 divider's quiet
    /// line, inset to the content's own width.
    private var cardDivider: some View {
        Rectangle()
            .fill(Color.primary.opacity(0.08))
            .frame(height: 0.5)
    }

    private var versionsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("settings.appVersion")
                Spacer()
                Text(appVersion)
                    .foregroundStyle(.secondary)
            }
            .font(.system(size: 15))
            cardDivider
            HStack {
                Text("settings.coreVersion")
                Spacer()
                Text(coreVersion)
                    .foregroundStyle(.secondary)
            }
            .font(.system(size: 15))
        }
        .padding(16)
        .chumpyCard()
    }

    /// The live core version, asked of the framework itself — a hardcoded
    /// string here once lied about the core after the swap to the cucx
    /// build (it kept saying "libXray-apple v26.3.27" over v26.10.31).
    private var coreVersion: String {
        (try? SwiftyXray.xrayVersion()) ?? "—"
    }

    private var appVersion: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString")
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion")
        return "\(short ?? "?") (\(build ?? "?"))"
    }

    // MARK: - The project's homes

    /// The project's two homes, the original client's own link rows:
    /// the title and the handle on the left, the brand's own glyph at
    /// the trailing edge — the row goes out, nothing unfolds here.
    private var linksCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            linkRow(
                title: "settings.about.telegram",
                handle: "t.me/ChumpyXray",
                icon: "brand-telegram",
                url: "https://t.me/ChumpyXray"
            )
            cardDivider
            linkRow(
                title: "settings.about.github",
                handle: "github.com/ChumpyXray/Chumpy",
                icon: "brand-github",
                url: "https://github.com/ChumpyXray/Chumpy"
            )
        }
        .padding(16)
        .chumpyCard()
    }

    private func linkRow(title: LocalizedStringKey, handle: String, icon: String, url: String) -> some View {
        Button {
            Haptics.poke()
            if let link = URL(string: url) { UIApplication.shared.open(link) }
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 15))
                        .foregroundStyle(.primary)
                    Text(handle)
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(icon)
                    .resizable()
                    .renderingMode(.template)
                    .frame(width: 22, height: 22)
                    .foregroundStyle(Chumpy.accent)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
