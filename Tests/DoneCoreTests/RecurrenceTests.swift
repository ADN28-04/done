import XCTest
@testable import DoneCore

final class RecurrenceTests: XCTestCase {
    func testRawFormRoundTrips() {
        for raw in ["daily", "weekdays", "weekly:2,5", "biweekly", "monthly:31", "monthly"] {
            XCTAssertEqual(Recurrence(raw: raw)?.raw, raw)
        }
        XCTAssertNil(Recurrence(raw: "weekly:9"))
        XCTAssertNil(Recurrence(raw: "monthly:32"))
        XCTAssertNil(Recurrence(raw: "yearly"))
    }

    func testLabels() {
        XCTAssertEqual(Recurrence.weekly([2, 5]).label, "Chaque lundi et jeudi")
        XCTAssertEqual(Recurrence.weekly([]).label, "Chaque semaine")
        XCTAssertEqual(Recurrence.daily.label, "Chaque jour")
    }

    func testNextComesAfterDueAndToday() {
        // Lundi 14 coché mercredi 16 : lundi 21.
        XCTAssertEqual(Recurrence.weekly([2]).next(after: day(14), today: day(16)), startOf(day(21)))
        // En retard depuis lundi 7 : demain, pas une date passée.
        XCTAssertEqual(Recurrence.daily.next(after: day(7), today: day(14)), startOf(day(15)))
        // Vendredi 18 en jours ouvrés : lundi 21.
        XCTAssertEqual(Recurrence.weekdays.next(after: day(18), today: day(18)), startOf(day(21)))
        // Toutes les deux semaines, le même jour.
        XCTAssertEqual(Recurrence.biweekly.next(after: day(14), today: day(14)), startOf(day(28)))
    }

    func testMonthlyFallsBackToLastDay() {
        let next = Recurrence.monthly(31).next(after: day(31, month: 1, year: 2027), today: day(31, month: 1, year: 2027))
        XCTAssertEqual(next, startOf(day(28, month: 2, year: 2027)))
    }

    func testAnchoringFixesTheDay() {
        XCTAssertEqual(Recurrence.weekly([]).anchored(to: day(16)), .weekly([4]))
        XCTAssertEqual(Recurrence.monthly(0).anchored(to: day(16)), .monthly(16))
    }
}
