import Foundation
import GuitarTunerKit

func runGuitarSetupChecks(_ check: CheckRunner) {
    check.group("Guitar setup")
    check.expect(TuningPreset.standardGuitar.supportsSetupMeasurement, "support standard guitar")
    check.expect(!TuningPreset.bassSixString.supportsSetupMeasurement, "six strings alone do not imply guitar")
    check.expect(!TuningPreset.sevenStringStandard.supportsSetupMeasurement, "do not mislabel extended range")
    let custom = TuningPreset(id: "test", name: "test", instrument: "Custom", strings: TuningPreset.standardGuitar.strings)
    check.expect(custom.supportsSetupMeasurement, "custom six-string guitar")
    var sheet = GuitarSetup()
    check.expect(!sheet.snapshot(), "empty readings do not create a baseline")
    check.equal(sheet.advice(for: 6, bridge: .individual), .incomplete, "blank is not zero")
    let entry = GuitarSetup.Entry("1", unit: .sixtyFourths)
    check.near(entry.mm ?? -1, 0.396875, accuracy: 1e-10, "1/64 inch")
    check.near(GuitarSetup.Entry("0,254").value(in: .sixtyFourths) ?? -1, 0.64, accuracy: 1e-10, "10 thou")
    for bad in ["", "1e4", "0.3.4", "1,2,3", "NaN", "+", "∞", "1 000", "-1"] {
        check.isNil(GuitarSetup.Entry(bad).mm, "reject malformed length: \(bad)")
    }
    sheet.readings = [.relief: .init("0"), .bass: .init("0")]
    check.equal(sheet.measurement(.relief), 0, "zero gap can be recorded")
    check.isNil(sheet.measurement(.bass), "zero action is not a usable height")
    sheet.readings = [.relief: .init("0.25"), .bass: .init("4", unit: .sixtyFourths), .treble: .init("1.5")]
    check.expect(sheet.snapshot(), "complete readings are saved")
    sheet.readings[.bass] = .init("1.20")
    check.near(sheet.change(.bass) ?? 0, -0.3875, accuracy: 1e-8, "cross-unit action delta")
    sheet.readings[.relief] = .init("90")
    check.expect(!sheet.snapshot(), "bad draft cannot replace baseline")
    check.near(sheet.baseline[.relief] ?? -1, 0.25, accuracy: 1e-8, "preserve baseline")
    check.isNil(sheet.change(.relief), "no spurious comparison for invalid value")
    for string in [6, 4, 2] {
        sheet.errors[string] = "+6"
        check.equal(sheet.advice(for: string, bridge: .shared), .incomplete, "require both strings")
        sheet.errors[string - 1] = "−6"
        check.equal(sheet.advice(for: string, bridge: .shared), .compromise, "opposite deviations")
        check.equal(sheet.advice(for: string - 1, bridge: .shared), .compromise, "symmetric pair")
        check.equal(sheet.advice(for: string - 1, bridge: .tuneOMatic), .shorten, "flat individual")
        check.equal(sheet.advice(for: string, bridge: .individual), .lengthen, "sharp individual")
        check.equal(sheet.advice(for: string, bridge: .fixedOrUnknown), .observeOnly, "fixed bridge")
        sheet.errors[string - 1] = "2"
        check.equal(sheet.advice(for: string, bridge: .shared), .compromise, "one string already close")
        sheet.errors[string - 1] = "3"
        check.equal(sheet.advice(for: string, bridge: .shared), .lengthen, "both sharp")
    }
    sheet.errors[1] = "0"
    check.equal(sheet.advice(for: 1, bridge: .individual), .close, "zero is meaningful")
    sheet.errors[1] = "101"
    check.isNil(sheet.cents(1), "reject likely note mismatch")
    check.isNil(sheet.cents(7), "outside six-string scope")
    var worksheet = GuitarSetup()
    check.equal(worksheet.nextAction(for: .prepare, bridge: .shared), .tuneAndMeasure, "guide: tuneAndMeasure")
    check.equal(worksheet.nextAction(for: .relief, bridge: .shared), .measureRelief, "guide: measureRelief")
    check.equal(worksheet.nextAction(for: .action, bridge: .shared), .measureBothHeights, "guide: measureBothHeights")
    check.equal(worksheet.nextAction(for: .recheck, bridge: .shared), .finishMeasurements, "guide: finishMeasurements")
    worksheet.readings[.relief] = .init("0")
    check.equal(worksheet.nextAction(for: .relief, bridge: .shared), .verifyZeroRelief, "guide: verifyZeroRelief")
    check.equal(worksheet.nextAction(for: .action, bridge: .shared), .verifyZeroRelief, "zero gap remains flagged at string height")
    for entry in [GuitarSetup.Entry("2"), .init("2,00"), .init("5", unit: .sixtyFourths), .init("1")] {
        worksheet.readings[.relief] = entry
        for bridge in GuitarSetup.Bridge.allCases {
            for stage in [GuitarSetup.Stage.relief, .action, .intonation, .recheck] {
                check.equal(worksheet.nextAction(for: stage, bridge: bridge), .recheckLargeRelief, "large gap takes priority at \(stage) for \(bridge)")
            }
        }
    }
    worksheet.readings[.relief] = .init("0.99")
    check.equal(worksheet.nextAction(for: .relief, bridge: .shared), .measureAction, "below the remeasurement flag still compare with model spec")
    worksheet.readings[.relief] = .init("5.01")
    check.equal(worksheet.nextAction(for: .relief, bridge: .shared), .measureRelief, "invalid input does not give a diagnosis")
    worksheet.readings[.relief] = .init("0.25")
    check.equal(worksheet.nextAction(for: .relief, bridge: .shared), .measureAction, "guide: measureAction")
    worksheet.readings[.bass] = .init("2.4")
    worksheet.readings[.treble] = .init("1.8")
    check.equal(worksheet.nextAction(for: .action, bridge: .shared), .saveBaseline, "guide: saveBaseline")
    check.expect(worksheet.snapshot(), "save baseline before recommending intonation")
    check.equal(worksheet.nextAction(for: .action, bridge: .shared), .retuneAndCheckOctaves, "guide: retuneAndCheckOctaves")
    check.equal(worksheet.nextAction(for: .intonation, bridge: .shared), .completeOctaveReadings, "guide: completeOctaveReadings")
    worksheet.errors = [1: "0", 2: "0", 3: "0", 4: "0", 5: "−6", 6: "+6"]
    check.equal(worksheet.nextAction(for: .intonation, bridge: .shared), .recheckSharedSaddles, "guide: recheckSharedSaddles")
    check.equal(worksheet.nextAction(for: .intonation, bridge: .fixedOrUnknown), .reviewFixedBridge, "guide: reviewFixedBridge")
    check.equal(worksheet.nextAction(for: .intonation, bridge: .individual), .confirmSaddleDirection, "guide: confirmSaddleDirection")
    worksheet.errors[5] = "0"
    worksheet.errors[6] = "0"
    check.equal(worksheet.nextAction(for: .intonation, bridge: .fixedOrUnknown), .recheckPlayingFeel, "guide: recheckPlayingFeel")
    let restored = try? JSONDecoder().decode(GuitarSetup.self, from: JSONEncoder().encode(sheet))
    check.equal(restored, sheet, "local worksheet round-trip")
    let key = GuitarSetup.storageKey(bridge: .shared, profile: "a", tuning: [40, 45], reference: 440)
    for alternative in [
        GuitarSetup.storageKey(bridge: .individual, profile: "a", tuning: [40, 45], reference: 440),
        GuitarSetup.storageKey(bridge: .shared, profile: "b", tuning: [40, 45], reference: 440),
        GuitarSetup.storageKey(bridge: .shared, profile: "a", tuning: [38, 45], reference: 440),
        GuitarSetup.storageKey(bridge: .shared, profile: "a", tuning: [40, 45], reference: 432)
    ] {
        check.expect(alternative != key, "different setups cannot share a worksheet")
    }
}
