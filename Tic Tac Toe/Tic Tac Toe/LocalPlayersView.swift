import SwiftUI

/// Asks for both players' names before a game on this device. X starts
/// filled in with your name from Settings; O remembers the last friend
/// who played here. Also used to rename players during a game.
struct LocalPlayersView: View {
    /// The current names when renaming during a game; nil for a new game.
    var current: (x: String, o: String)? = nil
    /// Called with (X name, O name) when the players tap Start or Save.
    var onStart: (String, String) -> Void

    @AppStorage(SettingsKey.playerName) private var playerName = ""
    @AppStorage(SettingsKey.lastLocalOpponent) private var lastOpponent = ""
    @State private var xDraft = ""
    @State private var oDraft = ""
    @FocusState private var focus: Mark?
    @Environment(\.dismiss) private var dismiss

    private enum Mark { case x, o }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    nameField(mark: "X", placeholder: "Player 1", text: $xDraft, field: .x)
                    nameField(mark: "O", placeholder: "Player 2", text: $oDraft, field: .o)
                } header: {
                    Text("Who's playing?").styled(13)
                } footer: {
                    Text(current != nil
                         ? "Wins and the board stay the same."
                         : "Take turns tapping on this \(UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone"). Leave a name blank to use Player 1 or Player 2.")
                }
                .cardRow()
            }
            .backdrop()
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(current != nil ? "Players" : "Play on This Device").styled(18)
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(current != nil ? "Save" : "Start", action: start)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
        .themedTint()
        .onAppear {
            if let current {
                xDraft = current.x
                oDraft = current.o
                focus = .x
            } else {
                xDraft = playerName
                oDraft = lastOpponent
                focus = xDraft.isEmpty ? .x : .o
            }
        }
    }

    private func nameField(mark: String, placeholder: String,
                           text: Binding<String>, field: Mark) -> some View {
        HStack(spacing: 12) {
            MarkChip(mark: mark)
            TextField(placeholder, text: text)
                .textContentType(.givenName)
                .focused($focus, equals: field)
                .submitLabel(field == .x ? .next : .go)
                .onSubmit { if field == .x { focus = .o } else { start() } }
        }
    }

    private func start() {
        let x = clean(xDraft, or: "Player 1")
        var o = clean(oDraft, or: "Player 2")
        // Two players with the same name would make "Sam won!" ambiguous.
        if o.caseInsensitiveCompare(x) == .orderedSame { o += " 2" }
        if !oDraft.trimmingCharacters(in: .whitespaces).isEmpty { lastOpponent = o }
        dismiss()
        onStart(x, o)
    }

    private func clean(_ s: String, or fallback: String) -> String {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? fallback : String(t.prefix(20))
    }
}

#Preview {
    LocalPlayersView { _, _ in }
}
