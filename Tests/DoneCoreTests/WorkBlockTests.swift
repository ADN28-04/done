import XCTest
@testable import DoneCore

/// Le bloc de travail mis en avant dans la grille, et les créneaux écrits « 14:00 à 15:30 ».
final class WorkBlockTests: XCTestCase {
    private func makeStore() throws -> (store: TaskStore, first: TodoTask, second: TodoTask) {
        var store = TaskStore()
        let first = try XCTUnwrap(store.addTask(TaskDraft(title: "Préparer le bilan")))
        let second = try XCTUnwrap(store.addTask(TaskDraft(title: "Relire trois fiches produit")))
        return (store, first, second)
    }

    private func block(_ id: String, _ task: TodoTask, _ start: Date, _ end: Date) -> WorkBlock {
        WorkBlock(id: id, taskID: task.id, start: start, end: end)
    }

    func testNextBlockIsTheEarliestNotFinished() throws {
        var (store, first, second) = try makeStore()
        store.workBlocks = [
            block("demain", first, day(15, 9), day(15, 10)),
            block("passé", first, day(14, 8), day(14, 9)),
            block("tantôt", second, day(14, 14), day(14, 15)),
        ]
        XCTAssertEqual(store.nextWorkBlock(now: day(14, 11))?.id, "tantôt")
        XCTAssertEqual(store.nextWorkBlock(now: day(14, 14, 30))?.id, "tantôt", "le bloc en cours reste en avant")
        XCTAssertEqual(store.nextWorkBlock(now: day(14, 15))?.id, "demain")
        XCTAssertNil(store.nextWorkBlock(now: day(16)))
    }

    func testNextBlockSkipsDoneAndMissingTasks() throws {
        var (store, first, second) = try makeStore()
        store.workBlocks = [
            WorkBlock(id: "orphelin", taskID: "absente", start: day(14, 9), end: day(14, 10)),
            block("fait", first, day(14, 10), day(14, 11)),
            block("à faire", second, day(14, 14), day(14, 15)),
        ]
        store.complete(first.id, at: day(14, 8))
        XCTAssertEqual(store.nextWorkBlock(now: day(14, 8, 30))?.id, "à faire")
    }

    func testRangeAndSlot() {
        XCTAssertEqual(Format.range(day(14, 14), day(14, 15, 30)), "14:00 à 15:30")
        let meeting = Meeting(id: "m", title: "Point d'équipe", start: day(15, 10), end: day(15, 11))
        XCTAssertEqual(Format.slot(meeting, now: day(15, 8)), "10:00 à 11:00")
        XCTAssertEqual(Format.slot(meeting, now: day(14, 8)), "Demain 10:00 à 11:00")
    }
}
