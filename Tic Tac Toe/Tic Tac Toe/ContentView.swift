import CloudKit
import SwiftUI

/// Home screen in the Figma layout: every game session you're in, newest first.
struct ContentView: View {
    @State private var store = GameStore.shared
    @State private var path: [CKRecord.ID] = []
    @State private var showSettings = false
    @State private var inviteGameID: CKRecord.ID?
    @State private var creating = false
    @State private var problem: String?
    @State private var choosingKind = false
    @State private var namingPlayers = false
    @Environment(\.openURL) private var openURL
    @AppStorage(SettingsKey.playerName) private var playerName = ""
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    EyebrowRow(leading: "Phone Invitation", trailing: "2 Players")
                        .padding(.top, 24)
                    TitleText()
                        .padding(.top, 14)

                    if store.games.isEmpty {
                        emptyState
                    } else {
                        gameList
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 32)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .refreshable { await store.refresh() }
            .backdrop()
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showSettings = true } label: {
                        Image(systemName: "paintpalette")
                    }
                    .accessibilityLabel("Settings")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { choosingKind = true } label: {
                        Image(systemName: "plus")
                    }
                    .disabled(creating)
                    .accessibilityLabel("New game")
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: CKRecord.ID.self) { id in
                GameView(gameID: id)
            }
        }
        .themedTint()
        .sheet(isPresented: $showSettings) { SettingsView() }
        .sheet(isPresented: needsName) { SettingsView(firstLaunch: true) }
        .sheet(item: $inviteGameID) { id in InviteView(gameID: id) }
        .sheet(isPresented: $namingPlayers) {
            LocalPlayersView { x, o in
                path = [store.newLocalGame(xName: x, oName: o).id]
            }
        }
        .confirmationDialog("New Game", isPresented: $choosingKind) {
            Button("Invite a Friend") { Task { await newGame() } }
            Button("Play on This Device") { namingPlayers = true }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Play a friend on their own iPhone or iPad, or take turns on this one.")
        }
        .alert(store.iCloudAvailable ? "Couldn't Start a Game" : "Sign In to iCloud",
               isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            if !store.iCloudAvailable {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
            }
            Button("Play on This Device") { namingPlayers = true }
            Button("OK", role: .cancel) {}
        } message: {
            Text(problem ?? "")
        }
        .task { await store.refresh() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await store.refresh() } }
        }
        .onChange(of: store.openGameID) { _, id in
            guard let id else { return }
            path = [id]
            store.openGameID = nil
        }
    }

    /// Asks for the player's name the first time the app opens.
    private var needsName: Binding<Bool> {
        Binding(get: { playerName.isEmpty && !showSettings }, set: { _ in })
    }

    /// Before any games exist the screen matches the Figma frame: an empty
    /// board, the player legend, and a button to start.
    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 0) {
            BoardView(board: Array(repeating: ".", count: 9))
                .allowsHitTesting(false)
                .padding(.top, 24)

            HStack(spacing: 0) {
                legendItem("X", "Player 1")
                legendItem("O", "Player 2").padding(.leading, 18)
                Spacer(minLength: 12)
                Text("Three in a row wins.").styled(13, role: .label).lineLimit(1)
            }
            .padding(.top, 28)

            if let message = store.message {
                Text(message).styled(13, role: .label).padding(.top, 20)
            } else if store.isLoading {
                ProgressView().padding(.top, 20)
            }

            Button("New Game") { choosingKind = true }
                .buttonStyle(InkButtonStyle())
                .disabled(creating)
                .padding(.top, 28)
        }
    }

    private var gameList: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let message = store.message {
                Text(message).styled(13, role: .label)
            }
            ForEach(store.games) { game in
                NavigationLink(value: game.id) { GameRow(game: game) }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button(game.isHost || game.isLocal ? "Delete Game" : "Leave Game", role: .destructive) {
                            Task { await store.remove(game.id) }
                        }
                    }
            }
            Button("New Game") { choosingKind = true }
                .buttonStyle(InkButtonStyle())
                .disabled(creating)
                .padding(.top, 12)
        }
        .padding(.top, 24)
    }

    private func legendItem(_ mark: String, _ name: String) -> some View {
        HStack(spacing: 10) {
            MarkChip(mark: mark)
            Text(name).styled(15, weight: .medium).lineLimit(1)
        }
    }

    private func newGame() async {
        creating = true
        defer { creating = false }
        if let game = await store.newGame() {
            path = [game.id]
            inviteGameID = game.id
        } else if !store.iCloudAvailable {
            // Without this the tap looks like it did nothing: the same
            // sign-in note was already on screen.
            problem = "Games are shared through iCloud so your friend can play on their own device. Sign in to iCloud in the Settings app, then tap New Game again. Or take turns on this device instead."
        } else {
            problem = store.message ?? "Something went wrong. Please try again."
        }
    }
}

extension CKRecord.ID: @retroactive Identifiable {
    public var id: String { "\(zoneID.ownerName)/\(zoneID.zoneName)/\(recordName)" }
}

/// One game in the list: a mini board, who it's against, and whose turn it is.
struct GameRow: View {
    var game: Game

    var body: some View {
        HStack(spacing: 14) {
            BoardView(board: game.board)
                .frame(width: 58, height: 58)
                .allowsHitTesting(false)
            VStack(alignment: .leading, spacing: 4) {
                Text(game.title)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Color.ink)
                Text(game.statusLine)
                    .font(.system(size: 14, weight: game.isMyTurn ? .semibold : .regular))
                    .foregroundStyle(game.isMyTurn ? Color.xGreen : Color.labelInk)
            }
            Spacer()
            Text(score)
                .font(.system(size: 13, weight: .medium).monospacedDigit())
                .foregroundStyle(Color.labelInk)
            Image(systemName: "chevron.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.labelInk)
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.cellWhite)
                .strokeBorder(Color.gridLine.opacity(0.15), lineWidth: 1)
        )
        .contentShape(Rectangle())
    }

    private var score: String {
        if game.isLocal { return "\(game.xWins) – \(game.oWins)" }
        let mine = game.isHost ? game.xWins : game.oWins
        let theirs = game.isHost ? game.oWins : game.xWins
        return "\(mine) – \(theirs)"
    }
}

#Preview {
    ContentView()
}
