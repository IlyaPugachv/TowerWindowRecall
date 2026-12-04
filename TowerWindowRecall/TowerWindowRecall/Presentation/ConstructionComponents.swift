import SwiftUI

// Shared material and geometry keep the tutorial, live board, and review consistent.
enum Palette {
    static let sky = Color(red: 73/255, green: 184/255, blue: 232/255)
    static let blue = Color(red: 24/255, green: 123/255, blue: 194/255)
    static let gold = Color(red: 1, green: 196/255, blue: 61/255)
    static let inkBlue = Color(red: 0.035, green: 0.39, blue: 0.60)
    static let night = Color(red: 12/255, green: 24/255, blue: 43/255)
    static let panel = Color(red: 17/255, green: 35/255, blue: 56/255)
    static let panelTop = Color(red: 25/255, green: 51/255, blue: 78/255)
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
    var artwork: String? = nil
    var showsYardMotion = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    var body: some View {
        let backgroundDistrict = min(5, max(1, district))
        let asset = artwork ?? DistrictDefinition.backgroundAssetID(for: backgroundDistrict)
        GeometryReader { proxy in
            if reduceTransparency {
                Palette.night
            } else {
                DistrictBackdrop(asset: asset, speed: motionSpeed,
                                 moving: animated && scenePhase == .active && !paused && !reduceMotion,
                                 yardDistrict: showsYardMotion ? backgroundDistrict : nil)
                    .frame(width: proxy.size.width, height: proxy.size.height)
            }
        }
        .background(Palette.night)
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct ConstructionButton: View {
    let title: String
    var systemImage: String? = nil
    let imageAsset: String?
    var secondary = false
    var sound = true
    let haptic: Bool
    let rivetStep: RivetStep?
    let usesGoldArtwork: Bool
    let action: () -> Void
    init(_ title: String, systemImage: String? = nil, imageAsset: String? = nil, secondary: Bool = false, sound: Bool = true, haptic: Bool = true,
         rivetStep: RivetStep? = nil, usesGoldArtwork: Bool = false, action: @escaping () -> Void) {
        self.imageAsset = imageAsset
        self.haptic = haptic
        self.rivetStep = rivetStep
        self.usesGoldArtwork = usesGoldArtwork
        self.title = title; self.systemImage = systemImage; self.secondary = secondary; self.sound = sound; self.action = action
    }
    init(title: String, systemImage: String? = nil, secondary: Bool = false, action: @escaping () -> Void) {
        self.init(title, systemImage: systemImage, secondary: secondary, action: action)
    }
    var body: some View {
        Button {
            if haptic { AudioFeedback.shared.buttonTap(sound: sound) }
            else if sound { AudioFeedback.shared.play(.uiTap) }
            action()
        } label: {
            HStack(spacing: 8) {
                if let imageAsset {
                    Image(decorative: imageAsset)
                        .renderingMode(.original)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 28, height: 28)
                } else if let systemImage {
                    Image(systemName: systemImage)
                }
                Text(title).multilineTextAlignment(.center)
            }.font(.yardDisplay(.title3))
                .padding(.horizontal, 12)
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 48)
                .contentShape([.interaction, .accessibility], Rectangle())
        }.buttonStyle(ConstructionButtonStyle(secondary: secondary, rivetStep: rivetStep, usesGoldArtwork: usesGoldArtwork))
            .accessibilityLabel(title)
    }
}
struct ConstructionButtonStyle: ButtonStyle {
    var secondary = false
    var destructive = false
    var rivetStep: RivetStep?
    var usesGoldArtwork = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(secondary || destructive ? Color.white : Palette.navy)
            .background { face }
            .rivetTarget(rivetStep) { face }
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .offset(y: configuration.isPressed && !reduceMotion ? 2 : 0)
            .brightness(configuration.isPressed ? -0.07 : 0)
            .opacity(enabled ? 1 : 0.55)
            .animation(reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.86), value: configuration.isPressed)
    }

    @ViewBuilder private var face: some View {
        if usesGoldArtwork {
            StretchableArtwork(asset: "wr_ui_button_gold",
                               xCuts: [0, 66.0 / 720, 654.0 / 720, 1],
                               yCuts: [11.0 / 192, 0.25, 0.75, 181.0 / 192], edgeWidth: 15, edgeHeight: 10)
        } else {
            gradientFace
        }
    }

    private var gradientFace: some View {
        let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
        let colors: [Color]
        if destructive {
            colors = [Color(red: 0.61, green: 0.22, blue: 0.17), Color(red: 0.39, green: 0.11, blue: 0.10)]
        } else if secondary {
            colors = [Color(red: 0.11, green: 0.39, blue: 0.68), Color(red: 0.06, green: 0.27, blue: 0.51)]
        } else {
            colors = [Color(red: 1.0, green: 0.86, blue: 0.42), Color(red: 0.96, green: 0.61, blue: 0.12)]
        }
        return shape.fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
            .overlay {
                shape.strokeBorder(Palette.navy, lineWidth: 1)
            }
            .allowsHitTesting(false)
    }
}

extension View {
    func arcadePanel(radius: CGFloat = 15) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background {
            shape.fill(
                LinearGradient(colors: [Palette.panelTop, Palette.panel], startPoint: .top, endPoint: .bottom)
            )
            .overlay {
                shape.strokeBorder(Palette.sky.opacity(0.55), lineWidth: 1.5)
            }
            .shadow(color: Color.black.opacity(0.45), radius: 3, y: 3)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

struct ConstructionPanel<Content: View>: View {
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(Palette.cream)
            .arcadePanel()
    }
}
struct StarsView: View {
    let count: Int
    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<3) { index in
                if index < count {
                    Image("wr_ui_star").resizable().scaledToFit().frame(width: 24, height: 24)
                } else { Image(systemName: "star").foregroundStyle(Palette.cream.opacity(0.72)).frame(width: 24, height: 24) }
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
    var completed = false
    var showCrane = true
    var swayingCrane = false

    var body: some View {
        GeometryReader { proxy in
            let count = min(30, max(0, floors))
            // A compact skyline represents the upper stories in sections as the tower grows.
            // Each earned floor adds height while the facade artwork keeps its original proportions.
            let sections = CGFloat(min(3, count)) + CGFloat(max(0, count - 3)) / 8
            let visibleSections = Int(ceil(sections))
            let facadeRatio: CGFloat = 245 / 720
            let rise: CGFloat = 0.245
            let bodyRatio = sections == 0 ? 0 : facadeRatio + (sections - 1) * rise
            let crownRatio: CGFloat = completed ? 0.36 : showCrane ? 0.51 : 0
            let width = min(162, proxy.size.width / 1.65,
                            max(1, proxy.size.height - 6) / (crownRatio + bodyRatio + 0.30))
            VStack(spacing: 0) {
                if completed {
                    Image(decorative: "wr_roof_beacon").resizable().scaledToFit()
                        .frame(height: width * crownRatio)
                } else if showCrane {
                    CraneRig(swaying: swayingCrane)
                        .frame(width: width * 1.58, height: width * crownRatio)
                }
                if visibleSections > 0 {
                    VStack(spacing: -width * (facadeRatio - rise)) {
                        ForEach(0..<visibleSections, id: \.self) { _ in
                            Image(decorative: "wr_loader_floor").resizable()
                                .frame(width: width, height: width * facadeRatio)
                        }
                    }
                    .frame(height: bodyRatio * width, alignment: .top)
                    .clipped()
                }
                Image(decorative: "wr_foundation_platform").resizable().scaledToFit()
                    .frame(width: width * 1.20, height: width * 0.36)
                    .padding(.top, -width * 0.06)
            }
            .padding(.bottom, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }.accessibilityElement(children: .ignore).accessibilityLabel("Tower with \(floors) completed floors")
    }
}

enum FacadePresentation { case neutral, study, answer, original, review }
struct FacadeBoard: View {
    let pattern: Pattern
    var selected: [Int] = []
    var presentation: FacadePresentation = .neutral
    var highlighted: Int? = nil
    var signalNumber: Int? = nil
    var expanded = false
    var onTap: ((Int) -> Void)? = nil
    @Environment(\.dynamicTypeSize) private var typeSize
    private var isStudy: Bool { presentation == .study || presentation == .original }
    var body: some View {
        GeometryReader { proxy in
            let gap: CGFloat = expanded ? 6 : 4
            let side: CGFloat = expanded ? 22 : 15
            let top: CGFloat = expanded ? 26 : 12
            let bottom: CGFloat = expanded ? 24 : 12
            let axisHeight: CGFloat = typeSize.isAccessibilitySize ? 0 : 14 + gap
            let widthLimit = (proxy.size.width - side * 2 - CGFloat(pattern.grid.columns - 1) * gap) / CGFloat(pattern.grid.columns)
            let heightLimit = (proxy.size.height - top - bottom - axisHeight - CGFloat(pattern.grid.rows - 1) * gap) / CGFloat(pattern.grid.rows)
            let cell = max(expanded ? 44 : 1, min(expanded ? 100 : 62, min(widthLimit, heightLimit)))
            let backing = RoundedRectangle(cornerRadius: 14).fill(Palette.navy)
            let surround = FacadeSurround(asset: String(format: "wr_facade_%02d", min(5, max(1, pattern.difficultyBand))),
                                         edgeWidth: expanded ? 22 : 10, edgeHeight: expanded ? 26 : 6)
            VStack(spacing: gap) {
                ForEach(Array((0..<pattern.grid.rows).reversed()), id: \.self) { row in
                    HStack(spacing: gap) {
                        ForEach(0..<pattern.grid.columns, id: \.self) { column in
                            let index = row * pattern.grid.columns + column
                            window(index, size: cell).accessibilitySortPriority(Double(pattern.grid.cellCount - index))
                        }
                    }
                }
                if !typeSize.isAccessibilitySize {
                    HStack(spacing: gap) {
                        ForEach(0..<pattern.grid.columns, id: \.self) { column in
                            Text("\(column + 1)").font(.custom("Barlow-SemiBold", fixedSize: 12))
                                .foregroundStyle(Palette.cream.opacity(0.8)).frame(width: cell, height: 14)
                        }
                    }.accessibilityHidden(true)
                }
            }
            .padding(.horizontal, side).padding(.top, top).padding(.bottom, bottom)
            .background { backing }
            .overlay { surround.allowsHitTesting(false).accessibilityHidden(true) }
            .shadow(color: .black.opacity(expanded ? 0.4 : 0.2), radius: expanded ? 10 : 3, y: expanded ? 7 : 2)
            .rivetTarget(presentation == .answer ? .recall : nil) {
                ZStack { backing; surround }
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
            if signal(index), let signalNumber { text += ", signal \(signalNumber)" }
            else if signal(index) { text += ", gold circle" }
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
        let highlightedAnswer = highlighted == index && !isStudy
        let lit = signal(index) || marked || correct || highlightedAnswer
        let content = Image(decorative: lit ? "wr_game_window_lit" : "wr_game_window_idle")
            .resizable().scaledToFit()
            .frame(width: size, height: size)
            .shadow(color: lit ? Palette.gold.opacity(0.5) : .clear, radius: 5)
            .overlay {
                Group {
                    if signal(index), let signalNumber {
                        Text("\(signalNumber)").font(.custom("BarlowCondensed-Bold", fixedSize: max(20, size * 0.36)))
                            .foregroundStyle(Palette.navy).monospacedDigit()
                    } else if signal(index) {
                        Image(systemName: "circle.fill").foregroundStyle(Palette.navy)
                    } else if distractor(index) {
                        Image(systemName: "diamond.fill").foregroundStyle(Palette.sky)
                    } else if extra {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(Color.white, Palette.clay)
                    } else if missed {
                        Image(systemName: "minus.circle.fill").foregroundStyle(Palette.navy, Palette.gold)
                    }
                }
                .font(.system(size: max(16, size * 0.25), weight: .black))
                .offset(y: size * 0.04)
                .allowsHitTesting(false)
            }
        // Signal artwork changes instantly: a fade must not extend memorisation time.
        if let onTap, presentation == .answer {
            Button { onTap(index) } label: { content.contentShape(Rectangle()) }
                .buttonStyle(GameWindowPressStyle())
                .accessibilityLabel(label(index))
                .accessibilityAddTraits(marked ? .isSelected : [])
                .accessibilityHint(pattern.rule == .sequence ? "Add this window to the sequence" : "Toggle selection")
        } else {
            content.accessibilityElement(children: .ignore).accessibilityLabel(label(index))
        }
    }
}

struct GameWindowPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
            .brightness(configuration.isPressed ? 0.06 : 0)
            .animation(reduceMotion ? nil : .spring(response: 0.2, dampingFraction: 0.75), value: configuration.isPressed)
    }
}

/// Nine regions keep source-pixel corner dimensions out of point-based layout.
private struct FacadeSurround: View {
    let asset: String
    var edgeWidth: CGFloat = 10
    var edgeHeight: CGFloat = 6
    var body: some View {
        StretchableArtwork(asset: asset, xCuts: [0, 0.15, 0.85, 1], yCuts: [0, 0.14, 0.88, 1],
                           edgeWidth: edgeWidth, edgeHeight: edgeHeight, openCenter: true)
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
    let swaying: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            let scale = proxy.size.width / 1230
            let anchor = CGPoint(x: 700 * scale, y: 216 * scale)
            let moving = swaying && !reduceMotion
            ZStack(alignment: .topLeading) {
                Image("wr_crane_jib").resizable().scaledToFit()
                    .frame(width: proxy.size.width, height: 330 * scale)
                TimelineView(.animation(minimumInterval: 1.0 / 20, paused: !moving)) { timeline in
                    let phase = timeline.date.timeIntervalSinceReferenceDate * 2 * .pi / 4.8
                    let hookX = anchor.x + (moving ? CGFloat(sin(phase)) * 3.5 : 0)
                    ZStack {
                        Path { path in
                            path.move(to: anchor)
                            path.addLine(to: CGPoint(x: hookX, y: proxy.size.height - 21))
                        }.stroke(Palette.navy, lineWidth: 1.5)
                        Image("wr_crane_hook").resizable().scaledToFit().frame(width: 18, height: 23)
                            .position(x: hookX, y: proxy.size.height - 11.5)
                    }
                }
            }
        }.accessibilityHidden(true)
    }
}
