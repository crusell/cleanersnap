import SnapCore
import Testing

@Suite struct SystemTilingTests {
    private func tiling(ignored: Bool = false, _ settings: [String: Bool]) -> SystemTiling {
        SystemTiling(ignored: ignored) { settings[$0] }
    }

    @Test func missingKeysMeanOn() {
        #expect(tiling([:]).pausesDragging)
        #expect(tiling([:]).usesOption)
        #expect(tiling(["EnableTilingByEdgeDrag": false]).pausesDragging)
        #expect(tiling(["EnableTopTilingByEdgeDrag": false]).pausesDragging)
    }

    @Test func bothEdgeSettingsMustBeOff() {
        #expect(!tiling(["EnableTilingByEdgeDrag": false, "EnableTopTilingByEdgeDrag": false]).pausesDragging)
        #expect(tiling(["EnableTilingByEdgeDrag": true, "EnableTopTilingByEdgeDrag": false]).pausesDragging)
        #expect(tiling(["EnableTilingByEdgeDrag": false, "EnableTopTilingByEdgeDrag": true]).pausesDragging)
        #expect(!tiling(["EnableTilingOptionAccelerator": false]).usesOption)
    }

    @Test func ignoringOnlyLiftsThePause() {
        #expect(!tiling(ignored: true, [:]).pausesDragging)
        #expect(tiling(ignored: true, [:]).usesOption)
    }
}
