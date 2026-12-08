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

@Test func everyActionIsInOneGroup() {
    let grouped = SnapAction.groups.flatMap(\.actions)
    #expect(grouped.count == SnapAction.allCases.count)
    #expect(Set(grouped) == Set(SnapAction.allCases))
}
