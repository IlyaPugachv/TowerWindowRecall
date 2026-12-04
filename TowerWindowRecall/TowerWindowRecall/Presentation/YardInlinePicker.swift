import SwiftUI

/// A compact row of choices with the same VoiceOver semantics as a segmented picker.
struct YardInlinePicker<Choice: Hashable>: View {
    let label: String
    let choices: [Choice]
    @Binding var selection: Choice
    let title: (Choice) -> String
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(_ label: String, choices: [Choice], selection: Binding<Choice>, title: @escaping (Choice) -> String) {
        self.label = label
        self.choices = choices
        self._selection = selection
        self.title = title
    }

    var body: some View {
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 3) {
                ForEach(choices, id: \.self) { choice in option(choice) }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel(label)
        } else {
            HStack(spacing: 0) {
                ForEach(choices, id: \.self) { choice in
                    option(choice)
                    if choice != choices.last {
                        Divider().frame(height: 18)
                    }
                }
            }
            .accessibilityRepresentation {
                Picker(label, selection: feedbackSelection) {
                    ForEach(choices, id: \.self) { choice in Text(title(choice)).tag(choice) }
                }
                .pickerStyle(.segmented)
            }
        }
    }

    private var feedbackSelection: Binding<Choice> {
        Binding(get: { selection }, set: { choice in
            guard choice != selection else {
                AudioFeedback.shared.buttonTap()
                return
            }
            selection = choice
            AudioFeedback.shared.choiceChanged()
        })
    }

    private func option(_ choice: Choice) -> some View {
        Button {
            feedbackSelection.wrappedValue = choice
        } label: {
            Text(title(choice))
                .font(.yardBody(.subheadline))
                .fontWeight(choice == selection ? .bold : .regular)
                .foregroundStyle(choice == selection ? Palette.navy : Palette.cream)
                .padding(.horizontal, 6)
                .frame(minWidth: 44, maxWidth: .infinity, minHeight: 44, alignment: typeSize.isAccessibilitySize ? .leading : .center)
                .background {
                    if choice == selection {
                        let shape = RoundedRectangle(cornerRadius: 8)
                        shape.fill(Palette.gold)
                            .overlay { shape.strokeBorder(Palette.navy.opacity(0.55), lineWidth: 1) }
                            .padding(2)
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(choice == selection ? .isSelected : [])
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: selection)
    }
}
