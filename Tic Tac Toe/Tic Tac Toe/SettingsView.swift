import SwiftUI

/// Player name, background color and font.
struct SettingsView: View {
    var firstLaunch = false
    @AppStorage(SettingsKey.playerName) private var playerName = ""
    @AppStorage(SettingsKey.backdrop) private var backdropRaw = Backdrop.linen.rawValue
    @AppStorage(SettingsKey.font) private var fontRaw = GameFont.system.rawValue
    @State private var nameDraft = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Your name", text: $nameDraft)
                        .textContentType(.givenName)
                        .submitLabel(.done)
                        .onSubmit(save)
                } header: {
                    Text("Your name").styled(13)
                } footer: {
                    Text("Your friend sees this name in your games.")
                }
                .cardRow()

                Section {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 64))], spacing: 14) {
                        ForEach(Backdrop.allCases) { b in
                            Button { backdropRaw = b.rawValue } label: {
                                VStack(spacing: 6) {
                                    Circle()
                                        .fill(b.color)
                                        .frame(width: 48, height: 48)
                                        .overlay(Circle().stroke(Color.gray.opacity(0.4), lineWidth: 1))
                                        .overlay(
                                            Circle().stroke(.tint, lineWidth: backdropRaw == b.rawValue ? 4 : 0)
                                                .padding(-5)
                                        )
                                    Text(b.name).font(.caption)
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(backdropRaw == b.rawValue ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 8)
                } header: {
                    Text("Background").styled(13)
                }
                .cardRow()

                Section {
                    ForEach(GameFont.allCases) { f in
                        Button { fontRaw = f.rawValue } label: {
                            HStack {
                                Text(f.name).font(f.font(20, weight: .semibold))
                                Spacer()
                                if fontRaw == f.rawValue {
                                    Image(systemName: "checkmark").foregroundStyle(.tint)
                                }
                            }
                        }
                    }
                } header: {
                    Text("Font").styled(13)
                }
                .cardRow()
            }
            .backdrop()
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(firstLaunch ? "Welcome" : "Settings").styled(18)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: save)
                        .disabled(nameDraft.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
        .themedTint()
        .interactiveDismissDisabled(firstLaunch)
        .onAppear { nameDraft = playerName }
    }

    private func save() {
        let name = nameDraft.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        playerName = name
        dismiss()
    }
}

#Preview {
    SettingsView()
}
