import SwiftUI
import ChumpyCore

/// The spoof strings' own editor — the sheet the spoofer card's edit row
/// opens, the strings' doorway the Android client's "Edit spoof strings"
/// disclosure kept. The seven fields, the HWID toggle, and the identity's
/// regenerate, all writing straight to the shared defaults they read from:
/// blank keeps the default, the placeholder spells it.
struct SpoofEditorSheet: View {
    @Environment(\.dismiss) private var dismiss

    // The same storage the fetch reads — every keystroke is live.
    @AppStorage(
        ChumpyConstant.Keys.spoofMode,
        store: ChumpyConstant.sharedDefaults
    ) private var spoofModeRaw = SpoofMode.happ.rawValue
    @AppStorage(
        ChumpyConstant.Keys.happAppVersion,
        store: ChumpyConstant.sharedDefaults
    ) private var happAppVersion = ""
    @AppStorage(
        ChumpyConstant.Keys.incyAppVersion,
        store: ChumpyConstant.sharedDefaults
    ) private var incyAppVersion = ""
    @AppStorage(
        ChumpyConstant.Keys.happLocale,
        store: ChumpyConstant.sharedDefaults
    ) private var happLocale = ""
    @AppStorage(
        ChumpyConstant.Keys.happOs,
        store: ChumpyConstant.sharedDefaults
    ) private var happOs = ""
    @AppStorage(
        ChumpyConstant.Keys.happOsVersion,
        store: ChumpyConstant.sharedDefaults
    ) private var happOsVersion = ""
    @AppStorage(
        ChumpyConstant.Keys.happDeviceModel,
        store: ChumpyConstant.sharedDefaults
    ) private var happDeviceModel = ""
    @AppStorage(
        ChumpyConstant.Keys.happUserId,
        store: ChumpyConstant.sharedDefaults
    ) private var happUserId = ""
    @AppStorage(
        ChumpyConstant.Keys.happHwid,
        store: ChumpyConstant.sharedDefaults
    ) private var happHwid = ""
    @AppStorage(
        ChumpyConstant.Keys.happSendHwid,
        store: ChumpyConstant.sharedDefaults
    ) private var happSendHwid = true
    /// The regenerate confirmation's own flag.
    @State private var regeneratePending = false

    private var spoofMode: SpoofMode {
        SpoofMode(rawValue: spoofModeRaw) ?? .happ
    }

    var body: some View {
        NavHost {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    field(
                        "spoof.appVersion",
                        text: appVersionBinding,
                        placeholder: spoofMode == .incy
                            ? HappSpoof.defaultIncyAppVersion
                            : HappSpoof.defaultAppVersion
                    )
                    field("spoof.locale", text: $happLocale, placeholder: HappSpoof.defaultLocale)
                    field("spoof.os", text: $happOs, placeholder: HappSpoof.defaultOS)
                    field(
                        "spoof.osVersion",
                        text: $happOsVersion,
                        placeholder: HappSpoof.defaultOsVersion()
                    )
                    field(
                        "spoof.deviceModel",
                        text: $happDeviceModel,
                        placeholder: HappSpoof.defaultDeviceModel()
                    )
                    field("spoof.userId", text: $happUserId, placeholder: "10000000000000000000")
                    field("spoof.hwid", text: $happHwid, placeholder: "0123456789abcdef")

                    Toggle(isOn: $happSendHwid) {
                        Text("spoof.sendHwid")
                    }
                    .tint(Chumpy.accent)

                    Button(role: .destructive) {
                        Haptics.poke()
                        regeneratePending = true
                    } label: {
                        Label("spoof.regenerate", systemImage: "wand.and.rays")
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
                    .confirmationDialog(
                        "spoof.regenerate.title",
                        isPresented: $regeneratePending,
                        titleVisibility: .visible
                    ) {
                        Button("spoof.regenerate.confirm", role: .destructive) {
                            happUserId = HappSpoof.randomUserId()
                            happHwid = HappSpoof.randomHwid()
                        }
                    } message: {
                        Text("spoof.regenerate.text")
                    }
                }
                .padding(16)
                .padding(.bottom, 24)
            }
            .navigationTitle("spoof.edit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("common.cancel") { dismiss() }
                }
            }
        }
    }

    /// The app-version field edits whichever client the current mode
    /// claims — the two pinned versions live apart, like the Android
    /// client's single field over the two settings.
    private var appVersionBinding: Binding<String> {
        Binding(
            get: { spoofMode == .incy ? incyAppVersion : happAppVersion },
            set: { value in
                if spoofMode == .incy { incyAppVersion = value } else { happAppVersion = value }
            }
        )
    }

    /// One labelled string field — the settings page's own test-URL shape,
    /// placeholder spelling the effective default.
    private func field(
        _ label: LocalizedStringKey, text: Binding<String>, placeholder: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label)
                .font(.system(size: 12))
                .foregroundStyle(Color.secondary)
            TextField(placeholder, text: text)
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
}
