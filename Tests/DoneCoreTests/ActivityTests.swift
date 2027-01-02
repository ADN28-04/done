import XCTest
@testable import DoneCore

final class ActivityTests: XCTestCase {
    // MARK: Période

    func testStartsAtThePreviousWorkday() {
        // Mercredi 16 : depuis mardi. Lundi 14 : depuis vendredi 11.
        XCTAssertEqual(Activity.defaultSince(lastStatus: nil, now: day(16, 18)), startOf(day(15)))
        XCTAssertEqual(Activity.defaultSince(lastStatus: nil, now: day(14, 9)), startOf(day(11)))
        let off = Format.dayKey(day(15))
        XCTAssertEqual(Activity.defaultSince(lastStatus: nil, isOff: { Format.dayKey($0) == off }, now: day(16, 18)), startOf(day(14)), "un congé ne compte pas")
    }

    func testGoesBackToTheLastStatusWithinTwoWeeks() {
        XCTAssertEqual(Activity.defaultSince(lastStatus: day(10, 18), now: day(16, 18)), day(10, 18))
        XCTAssertEqual(Activity.defaultSince(lastStatus: day(16, 8), now: day(16, 18)), startOf(day(15)), "plus récent : on garde la veille")
        XCTAssertEqual(Activity.defaultSince(lastStatus: day(1, 18, month: 11), now: day(16, 18)), startOf(day(2)))
    }

    // MARK: Sessions publiées

    func testPublishedSessionsReadBackTheSame() throws {
        let log = Activity.Log(sessions: [
            Activity.Session(taskID: "a", rootTaskID: "a", projectID: "", startedAt: day(14).addingTimeInterval(0.73), focusedSeconds: 1499.6, interruptions: [.meeting]),
        ])
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        XCTAssertEqual(try decoder.decode(Activity.Log.self, from: encoder.encode(log)), log, "sinon le fichier se réécrirait sans fin")
        XCTAssertNil(log.sessions[0].projectID)
        XCTAssertEqual(log.sessions[0].seconds, 1500)
    }

    // MARK: Rapport

    private var store: TaskStore {
        var store = TaskStore()
        store.projects = [
            Project(id: "p", name: "Refonte", position: 0),
            Project(id: "s", name: "Mobile", position: 0, parentID: "p"),
            Project(id: "o", name: "Autre", position: 1),
            Project(id: "q", name: "Calme", position: 2),
        ]
        store.tasks = [
            TodoTask(id: "a", title: "Page d'accueil", projectID: "p", createdAt: day(1)),
            TodoTask(id: "a1", title: "Maquette", projectID: "p", parentID: "a", createdAt: day(1), completedAt: day(15, 10)),
            TodoTask(id: "a2", title: "Visuels", projectID: "p", parentID: "a", isBlocked: true, createdAt: day(1)),
            TodoTask(id: "b", title: "Bannière", projectID: "s", createdAt: day(15, 9)),
            TodoTask(id: "q1", title: "Rien de neuf", projectID: "q", createdAt: day(1)),
        ]
        store.meetings = [Meeting(id: "m", title: "Point", start: day(15, 14), end: day(15, 15)), Meeting(id: "n", title: "Plus tard", start: day(17, 14), end: day(17, 15))]
        return store
    }

    private func report(projectID: String? = nil, notes: [Note] = [], resume: ResumeNotes = ResumeNotes()) -> Activity.Report {
        let log = Activity.Log(sessions: [
            Activity.Session(taskID: "a1", rootTaskID: "a", projectID: "p", startedAt: day(15, 9), focusedSeconds: 1500, interruptions: [.urgent, .urgent]),
            Activity.Session(taskID: "gone", rootTaskID: "gone", projectID: "o", startedAt: day(15, 11), focusedSeconds: 600),
            Activity.Session(taskID: "a1", rootTaskID: "a", projectID: "p", startedAt: day(8), focusedSeconds: 1500),
        ])
        return Activity.report(store: store, notes: notes, resume: resume, log: log, since: startOf(day(15)), until: day(16, 18), projectID: projectID)
    }

    func testReportGathersWhatMoved() {
        var resume = ResumeNotes()
        resume.set("Reste le format large", for: "b", at: day(16, 11))
        let report = report(resume: resume)
        XCTAssertEqual(report.finished.map(\.id), ["a1"])
        XCTAssertEqual(report.inProgress.map(\.id), ["b"])
        XCTAssertEqual(report.blocked.map(\.id), ["a2"])
        XCTAssertEqual(report.added.map(\.id), ["b"])
        XCTAssertEqual(report.meetings.map(\.id), ["m"], "pas les réunions à venir")
        XCTAssertEqual(report.projects.map(\.id), ["p", "s", "o"], "dans l'ordre des listes, sans le projet calme")
        XCTAssertEqual(report.focusMinutes, 35, "la session d'une tâche supprimée compte aussi")
        XCTAssertEqual(report.focusMinutes(on: store["a"]!), 25)
        XCTAssertEqual(report.interruptions(), [.urgent: 2])
    }

    func testOneProjectOnly() {
        let report = report(projectID: "p")
        XCTAssertEqual(report.projects.map(\.id), ["p", "s"])
        XCTAssertEqual(report.focusMinutes, 25)
        XCTAssertTrue(report.meetings.isEmpty)
        XCTAssertTrue(self.report(projectID: "q").finished.isEmpty)
    }

    func testStatusWrittenByClaudeIsNotNews() {
        let page = Note(id: "page", kind: .project, title: "Calme", body: "## Où on en est\n\nEn pause.", projectID: "q", statusAt: day(16, 9), createdAt: day(1), updatedAt: day(16, 9))
        XCTAssertTrue(report(notes: [page]).notes.isEmpty)
        var corrected = page
        corrected.updatedAt = day(16, 10)
        let report = report(notes: [corrected])
        XCTAssertEqual(report.notes.map(\.id), ["page"])
        XCTAssertTrue(report.projects.contains { $0.id == "q" })
    }
}
