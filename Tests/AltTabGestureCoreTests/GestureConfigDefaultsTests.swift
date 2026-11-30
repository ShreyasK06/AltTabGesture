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

    @Test func tapKeysParseAndFallBack() {
        let def = GestureConfig()
        #expect(def.tapMaxDuration == 0.30)
        #expect(def.tapMaxTravel == 0.03)
        #expect(def.tapIgnoreAfterSession == 0.4)
        let c = config(["tapMaxDuration": 0.5, "tapMaxTravel": 0.05])
        #expect(c.tapMaxDuration == 0.5)
        #expect(c.tapMaxTravel == 0.05)
        let one = config(["tapMaxDuration": 1, "tapMaxTravel": 1])
        #expect(one.tapMaxDuration == 1)
        #expect(one.tapMaxTravel == 1)
        let bad = config(["tapMaxDuration": -1.0, "tapMaxTravel": true])
        #expect(bad.tapMaxDuration == 0.30)
        #expect(bad.tapMaxTravel == 0.03)
        #expect(config([:]).tapMaxDuration == 0.30)
    }

    @Test func tapEpisodeMaxParsesAndFallsBack() {
        #expect(GestureConfig().tapEpisodeMax == 0.50)
        #expect(config(["tapEpisodeMax": 0.8]).tapEpisodeMax == 0.8)
        #expect(config(["tapEpisodeMax": 1]).tapEpisodeMax == 1)
        #expect(config(["tapEpisodeMax": -1.0]).tapEpisodeMax == 0.50)
        #expect(config(["tapEpisodeMax": true]).tapEpisodeMax == 0.50)
        #expect(config([:]).tapEpisodeMax == 0.50)
    }

    @Test func dipGraceTimeParsesAndFallsBack() {
        #expect(GestureConfig().dipGraceTime == 0.12)
        #expect(config(["dipGraceTime": 0.2]).dipGraceTime == 0.2)
        #expect(config(["dipGraceTime": 1]).dipGraceTime == 1)
        #expect(config(["dipGraceTime": -1.0]).dipGraceTime == 0.12)
        #expect(config(["dipGraceTime": 0]).dipGraceTime == 0.12)
        #expect(config(["dipGraceTime": Double.nan]).dipGraceTime == 0.12)
        #expect(config(["dipGraceTime": true]).dipGraceTime == 0.12)
        #expect(config(["dipGraceTime": "0.2"]).dipGraceTime == 0.12)
        #expect(config([:]).dipGraceTime == 0.12)
    }

    @Test func reversalFactorParsesAndFallsBack() {
        #expect(GestureConfig().reversalFactor == 1.25)
        #expect(config(["reversalFactor": 1.5]).reversalFactor == 1.5)
        #expect(config(["reversalFactor": 1]).reversalFactor == 1)
        #expect(config(["reversalFactor": 2]).reversalFactor == 2)
        #expect(config(["reversalFactor": 0.5]).reversalFactor == 1.25)
        #expect(config(["reversalFactor": 0]).reversalFactor == 1.25)
        #expect(config(["reversalFactor": -1.0]).reversalFactor == 1.25)
        #expect(config(["reversalFactor": Double.infinity]).reversalFactor == 1.25)
        #expect(config(["reversalFactor": true]).reversalFactor == 1.25)
        #expect(config([:]).reversalFactor == 1.25)
    }

    @Test func maxStepsPerFrameParsesAndFallsBack() {
        #expect(GestureConfig().maxStepsPerFrame == 3)
        #expect(config(["maxStepsPerFrame": 1]).maxStepsPerFrame == 1)
        #expect(config(["maxStepsPerFrame": 5]).maxStepsPerFrame == 5)
        #expect(config(["maxStepsPerFrame": 10]).maxStepsPerFrame == 10)
        #expect(config(["maxStepsPerFrame": 11]).maxStepsPerFrame == 3)
        #expect(config(["maxStepsPerFrame": 0]).maxStepsPerFrame == 3)
        #expect(config(["maxStepsPerFrame": -2]).maxStepsPerFrame == 3)
        #expect(config(["maxStepsPerFrame": 2.5]).maxStepsPerFrame == 3)
        #expect(config(["maxStepsPerFrame": true]).maxStepsPerFrame == 3)
        #expect(config(["maxStepsPerFrame": "4"]).maxStepsPerFrame == 3)
        #expect(config([:]).maxStepsPerFrame == 3)
    }
}
