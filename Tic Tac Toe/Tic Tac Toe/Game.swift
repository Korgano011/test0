import CloudKit

/// One game session between two players, stored as a CloudKit record.
/// The player who starts the game is X and owns the record; the invited
/// friend is O and sees it through the shared database.
struct Game: Identifiable {
    static let recordType = "Game"

    var record: CKRecord
    /// True when this device's player created the game (plays X).
    var isHost: Bool

    var id: CKRecord.ID { record.recordID }

    /// Zone name for games two people play on one device. These records are
    /// never sent to iCloud; GameStore keeps them in a file on the device.
    static let localZoneName = "OnThisDevice"
    /// True for a pass-and-play game on this device: both players tap here.
    var isLocal: Bool { record.recordID.zoneID.zoneName == Game.localZoneName }

    // MARK: Stored fields

    /// Nine characters, "X", "O" or "." for empty, row by row.
    var board: [Character] {
        get {
            let s = record["board"] as? String ?? ""
            return s.count == 9 ? Array(s) : Array(repeating: ".", count: 9)
        }
        nonmutating set { record["board"] = String(newValue) }
    }
    var turn: String {
        get { record["turn"] as? String ?? "X" }
        nonmutating set { record["turn"] = newValue }
    }
    var xName: String {
        get { record["xName"] as? String ?? "" }
        nonmutating set { record["xName"] = newValue }
    }
    var oName: String {
        get { record["oName"] as? String ?? "" }
        nonmutating set { record["oName"] = newValue }
    }
    var round: Int {
        get { record["round"] as? Int ?? 1 }
        nonmutating set { record["round"] = newValue }
    }
    var xWins: Int {
        get { record["xWins"] as? Int ?? 0 }
        nonmutating set { record["xWins"] = newValue }
    }
    var oWins: Int {
        get { record["oWins"] as? Int ?? 0 }
        nonmutating set { record["oWins"] = newValue }
    }
    var draws: Int {
        get { record["draws"] as? Int ?? 0 }
        nonmutating set { record["draws"] = newValue }
    }
    var updated: Date {
        record.modificationDate ?? record["localUpdated"] as? Date ?? record.creationDate ?? .distantPast
    }

    // MARK: Derived

    /// On one device, whoever's turn it is plays.
    var myMark: String { isLocal ? turn : (isHost ? "X" : "O") }
    func name(of mark: String) -> String { mark == "X" ? xName : oName }
    var opponentName: String {
        let n = isHost ? oName : xName
        return n.isEmpty ? (isHost ? "Waiting for friend" : "Friend") : n
    }
    var opponentJoined: Bool { !oName.isEmpty }
    var isShared: Bool { record.share != nil }
    var result: GameResult? { GameRules.result(of: board) }
    var isMyTurn: Bool { result == nil && (isLocal || (turn == myMark && opponentJoined)) }

    var statusLine: String {
        if isLocal {
            switch result {
            case .win(let mark, _): return "\(name(of: mark)) won!"
            case .draw: return "It's a draw"
            case nil: return "\(name(of: turn))'s turn"
            }
        }
        return switch result {
        case .win(let mark, _): mark == myMark ? "You won!" : "\(opponentName) won"
        case .draw: "It's a draw"
        case nil:
            if !opponentJoined { isHost ? "Invite a friend to play" : "Waiting to start" }
            else if isMyTurn { "Your turn" }
            else { "\(opponentName)'s turn" }
        }
    }

    /// Title for the game list: who's playing.
    var title: String { isLocal ? "\(xName) vs \(oName)" : "vs \(opponentName)" }

    // MARK: Changes

    static func new(in zone: CKRecordZone.ID, hostName: String) -> CKRecord {
        let record = CKRecord(recordType: recordType, recordID: CKRecord.ID(zoneID: zone))
        record["board"] = "........."
        record["turn"] = "X"
        record["xName"] = hostName
        record["oName"] = ""
        record["round"] = 1
        record["xWins"] = 0
        record["oWins"] = 0
        record["draws"] = 0
        return record
    }

    /// A game two people play by passing this device back and forth.
    static func newLocal(xName: String, oName: String) -> CKRecord {
        let zone = CKRecordZone.ID(zoneName: localZoneName, ownerName: CKCurrentUserDefaultName)
        let record = new(in: zone, hostName: xName)
        record["oName"] = oName
        record["localUpdated"] = Date()
        return record
    }

    /// Places the current player's mark. Returns false if the move isn't allowed.
    func place(at index: Int) -> Bool {
        guard isMyTurn, board.indices.contains(index), board[index] == "." else { return false }
        var b = board
        b[index] = Character(myMark)
        board = b
        switch GameRules.result(of: b) {
        case .win(let mark, _):
            if mark == "X" { xWins += 1 } else { oWins += 1 }
        case .draw:
            draws += 1
        case nil:
            turn = myMark == "X" ? "O" : "X"
        }
        return true
    }

    /// Clears the board for another round; the starting player alternates.
    func startNextRound() {
        round += 1
        board = Array(repeating: ".", count: 9)
        turn = round.isMultiple(of: 2) ? "O" : "X"
    }
}

enum GameResult: Equatable {
    case win(String, [Int])
    case draw
}

enum GameRules {
    static let lines = [
        [0, 1, 2], [3, 4, 5], [6, 7, 8],
        [0, 3, 6], [1, 4, 7], [2, 5, 8],
        [0, 4, 8], [2, 4, 6],
    ]

    static func result(of board: [Character]) -> GameResult? {
        for line in lines {
            let a = board[line[0]]
            if a != ".", a == board[line[1]], a == board[line[2]] {
                return .win(String(a), line)
            }
        }
        return board.contains(".") ? nil : .draw
    }
}
