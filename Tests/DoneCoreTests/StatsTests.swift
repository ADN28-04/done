import XCTest
@testable import DoneCore

final class StatsTests: XCTestCase {
    func testPomodoroIsATimerRunToTheEnd() {
        XCTAssertTrue(Stats.isPomodoro(session(at: day(14), minutes: 25, planned: 25)))
        XCTAssertTrue(Stats.isPomodoro(session(at: day(14), minutes: 25 - 1.0 / 60, planned: 25)), "une seconde de marge")
        XCTAssertFalse(Stats.isPomodoro(session(at: day(14), minutes: 20, planned: 25)))
        XCTAssertFalse(Stats.isPomodoro(session(at: day(14), minutes: 20, planned: 0)))
    }

    func testStreakSkipsWeekendAndToday() {
        // Jeudi 10, vendredi 11, lundi 14.
        let sessions = [day(10), day(11), day(14)].map { session(at: $0, minutes: 25) }
        XCTAssertEqual(Stats.streak(sessions, through: day(14, 18)), 3, "le week-end ne casse pas la série")
        XCTAssertEqual(Stats.streak(sessions, through: day(15, 18)), 3, "le jour même, pas fini, ne la casse pas")
        XCTAssertEqual(Stats.streak(sessions, through: day(16, 18)), 0, "un jour ouvré sans pomodoro la casse")
    }

    func testStreakSkipsDaysOff() {
        // Mardi 8, puis mercredi 9 en congé, puis jeudi 10 et vendredi 11.
        let sessions = [day(8), day(10), day(11)].map { session(at: $0, minutes: 25) }
        let dayOff = startOf(day(9))
        XCTAssertEqual(Stats.streak(sessions, through: day(11, 18)) { startOf($0) == dayOff }, 3)
        XCTAssertEqual(Stats.streak(sessions, through: day(11, 18)), 2)
    }

    func testUnfinishedSessionsDoNotCountInStreak() {
        let sessions = [session(at: day(14), minutes: 10, planned: 25)]
        XCTAssertEqual(Stats.streak(sessions, through: day(14, 18)), 0)
    }

    func testFocusSpreadsAcrossHours() {
        let hours = Stats.byHour([session(at: day(14, 9, 30), minutes: 60)])
        XCTAssertEqual(hours[9], 30, accuracy: 0.001)
        XCTAssertEqual(hours[10], 30, accuracy: 0.001)
        XCTAssertEqual(hours.reduce(0, +), 60, accuracy: 0.001)
    }

    func testBestHours() {
        var hours = Array(repeating: 0.0, count: 24)
        hours[9] = 30
        hours[10] = 30
        hours[14] = 50
        XCTAssertEqual(Stats.bestHours(hours), 9..<11)
        XCTAssertNil(Stats.bestHours(Array(repeating: 0, count: 24)))

        var single = Array(repeating: 0.0, count: 24)
        single[10] = 50
        XCTAssertEqual(Stats.bestHours(single), 10..<11, "une heure vide au bord sort de la plage")
    }

    func testWeekComparison() {
        XCTAssertEqual(Stats.comparison(total: 90, previous: 45, isCurrent: true), "45 min de plus qu'à ce moment la semaine dernière.")
        XCTAssertEqual(Stats.comparison(total: 30, previous: 100, isCurrent: false), "1 h 10 de moins que la semaine d'avant.")
        XCTAssertEqual(Stats.comparison(total: 60, previous: 60.5, isCurrent: false), "Autant que la semaine d'avant.")
        XCTAssertEqual(Stats.comparison(total: 0, previous: 0, isCurrent: true), "Pas encore de focus cette semaine.")
        XCTAssertEqual(Stats.comparison(total: 30, previous: 0, isCurrent: false), "Rien la semaine d'avant.")
    }

    func testPomodorosPerWorkedDay() {
        let days = [
            Stats.DayFocus(day: day(14), minutes: 75, sessions: 3, pomodoros: 3),
            Stats.DayFocus(day: day(15), minutes: 50, sessions: 2, pomodoros: 2),
            Stats.DayFocus(day: day(16), minutes: 0, sessions: 0),
        ]
        XCTAssertEqual(Stats.perWorkedDay(days), "2,5", "les jours sans session ne comptent pas")
        XCTAssertEqual(Stats.perWorkedDay([]), "0")
    }

    func testWeekRunsMondayToSunday() {
        let week = Stats.week(containing: day(16))
        XCTAssertEqual(week.start, startOf(day(14)))
        let days = Stats.byDay([session(at: day(14, 10), minutes: 25), session(at: day(16, 10), minutes: 50)], in: week)
        XCTAssertEqual(days.count, 7)
        XCTAssertEqual(days[0].minutes, 25, accuracy: 0.001)
        XCTAssertEqual(days[2].minutes, 50, accuracy: 0.001)
        XCTAssertEqual(Stats.bestDay(days), startOf(day(16)))
    }

    func testFocusByProject() {
        let projects = Stats.byProject([
            session(at: day(14), minutes: 25, project: ""),
            session(at: day(14), minutes: 50, project: "Refonte"),
            session(at: day(15), minutes: 10, project: ""),
        ])
        XCTAssertEqual(projects.map(\.name), ["Refonte", "Sans projet"])
        XCTAssertEqual(projects[1].minutes, 35, accuracy: 0.001)
    }

    func testMinutesText() {
        XCTAssertEqual(Format.minutes(45), "45 min")
        XCTAssertEqual(Format.minutes(70), "1 h 10")
        XCTAssertEqual(Format.minutes(120), "2 h")
        XCTAssertEqual(Format.minutes(0.2), "moins d'1 min")
    }
}
