import SwiftUI

/// The numbered windows show order independently of the exercise pattern.
struct SequenceRoutePreview: View {
    let compact: Bool
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var litStep = 1

    private var animates: Bool { scenePhase == .active && !reduceMotion }

    var body: some View {
        GeometryReader { proxy in
            facade
                .aspectRatio(3.0 / 4.0, contentMode: .fit)
                .frame(maxWidth: compact ? 204 : 240)
                .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Example. Three numbered windows light up in order, from one to three.")
        .task(id: animates) {
            litStep = 1
            guard animates else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(850)) } catch { return }
                guard !Task.isCancelled else { return }
                withAnimation(.easeInOut(duration: 0.18)) { litStep = litStep % 3 + 1 }
            }
        }
    }

    private var facade: some View {
        VStack(spacing: 5) {
            ForEach(0..<4, id: \.self) { row in
                HStack(spacing: 5) {
                    ForEach(0..<3, id: \.self) { column in
                        pane(row * 3 + column)
                    }
                }
            }
        }
        .padding(9)
        .background {
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(LinearGradient(colors: [Palette.sky, Palette.inkBlue],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .shadow(color: Palette.navy.opacity(0.28), radius: 0, y: 3)
        }
        .overlay {
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(Palette.navy, lineWidth: 2)
        }
    }

    private func pane(_ index: Int) -> some View {
        let number: Int? = switch index {
        case 0: 1
        case 8: 2
        case 10: 3
        default: nil
        }
        let lit = number != nil && (!animates || number == litStep)
        let glass = RoundedRectangle(cornerRadius: 7, style: .continuous)
        return glass
            .fill(lit ? Palette.gold : Palette.window)
            .overlay(glass.strokeBorder(lit ? Palette.cream : Palette.navy, lineWidth: 2))
            .shadow(color: Palette.navy.opacity(0.35), radius: 0, y: 1)
            .overlay {
                if let number {
                    Text("\(number)")
                        .font(.yardDisplay(.title2).monospacedDigit())
                        .lineLimit(1).minimumScaleFactor(0.65)
                        .foregroundStyle(lit ? Palette.navy : Palette.paper)
                } else {
                    Capsule().fill(Palette.rim.opacity(0.6))
                        .frame(width: 10, height: 2)
                        .rotationEffect(.degrees(-40))
                }
            }
    }
}

struct SequenceAnswerStrip: View {
    let entered: [Int]
    let grid: FacadeSize
    let length: Int

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<length, id: \.self) { index in
                if index > 0 {
                    Rectangle().fill(Palette.navy.opacity(0.24)).frame(width: 1, height: 20)
                        .accessibilityHidden(true)
                }
                let cell = entered.indices.contains(index) ? entered[index] : nil
                HStack(spacing: 5) {
                    Text("\(index + 1).").foregroundStyle(Palette.inkBlue)
                    Text(cell.map(grid.shortCoordinate) ?? "—")
                        .fontWeight(.bold)
                        .foregroundStyle(Palette.navy)
                }
                .font(.yardBody(.callout).monospacedDigit())
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Step \(index + 1)")
                .accessibilityValue(Text(verbatim: cell.map(grid.coordinate) ?? "Empty"))
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.horizontal, 8)
        .frame(minHeight: 44)
        .background(Palette.gold.opacity(0.16), in: RoundedRectangle(cornerRadius: 10))
        .overlay {
            RoundedRectangle(cornerRadius: 10).strokeBorder(Palette.inkBlue.opacity(0.42), lineWidth: 1.5)
        }
        .accessibilityElement(children: .contain)
    }
}

/// A single sample floor, separate from the pattern the player will be asked to recall.
struct FocusWorkedExample: View {
    private enum Pane { case diamond, empty, circle, marked }

    let compact: Bool
    @ScaledMetric(relativeTo: .headline) private var labelWidth: CGFloat = 66

    var body: some View {
        VStack(spacing: compact ? 8 : 10) {
            exampleRow("Signals", panes: [.diamond, .empty, .circle],
                       description: "From left to right: blue diamond, empty window, gold circle.")
            Capsule().fill(Palette.inkBlue.opacity(0.20))
                .frame(height: 2)
                .accessibilityHidden(true)
            exampleRow("Answer", panes: [.empty, .empty, .marked],
                       description: "Only the right window, where the gold circle appeared, is marked.")
        }
        .padding(.vertical, compact ? 6 : 8)
        .accessibilityElement(children: .contain)
    }

    private func exampleRow(_ title: String, panes: [Pane], description: String) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: compact ? 8 : 12) {
                Text(title)
                    .fixedSize(horizontal: true, vertical: false)
                    .frame(minWidth: labelWidth, alignment: .leading)
                sampleWindows(panes)
            }
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                sampleWindows(panes)
            }
        }
        .font(.yardBody(.headline))
        .foregroundStyle(Palette.navy)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(description))
    }

    private func sampleWindows(_ panes: [Pane]) -> some View {
        HStack(spacing: compact ? 6 : 8) {
            ForEach(panes.indices, id: \.self) { index in
                sampleWindow(panes[index])
            }
        }
    }

    private func sampleWindow(_ pane: Pane) -> some View {
        let glass = RoundedRectangle(cornerRadius: 8, style: .continuous)
        return glass
            .fill(pane == .circle ? Palette.gold : Palette.window)
            .overlay(glass.strokeBorder(pane == .marked ? Palette.sky : Palette.rim,
                                        lineWidth: pane == .marked ? 3 : 2))
            .shadow(color: Palette.navy.opacity(0.24), radius: 0, y: 2)
            .overlay {
                switch pane {
                case .circle:
                    Circle().fill(Palette.navy).frame(width: 17, height: 17)
                case .diamond:
                    Rectangle().fill(Palette.blue)
                        .overlay(Rectangle().strokeBorder(Palette.cream, lineWidth: 2))
                        .frame(width: 20, height: 20).rotationEffect(.degrees(45))
                case .marked:
                    Image(systemName: "checkmark")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(Palette.cream)
                case .empty:
                    EmptyView()
                }
            }
            .frame(minWidth: 44, maxWidth: .infinity)
            .frame(height: compact ? 44 : 52)
    }
}
