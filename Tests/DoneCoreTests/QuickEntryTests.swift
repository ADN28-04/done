import XCTest
@testable import DoneCore

final class QuickEntryTests: XCTestCase {
    private let now = day(14, 9)

    func testEndOfTitleGivesDuePriorityAndTag() {
        let entry = QuickEntry.parse("Relire la spec demain p1 #Shop", now: now)
        XCTAssertEqual(entry.title, "Relire la spec")
        XCTAssertEqual(entry.due, startOf(day(15)))
        XCTAssertEqual(entry.priority, 1)
        XCTAssertEqual(entry.tags, ["Shop"])
        XCTAssertFalse(entry.isExpress)
    }

    func testMiddleOfTitleIsLeftAlone() {
        let entry = QuickEntry.parse("Préparer la réunion de lundi avec l'équipe", now: now)
        XCTAssertEqual(entry.title, "Préparer la réunion de lundi avec l'équipe")
        XCTAssertNil(entry.due)
    }

    func testRepetition() {
        let entry = QuickEntry.parse("Reporting chaque lundi", now: now)
        XCTAssertEqual(entry.title, "Reporting")
        XCTAssertEqual(entry.recurrence, .weekly([2]))
    }

    func testViteMakesAnExpress() {
        let entry = QuickEntry.parse("Répondre sur le devis vite", now: now)
        XCTAssertEqual(entry.title, "Répondre sur le devis")
        XCTAssertTrue(entry.isExpress)
        XCTAssertEqual(TaskDraft(title: "Répondre sur le devis vite").applying(entry).kind, .express)
    }

    func testViteWithADate() {
        let entry = QuickEntry.parse("Relancer le studio demain vite", now: now)
        XCTAssertEqual(entry.title, "Relancer le studio")
        XCTAssertTrue(entry.isExpress)
        XCTAssertEqual(entry.due, startOf(day(15)))
    }

    func testTitleKeepsAtLeastOneWord() {
        XCTAssertFalse(QuickEntry.parse("Vite", now: now).isExpress)
        XCTAssertEqual(QuickEntry.parse("Faire vite vite", now: now).title, "Faire vite", "une seule fois")
    }

    func testApplyingKeepsDraftDetails() {
        var draft = TaskDraft(title: "Relire la spec demain p2 #Shop")
        draft.notes = "Version 3"
        let result = draft.applying(QuickEntry.parse(draft.title, now: now))
        XCTAssertEqual(result.title, "Relire la spec")
        XCTAssertEqual(result.priority, 2)
        XCTAssertEqual(result.due, startOf(day(15)))
        XCTAssertEqual(result.tags, ["Shop"])
        XCTAssertEqual(result.notes, "Version 3")
    }
}
