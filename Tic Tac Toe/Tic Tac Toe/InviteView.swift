import CloudKit
import MessageUI
import SwiftUI

/// Invites a friend to a game by their email address. The game is shared
/// through iCloud and a link is emailed to them; tapping it on their iPhone
/// or iPad opens the game in this app.
struct InviteView: View {
    var gameID: CKRecord.ID
    @State private var store = GameStore.shared
    @State private var email = ""
    @State private var working = false
    @State private var error: String?
    @State private var link: URL?
    @State private var showMail = false
    @AppStorage(SettingsKey.playerName) private var playerName = ""
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("friend@example.com", text: $email)
                        .keyboardType(.emailAddress)
                        .textContentType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.send)
                        .onSubmit { Task { await send() } }
                } header: {
                    Text("Friend's email").styled(13)
                } footer: {
                    Text("Use the email for their Apple Account if you can. They'll need this app on their iPhone or iPad.")
                }
                .cardRow()

                Section {
                    Button {
                        Task { await send() }
                    } label: {
                        HStack {
                            Text("Send Invitation")
                            Spacer()
                            if working { ProgressView() }
                        }
                    }
                    .disabled(!isValidEmail || working)

                    if let link {
                        ShareLink(item: link, subject: Text(subject), message: Text(body(link))) {
                            Label("Send the link another way", systemImage: "square.and.arrow.up")
                        }
                    }
                }
                .cardRow()

                if let error {
                    Text(error).cardRow().foregroundStyle(.red)
                }
            }
            .backdrop()
            .toolbar {
                ToolbarItem(placement: .principal) { Text("Invite").styled(18) }
                ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
        .themedTint()
        .sheet(isPresented: $showMail) {
            if let link {
                MailComposer(to: email, subject: subject, body: body(link)) { sent in
                    showMail = false
                    if sent { dismiss() }
                }
                .ignoresSafeArea()
            }
        }
    }

    private var isValidEmail: Bool {
        let e = email.trimmingCharacters(in: .whitespaces)
        return e.contains("@") && e.contains(".") && !e.contains(" ")
    }

    private var subject: String { "\(playerName.isEmpty ? "A friend" : playerName) challenged you to Tic Tac Toe" }

    private func body(_ link: URL) -> String {
        """
        Let's play Tic Tac Toe! Open this link on your iPhone or iPad to join my game:

        \(link.absoluteString)

        We each play on our own device, and we can pick the game back up whenever we like.
        """
    }

    private func send() async {
        guard isValidEmail, !working else { return }
        working = true
        error = nil
        defer { working = false }
        do {
            let url = try await store.invitationLink(for: gameID, email: email)
            link = url
            if MFMailComposeViewController.canSendMail() {
                showMail = true
            } else if let mailto = mailtoURL(url) {
                openURL(mailto)
            }
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// For devices without the Mail app set up: hand off to whatever mail app they use.
    private func mailtoURL(_ link: URL) -> URL? {
        var c = URLComponents()
        c.scheme = "mailto"
        c.path = email.trimmingCharacters(in: .whitespaces)
        c.queryItems = [URLQueryItem(name: "subject", value: subject),
                        URLQueryItem(name: "body", value: body(link))]
        return c.url
    }
}

/// The system email composer, filled in with the invitation.
struct MailComposer: UIViewControllerRepresentable {
    var to: String
    var subject: String
    var body: String
    var onFinish: (Bool) -> Void

    func makeUIViewController(context: Context) -> MFMailComposeViewController {
        let vc = MFMailComposeViewController()
        vc.mailComposeDelegate = context.coordinator
        vc.setToRecipients([to.trimmingCharacters(in: .whitespaces)])
        vc.setSubject(subject)
        vc.setMessageBody(body, isHTML: false)
        return vc
    }

    func updateUIViewController(_ vc: MFMailComposeViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onFinish: onFinish) }

    final class Coordinator: NSObject, MFMailComposeViewControllerDelegate {
        let onFinish: (Bool) -> Void
        init(onFinish: @escaping (Bool) -> Void) { self.onFinish = onFinish }

        func mailComposeController(_ controller: MFMailComposeViewController,
                                   didFinishWith result: MFMailComposeResult, error: Error?) {
            onFinish(result == .sent)
        }
    }
}
