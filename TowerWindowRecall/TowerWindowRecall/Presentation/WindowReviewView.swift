import SwiftUI

struct WindowReviewView: View {
    let result: AttemptResult
    @State private var selectedStep = 0
    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                ConstructionPanel {
                    VStack(spacing: 8) {
                        Text(result.rule.title).font(.title2.bold())
                        Text("\(result.roundedAccuracy)% accuracy").font(.title3.monospacedDigit())
                        Text(result.pattern.guided ? "Guided Study" : "Standard Study").font(.caption)
                    }
                }
                if result.rule == .sequence { sequenceReview }
                else { setReview }
            }.padding(16)
        }.background(SceneBackground(district: result.pattern.difficultyBand))
            .navigationTitle("Window Review").navigationBarTitleDisplayMode(.inline)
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
                }.font(.body)
            }
        }
    }
    private func reviewBoard(title: String, presentation: FacadePresentation, selection: [Int], highlight: Int? = nil) -> some View {
        VStack(spacing: 10) {
            Text(title).font(.headline).foregroundStyle(Palette.navy).padding(8).background(Palette.cream, in: Capsule())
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
                    Text("\(result.correctSteps) of \(result.pattern.sequence.count) steps matched").font(.headline)
                    Text("Tap a step to locate both windows.").font(.caption)
                    ForEach(Array(result.pattern.sequence.enumerated()), id: \.offset) { index, expected in
                        let actual = result.answer.sequence.indices.contains(index) ? result.answer.sequence[index] : nil
                        Button {
                            selectedStep = index
                            AudioFeedback.shared.play(.uiTap)
                        } label: {
                            HStack(alignment: .top) {
                                Image(systemName: actual == expected ? "checkmark.circle.fill" : "xmark.circle.fill")
                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Step \(index + 1)").font(.headline)
                                    Text("Expected: \(result.pattern.grid.coordinate(expected))")
                                    Text("Your answer: \(actual.map(result.pattern.grid.coordinate) ?? "No step")")
                                }
                                Spacer(minLength: 0)
                            }.font(.subheadline).padding(10).frame(maxWidth: .infinity, alignment: .leading)
                                .background(selectedStep == index ? Palette.gold.opacity(0.35) : Color.clear, in: RoundedRectangle(cornerRadius: 12))
                                .foregroundStyle(Palette.navy)
                        }.buttonStyle(.plain)
                    }
                }
            }
        }
    }
}
