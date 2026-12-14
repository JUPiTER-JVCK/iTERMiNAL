import SwiftUI

/// A settings form row whose choice is drawn as every exclusive choice in the
/// app is (`PanelChoice`).
///
/// It lays out as a form row — the title at the leading edge,
/// the control at the trailing one — as a `Picker` does.
struct PillSegmentedPicker<Value: Hashable>: View {
    struct Option: Identifiable {
        let value: Value
        let label: String
        var id: Value { value }
    }

    let title: String
    @Binding var selection: Value
    let options: [Option]

    init(title: String, selection: Binding<Value>, values: [Value], label: (Value) -> String) {
        self.title = title
        self._selection = selection
        self.options = values.map { Option(value: $0, label: label($0)) }
    }

    var body: some View {
        LabeledContent(title) {
            PanelChoice(title: title,
                        options: options.map { PanelChoiceOption(value: $0.value, label: $0.label) },
                        selection: $selection)
        }
    }
}
