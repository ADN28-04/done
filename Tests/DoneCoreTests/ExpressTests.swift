import XCTest
@testable import DoneCore

/// Une express (moins de 5 min, sans minuteur) n'entre jamais dans le plan ni dans les propositions.
final class ExpressTests: XCTestCase {
    private let now = day(14, 9)

    private var tasks: [TodoTask] {
        [
            TodoTask(id: "e", title: "Répondre au mail", priority: 1, kind: .express, due: startOf(day(14)), createdAt: day(10)),
            TodoTask(id: "e2", title: "Confirmer la salle", kind: .express, createdAt: day(13)),
            TodoTask(id: "t", title: "Préparer le bilan", priority: 1, createdAt: day(7)),
            TodoTask(id: "p", title: "Refonte", priority: 2, createdAt: day(7)),
            TodoTask(id: "p1", title: "Envoyer le lien", parentID: "p", position: 0, kind: .express, createdAt: day(14)),
            TodoTask(id: "p2", title: "Maquette", parentID: "p", position: 1, createdAt: day(7)),
        ]
    }

    func testNeverACandidate() {
        let candidates = Planner.candidates(in: TaskIndex(tasks), rules: Rules(), now: now)
        XCTAssertFalse(candidates.contains { $0.kind == .express })
    }

    func testSkippedInPlanAndNextAction() {
        let index = TaskIndex(tasks)
        let suggestion = Planner.suggest(plan: ["e", "t"], index: index, meetings: [], rules: Rules(), now: now)
        XCTAssertEqual(suggestion.planTask?.id, "t")
        XCTAssertEqual(suggestion.planCount, 1)
        XCTAssertEqual(Planner.nextAction(for: tasks[3], in: index, rules: Rules(), now: now)?.id, "p2", "une étape express est sautée")
        XCTAssertNil(Planner.nextAction(for: tasks[0], in: index, rules: Rules(), now: now))
    }

    func testNotInDueList() {
        XCTAssertTrue(DayAgenda.dueOrLate(in: tasks, plan: [], today: now).isEmpty)
    }

    func testListedOldestFirstWithAge() {
        XCTAssertEqual(DayAgenda.express(in: tasks).map(\.id), ["e", "e2", "p1"])
        XCTAssertEqual(DayAgenda.expressAge(tasks[0], now: day(14, 16)), "depuis 4 j")
        XCTAssertNil(DayAgenda.expressAge(tasks[1], now: day(14, 16)), "rien avant deux jours")
    }

    func testDaySentence() {
        XCTAssertEqual(
            DaySummary.sentence(.init(openTasks: 3, express: 4, hasPlan: true, meetingsLeft: 2)),
            "trois tâches, quatre express et deux réunions aujourd'hui."
        )
        XCTAssertEqual(
            DaySummary.sentence(.init(openTasks: 2, express: 1, hasPlan: true)),
            "deux tâches et une express aujourd'hui, sans réunion."
        )
        XCTAssertEqual(
            DaySummary.sentence(.init(openTasks: 3, hasPlan: true, meetingsLeft: 2)),
            "trois tâches et deux réunions aujourd'hui."
        )
    }

    func testToolbarTitleAndSubtitle() {
        XCTAssertEqual(DaySummary.title("Bonjour Camille,"), "Bonjour Camille")
        XCTAssertEqual(DaySummary.title("Il se fait tard, Camille."), "Il se fait tard, Camille")
        XCTAssertEqual(DaySummary.title("Un café d'abord\u{00A0}?"), "Un café d'abord\u{00A0}?", "une question reste une question")
        XCTAssertEqual(DaySummary.subtitle("trois tâches et deux réunions aujourd'hui."), "Trois tâches et deux réunions aujourd'hui")
        XCTAssertEqual(DaySummary.subtitle("jour de congé. Rien de prévu."), "Jour de congé. Rien de prévu")
        XCTAssertEqual(DaySummary.subtitle(""), "")
    }
}
