import SnapCore
import Testing

@Suite struct SystemTilingTests {
    private func tiling(ignored: Bool = false, _ settings: [String: Bool]) -> SystemTiling {
        SystemTiling(ignored: ignored) { settings[$0] }
    }

    @Test func missingKeysMeanOn() {
        #expect(tiling([:]).pausesDragging)
        #expect(tiling([:]).takesTopEdge)
        #expect(tiling([:]).usesOption)
        #expect(tiling(["EnableTopTilingByEdgeDrag": false]).pausesDragging)
        #expect(!tiling(["EnableTilingOptionAccelerator": false]).usesOption)
    }

    @Test func missingTopSettingFollowsTheEdgeSetting() {
        #expect(!tiling(["EnableTilingByEdgeDrag": false]).pausesDragging)
        #expect(!tiling(["EnableTilingByEdgeDrag": false]).takesTopEdge)
    }

    @Test func topSettingAloneOnlyTakesTheTopEdge() {
        let top = tiling(["EnableTilingByEdgeDrag": false, "EnableTopTilingByEdgeDrag": true])
        #expect(!top.pausesDragging && top.takesTopEdge)
    }

    @Test func ignoringOnlyLiftsThePause() {
        #expect(!tiling(ignored: true, [:]).pausesDragging)
        #expect(!tiling(ignored: true, [:]).takesTopEdge)
        #expect(tiling(ignored: true, [:]).usesOption)
    }
}
