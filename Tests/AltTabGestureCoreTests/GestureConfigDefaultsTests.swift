import Testing
@testable import AltTabGestureCore

@Suite struct GestureConfigDefaultsTests {
    private func config(_ d: [String: Any]) -> GestureConfig {
        GestureConfig.fromDefaults { d[$0] }
    }

    @Test func missingKeysGiveDefaults() {
        let c = config([:])
        let def = GestureConfig()
        #expect(c.stepThreshold == def.stepThreshold)
        #expect(c.settleFrames == def.settleFrames)
        #expect(c.invertDirection == def.invertDirection)
        #expect(c.inactivityTimeout == def.inactivityTimeout)
        #expect(c.frameSilenceTimeout == def.frameSilenceTimeout)
    }

    @Test func validOverrides() {
        let c = config(["stepThreshold": 0.06, "settleFrames": 5, "invertDirection": true,
                        "inactivityTimeout": 20.0, "frameSilenceTimeout": 4.5])
        #expect(c.stepThreshold == 0.06)
        #expect(c.settleFrames == 5)
        #expect(c.invertDirection == true)
        #expect(c.inactivityTimeout == 20)
        #expect(c.frameSilenceTimeout == 4.5)
    }

    @Test func invalidOrNonPositiveFallBack() {
        let c = config(["stepThreshold": -1.0, "settleFrames": 0, "invertDirection": "yes",
                        "inactivityTimeout": 0.0, "frameSilenceTimeout": "abc"])
        let def = GestureConfig()
        #expect(c.stepThreshold == def.stepThreshold)
        #expect(c.settleFrames == def.settleFrames)
        #expect(c.invertDirection == def.invertDirection)
        #expect(c.inactivityTimeout == def.inactivityTimeout)
        #expect(c.frameSilenceTimeout == def.frameSilenceTimeout)
    }

    @Test func nanAndInfiniteFallBack() {
        let c = config(["stepThreshold": Double.nan, "inactivityTimeout": Double.infinity])
        #expect(c.stepThreshold == GestureConfig().stepThreshold)
        #expect(c.inactivityTimeout == GestureConfig().inactivityTimeout)
    }

    @Test func verticalKeysParseAndFallBack() {
        let def = GestureConfig()
        #expect(def.verticalStepThreshold == 0.12)
        #expect(def.invertVertical == false)
        let c = config(["verticalStepThreshold": 0.2, "invertVertical": true])
        #expect(c.verticalStepThreshold == 0.2)
        #expect(c.invertVertical == true)
        let bad = config(["verticalStepThreshold": -1.0, "invertVertical": "yes"])
        #expect(bad.verticalStepThreshold == 0.12)
        #expect(bad.invertVertical == false)
        #expect(config([:]).verticalStepThreshold == 0.12)
    }

    @Test func valueOfOneAccepted() {
        let c = config(["settleFrames": 1, "inactivityTimeout": 1, "frameSilenceTimeout": 1])
        #expect(c.settleFrames == 1)
        #expect(c.inactivityTimeout == 1)
        #expect(c.frameSilenceTimeout == 1)
    }

    @Test func boolForNumericKeysRejected() {
        let c = config(["settleFrames": true, "inactivityTimeout": true, "frameSilenceTimeout": false,
                        "stepThreshold": true, "verticalStepThreshold": true])
        let def = GestureConfig()
        #expect(c.settleFrames == def.settleFrames)
        #expect(c.inactivityTimeout == def.inactivityTimeout)
        #expect(c.frameSilenceTimeout == def.frameSilenceTimeout)
        #expect(c.stepThreshold == def.stepThreshold)
        #expect(c.verticalStepThreshold == def.verticalStepThreshold)
    }
}
