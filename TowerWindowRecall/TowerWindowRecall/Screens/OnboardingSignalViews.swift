import SwiftUI

/// A small elevation used only to illustrate order, independently of the exercise pattern.
struct SequenceRoutePreview: View {
    let compact: Bool
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var litStep = 1

    private var animates: Bool { scenePhase == .active && !reduceMotion }

    var body: some View {
        GeometryReader { proxy in
            let scale = min(compact ? 1.1 : 1.28, min(proxy.size.width / 224, proxy.size.height / 292))
            ZStack {
                facade
                    .frame(width: 208, height: 194)
                    .position(x: 112, y: 195)
                Image(decorative: "wr_onboarding_sequence")
                    .resizable().scaledToFit()
                    .frame(width: 224, height: 142)
                    .position(x: 112, y: 53)
            }
            .frame(width: 224, height: 292)
            .scaleEffect(scale)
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
        ZStack {
            RoundedRectangle(cornerRadius: 8)
                .fill(LinearGradient(colors: [Palette.window, Palette.navy], startPoint: .top, endPoint: .bottom))
                .padding(.horizontal, 12).padding(.vertical, 9)
            VStack(spacing: 4) {
                ForEach(0..<4, id: \.self) { row in
                    HStack(spacing: 5) {
                        ForEach(0..<3, id: \.self) { column in
                            pane(row * 3 + column)
                        }
                    }
                }
            }
            .padding(.horizontal, 31).padding(.top, 29).padding(.bottom, 22)
            Image(decorative: "wr_facade_02").resizable()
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
        let glass = UnevenRoundedRectangle(topLeadingRadius: 9, bottomLeadingRadius: 2,
                                           bottomTrailingRadius: 2, topTrailingRadius: 9)
        return glass
            .fill(lit ? Palette.gold : number != nil ? Palette.cream : Palette.window)
            .overlay(glass.strokeBorder(lit ? Palette.cream : Palette.rim, lineWidth: lit ? 2 : 1))
            .overlay {
                if let number {
                    Text("\(number)")
                        .font(.system(size: 19, weight: .heavy, design: .rounded).monospacedDigit())
                        .foregroundStyle(Palette.navy)
                } else {
                    Rectangle().fill(Palette.rim.opacity(0.55)).frame(width: 1)
                        .padding(.vertical, 3)
                }
            }
            .shadow(color: lit ? Palette.gold.opacity(0.5) : .clear, radius: 4)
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
                    Rectangle().fill(Palette.clay.opacity(0.35)).frame(width: 1, height: 20)
                        .accessibilityHidden(true)
                }
                let cell = entered.indices.contains(index) ? entered[index] : nil
                HStack(spacing: 5) {
                    Text("\(index + 1).").foregroundStyle(Palette.navy.opacity(0.7))
                    Text(cell.map(grid.shortCoordinate) ?? "—")
                        .fontWeight(.bold)
                        .foregroundStyle(Palette.navy)
                }
                .font(.system(.subheadline, design: .rounded).monospacedDigit())
                .lineLimit(1).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Step \(index + 1)")
                .accessibilityValue(Text(verbatim: cell.map(grid.coordinate) ?? "Empty"))
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.horizontal, 8)
        .frame(minHeight: 40)
        .background(Palette.cream, in: RoundedRectangle(cornerRadius: 8))
        .overlay(alignment: .bottom) {
            Capsule().fill(Palette.clay.opacity(0.35)).frame(height: 1).padding(.horizontal, 7)
        }
        .accessibilityElement(children: .contain)
    }
}

/// A single sample floor, separate from the pattern the player will be asked to recall.
struct FocusWorkedExample: View {
    private enum Pane { case diamond, empty, circle, marked }

    let compact: Bool
    @ScaledMetric(relativeTo: .subheadline) private var labelWidth: CGFloat = 56

    var body: some View {
        VStack(spacing: compact ? 8 : 10) {
            exampleRow("Signals", panes: [.diamond, .empty, .circle],
                       description: "From left to right: blue diamond, empty window, gold circle.")
            Rectangle().fill(Palette.rim.opacity(0.45)).frame(height: 1)
                .accessibilityHidden(true)
            exampleRow("Answer", panes: [.empty, .empty, .marked],
                       description: "Only the right window, where the gold circle appeared, is marked.")
        }
        .padding(compact ? 10 : 14)
        .background(Palette.navy, in: RoundedRectangle(cornerRadius: 14))
        .accessibilityElement(children: .contain)
    }

    private func exampleRow(_ title: String, panes: [Pane], description: String) -> some View {
        HStack(spacing: compact ? 6 : 8) {
            Text(title)
                .font(.system(.subheadline, design: .rounded, weight: .bold))
                .foregroundStyle(Palette.cream)
                .lineLimit(1).minimumScaleFactor(0.75)
                .frame(width: min(labelWidth, 114), alignment: .leading)
            ForEach(panes.indices, id: \.self) { index in
                sampleWindow(panes[index])
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(title))
        .accessibilityValue(Text(description))
    }

    private func sampleWindow(_ pane: Pane) -> some View {
        let glass = RoundedRectangle(cornerRadius: 7)
        return glass
            .fill(pane == .circle ? Palette.gold : Palette.window)
            .overlay(glass.strokeBorder(pane == .marked ? Palette.sky : Palette.rim,
                                        lineWidth: pane == .marked ? 3 : 1.5))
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
            .frame(maxWidth: .infinity)
            .frame(height: compact ? 44 : 52)
    }
}
