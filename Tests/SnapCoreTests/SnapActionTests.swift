import CoreGraphics
import SnapCore
import Testing

/// Saved settings use the raw values, so renaming a case would lose people's shortcuts.
@Test func rawValuesAreStable() {
    #expect(SnapAction.allCases.map(\.rawValue) == [
        "leftHalf", "rightHalf", "topHalf", "bottomHalf", "maximise", "topLeft", "topRight", "bottomLeft", "bottomRight",
        "leftThird", "centreThird", "rightThird", "restore", "centre", "nextDisplay",
        "tile", "makeMain", "float", "keepApp",
    ])
}

@Test func menuSuitsTheDisplay() {
    func menu(_ display: Display, tiled: Set<CGDirectDisplayID> = []) -> [String] {
        SnapAction.groups.flatMap(\.actions).filter { $0.isInMenu(on: display, tiled: tiled) }.map { $0.title(on: display) }
    }
    let other = ["Maximise", "Restore", "Centre", "Next display", "Tile this display"]
    let quarters = ["Top left quarter", "Top right quarter", "Bottom left quarter", "Bottom right quarter"]
    #expect(menu(.main) == ["Left half", "Right half", "Top half", "Bottom half"] + quarters + ["Left third", "Centre third", "Right third"] + other)
    #expect(menu(.standing) == ["Top half", "Bottom half"] + quarters + ["Top third", "Middle third", "Bottom third"] + other)
    #expect(menu(.main, tiled: [1]) == other + ["Make main window", "Float window", "Keep app on this display"])
    // Another display is tiled.
    #expect(menu(.main, tiled: [2]) == menu(.main) + ["Keep app on this display"])
}

@Test func everyActionIsInOneGroup() {
    let grouped = SnapAction.groups.flatMap(\.actions)
    #expect(grouped.count == SnapAction.allCases.count)
    #expect(Set(grouped) == Set(SnapAction.allCases))
}
