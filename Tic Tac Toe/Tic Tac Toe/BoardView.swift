import SwiftUI

/// The board from the Figma design: white squares, dark grid lines and a
/// rounded dark border, with green X's and rust O's.
struct BoardView: View {
    var board: [Character]
    var winningLine: [Int] = []
    var canPlay: Bool = false
    var onTap: (Int) -> Void = { _ in }
    @AppStorage(SettingsKey.backdrop) private var backdropRaw = Backdrop.linen.rawValue

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let line = max(1, side * 0.0057)   // 2pt on an iPhone-width board
            let radius = side * 0.034          // 12pt on an iPhone-width board
            let cell = side / 3
            let lineColor = (Backdrop(rawValue: backdropRaw) ?? .linen).boardLine

            ZStack {
                RoundedRectangle(cornerRadius: radius).fill(Color.cellWhite)

                VStack(spacing: 0) {
                    ForEach(0..<3, id: \.self) { row in
                        HStack(spacing: 0) {
                            ForEach(0..<3, id: \.self) { col in
                                cellView(row * 3 + col, size: cell)
                            }
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: radius))

                // Grid lines
                Path { p in
                    for i in 1...2 {
                        let v = cell * CGFloat(i)
                        p.move(to: CGPoint(x: v, y: 0)); p.addLine(to: CGPoint(x: v, y: side))
                        p.move(to: CGPoint(x: 0, y: v)); p.addLine(to: CGPoint(x: side, y: v))
                    }
                }
                .stroke(lineColor, lineWidth: line)
                .allowsHitTesting(false)

                RoundedRectangle(cornerRadius: radius)
                    .strokeBorder(lineColor, lineWidth: line)
                    .allowsHitTesting(false)
            }
            .frame(width: side, height: side)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    @ViewBuilder
    private func cellView(_ index: Int, size: CGFloat) -> some View {
        let mark = board.indices.contains(index) ? board[index] : "."
        let isWin = winningLine.contains(index)
        Button {
            onTap(index)
        } label: {
            ZStack {
                Rectangle().fill(isWin ? (mark == "X" ? Color.xChip : Color.oChip) : Color.cellWhite)
                switch mark {
                case "X": XMark().padding(size * 0.27).transition(.scale(scale: 0.5).combined(with: .opacity))
                case "O": OMark().padding(size * 0.27).transition(.scale(scale: 0.5).combined(with: .opacity))
                default: EmptyView()
                }
            }
            .frame(width: size, height: size)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // Block taps without the dimmed "disabled" look, so the board keeps its colors.
        .allowsHitTesting(canPlay && mark == ".")
        .animation(.spring(response: 0.3, dampingFraction: 0.7), value: mark)
        .accessibilityLabel(mark == "." ? "Empty square \(index + 1)" : "\(String(mark)) at square \(index + 1)")
    }
}

/// A flat X with rounded ends, in the Figma green.
struct XMark: View {
    var color: Color = .xGreen
    var weight: CGFloat = 0.13

    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            Path { p in
                p.move(to: .zero); p.addLine(to: CGPoint(x: s, y: s))
                p.move(to: CGPoint(x: s, y: 0)); p.addLine(to: CGPoint(x: 0, y: s))
            }
            .stroke(color, style: StrokeStyle(lineWidth: s * weight, lineCap: .round))
            .frame(width: s, height: s)
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }
}

/// A flat O ring, in the Figma rust.
struct OMark: View {
    var color: Color = .oRust
    var weight: CGFloat = 0.13

    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            Circle()
                .strokeBorder(color, lineWidth: s * weight)
                .frame(width: s, height: s)
                .frame(width: geo.size.width, height: geo.size.height)
        }
    }
}

/// The small tinted square with an X or O used in the player legend.
struct MarkChip: View {
    var mark: String
    var size: CGFloat = 29

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.24)
                .fill(mark == "X" ? Color.xChip : Color.oChip)
            Group {
                if mark == "X" { XMark(weight: 0.2) } else { OMark(weight: 0.2) }
            }
            .padding(size * 0.29)
        }
        .frame(width: size, height: size)
    }
}

#Preview {
    BoardView(board: Array("X.OOX..OX"), winningLine: [0, 4, 8])
        .padding(20)
        .background(Color.linen)
}
