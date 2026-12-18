import SwiftUI

// Colors sampled from the Figma design ("figma files/Tic Tac Toe@2x.png").
extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }

    static let linen = Color(hex: 0xF7F3EB)       // page background
    static let cellWhite = Color(hex: 0xFFFDFA)   // board squares
    static let gridLine = Color(hex: 0x283830)    // board lines and border
    static let ink = Color(hex: 0x242B27)         // title
    static let bodyInk = Color(hex: 0x41483F)     // player names
    static let labelInk = Color(hex: 0x675F50)    // small caps labels, captions
    static let xGreen = Color(hex: 0x315540)
    static let xChip = Color(hex: 0xDCE8DD)
    static let oRust = Color(hex: 0x90412C)
    static let oChip = Color(hex: 0xF5E2D2)
}

/// Background color choices. Linen is the Figma background.
enum Backdrop: String, CaseIterable, Identifiable {
    case linen, sage, blush, sky, lavender, slate, midnight

    var id: String { rawValue }
    var name: String { rawValue.capitalized }

    var color: Color {
        switch self {
        case .linen: .linen
        case .sage: Color(hex: 0xE6EEE4)
        case .blush: Color(hex: 0xF8E8DE)
        case .sky: Color(hex: 0xE3ECF5)
        case .lavender: Color(hex: 0xECE7F4)
        case .slate: Color(hex: 0x283830)
        case .midnight: Color(hex: 0x15171A)
        }
    }

    var isDark: Bool { self == .slate || self == .midnight }

    /// Headline and body text color for this background.
    var ink: Color { isDark ? Color(hex: 0xF7F3EB) : .ink }
    /// Small labels and captions.
    var label: Color { isDark ? Color(hex: 0xC9C2B4) : .labelInk }
    /// Board outline; light on dark backgrounds so the board still stands out.
    var boardLine: Color { isDark ? Color(hex: 0xC9C2B4) : .gridLine }
    /// Toolbar icons, checkmarks and links.
    var accent: Color { isDark ? Color(hex: 0xF7F3EB) : .gridLine }
    /// Settings rows and other boxes that hold text.
    var card: Color {
        switch self {
        case .slate: Color(hex: 0x3A4C43)
        case .midnight: Color(hex: 0x272A2F)
        default: .cellWhite
        }
    }
    /// The main button: dark on light backgrounds, light on dark ones.
    var buttonFill: Color { isDark ? Color(hex: 0xF7F3EB) : .gridLine }
    var buttonText: Color { isDark ? .ink : .cellWhite }
}

/// Uses the current background to pick the accent color for buttons and icons.
struct ThemedTint: ViewModifier {
    @AppStorage(SettingsKey.backdrop) private var backdropRaw = Backdrop.linen.rawValue

    func body(content: Content) -> some View {
        content.tint((Backdrop(rawValue: backdropRaw) ?? .linen).accent)
    }
}

/// Settings and invite rows: a box that contrasts with the background, with readable text.
struct CardRow: ViewModifier {
    @AppStorage(SettingsKey.backdrop) private var backdropRaw = Backdrop.linen.rawValue

    func body(content: Content) -> some View {
        let backdrop = Backdrop(rawValue: backdropRaw) ?? .linen
        content
            .listRowBackground(backdrop.card)
            .foregroundStyle(backdrop.ink)
    }
}

/// Font choices, including the bundled Atari Vector font.
/// "Classic" is the bold sans-serif used in the Figma design.
enum GameFont: String, CaseIterable, Identifiable {
    case system, atari, rounded, serif, mono

    var id: String { rawValue }

    var name: String {
        switch self {
        case .system: "Classic"
        case .atari: "Atari Vector"
        case .rounded: "Rounded"
        case .serif: "Serif"
        case .mono: "Typewriter"
        }
    }

    func font(_ size: CGFloat, weight: Font.Weight = .regular) -> Font {
        switch self {
        // Atari Vector runs wide and has one weight, so it is drawn a little smaller.
        case .system: .system(size: size, weight: weight)
        case .atari: .custom("AtariVector", size: size * 0.8)
        case .rounded: .system(size: size, weight: weight, design: .rounded)
        case .serif: .system(size: size, weight: weight, design: .serif)
        case .mono: .system(size: size, weight: weight, design: .monospaced)
        }
    }
}

enum SettingsKey {
    // New keys so earlier test settings don't carry over from the first style.
    static let backdrop = "backdropColor"
    static let font = "fontChoice"
    static let playerName = "playerName"
    /// The second player's name in the last game played on this device.
    static let lastLocalOpponent = "lastLocalOpponent"
}

enum TextRole { case title, body, label }

/// Applies the chosen font and the right text color for the chosen background.
struct Styled: ViewModifier {
    var size: CGFloat
    var weight: Font.Weight
    var role: TextRole
    @AppStorage(SettingsKey.font) private var fontRaw = GameFont.system.rawValue
    @AppStorage(SettingsKey.backdrop) private var backdropRaw = Backdrop.linen.rawValue

    func body(content: Content) -> some View {
        let font = GameFont(rawValue: fontRaw) ?? .system
        let backdrop = Backdrop(rawValue: backdropRaw) ?? .linen
        content
            .font(font.font(size, weight: weight))
            .foregroundStyle(role == .label ? backdrop.label : backdrop.ink)
    }
}

/// Fills the screen with the chosen background color.
struct BackdropFill: ViewModifier {
    @AppStorage(SettingsKey.backdrop) private var backdropRaw = Backdrop.linen.rawValue

    func body(content: Content) -> some View {
        let backdrop = Backdrop(rawValue: backdropRaw) ?? .linen
        content
            .scrollContentBackground(.hidden)
            .background(backdrop.color.ignoresSafeArea())
            .preferredColorScheme(backdrop.isDark ? .dark : .light)
    }
}

extension View {
    func styled(_ size: CGFloat = 17, weight: Font.Weight = .regular, role: TextRole = .body) -> some View {
        modifier(Styled(size: size, weight: weight, role: role))
    }
    func backdrop() -> some View { modifier(BackdropFill()) }
    func themedTint() -> some View { modifier(ThemedTint()) }
    func cardRow() -> some View { modifier(CardRow()) }
}

/// The spaced-out small caps labels across the top of the Figma screen.
struct EyebrowRow: View {
    var leading: String
    var trailing: String

    var body: some View {
        HStack {
            Text(leading.uppercased())
            Spacer()
            Text(trailing.uppercased())
        }
        .styled(11, weight: .semibold, role: .label)
        .tracking(2)
        .lineLimit(1)
    }
}

/// The big "Tic-tac-toe" headline.
struct TitleText: View {
    var text = "Tic-tac-toe"
    @AppStorage(SettingsKey.font) private var fontRaw = GameFont.system.rawValue

    var body: some View {
        Text(text)
            .styled(56, weight: .heavy)
            .tracking(fontRaw == GameFont.system.rawValue ? -2.5 : 0)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Dark rounded button in the board-line color.
struct InkButtonStyle: ButtonStyle {
    @AppStorage(SettingsKey.font) private var fontRaw = GameFont.system.rawValue
    @AppStorage(SettingsKey.backdrop) private var backdropRaw = Backdrop.linen.rawValue

    func makeBody(configuration: Configuration) -> some View {
        let backdrop = Backdrop(rawValue: backdropRaw) ?? .linen
        configuration.label
            .font((GameFont(rawValue: fontRaw) ?? .system).font(16, weight: .semibold))
            .foregroundStyle(backdrop.buttonText)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 15)
            .background(RoundedRectangle(cornerRadius: 12).fill(backdrop.buttonFill))
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}
