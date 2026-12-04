import SwiftUI

struct WindowReviewView: View {
    let result: AttemptResult
    @State private var selectedStep = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ConstructionPanel {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(result.rule.title).font(.yardDisplay(.title)).accessibilityAddTraits(.isHeader)
                            Text("\(result.roundedAccuracy)% accuracy").font(.yardDisplay(.title2)).monospacedDigit()
                                .foregroundStyle(Palette.inkBlue)
                            Text(result.pattern.guided ? "Guided Study" : "Standard Study").font(.yardBody(.subheadline))
                        }
                        Spacer(minLength: 0)
                        Image(decorative: "wr_ui_record_emblem")
                            .resizable().scaledToFit().frame(width: 52, height: 52)
                    }
                }
                if result.rule == .sequence { sequenceReview }
                else { setReview }
            }
            .font(.yardBody(.body)).foregroundStyle(Palette.navy)
            .padding(20).frame(maxWidth: 480).frame(maxWidth: .infinity)
        }.background(SceneBackground(district: result.pattern.difficultyBand))
            .navigationTitle("Window Review").navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Palette.cream, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
    }
    private var boardHeight: CGFloat { CGFloat(result.pattern.grid.rows) * 52 + 30 }
    private var setReview: some View {
        VStack(spacing: 18) {
            reviewBoard(title: "Original", presentation: .original, selection: [])
            reviewBoard(title: "Your Answer", presentation: .review, selection: Array(result.answer.selectedCells))
            ConstructionPanel {
                VStack(alignment: .leading, spacing: 12) {
                    Label("Correct · \(result.correctCells.count)", systemImage: "checkmark")
                    Label("Missed · \(result.missedCells.count)", systemImage: "minus")
                    Label("Extra · \(result.extraCells.count)", systemImage: "xmark")
                    if result.rule == .focus { Label("Blue diamond · Distractor", systemImage: "diamond") }
                    Divider()
                    if result.missedCells.isEmpty && result.extraCells.isEmpty { Text("Every window is in the right place.") }
                    ForEach(result.missedCells, id: \.self) { cell in Text("Missed — \(result.pattern.grid.coordinate(cell))") }
                    ForEach(result.extraCells, id: \.self) { cell in
                        Text("Extra — \(result.pattern.grid.coordinate(cell))\(result.pattern.distractorCells.contains(cell) ? " · Distractor" : "")")
                    }
                }.font(.yardBody(.body))
            }
        }
    }
    private func reviewBoard(title: String, presentation: FacadePresentation, selection: [Int], highlight: Int? = nil) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.yardDisplay(.title2)).foregroundStyle(Palette.navy)
                .padding(.horizontal, 14).padding(.vertical, 4)
                .arcadePanel()
                .accessibilityAddTraits(.isHeader)
            FacadeBoard(pattern: result.pattern, selected: selection, presentation: presentation, highlighted: highlight)
                .frame(height: boardHeight)
        }
    }
    private var sequenceReview: some View {
        VStack(spacing: 18) {
            reviewBoard(title: "Expected · Step \(selectedStep + 1)", presentation: .study, selection: [], highlight: result.pattern.sequence.indices.contains(selectedStep) ? result.pattern.sequence[selectedStep] : nil)
            reviewBoard(title: "Your Answer · Step \(selectedStep + 1)", presentation: .neutral, selection: [], highlight: result.answer.sequence.indices.contains(selectedStep) ? result.answer.sequence[selectedStep] : nil)
            ConstructionPanel {
                VStack(alignment: .leading, spacing: 10) {
                    Text("\(result.correctSteps) of \(result.pattern.sequence.count) steps matched").font(.yardBody(.headline))
                    Text("Tap a step to locate both windows.").font(.yardBody(.caption))
                    ForEach(Array(result.pattern.sequence.enumerated()), id: \.offset) { index, expected in
                        let actual = result.answer.sequence.indices.contains(index) ? result.answer.sequence[index] : nil
                        Button {
                            selectedStep = index
                            AudioFeedback.shared.play(.uiTap)
                        } label: {
                            HStack(alignment: .top) {
                                Image(systemName: actual == expected ? "checkmark.circle.fill" : "xmark.circle.fill")
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Step \(index + 1)").font(.yardBody(.headline))
                                    Text("Expected: \(result.pattern.grid.coordinate(expected))")
                                    Text("Your answer: \(actual.map(result.pattern.grid.coordinate) ?? "No step")")
                                }
                                Spacer(minLength: 0)
                            }.font(.yardBody(.subheadline)).padding(10).frame(maxWidth: .infinity, alignment: .leading)
                                .background(selectedStep == index ? Palette.gold.opacity(0.38) : Color.clear, in: RoundedRectangle(cornerRadius: 10))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 10).strokeBorder(Palette.navy, lineWidth: 1.5)
                                        .opacity(selectedStep == index ? 1 : 0)
                                }
                                .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: selectedStep)
                                .foregroundStyle(Palette.navy)
                        }.buttonStyle(.plain)
                            .accessibilityAddTraits(selectedStep == index ? .isSelected : [])
                    }
                }
            }
        }
    }
}
