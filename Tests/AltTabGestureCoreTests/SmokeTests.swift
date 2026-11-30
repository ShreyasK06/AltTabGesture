import Testing
@testable import AltTabGestureCore

@Test func configDefaults() {
    #expect(GestureConfig().stepThreshold == 0.08)
    #expect(GestureConfig().settleFrames == 3)
    #expect(GestureConfig().frameSilenceTimeout == 2.0)
}
