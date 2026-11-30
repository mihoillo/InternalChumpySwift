import SwiftUI
import UIKit
import ChumpyCore

/// The custom routing editor — the tile strip's own doorway sheet, the
/// Android client's CustomRoutingActivity in the subscriptions chooser's
/// own clothes. The staged lists, their order, and the geodata sources
/// are one live draft: every change writes straight through the same
/// ConnectionStore the connect flow reads. Ported minus the Android
/// activity's imported-database half — the URL sources below cover the
/// same need through the download path the panel's own databases ride.
struct CustomRoutingSheet: View {
    @Environment(\.dismiss) private var dismiss

    @State private var value = CustomRouting()
    @State private var blockedText = ""
    @State private var directText = ""
    @State private var proxyText = ""
    /// The draft waits for its load; the fields' first fill must not
    /// count as a user edit.
    @State private var loaded = false

    /// The geodata presets the Android editor's strip carries.
    private static let presets: [(name: String, geosite: String, geoip: String)] = [
        (
            "v2fly/domain-list-community",
            "https://github.com/v2fly/domain-list-community/releases/latest/download/dlc.dat",
            ""
        ),
        (
            "Chocolate4U/Iran-v2ray-rules",
            "https://raw.githubusercontent.com/Chocolate4U/Iran-v2ray-rules/release/geosite.dat",
            "https://raw.githubusercontent.com/Chocolate4U/Iran-v2ray-rules/release/geoip.dat"
        ),
        (
            "runetfreedom/russia-v2ray-rules-dat",
            "https://raw.githubusercontent.com/runetfreedom/russia-v2ray-rules-dat/release/geosite.dat",
            "https://raw.githubusercontent.com/runetfreedom/russia-v2ray-rules-dat/release/geoip.dat"
        ),
    ]

    var body: some View {
        NavHost {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if loaded {
                        // The sheet's one doorway: off, the preset regional
                        // routing stands and the rules below are preparation;
                        // on, the stages replace the presets entirely.
                        VStack(alignment: .leading, spacing: 8) {
                            Toggle(
                                isOn: Binding(
                                    get: { value.enabled },
                                    set: { enabled in
                                        value.enabled = enabled
                                        persist()
                                    }
                                )
                            ) {
                                Text("customRouting.enabled")
                            }
                            .tint(Chumpy.accent)
                            Text(value.enabled ? "routing.hint.custom" : "customRouting.off")
                                .font(.system(size: 12))
                                .foregroundStyle(Color.secondary)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .chumpyCard()

                        stageOrderCard
                        stageCard("customRouting.target.blocked", text: $blockedText) { value.blocked = $0 }
                        stageCard("customRouting.target.direct", text: $directText) { value.direct = $0 }
                        stageCard("customRouting.target.proxy", text: $proxyText) { value.proxy = $0 }
                        sourcesCard
                    }
                }
                .padding(16)
                .padding(.bottom, 24)
            }
            .navigationTitle("routing.custom")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("common.done") { dismiss() }
                }
            }
            .onAppear {
                guard !loaded else { return }
                value = ConnectionStore.current().customRouting
                blockedText = value.blocked.joined(separator: "\n")
                directText = value.direct.joined(separator: "\n")
                proxyText = value.proxy.joined(separator: "\n")
                loaded = true
            }
            .onAppear {
                // The editor's own ground under the text: the system view's
                // opaque background gives way to the card's fill.
                UITextView.appearance().backgroundColor = .clear
            }
        }
    }

    // MARK: - Stage order

    /// The stages' order: each row its name and the two square buttons
    /// that move it — the disabled direction untouchable, like the
    /// Android editor's own move rows.
    private var stageOrderCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("customRouting.order")
                .font(.system(size: 15, weight: .medium))
            Text("customRouting.lastStageFallback")
                .font(.system(size: 12))
                .foregroundStyle(Color.secondary)

            ForEach(Array(value.stageOrder.enumerated()), id: \.element) { index, stage in
                HStack {
                    Text(LocalizedStringKey(stage.localizationKey))
                        .font(.system(size: 15))
                    Spacer()
                    Button {
                        Haptics.poke()
                        moveStage(at: index, by: -1)
                    } label: {
                        Image(systemName: "chevron.up")
                            .font(.system(size: 15, weight: .medium))
                            .frame(width: 36, height: 36)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(Chumpy.surfaceContainerLow)
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(index == 0)
                    Button {
                        Haptics.poke()
                        moveStage(at: index, by: 1)
                    } label: {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 15, weight: .medium))
                            .frame(width: 36, height: 36)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(Chumpy.surfaceContainerLow)
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(index == value.stageOrder.count - 1)
                }
                if index < value.stageOrder.count - 1 {
                    Rectangle()
                        .fill(Color.secondary.opacity(0.15))
                        .frame(height: 1)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .chumpyCard()
    }

    private func moveStage(at index: Int, by offset: Int) {
        let target = index + offset
        guard value.stageOrder.indices.contains(target) else { return }
        value.stageOrder.swapAt(index, target)
        persist()
    }

    // MARK: - Stage lists

    /// One stage's own list: the label on top, the multi-line editor the
    /// entries ride in — one rule per line, blank lines dropped, doubles
    /// folded, every keystroke straight into the store.
    private func stageCard(
        _ label: LocalizedStringKey, text: Binding<String>,
        commit: @escaping ([String]) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.system(size: 15, weight: .medium))
            TextEditor(text: text)
                .font(.system(size: 15))
                .frame(minHeight: 88)
                .padding(6)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Chumpy.surfaceContainerLow)
                )
                .onChange(of: text.wrappedValue) { edited in
                    guard loaded else { return }
                    commit(Self.entries(edited))
                    persist()
                }
            Text("customRouting.entriesPlaceholder")
                .font(.system(size: 12))
                .foregroundStyle(Color.secondary)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .chumpyCard()
    }

    /// One rule per line: trimmed, blank-dropped, order-keeping distinct.
    private static func entries(_ raw: String) -> [String] {
        var seen: Set<String> = []
        return raw
            .split(separator: "\n", omittingEmptySubsequences: true)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    // MARK: - Geodata sources

    /// The geodata source: the presets strip, then the two URLs the
    /// strip fills in. A hand-edited URL matching no preset leaves the
    /// strip with nothing picked.
    private var sourcesCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("customRouting.sources")
                .font(.system(size: 15, weight: .medium))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Array(Self.presets.enumerated()), id: \.offset) { _, preset in
                        let picked = value.geositeUrl == preset.geosite && value.geoipUrl == preset.geoip
                        Button {
                            Haptics.poke()
                            value.geositeUrl = preset.geosite
                            value.geoipUrl = preset.geoip
                            persist()
                        } label: {
                            Text(preset.name)
                                .font(.system(size: 13))
                                .lineLimit(1)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(picked ? Chumpy.accent.opacity(0.18) : Chumpy.surfaceContainerLow)
                                )
                                .foregroundStyle(picked ? Chumpy.accent : Color.primary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            urlField("customRouting.geositeUrl", text: Binding(
                get: { value.geositeUrl },
                set: { url in
                    value.geositeUrl = url
                    persist()
                }
            ))
            urlField("customRouting.geoipUrl", text: Binding(
                get: { value.geoipUrl },
                set: { url in
                    value.geoipUrl = url
                    persist()
                }
            ))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .chumpyCard()
    }

    private func urlField(_ label: LocalizedStringKey, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(Color.secondary)
            TextField("https://…", text: text)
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

    // MARK: - Persistence

    /// Every change is a save: the draft lives in the store the connect
    /// flow reads, no separate confirm to forget.
    private func persist() {
        ConnectionStore.update { settings in
            settings.customRouting = value
        }
    }
}

private extension CustomRouteStage {
    /// Key used to localize the stage's name (en: "Blocked" …).
    var localizationKey: String {
        switch self {
        case .blocked: return "customRouting.target.blocked"
        case .direct: return "customRouting.target.direct"
        case .proxy: return "customRouting.target.proxy"
        }
    }
}
