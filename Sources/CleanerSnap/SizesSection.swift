import SnapCore
import SwiftUI

/// How large halves and thirds are, as numbers and as a display with dividers to drag.
struct SizesSection: View {
    @Bindable private var settings = Settings.shared

    var body: some View {
        Section {
            SplitRow(title: "Halves", names: ["Left", "Right"], split: $settings.halves)
            SplitRow(title: "Thirds", names: ["Left", "Centre", "Right"], split: $settings.thirds)
        } header: {
            Text("Sizes")
        } footer: {
            HStack(alignment: .top) {
                Text("Drag a divider or type a number. Left also sets the top half, and the top third on a display that is taller than it is wide.")
                    .font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                Spacer()
                Button("Restore Defaults") {
                    settings.halves = .halves
                    settings.thirds = .thirds
                }
                .disabled(settings.halves == .halves && settings.thirds == .thirds)
            }
        }
    }
}

private struct SplitRow: View {
    let title: String
    let names: [String]
    @Binding var split: Split

    var body: some View {
        HStack(spacing: 20) {
            SplitDisplay(split: $split)
            VStack(alignment: .leading, spacing: 6) {
                Text(title)
                ForEach(names.indices, id: \.self) { i in
                    LabeledContent(names[i]) {
                        PercentField(name: "\(title), \(names[i])", value: split.parts[i]) { split.set(i, to: $0) }
                    }
                    .controlSize(.small).foregroundStyle(.secondary)
                }
            }
        }
    }
}

private struct PercentField: View {
    let name: String
    let value: Int
    let set: (Int) -> Void
    @State private var text = ""
    @FocusState private var isFocused

    var body: some View {
        HStack(spacing: 3) {
            TextField(name, text: $text)
                .labelsHidden().textFieldStyle(.roundedBorder).multilineTextAlignment(.trailing).monospacedDigit()
                .frame(width: 44)
                .focused($isFocused)
                .onSubmit(commit)
                .onChange(of: isFocused) { if !isFocused { commit() } }
                .onChange(of: value, initial: true) { text = "\(value)" }
                // No part is smaller than two digits, so one digit is a number half typed.
                .onChange(of: text) { if let number, number >= 10 { set(number) } }
            Text("%")
        }
    }

    /// What was typed, unless that is the size already.
    private var number: Int? {
        Int(text.trimmingCharacters(in: CharacterSet(charactersIn: " %"))).flatMap { $0 == value ? nil : $0 }
    }

    private func commit() {
        if let number { set(number) }
        // The number may have been out of range, or no number at all.
        text = "\(value)"
    }
}

private struct SplitDisplay: View {
    @Binding var split: Split
    /// Where the divider was when the drag began.
    @State private var start: Int?
    private let size = CGSize(width: 176, height: 110)

    var body: some View {
        HStack(spacing: 0) {
            ForEach(split.parts.indices, id: \.self) { i in
                RoundedRectangle(cornerRadius: 4).fill(.tint.opacity(0.25))
                    .strokeBorder(.tint, lineWidth: 1)
                    .overlay { Text("\(split.parts[i])").font(.caption).monospacedDigit().fixedSize() }
                    .padding(1.5)
                    .frame(width: size.width * CGFloat(split.parts[i]) / 100)
            }
        }
        .frame(width: size.width, height: size.height)
        .overlay(alignment: .leading) {
            ForEach(split.dividers.indices, id: \.self) { i in
                Capsule().fill(.primary.opacity(0.6)).frame(width: 3, height: 24)
                    .frame(width: 14, height: size.height).contentShape(.rect)
                    .pointerStyle(.columnResize)
                    .gesture(drag(i))
                    .offset(x: size.width * split.dividers[i] - 7)
            }
        }
        .padding(4)
        .background(.quaternary, in: .rect(cornerRadius: 8))
        .accessibilityHidden(true)
    }

    private func drag(_ i: Int) -> some Gesture {
        DragGesture(minimumDistance: 1, coordinateSpace: .global)
            .onChanged { drag in
                let from = start ?? split.parts[...i].reduce(0, +)
                start = from
                split.moveDivider(i, to: from + Int((drag.translation.width / size.width * 100).rounded()))
            }
            .onEnded { _ in start = nil }
    }
}
