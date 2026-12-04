import SwiftUI

struct HowToPlayView: View {
    @Environment(\.dismiss) private var dismiss
    var onGuidedPractice: () -> Void

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    HStack(alignment: .center, spacing: 14) {
                        Image(decorative: "wr_onboarding_recall")
                            .resizable().scaledToFit().frame(width: 72, height: 82)
                        Text("Remember the windows").font(.yardDisplay(.title))
                            .accessibilityAddTraits(.isHeader)
                    }
                    Text("Watch the gold windows. When they fade, tap the same places. Tap again to remove a mark. Use Clear to start your answer again.")
                        .fixedSize(horizontal: false, vertical: true)
                    Divider()
                    instruction("Follow the light", symbol: "point.topleft.down.curvedto.point.bottomright.up",
                                text: "Repeat the windows in the order they light up. A window may appear more than once. Undo removes your last step. Enter every step, then tap Check.")
                    Divider()
                    instruction("Choose the right signals", symbol: "circle.lefthalf.filled",
                                text: "Remember gold circles. Leave blue diamonds unmarked. Shapes and colors distinguish the signals. Your blue selection outline never tells you whether a window is correct.")
                    Divider()
                    instruction("Keep your tower standing", symbol: "building.2.fill",
                                text: "You have three chances per campaign level. Every exact match builds one floor and earns stars for the stability you have left. A wrong answer removes one segment. Rebuild starts a new cycle after a collapse. Your completed floors always remain.")
                    Divider()
                    instruction("Take your time", symbol: "hand.tap.fill",
                                text: "The answer phase has no timer. Nothing is submitted automatically. Pause keeps your answer, but interrupting a pattern means starting its study again. Endless Tower unlocks after Level 6.")
                    ConstructionPanel {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Guided Study").font(.yardDisplay(.title2)).accessibilityAddTraits(.isHeader)
                            Text("Practice at your own pace. Hide the pattern when you are ready, or move through a sequence one signal at a time. Guided attempts are saved separately from standard study.")
                            ConstructionButton(title: "Open Guided Practice", systemImage: "hand.raised.fill") {
                                dismiss()
                                onGuidedPractice()
                            }
                        }
                    }
                }
                .font(.yardBody(.body)).lineSpacing(2)
                .padding(16).arcadePanel()
                .padding(20).frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
            .background { SceneBackground(animated: false) }
            .toolbarBackground(Palette.cream, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .foregroundStyle(Palette.navy)
            .navigationTitle("How to Play")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("How to Play").font(.yardDisplay(.title2)).accessibilityAddTraits(.isHeader)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.font(.yardBody(.headline))
                }
            }
            .tint(Palette.inkBlue)
        }
    }

    private func instruction(_ title: String, symbol: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label {
                Text(title)
            } icon: {
                Image(systemName: symbol).font(.yardBody(.headline)).foregroundStyle(Palette.inkBlue)
            }
            .font(.yardDisplay(.title2))
            .accessibilityAddTraits(.isHeader)
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }
}
