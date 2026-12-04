import SwiftUI

// Shared material and geometry keep the tutorial, live board, and review consistent.
enum Palette {
    static let sky = Color(red: 73/255, green: 184/255, blue: 232/255)
    static let blue = Color(red: 24/255, green: 123/255, blue: 194/255)
    static let gold = Color(red: 1, green: 196/255, blue: 61/255)
    static let clay = Color(red: 187/255, green: 101/255, blue: 70/255)
    static let navy = Color(red: 24/255, green: 43/255, blue: 70/255)
    static let cream = Color(red: 1, green: 242/255, blue: 214/255)
    static let window = Color(red: 35/255, green: 57/255, blue: 83/255)
    static let rim = Color(red: 116/255, green: 141/255, blue: 166/255)
}
struct SceneBackground: View {
    var district = 1
    var animated = true
    var paused = false
    var motionSpeed = 1.0
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var motionElapsed = Duration.zero
    @State private var motionStartedAt: ContinuousClock.Instant?

    private var isRunning: Bool {
        animated && !paused && !reduceMotion && scenePhase == .active
    }

    var body: some View {
        GeometryReader { proxy in
            TimelineView(.animation(paused: !isRunning)) { _ in
                let runningTime = motionStartedAt?.duration(to: ContinuousClock().now) ?? .zero
                let elapsed = (motionElapsed + runningTime).components
                let time = (Double(elapsed.seconds) + Double(elapsed.attoseconds) / 1e18) * motionSpeed
                ZStack {
                    Image(String(format: "wr_background_%02d", min(5, max(1, district))))
                        .resizable().scaledToFill()
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .scaleEffect(animated ? 1.035 : 1)
                        .offset(x: animated ? sin(time / 7) * 5 : 0,
                                y: animated ? cos(time / 9) * 4 : 0)
                    if animated { ConstructionSkyLights(time: time) }
                }.frame(width: proxy.size.width, height: proxy.size.height).clipped()
            }
        }
        .background(Palette.sky).ignoresSafeArea()
        .allowsHitTesting(false).accessibilityHidden(true)
        // Page transitions must not repeatedly interpolate the frame-by-frame offsets.
        .transaction { $0.animation = nil }
        .onAppear { setMotionRunning(isRunning) }
        .onChange(of: isRunning) { _, running in setMotionRunning(running) }
        .onDisappear { setMotionRunning(false) }
    }

    private func setMotionRunning(_ running: Bool) {
        let now = ContinuousClock().now
        if running {
            if motionStartedAt == nil { motionStartedAt = now }
        } else if let startedAt = motionStartedAt {
            // Freeze the current phase instead of snapping back or counting time off-screen.
            motionElapsed += startedAt.duration(to: now)
            motionStartedAt = nil
        }
    }
}

/// Slow sunlight and drifting dust belong to the scenery, never to the memory board.
private struct ConstructionSkyLights: View {
    let time: TimeInterval
    var body: some View {
        Canvas { context, size in
            for index in 0..<12 {
                let seed = Double(index)
                let travel = (time / (18 + seed) + seed * 0.173).truncatingRemainder(dividingBy: 1)
                let x = size.width * (0.08 + 0.84 * (sin(seed * 3.9) + 1) / 2)
                    + sin(time / 4 + seed) * 9
                let y = size.height * (1.06 - travel * 1.16)
                let radius = 1.5 + Double(index % 3)
                let opacity = sin(travel * .pi) * 0.48
                let rect = CGRect(x: x, y: y, width: radius * 2, height: radius * 2)
                context.fill(Path(ellipseIn: rect), with: .color(Palette.cream.opacity(opacity)))
            }
        }
        .overlay(alignment: .topLeading) {
            Circle().fill(RadialGradient(colors: [Palette.cream.opacity(0.3), .clear],
                                        center: .center, startRadius: 0, endRadius: 180))
                .frame(width: 360, height: 360).offset(x: -100, y: -140)
        }
    }
}
struct ConstructionButton: View {
    let title: String
    var systemImage: String? = nil
    var secondary = false
    var sound = true
    let action: () -> Void
    init(_ title: String, systemImage: String? = nil, secondary: Bool = false, sound: Bool = true, action: @escaping () -> Void) {
        self.title = title; self.systemImage = systemImage; self.secondary = secondary; self.sound = sound; self.action = action
    }
    init(title: String, systemImage: String? = nil, secondary: Bool = false, action: @escaping () -> Void) {
        self.init(title, systemImage: systemImage, secondary: secondary, action: action)
    }
    var body: some View {
        Button { if sound { AudioFeedback.shared.play(.uiTap) }; action() } label: {
            HStack(spacing: 8) {
                if let systemImage { Image(systemName: systemImage) }
                Text(title).multilineTextAlignment(.center)
            }.font(.headline).frame(maxWidth: .infinity, minHeight: 52).padding(.horizontal, 12)
                .contentShape([.interaction, .accessibility], Rectangle())
        }.buttonStyle(ConstructionButtonStyle(secondary: secondary))
            .accessibilityLabel(title)
    }
}
struct ConstructionButtonStyle: ButtonStyle {
    var secondary = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(secondary ? Palette.cream : Palette.navy)
            .background {
                StretchableArtwork(asset: secondary ? "wr_ui_button_blue" : "wr_ui_button_gold",
                                   xCuts: [0, 66.0/720, 654.0/720, 1], yCuts: [0, 0.25, 0.75, 1],
                                   edgeWidth: 15, edgeHeight: 10)
            }
            .background(secondary ? Color(red: 16/255, green: 88/255, blue: 140/255) : Palette.gold, in: RoundedRectangle(cornerRadius: 16))
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .brightness(configuration.isPressed ? -0.07 : 0)
            .opacity(enabled ? 1 : 0.55)
            .animation(.easeOut(duration: configuration.isPressed ? 0.09 : 0.11), value: configuration.isPressed)
    }
}
struct ConstructionPanel<Content: View>: View {
    @ViewBuilder var content: () -> Content
    var body: some View {
        content().padding(18).frame(maxWidth: .infinity)
            .foregroundStyle(Palette.navy)
            .background {
                StretchableArtwork(asset: "wr_ui_panel_frame",
                                   xCuts: [0, 104.0/960, 856.0/960, 1], yCuts: [0, 104.0/660, 556.0/660, 1],
                                   edgeWidth: 20, edgeHeight: 20)
            }.background(Palette.cream, in: RoundedRectangle(cornerRadius: 20)).overlay(RoundedRectangle(cornerRadius: 20).stroke(Palette.navy.opacity(0.13), lineWidth: 1))
    }
}
struct StarsView: View {
    let count: Int
    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<3) { index in
                if index < count {
                    Image("wr_ui_star").resizable().scaledToFit().frame(width: 24, height: 24)
                } else { Image(systemName: "star").foregroundStyle(Palette.navy.opacity(0.6)).frame(width: 24, height: 24) }
            }
        }.accessibilityElement(children: .ignore).accessibilityLabel("\(count) of 3 stars")
    }
}
struct StabilityMeter: View {
    let value: Int
    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<3) { index in
                Image("wr_ui_stability_segment").resizable().scaledToFit().frame(width: 31, height: 16)
                    .opacity(index < value ? 1 : 0.22)
                    .overlay { if index >= value { Image(systemName: "bolt.slash.fill").font(.caption2).foregroundStyle(Palette.cream) } }
            }
        }.accessibilityElement(children: .ignore).accessibilityLabel("Stability \(value) of 3")
    }
}
struct TowerIllustration: View {
    let floors: Int
    var district = 1
    var completed = false
    var showCrane = true
    var body: some View {
        GeometryReader { proxy in
            let count = max(0, min(30, floors))
            let headerHeight: CGFloat = completed ? 54 : showCrane ? 76 : 0
            let floorHeight = max(1, min(32, (proxy.size.height - headerHeight - 68 - CGFloat(max(0, count - 1))) / CGFloat(max(1, count))))
            VStack(spacing: 0) {
                if completed { Image("wr_roof_beacon").resizable().scaledToFit().frame(height: 54).offset(y: 5) }
                else if showCrane {
                    CraneRig().frame(width: 260, height: 76)
                }
                VStack(spacing: 1) {
                    ForEach(Array((0..<count).reversed()), id: \.self) { floor in
                        HStack(spacing: 8) {
                            if floorHeight >= 2 {
                                ForEach(0..<3) { _ in
                                    RoundedRectangle(cornerRadius: min(2, floorHeight * 0.1))
                                        .fill(floor / 6 == 4 ? Palette.navy.opacity(0.8) : Palette.cream.opacity(0.9))
                                        .frame(width: 12, height: max(1.5, min(16, floorHeight * 0.52)))
                                }
                            }
                        }.padding(.horizontal, 18).padding(.vertical, 3)
                            .frame(width: 132, height: floorHeight)
                            .background([Palette.blue, Palette.clay, Color(red: 0.65, green: 0.45, blue: 0.25), Palette.sky, Palette.cream][min(4, floor / 6)])
                            .overlay(alignment: .trailing) { Rectangle().fill(Palette.navy.opacity(0.4)).frame(width: 15) }
                            .overlay(Rectangle().stroke(Palette.navy.opacity(0.2), lineWidth: 1))
                            .overlay {
                                if floorHeight >= 16 {
                                    FacadeSurround(asset: String(format: "wr_facade_%02d", min(5, floor / 6 + 1)))
                                }
                            }
                    }
                }
                Image("wr_foundation_platform").resizable().scaledToFit().frame(width: 225, height: 68).offset(y: -16)
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }.accessibilityElement(children: .ignore).accessibilityLabel("Tower with \(floors) completed floors")
    }
}

enum FacadePresentation { case neutral, study, answer, original, review }
struct FacadeBoard: View {
    let pattern: Pattern
    var selected: [Int] = []
    var presentation: FacadePresentation = .neutral
    var highlighted: Int? = nil
    var onTap: ((Int) -> Void)? = nil
    @Environment(\.dynamicTypeSize) private var typeSize
    private var isStudy: Bool { presentation == .study || presentation == .original }
    var body: some View {
        GeometryReader { proxy in
            let gap: CGFloat = 4
            let widthLimit = (proxy.size.width - 44 - CGFloat(pattern.grid.columns - 1) * gap) / CGFloat(pattern.grid.columns)
            let heightLimit = (proxy.size.height - 30 - CGFloat(pattern.grid.rows - 1) * gap) / CGFloat(pattern.grid.rows)
            let cell = max(44, min(62, min(widthLimit, heightLimit)))
            VStack(spacing: gap) {
                ForEach(Array((0..<pattern.grid.rows).reversed()), id: \.self) { row in
                    HStack(spacing: gap) {
                        Text("\(row + 1)").font(.system(size: 12, weight: .bold, design: .rounded)).foregroundStyle(Palette.cream).frame(width: 18).accessibilityHidden(true)
                        ForEach(0..<pattern.grid.columns, id: \.self) { column in
                            let index = row * pattern.grid.columns + column
                            window(index, size: cell).accessibilitySortPriority(Double(pattern.grid.cellCount - index))
                        }
                    }
                }
                if !typeSize.isAccessibilitySize {
                    HStack(spacing: gap) {
                        Color.clear.frame(width: 18, height: 14)
                        ForEach(0..<pattern.grid.columns, id: \.self) { column in
                            Text("\(column + 1)").font(.system(size: 11, weight: .bold)).foregroundStyle(Palette.cream).frame(width: cell, height: 14)
                        }
                    }.accessibilityHidden(true)
                }
            }.padding(.horizontal, 9).padding(.vertical, 6)
                .background(Palette.navy, in: RoundedRectangle(cornerRadius: 14))
                .overlay {
                    FacadeSurround(asset: String(format: "wr_facade_%02d", min(5, max(1, pattern.difficultyBand))))
                        .allowsHitTesting(false).accessibilityHidden(true).padding(-6)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .accessibilityElement(children: .contain)
    }
    private func signal(_ index: Int) -> Bool {
        guard isStudy else { return false }
        return pattern.rule == .sequence ? highlighted == index : pattern.targetCells.contains(index)
    }
    private func distractor(_ index: Int) -> Bool { isStudy && pattern.rule == .focus && pattern.distractorCells.contains(index) }
    private func label(_ index: Int) -> String {
        var text = pattern.grid.coordinate(index)
        if isStudy {
            if signal(index) { text += ", gold circle" }
            else if distractor(index) { text += ", blue diamond, distractor" }
        } else if presentation == .review {
            if selected.contains(index) { text += pattern.targetCells.contains(index) ? ", correct" : ", extra" }
            else if pattern.targetCells.contains(index) { text += ", missed" }
        } else if presentation == .answer, pattern.rule != .sequence {
            text += selected.contains(index) ? ", selected" : ", not selected"
        }
        return text
    }
    @ViewBuilder private func window(_ index: Int, size: CGFloat) -> some View {
        let marked = presentation == .answer && pattern.rule != .sequence && selected.contains(index)
        let reviewing = presentation == .review
        let correct = reviewing && selected.contains(index) && pattern.targetCells.contains(index)
        let missed = reviewing && !selected.contains(index) && pattern.targetCells.contains(index)
        let extra = reviewing && selected.contains(index) && !pattern.targetCells.contains(index)
        let content = RoundedRectangle(cornerRadius: 7)
            .fill(signal(index) ? Palette.gold : Palette.window)
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(marked ? Palette.sky : Palette.rim, style: StrokeStyle(lineWidth: marked ? 3 : 1.5, dash: missed ? [4, 3] : [])))
            .overlay {
                if signal(index) { Circle().fill(Palette.navy).frame(width: 12, height: 12) }
                else if distractor(index) { Rectangle().fill(Palette.blue).frame(width: 15, height: 15).overlay(Rectangle().stroke(Palette.cream, lineWidth: 2)).rotationEffect(.degrees(45)) }
                else if marked || correct { Image(systemName: "checkmark").font(.system(size: 19, weight: .bold)).foregroundStyle(Palette.cream) }
                else if extra { Image(systemName: "xmark").font(.system(size: 18, weight: .bold)).foregroundStyle(Palette.cream).padding(5).background(Palette.clay, in: RoundedRectangle(cornerRadius: 4)) }
                else if missed { Image(systemName: "minus").font(.system(size: 18, weight: .bold)).foregroundStyle(Palette.cream) }
            }
            .overlay { if highlighted == index && !isStudy { RoundedRectangle(cornerRadius: 7).stroke(Palette.gold, lineWidth: 3) } }
            .frame(width: size, height: size)
        if let onTap, presentation == .answer {
            Button { onTap(index) } label: { content }.buttonStyle(.plain)
                .accessibilityLabel(label(index)).accessibilityHint(pattern.rule == .sequence ? "Add this window to the sequence" : "Toggle selection")
        } else { content.accessibilityElement(children: .ignore).accessibilityLabel(label(index)) }
    }
}

/// Nine regions keep source-pixel corner dimensions out of point-based layout.
private struct FacadeSurround: View {
    let asset: String
    var body: some View {
        StretchableArtwork(asset: asset, xCuts: [0, 0.15, 0.85, 1], yCuts: [0, 0.14, 0.88, 1],
                           edgeWidth: 10, edgeHeight: 6, openCenter: true)
    }
}
private struct StretchableArtwork: View {
    let asset: String
    let xCuts: [CGFloat]
    let yCuts: [CGFloat]
    let edgeWidth: CGFloat
    let edgeHeight: CGFloat
    var openCenter = false
    var body: some View {
        GeometryReader { proxy in
            let dx: [CGFloat] = [0, edgeWidth, proxy.size.width - edgeWidth, proxy.size.width]
            let dy: [CGFloat] = [0, edgeHeight, proxy.size.height - edgeHeight, proxy.size.height]
            ZStack(alignment: .topLeading) {
                ForEach(0..<9) { part in
                    let column = part % 3
                    let row = part / 3
                    if part != 4 || !openCenter {
                        let width = max(0, dx[column + 1] - dx[column])
                        let height = max(0, dy[row + 1] - dy[row])
                        let scaledWidth = width / (xCuts[column + 1] - xCuts[column])
                        let scaledHeight = height / (yCuts[row + 1] - yCuts[row])
                        Image(decorative: asset).resizable().frame(width: scaledWidth, height: scaledHeight)
                            .accessibilityHidden(true)
                            .offset(x: -xCuts[column] * scaledWidth, y: -yCuts[row] * scaledHeight)
                            .frame(width: width, height: height, alignment: .topLeading).clipped()
                            .offset(x: dx[column], y: dy[row])
                    }
                }
            }
        }.accessibilityHidden(true).allowsHitTesting(false)
    }
}

struct CraneRig: View {
    var body: some View {
        GeometryReader { proxy in
            let scale = proxy.size.width / 1230
            let anchor = CGPoint(x: 700 * scale, y: 216 * scale)
            ZStack(alignment: .topLeading) {
                Image("wr_crane_jib").resizable().scaledToFit().frame(width: proxy.size.width, height: 330 * scale)
                Path { path in
                    path.move(to: anchor)
                    path.addLine(to: CGPoint(x: anchor.x, y: proxy.size.height - 21))
                }.stroke(Palette.navy, lineWidth: 1.5)
                Image("wr_crane_hook").resizable().scaledToFit().frame(width: 18, height: 23)
                    .position(x: anchor.x, y: proxy.size.height - 11.5)
            }
        }.accessibilityHidden(true)
    }
}
