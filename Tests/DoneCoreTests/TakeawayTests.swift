import XCTest
@testable import DoneCore

final class TakeawayTests: XCTestCase {
    private func resume(_ text: String, at date: Date, for id: String = "a") -> ResumeNotes {
        var notes = ResumeNotes()
        notes.set(text, for: id, at: date)
        return notes
    }

    func testStaysOnOneLineWithinTheLimit() {
        XCTAssertEqual(Takeaway.clean("  Maquette validée \n\n par le studio\n"), "Maquette validée par le studio")
        XCTAssertEqual(Takeaway.clean(String(repeating: "a", count: 2000)).count, Takeaway.maxLength)
    }

    func testResumeNoteOfTheDayBecomesTheTakeaway() {
        var store = TaskStore()
        store.tasks = [TodoTask(id: "a", title: "Maquette")]
        store.complete("a", at: day(14, 17), resume: resume("Version 2 envoyée au studio", at: day(14, 16)))
        XCTAssertEqual(store["a"]?.takeaway, "Version 2 envoyée au studio")
    }

    func testOlderNoteAndBlockedReasonAreLeftOut() {
        var old = TaskStore()
        old.tasks = [TodoTask(id: "a", title: "Maquette")]
        old.complete("a", at: day(15, 10), resume: resume("J'en suis à la page 3", at: day(14, 16)))
        XCTAssertEqual(old["a"]?.takeaway, "", "la note de la veille parle d'un autre moment")

        var blocked = TaskStore()
        blocked.tasks = [TodoTask(id: "a", title: "Maquette", isBlocked: true)]
        blocked.complete("a", at: day(14, 17), resume: resume("J'attends le studio", at: day(14, 16)))
        XCTAssertEqual(blocked["a"]?.takeaway, "")

        var unblocked = TaskStore()
        unblocked.tasks = [TodoTask(id: "a", title: "Maquette")]
        unblocked.complete("a", at: day(14, 17), resume: resume(Planner.blockedNote("accès manquant"), at: day(14, 16)))
        XCTAssertEqual(unblocked["a"]?.takeaway, "", "débloquée puis cochée, la raison du blocage ne dit pas ce qui a été fait")
        XCTAssertEqual(Planner.blockedReason(Planner.blockedNote("accès manquant")), "accès manquant")
    }

    func testNothingWrittenIsLostWhenCheckedAgain() {
        var store = TaskStore()
        store.tasks = [TodoTask(id: "a", title: "Maquette", takeaway: "Version 1 envoyée")]
        store.complete("a", at: day(14, 17), resume: resume("Version 2 envoyée", at: day(14, 16)))
        XCTAssertEqual(store["a"]?.takeaway, "Version 1 envoyée · Version 2 envoyée")
        store.reopen("a")
        XCTAssertEqual(store["a"]?.takeaway, "Version 1 envoyée · Version 2 envoyée", "rouvrir garde la phrase")
        store.complete("a", at: day(14, 18), resume: resume("Version 2 envoyée", at: day(14, 17)))
        XCTAssertEqual(store["a"]?.takeaway, "Version 1 envoyée · Version 2 envoyée", "pas de répétition")
    }

    func testStepsKeepTheirOwnNote() {
        var store = TaskStore()
        store.tasks = [TodoTask(id: "a", title: "Page d'accueil"), TodoTask(id: "s", title: "Textes", parentID: "a")]
        store.complete("a", at: day(14, 17), resume: resume("Textes relus", at: day(14, 16), for: "s"))
        XCTAssertEqual(store["a"]?.takeaway, "")
        XCTAssertEqual(store["s"]?.takeaway, "Textes relus")
    }

    func testNextOccurrenceStartsWithoutIt() throws {
        var store = TaskStore()
        store.tasks = [TodoTask(id: "a", title: "Rapport", due: startOf(day(14)), recurrence: Recurrence(raw: "daily"))]
        store.complete("a", at: day(14, 17), resume: resume("Chiffres de novembre envoyés", at: day(14, 16)))
        let next = try XCTUnwrap(store["a"]?.nextOccurrenceID.flatMap { store[$0] })
        XCTAssertEqual(next.takeaway, "")
    }

    func testStoredOnlyWhenWritten() throws {
        let plain = try JSONEncoder().encode(TodoTask(id: "a", title: "Maquette"))
        XCTAssertFalse(String(decoding: plain, as: UTF8.self).contains("takeaway"))
        XCTAssertEqual(try JSONDecoder().decode(TodoTask.self, from: plain).takeaway, "")
        let written = try JSONEncoder().encode(TodoTask(id: "a", title: "Maquette", takeaway: "Validée"))
        XCTAssertEqual(try JSONDecoder().decode(TodoTask.self, from: written).takeaway, "Validée")
    }

    func testFinishedListsWhatWasReallyChecked() {
        var store = TaskStore()
        store.tasks = [
            TodoTask(id: "a", title: "Page d'accueil"),
            TodoTask(id: "a1", title: "Maquette", parentID: "a"),
            TodoTask(id: "a2", title: "Textes", parentID: "a"),
            TodoTask(id: "b", title: "Bannière"),
            TodoTask(id: "old", title: "Brief", completedAt: day(8)),
        ]
        store.complete("a1", at: day(14, 10))
        store.complete("a", at: day(14, 11))
        store.complete("b", at: day(14, 12))
        let finished = store.finished(since: startOf(day(14)), until: day(14, 18)).map(\.id)
        XCTAssertEqual(finished, ["b", "a", "a1"], "« Textes » s'est cochée avec sa tâche")
        store.setTakeaway("Relus", for: "a2")
        XCTAssertTrue(store.finished(since: startOf(day(14)), until: day(14, 18)).contains { $0.id == "a2" })
    }

    func testExportCarriesIt() {
        var store = TaskStore()
        store.tasks = [TodoTask(id: "a", title: "Maquette", notes: "Lien", takeaway: "Validée, avec réserves", createdAt: day(10), completedAt: day(14))]
        let markdown = TaskExport.markdown(store, includeDone: true, now: day(15))
        XCTAssertTrue(markdown.contains("- [x] Maquette · faite le 14 décembre 2026\n  À retenir : Validée, avec réserves\n  Lien\n"), markdown)
        let lines = TaskExport.csv(store, includeDone: true).components(separatedBy: "\r\n")
        XCTAssertTrue(lines[0].hasSuffix("Créée le,À retenir,Notes"))
        XCTAssertTrue(lines[1].hasSuffix("2026-12-10,\"Validée, avec réserves\",Lien"), lines[1])
    }
}
