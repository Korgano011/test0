import CloudKit
import SwiftUI

/// One game session, laid out like the Figma screen. Each player taps on
/// their own device; the other device picks up the move within a few seconds.
struct GameView: View {
    var gameID: CKRecord.ID
    @State private var store = GameStore.shared
    @State private var showInvite = false
    @State private var renaming = false
    @State private var busy = false

    var body: some View {
        Group {
            if let game = store.game(gameID) {
                content(game)
            } else {
                Text("This game is no longer available.").styled(16).padding()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .backdrop()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let game = store.game(gameID), game.isLocal {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { renaming = true } label: {
                        Image(systemName: "pencil")
                    }
                    .accessibilityLabel("Rename players")
                }
            }
            if let game = store.game(gameID), game.isHost, !game.isLocal {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showInvite = true } label: {
                        Image(systemName: "envelope")
                    }
                    .accessibilityLabel("Invite by email")
                }
            }
        }
        .sheet(isPresented: $showInvite) { InviteView(gameID: gameID) }
        .sheet(isPresented: $renaming) {
            if let game = store.game(gameID) {
                LocalPlayersView(current: (game.xName, game.oName)) { x, o in
                    Task { await store.renameLocal(gameID, xName: x, oName: o) }
                }
            }
        }
        .task(id: gameID) {
            // Check for the other player's move while this screen is open.
            while !Task.isCancelled {
                await store.reload(gameID)
                try? await Task.sleep(for: .seconds(3))
            }
        }
    }

    private func content(_ game: Game) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                EyebrowRow(leading: "Round \(game.round)", trailing: "2 Players")
                    .padding(.top, 24)

                TitleText()
                    .padding(.top, 14)

                BoardView(board: game.board, winningLine: winningLine(game),
                          canPlay: game.isMyTurn && !busy) { index in
                    Task {
                        busy = true
                        await store.play(index, in: gameID)
                        busy = false
                    }
                }
                .padding(.top, 24)
                .sensoryFeedback(.impact, trigger: game.board.filter { $0 != "." }.count)

                legend(game)
                    .padding(.top, 28)

                Text(game.statusLine)
                    .styled(22, weight: .bold)
                    .padding(.top, 28)
                    .contentTransition(.opacity)
                    .animation(.default, value: game.statusLine)

                Text(scoreLine(game))
                    .styled(13, role: .label)
                    .padding(.top, 6)

                if game.result != nil {
                    Button("Play Again") { Task { await store.rematch(gameID) } }
                        .buttonStyle(InkButtonStyle())
                        .padding(.top, 24)
                } else if !game.opponentJoined && game.isHost && !game.isLocal {
                    Button("Invite by Email") { showInvite = true }
                        .buttonStyle(InkButtonStyle())
                        .padding(.top, 24)
                }

                if let message = store.message {
                    Text(message)
                        .styled(13, role: .label)
                        .padding(.top, 16)
                        .onTapGesture { store.message = nil }
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
    }

    /// "[X] Player 1   [O] Player 2      Three in a row wins."
    private func legend(_ game: Game) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 0) {
                legendItems(game)
                Spacer(minLength: 12)
                Text("Three in a row wins.").styled(13, role: .label).lineLimit(1)
            }
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 0) { legendItems(game) }
                Text("Three in a row wins.").styled(13, role: .label)
            }
        }
    }

    @ViewBuilder
    private func legendItems(_ game: Game) -> some View {
        if game.isLocal {
            // Tap a name to rename.
            Button { renaming = true } label: {
                HStack(spacing: 0) {
                    player(mark: "X", name: game.xName, active: game.result == nil && game.turn == "X")
                    player(mark: "O", name: game.oName, active: game.result == nil && game.turn == "O")
                        .padding(.leading, 18)
                }
            }
            .buttonStyle(.plain)
            .accessibilityHint("Rename players")
        } else {
            remoteLegendItems(game)
        }
    }

    @ViewBuilder
    private func remoteLegendItems(_ game: Game) -> some View {
        player(mark: "X", name: game.isHost ? "You" : game.xName,
               active: game.result == nil && game.turn == "X" && game.opponentJoined)
        player(mark: "O", name: game.isHost ? (game.oName.isEmpty ? "Waiting…" : game.oName) : "You",
               active: game.result == nil && game.turn == "O" && game.opponentJoined)
            .padding(.leading, 18)
    }

    private func player(mark: String, name: String, active: Bool) -> some View {
        HStack(spacing: 10) {
            MarkChip(mark: mark)
                .overlay(
                    RoundedRectangle(cornerRadius: 9)
                        .stroke(.tint, lineWidth: active ? 2 : 0)
                        .padding(-3)
                )
            Text(name).styled(15, weight: .medium).lineLimit(1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(mark): \(name)\(active ? ", playing now" : "")")
    }

    private func scoreLine(_ game: Game) -> String {
        if game.isLocal {
            return "\(game.xName) \(game.xWins)  ·  \(game.oName) \(game.oWins)  ·  Draws \(game.draws)"
        }
        let mine = game.isHost ? game.xWins : game.oWins
        let theirs = game.isHost ? game.oWins : game.xWins
        return "You \(mine)  ·  \(game.opponentJoined ? game.opponentName : "Friend") \(theirs)  ·  Draws \(game.draws)"
    }

    private func winningLine(_ game: Game) -> [Int] {
        if case .win(_, let line) = game.result { return line }
        return []
    }
}
