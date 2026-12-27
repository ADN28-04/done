import XCTest
@testable import DoneCore

/// La journée à plat de Ma journée : sa plage horaire, sa précision, et l'heure des tâches du plan.
final class DayAgendaTests: XCTestCase {
    private func meeting(_ start: Date, _ end: Date) -> Meeting {
        Meeting(id: UUID().uuidString, title: "Point hebdo", start: start, end: end)
    }

    func testHoursStayFromEightToSix() {
        let morning = DateInterval(start: day(14, 9), end: day(14, 10))
        XCTAssertEqual(DayAgenda.hours(covering: [], on: day(14), now: day(14, 11)), 8..<18)
        XCTAssertEqual(DayAgenda.hours(covering: [morning], on: day(14), now: day(14, 11)), 8..<18)
    }

    func testHoursGrowWithWhatStandsOut() {
        let early = DateInterval(start: day(14, 7, 30), end: day(14, 8, 30))
        let late = DateInterval(start: day(14, 18), end: day(14, 19, 15))
        XCTAssertEqual(DayAgenda.hours(covering: [early, late], on: day(14), now: day(14, 11)), 7..<20)
        let onTheHour = DateInterval(start: day(14, 18), end: day(14, 19))
        XCTAssertEqual(DayAgenda.hours(covering: [onTheHour], on: day(14), now: day(14, 11)), 8..<19)
        let overnight = DateInterval(start: day(14, 22), end: day(15, 1))
        XCTAssertEqual(DayAgenda.hours(covering: [overnight], on: day(14), now: day(14, 11)), 8..<24)
        XCTAssertEqual(DayAgenda.hours(covering: [overnight], on: day(15), now: day(14, 11)), 0..<18)
    }

    func testHoursFollowTheCurrentTimeOnlyToday() {
        XCTAssertEqual(DayAgenda.hours(covering: [], on: day(14), now: day(14, 20, 40)), 8..<21)
        XCTAssertEqual(DayAgenda.hours(covering: [], on: day(14), now: day(14, 6, 10)), 6..<18)
        XCTAssertEqual(DayAgenda.hours(covering: [], on: day(14), now: day(14, 23, 59)), 8..<24)
        XCTAssertEqual(DayAgenda.hours(covering: [], on: day(15), now: day(14, 20, 40)), 8..<18)
    }

    func testHeadlineToday() {
        let meetings = [meeting(day(14, 10), day(14, 11)), meeting(day(14, 14), day(14, 15, 30))]
        func headline(_ now: Date) -> String {
            DayAgenda.headline(for: day(14), meetings: meetings, absence: nil, now: now)
        }
        XCTAssertEqual(headline(day(14, 9)), "prochaine réunion à 10:00")
        XCTAssertEqual(headline(day(14, 10, 20)), "en réunion jusqu'à 11:00")
        XCTAssertEqual(headline(day(14, 12)), "prochaine réunion à 14:00")
        XCTAssertEqual(headline(day(14, 16)), "plus de réunion aujourd'hui")
    }

    func testHeadlineOfAnotherDay() {
        let meetings = [meeting(day(15, 10), day(15, 11)), meeting(day(15, 14), day(15, 15))]
        XCTAssertEqual(DayAgenda.headline(for: day(15), meetings: meetings, absence: nil, now: day(14, 9)), "deux réunions")
        XCTAssertEqual(DayAgenda.headline(for: day(15), meetings: [], absence: nil, now: day(14, 9)), "aucune réunion")
        XCTAssertEqual(DayAgenda.headline(for: day(15), meetings: meetings, absence: "Congé", now: day(14, 9)), "absence : Congé")
    }

    func testPlannedStartOfATask() throws {
        var store = TaskStore()
        let task = try XCTUnwrap(store.addTask(TaskDraft(title: "Préparer la landing", steps: ["Choisir les visuels"])))
        let other = try XCTUnwrap(store.addTask(TaskDraft(title: "Relire trois fiches produit")))
        let step = try XCTUnwrap(store.tasks.first { $0.parentID == task.id })
        store.workBlocks = [
            WorkBlock(id: "tantôt", taskID: task.id, start: day(14, 16), end: day(14, 17)),
            WorkBlock(id: "étape", taskID: step.id, start: day(14, 11, 30), end: day(14, 12)),
            WorkBlock(id: "demain", taskID: other.id, start: day(15, 9), end: day(15, 10)),
        ]
        func start(_ id: String, _ now: Date) -> Date? { store.plannedStart(of: id, on: day(14), now: now) }
        XCTAssertEqual(start(task.id, day(14, 9)), day(14, 11, 30), "le bloc d'une étape compte pour sa tâche")
        XCTAssertEqual(start(task.id, day(14, 11, 45)), day(14, 11, 30), "le bloc en cours aussi")
        XCTAssertEqual(start(task.id, day(14, 13)), day(14, 16))
        XCTAssertNil(start(task.id, day(14, 18)))
        XCTAssertNil(start(other.id, day(14, 9)), "un bloc de demain ne compte pas aujourd'hui")
    }
}
