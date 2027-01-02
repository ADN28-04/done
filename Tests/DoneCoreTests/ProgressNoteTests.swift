import XCTest
@testable import DoneCore

final class ProgressNoteTests: XCTestCase {
    private let now = day(18, 17)

    private var store: TaskStore {
        var store = TaskStore()
        store.projects = [
            Project(id: "p", name: "Refonte", position: 0),
            Project(id: "s", name: "Mobile", position: 0, parentID: "p"),
            Project(id: "o", name: "Autre", position: 1),
        ]
        store.tasks = [
            TodoTask(id: "a", title: "Page d'accueil", projectID: "p", position: 0, priority: 2),
            TodoTask(id: "a1", title: "Maquette", projectID: "p", parentID: "a", position: 0, completedAt: day(14)),
            TodoTask(id: "a2", title: "Textes", projectID: "p", parentID: "a", position: 1),
            TodoTask(id: "a3", title: "Visuels hiver", projectID: "p", parentID: "a", position: 2, isBlocked: true),
            TodoTask(id: "b", title: "Bannière mobile", projectID: "s", completedAt: day(15)),
            TodoTask(id: "c", title: "Mise en ligne", projectID: "p", position: 1, priority: 1, due: startOf(day(22))),
            TodoTask(id: "e", title: "Répondre au studio", projectID: "p", kind: .express, completedAt: day(16)),
            TodoTask(id: "x", title: "Ailleurs", projectID: "o", completedAt: day(16)),
            TodoTask(id: "old", title: "Brief", projectID: "p", completedAt: day(8)),
        ]
        return store
    }

    private let sessions = [
        ProgressNote.Session(projectID: "p", startedAt: day(14), focusedSeconds: 50 * 60, rootTaskID: "a"),
        ProgressNote.Session(projectID: "p", startedAt: day(8), focusedSeconds: 25 * 60, rootTaskID: "a"),
        ProgressNote.Session(projectID: "o", startedAt: day(14), focusedSeconds: 30 * 60, rootTaskID: "x"),
        ProgressNote.Session(projectID: "s", startedAt: day(15), focusedSeconds: 20 * 60, rootTaskID: "b"),
    ]

    func testPeriodStartsAtPreviousProgressNote() {
        XCTAssertEqual(ProgressNote.since(notes: [], projectID: "p", now: now), Calendar.current.date(byAdding: .day, value: -7, to: now))
        let notes = [
            Note(kind: .progress, title: "Avancement · Refonte · 11 décembre", projectID: "p", createdAt: day(11)),
            Note(kind: .progress, title: "Autre projet", projectID: "o", createdAt: day(17)),
            Note(kind: .note, title: "Simple note", projectID: "p", createdAt: day(17)),
        ]
        XCTAssertEqual(ProgressNote.since(notes: notes, projectID: "p", now: now), day(11))
    }

    func testReportCoversProjectAndSubprojects() {
        let report = ProgressNote.report(projectID: "p", store: store, sessions: sessions, since: day(11), now: now, rules: Rules()) { id in
            id == "a3" ? "en attente du studio" : nil
        }
        XCTAssertEqual(report.done, ["Maquette (Page d'accueil)", "Bannière mobile"], "sans express, sans autre projet, sans ce qui précède la période")
        XCTAssertEqual(report.inProgress, ["Page d'accueil : 1 étape sur 3"])
        XCTAssertEqual(report.blocked, ["Visuels hiver (Page d'accueil) : en attente du studio"])
        XCTAssertEqual(report.next.first?.hasPrefix("Mise en ligne, pour le"), true)
        XCTAssertTrue(report.next.contains("Textes (Page d'accueil)"))
        XCTAssertEqual(report.focusMinutes, 70, accuracy: 0.01)
    }

    func testTakeawayFollowsTheTitleUnlessReserved() throws {
        var store = store
        store.setTakeaway("validée par le studio", for: "a1")
        store.setTakeaway("chiffres confidentiels", for: "b")
        store.tasks[try XCTUnwrap(store.tasks.firstIndex { $0.id == "b" })].claudePrepares = false
        store.tasks[try XCTUnwrap(store.tasks.firstIndex { $0.id == "a3" })].claudePrepares = false
        let report = ProgressNote.report(projectID: "p", store: store, sessions: [], since: day(11), now: now, rules: Rules()) { _ in
            Planner.blockedNote("en attente du studio")
        }
        XCTAssertEqual(report.done, ["Maquette (Page d'accueil) : validée par le studio", "Bannière mobile"])
        XCTAssertEqual(report.blocked, ["Visuels hiver (Page d'accueil)"], "la raison d'une tâche réservée reste dans Done")
    }

    func testBlockedReasonIsNotSaidTwice() {
        let report = ProgressNote.report(projectID: "p", store: store, sessions: [], since: day(11), now: now, rules: Rules()) { _ in
            Planner.blockedNote("en attente du studio")
        }
        XCTAssertEqual(report.blocked, ["Visuels hiver (Page d'accueil) : en attente du studio"])
    }

    func testMarkdownAndPlainText() {
        let report = ProgressNote.report(projectID: "p", store: store, sessions: sessions, since: day(11), now: now, rules: Rules()) { id in
            id == "a3" ? "en attente du studio" : nil
        }
        let body = ProgressNote.markdown(report, now: now)
        XCTAssertTrue(body.hasPrefix("Depuis le 11 décembre.\n\n## Fait\n- Maquette (Page d'accueil)\n- Bannière mobile\n\n## En cours"), body)
        XCTAssertTrue(body.contains("## Bloqué\n- Visuels hiver"))
        XCTAssertTrue(body.contains("## Ensuite\n- Mise en ligne"))
        XCTAssertTrue(body.hasSuffix("Temps passé : 1 h 10.\n"))
        XCTAssertFalse(body.contains("!"))

        let title = ProgressNote.title(projectName: "Refonte", now: now)
        XCTAssertEqual(title, "Avancement · Refonte · 18 décembre")
        let plain = ProgressNote.plainText(title: title, body: body + "\nVoir [[Brief créa]] et **la recette**.\n")
        XCTAssertTrue(plain.hasPrefix("Avancement · Refonte · 18 décembre\n\nDepuis le 11 décembre.\n\nFait\n- Maquette"), plain)
        XCTAssertFalse(plain.contains("##"))
        XCTAssertTrue(plain.contains("Voir Brief créa et la recette."))
    }

    func testEmptyPeriod() {
        let report = ProgressNote.report(projectID: "o", store: TaskStore(), sessions: [], since: day(11), now: now, rules: Rules())
        XCTAssertEqual(ProgressNote.markdown(report, now: now), "Depuis le 11 décembre.\n\nPas d'avancée notée sur la période.\n")
    }
}
