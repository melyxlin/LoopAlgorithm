import XCTest
@testable import LoopAlgorithm

final class NegativeInsulinDamperTests: XCTestCase {

    private let unit = LoopUnit.milligramsPerDeciliter

    private func prediction(
        values: [Double],
        damper: Double?
    ) -> [PredictedGlucoseValue] {

        let now = ISO8601DateFormatter()
            .date(from: "2024-01-03T12:00:00+0000")!

        var input = AlgorithmInputFixture.mock(for: now)

        input.glucoseHistory = values.enumerated().map { i, value in
            FixtureGlucoseSample(
                startDate: now.addingTimeInterval(
                    -Double(values.count - 1 - i) * 300
                ),
                quantity: .glucose(value)
            )
        }

        return Algorithm.generatePrediction(
            start: now,
            glucoseHistory: input.glucoseHistory,
            doses: input.doses,
            carbEntries: input.carbEntries,
            basal: input.basal,
            sensitivityMgdlPerUnit: input.sensitivityMgdlPerUnit,
            carbRatio: input.carbRatio,
            negativeInsulinDamper: damper
        ).glucose
    }

    func testZeroDamperMatchesDisabled() {
        let values: [Double] = [100, 110, 120, 130, 140, 150]

        let disabled = prediction(values: values, damper: nil)
        let zero = prediction(values: values, damper: 0)

        XCTAssertFalse(disabled.isEmpty)
        XCTAssertEqual(disabled.count, zero.count)

        for (a, b) in zip(disabled, zero) {
            XCTAssertEqual(a.startDate, b.startDate)
            XCTAssertEqual(
                a.quantity.doubleValue(for: unit),
                b.quantity.doubleValue(for: unit),
                accuracy: 1e-8
            )
        }
    }

    func testValidCoefficientsProduceFinitePredictions() {
        let scenarios: [[Double]] = [
            [100, 110, 120, 130, 140, 150],
            [150, 140, 130, 120, 110, 100],
            [120, 120, 120, 120, 120, 120],
            [100, 90, 80, 70, 65, 60]
        ]

        for values in scenarios {
            for coefficient in [0.0, 0.25, 0.5, 0.75, 1.0] {
                let result = prediction(
                    values: values,
                    damper: coefficient
                )

                XCTAssertFalse(result.isEmpty)
                XCTAssertTrue(result.allSatisfy {
                    $0.quantity.doubleValue(for: unit).isFinite
                })
            }
        }
    }

    func testDamperPreservesPredictionDatesAndAnchor() {
        let values: [Double] = [100, 110, 120, 130, 140, 150]

        let standard = prediction(values: values, damper: nil)
        let damped = prediction(values: values, damper: 0.5)

        XCTAssertFalse(standard.isEmpty)
        XCTAssertEqual(
            standard.map { $0.startDate },
            damped.map { $0.startDate }
        )
        XCTAssertEqual(
            standard.first?.quantity,
            damped.first?.quantity
        )
    }

    func testDamperDoesNotRaiseLowGlucoseForecast() {
        let values: [Double] = [100, 90, 80, 70, 65, 60]

        let standard = prediction(values: values, damper: nil)
        let damped = prediction(values: values, damper: 0.5)

        XCTAssertFalse(standard.isEmpty)
        XCTAssertEqual(standard.count, damped.count)

        for (a, b) in zip(standard, damped) {
            XCTAssertLessThanOrEqual(
                b.quantity.doubleValue(for: unit),
                a.quantity.doubleValue(for: unit) + 1e-8
            )
        }
    }
}
