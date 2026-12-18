import CloudKit
import Observation
import SwiftUI

/// Keeps games in iCloud (CloudKit) so two players on separate devices share
/// one board. The host's games live in their private database; games a friend
/// invited you to appear in your shared database.
@Observable
final class GameStore {
    static let shared = GameStore()

    static let containerID = "iCloud.com.Tomd.TicTacToe"
    let container = CKContainer(identifier: GameStore.containerID)
    private let zoneID = CKRecordZone.ID(zoneName: "Games", ownerName: CKCurrentUserDefaultName)
    private var zoneReady = false

    var games: [Game] = []
    /// Games from iCloud as of the last successful refresh, kept when a
    /// refresh fails so the list doesn't empty out offline.
    private var cloudGames: [Game] = []
    var isLoading = false
    var message: String?
    var iCloudAvailable = true
    /// Set when the player accepts an invitation, so the app can open that game.
    var openGameID: CKRecord.ID?

    private var playerName: String {
        let n = UserDefaults.standard.string(forKey: SettingsKey.playerName) ?? ""
        return n.isEmpty ? "Player" : n
    }

    func game(_ id: CKRecord.ID) -> Game? { games.first { $0.id == id } }

    init() {
        games = loadLocalGames().sorted { $0.updated > $1.updated }
    }

    private func database(for game: Game) -> CKDatabase {
        game.isHost ? container.privateCloudDatabase : container.sharedCloudDatabase
    }

    // MARK: Loading

    func refresh() async {
        #if DEBUG
        // Simulator layout check without iCloud: launch with -demoGame.
        if ProcessInfo.processInfo.arguments.contains("-demoGame") {
            if games.isEmpty {
                let record = Game.new(in: zoneID, hostName: playerName)
                record["oName"] = "Sam"
                record["board"] = "XO.OX...."
                record["xWins"] = 2
                record["oWins"] = 1
                record["round"] = 4
                let game = Game(record: record, isHost: true)
                games = [game]
                openGameID = game.id
            }
            return
        }
        #endif
        isLoading = true
        defer {
            isLoading = false
            games = (games.filter(\.isLocal) + cloudGames).sorted { $0.updated > $1.updated }
        }
        do {
            guard try await checkAccount() else { return }
            try await ensureZone()
            var found: [Game] = try await gameRecords(in: container.privateCloudDatabase, zone: zoneID)
                .map { Game(record: $0, isHost: true) }
            for zone in try await container.sharedCloudDatabase.allRecordZones() {
                found += try await gameRecords(in: container.sharedCloudDatabase, zone: zone.zoneID)
                    .map { Game(record: $0, isHost: false) }
            }
            cloudGames = found
            message = nil
        } catch {
            report(error)
        }
    }

    /// Fetches the latest copy of one game, e.g. to see the other player's move.
    func reload(_ id: CKRecord.ID) async {
        guard let game = game(id), !game.isLocal else { return }
        do {
            let record = try await database(for: game).record(for: id)
            replace(Game(record: record, isHost: game.isHost))
        } catch let error as CKError where error.code == .unknownItem {
            games.removeAll { $0.id == id }
        } catch {
            // Keep the copy we have; the next reload will try again.
        }
    }

    private func checkAccount() async throws -> Bool {
        let status = try await container.accountStatus()
        iCloudAvailable = status == .available
        if !iCloudAvailable {
            message = "Sign in to iCloud in Settings to play with friends."
        }
        return iCloudAvailable
    }

    private func ensureZone() async throws {
        guard !zoneReady else { return }
        _ = try await container.privateCloudDatabase.modifyRecordZones(
            saving: [CKRecordZone(zoneID: zoneID)], deleting: [])
        zoneReady = true
    }

    private func gameRecords(in db: CKDatabase, zone: CKRecordZone.ID) async throws -> [CKRecord] {
        var records: [CKRecord] = []
        var token: CKServerChangeToken?
        while true {
            let changes = try await db.recordZoneChanges(inZoneWith: zone, since: token)
            for result in changes.modificationResultsByID.values {
                if case .success(let mod) = result, mod.record.recordType == Game.recordType {
                    records.append(mod.record)
                }
            }
            token = changes.changeToken
            if !changes.moreComing { break }
        }
        return records
    }

    // MARK: Playing

    func newGame() async -> Game? {
        do {
            guard try await checkAccount() else { return nil }
            try await ensureZone()
            let record = Game.new(in: zoneID, hostName: playerName)
            let saved = try await container.privateCloudDatabase.save(record)
            let game = Game(record: saved, isHost: true)
            games.insert(game, at: 0)
            cloudGames.insert(game, at: 0)
            return game
        } catch {
            report(error)
            return nil
        }
    }

    /// Starts a pass-and-play game on this device. Works without iCloud.
    func newLocalGame(xName: String, oName: String) -> Game {
        let game = Game(record: Game.newLocal(xName: xName, oName: oName), isHost: true)
        games.insert(game, at: 0)
        saveLocalGames()
        return game
    }

    /// Changes the names in a game on this device; the score carries on.
    func renameLocal(_ id: CKRecord.ID, xName: String, oName: String) async {
        guard let game = game(id), game.isLocal else { return }
        game.xName = xName
        game.oName = oName
        replace(game)
        await save(game)
    }

    func play(_ index: Int, in id: CKRecord.ID) async {
        guard let game = game(id), game.place(at: index) else { return }
        replace(game) // show the move right away
        await save(game)
    }

    func rematch(_ id: CKRecord.ID) async {
        guard let game = game(id), game.result != nil else { return }
        game.startNextRound()
        replace(game)
        await save(game)
    }

    /// Saves only if nobody changed the game since we loaded it; otherwise
    /// shows the newer board instead.
    private func save(_ game: Game) async {
        if game.isLocal {
            game.record["localUpdated"] = Date()
            saveLocalGames()
            return
        }
        let db = database(for: game)
        do {
            let (results, _) = try await db.modifyRecords(
                saving: [game.record], deleting: [], savePolicy: .ifServerRecordUnchanged)
            if case .success(let record) = results[game.id] {
                replace(Game(record: record, isHost: game.isHost))
            } else if case .failure(let error) = results[game.id] {
                throw error
            }
        } catch {
            if let ck = error as? CKError, ck.code == .serverRecordChanged {
                message = "The board changed on the other device. Here is the latest."
            } else {
                report(error)
            }
            if let fresh = try? await db.record(for: game.id) {
                replace(Game(record: fresh, isHost: game.isHost))
            }
        }
    }

    /// Hosts delete the game; guests leave it.
    func remove(_ id: CKRecord.ID) async {
        guard let game = game(id) else { return }
        games.removeAll { $0.id == id }
        cloudGames.removeAll { $0.id == id }
        if game.isLocal {
            saveLocalGames()
            return
        }
        do {
            if game.isHost {
                _ = try await container.privateCloudDatabase.deleteRecord(withID: id)
            } else if let shareID = game.record.share?.recordID {
                _ = try await container.sharedCloudDatabase.deleteRecord(withID: shareID)
            }
        } catch {
            report(error)
        }
    }

    private func replace(_ game: Game) {
        if let i = games.firstIndex(where: { $0.id == game.id }) {
            games[i] = game
        } else {
            games.insert(game, at: 0)
        }
        if !game.isLocal {
            if let i = cloudGames.firstIndex(where: { $0.id == game.id }) {
                cloudGames[i] = game
            } else {
                cloudGames.insert(game, at: 0)
            }
        }
    }

    // MARK: Games on this device

    private var localGamesURL: URL {
        URL.applicationSupportDirectory.appending(path: "LocalGames.data")
    }

    private func loadLocalGames() -> [Game] {
        guard let data = try? Data(contentsOf: localGamesURL),
              // The array helper rejects a record's nested field dictionaries, so name the classes.
              let records = (try? NSKeyedUnarchiver.unarchivedObject(
                  ofClasses: [NSArray.self, CKRecord.self], from: data)) as? [CKRecord]
        else { return [] }
        return records.map { Game(record: $0, isHost: true) }
    }

    private func saveLocalGames() {
        let records = games.filter(\.isLocal).map(\.record)
        do {
            try FileManager.default.createDirectory(
                at: URL.applicationSupportDirectory, withIntermediateDirectories: true)
            let data = try NSKeyedArchiver.archivedData(withRootObject: records, requiringSecureCoding: true)
            try data.write(to: localGamesURL, options: .atomic)
        } catch {
            message = "Couldn't save your games on this device."
        }
    }

    // MARK: Invitations

    /// Shares the game with the friend's email address and returns the link
    /// to send them. If the address isn't tied to an iCloud account, the link
    /// is opened up so anyone who has it can join.
    func invitationLink(for id: CKRecord.ID, email: String) async throws -> URL {
        guard let game = game(id), game.isHost else { throw InviteError.notHost }
        let db = container.privateCloudDatabase

        let share: CKShare
        if let shareRef = game.record.share,
           let existing = try await db.record(for: shareRef.recordID) as? CKShare {
            share = existing
        } else {
            share = CKShare(rootRecord: game.record)
            share[CKShare.SystemFieldKey.title] = "Tic Tac Toe with \(playerName)"
            share.publicPermission = .none
        }

        let address = email.trimmingCharacters(in: .whitespacesAndNewlines)
        let alreadyInvited = share.participants.contains {
            $0.userIdentity.lookupInfo?.emailAddress?.caseInsensitiveCompare(address) == .orderedSame
        }
        if !alreadyInvited {
            if let participant = await Self.participant(forEmail: address, in: container) {
                participant.permission = .readWrite
                share.addParticipant(participant)
            } else {
                share.publicPermission = .readWrite
            }
        }

        let (results, _) = try await db.modifyRecords(
            saving: [game.record, share], deleting: [], savePolicy: .changedKeys)
        for result in results.values {
            if case .failure(let error) = result { throw error }
        }
        if case .success(let record) = results[game.id] {
            replace(Game(record: record, isHost: true))
        }
        guard case .success(let saved) = results[share.recordID],
              let url = (saved as? CKShare)?.url else { throw InviteError.noLink }
        return url
    }

    nonisolated private static func participant(forEmail email: String, in container: CKContainer) async -> CKShare.Participant? {
        await withCheckedContinuation { continuation in
            let op = CKFetchShareParticipantsOperation(
                userIdentityLookupInfos: [CKUserIdentity.LookupInfo(emailAddress: email)])
            let found = Found()
            op.perShareParticipantResultBlock = { _, result in
                if case .success(let p) = result { found.participant = p }
            }
            op.fetchShareParticipantsResultBlock = { _ in
                continuation.resume(returning: found.participant)
            }
            container.add(op)
        }
    }

    private final class Found: @unchecked Sendable {
        var participant: CKShare.Participant?
    }

    /// Called when the player taps an invitation link.
    func accept(_ metadata: CKShare.Metadata) async {
        do {
            try await Self.accept(metadata, in: container)
            let rootID = metadata.hierarchicalRootRecordID
            if let rootID {
                let db = container.sharedCloudDatabase
                let record = try await db.record(for: rootID)
                let game = Game(record: record, isHost: false)
                if game.oName != playerName {
                    game.oName = playerName
                    replace(game)
                    await save(game)
                } else {
                    replace(game)
                }
            }
            await refresh()
            openGameID = rootID
        } catch {
            report(error)
        }
    }

    nonisolated private static func accept(_ metadata: CKShare.Metadata, in container: CKContainer) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let op = CKAcceptSharesOperation(shareMetadatas: [metadata])
            op.acceptSharesResultBlock = { result in
                continuation.resume(with: result)
            }
            container.add(op)
        }
    }

    private func report(_ error: Error) {
        if let ck = error as? CKError {
            switch ck.code {
            case .notAuthenticated:
                iCloudAvailable = false
                message = "Sign in to iCloud in Settings to play with friends."
            case .networkUnavailable, .networkFailure:
                message = "No internet connection. Your games will update when you're back online."
            case .quotaExceeded:
                message = "Your iCloud storage is full."
            default:
                message = ck.localizedDescription
            }
        } else {
            message = error.localizedDescription
        }
    }
}

enum InviteError: LocalizedError {
    case notHost, noLink

    var errorDescription: String? {
        switch self {
        case .notHost: "Only the player who started this game can invite someone."
        case .noLink: "iCloud didn't return an invitation link. Please try again."
        }
    }
}
