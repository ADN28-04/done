import XCTest
@testable import DoneCore

final class PlannerTests: XCTestCase {
    private var rules: Rules {
        var rules = Rules()
        rules.horizonDays = 3
        return rules
    }

    private let now = day(14, 9)

    // MARK: Candidates du matin

    func testCandidatesFollowPriorityAndHorizon() {
        let tasks = [
            TodoTask(id: "p1", title: "Urgent", priority: 1),
            TodoTask(id: "p1-step", title: "Étape urgente", parentID: "p1", priority: 1),
            TodoTask(id: "soon", title: "Bientôt", due: startOf(day(16))),
            TodoTask(id: "late", title: "En retard", due: startOf(day(10))),
            TodoTask(id: "far", title: "Lointaine", due: startOf(day(25))),
            TodoTask(id: "later", title: "Pas avant", priority: 2, due: startOf(day(25))),
            TodoTask(id: "blocked", title: "Bloquée", priority: 1, isBlocked: true),
            TodoTask(id: "express", title: "Répondre au mail", priority: 1, kind: .express),
        ]

        let candidates = Planner.candidates(in: TaskIndex(tasks), rules: rules, now: now)

        // P1 d'abord, puis l'échéance la plus proche ; ni bloquée, ni datée plus tard, ni express,
        // ni étape d'une tâche déjà candidate.
        XCTAssertEqual(candidates.map(\.id), ["p1", "late", "soon"])
    }

    // MARK: Prochaine action

    func testNextActionSkipsBlockedAndLaterSteps() {
        let tasks = [
            TodoTask(id: "root", title: "Page d'accueil"),
            TodoTask(id: "s1", title: "Visuels", parentID: "root", position: 0, isBlocked: true),
            TodoTask(id: "s2", title: "Mise en ligne", parentID: "root", position: 1, due: startOf(day(25))),
            TodoTask(id: "s3", title: "Textes", parentID: "root", position: 2),
        ]
        let index = TaskIndex(tasks)
        XCTAssertEqual(Planner.nextAction(for: tasks[0], in: index, rules: rules, now: now)?.id, "s3")
    }

    func testNothingToDoWhenEveryStepWaits() {
        let tasks = [
            TodoTask(id: "root", title: "Page d'accueil"),
            TodoTask(id: "s1", title: "Visuels", parentID: "root", position: 0, isBlocked: true),
            TodoTask(id: "s2", title: "Mise en ligne", parentID: "root", position: 1, due: startOf(day(25))),
        ]
        let index = TaskIndex(tasks)
        XCTAssertNil(Planner.nextAction(for: tasks[0], in: index, rules: rules, now: now))
        XCTAssertEqual(Planner.resumeDay(of: tasks[0], in: index, rules: rules, now: now), startOf(day(25)))
    }

    func testMinutesFollowActionThenRoot() {
        var rules = Rules()
        rules.quickMinutes = 15
        rules.defaultMinutes = 25
        rules.deepworkMinutes = 50
        let normal = TodoTask(title: "Normale")
        let quick = TodoTask(title: "Rapide", kind: .quick)
        let deep = TodoTask(title: "Deepwork", kind: .deepwork)
        XCTAssertEqual(Planner.minutes(for: normal, root: normal, rules: rules), 25)
        XCTAssertEqual(Planner.minutes(for: normal, root: deep, rules: rules), 50)
        XCTAssertEqual(Planner.minutes(for: quick, root: deep, rules: rules), 15)
    }

    // MARK: Proposition

    func testEmptyOrExpressOnlyPlanAsksForAPlan() {
        let express = TodoTask(id: "e", title: "Répondre au mail", kind: .express)
        let index = TaskIndex([express])
        XCTAssertEqual(Planner.suggest(plan: [], index: index, meetings: [], rules: rules, now: now).status, .planEmpty)
        XCTAssertEqual(Planner.suggest(plan: ["e"], index: index, meetings: [], rules: rules, now: now).status, .planEmpty)
    }

    func testBlockedPlanSaysSo() {
        let index = TaskIndex([TodoTask(id: "a", title: "Bloquée", isBlocked: true)])
        XCTAssertEqual(Planner.suggest(plan: ["a"], index: index, meetings: [], rules: rules, now: now).status, .allBlocked)
    }

    func testFirstPlanTaskWithoutMeeting() {
        let index = TaskIndex([TodoTask(id: "a", title: "Bilan"), TodoTask(id: "b", title: "Maquette")])
        let suggestion = Planner.suggest(plan: ["a", "b"], index: index, meetings: [], rules: rules, now: now)
        XCTAssertEqual(suggestion.status, .ready)
        XCTAssertEqual(suggestion.action?.id, "a")
        XCTAssertEqual(suggestion.position, 1)
        XCTAssertEqual(suggestion.planCount, 2)
        XCTAssertEqual(suggestion.minutes, rules.defaultMinutes)
    }

    func testPlanTaskThatFitsBeforeMeeting() {
        let index = TaskIndex([
            TodoTask(id: "deep", title: "Spécification", kind: .deepwork),
            TodoTask(id: "short", title: "Relecture"),
        ])
        let meeting = Meeting(id: "m", title: "Point équipe", start: day(14, 9, 40), end: day(14, 10, 30))

        let suggestion = Planner.suggest(plan: ["deep", "short"], index: index, meetings: [meeting], rules: rules, now: now)

        XCTAssertEqual(suggestion.action?.id, "short")
        XCTAssertEqual(suggestion.position, 2)
        XCTAssertEqual(suggestion.minutesBeforeMeeting, 40)
        XCTAssertEqual(suggestion.note, "« Point équipe » commence à 09:40 : cette tâche tient dans les 40 min restantes.")
    }

    func testQuickTaskOutsidePlanWhenNothingFits() {
        let index = TaskIndex([
            TodoTask(id: "a", title: "Bilan"),
            TodoTask(id: "q", title: "Classer les factures", kind: .quick),
        ])
        let meeting = Meeting(id: "m", title: "Point équipe", start: day(14, 9, 20), end: day(14, 10))

        let suggestion = Planner.suggest(plan: ["a"], index: index, meetings: [meeting], rules: rules, now: now)

        XCTAssertEqual(suggestion.action?.id, "q")
        XCTAssertEqual(suggestion.position, 0, "hors plan")
        XCTAssertEqual(suggestion.note, "« Point équipe » commence à 09:20 : une tâche rapide en attendant.")
    }

    func testNoTimeBeforeMeetingOffersPreparation() {
        let index = TaskIndex([
            TodoTask(id: "a", title: "Bilan"),
            TodoTask(id: "prep", title: "Préparer le point équipe"),
        ])
        let meeting = Meeting(id: "m", title: "Point équipe", start: day(14, 9, 10), end: day(14, 10))

        let suggestion = Planner.suggest(plan: ["a"], index: index, meetings: [meeting], rules: rules, now: now)

        XCTAssertEqual(suggestion.status, .noTimeBeforeMeeting)
        XCTAssertEqual(suggestion.preparation?.id, "prep")
    }

    func testIgnoringMeetingsKeepsFirstTask() {
        let index = TaskIndex([TodoTask(id: "a", title: "Bilan", kind: .deepwork)])
        let meeting = Meeting(id: "m", title: "Point", start: day(14, 9, 10), end: day(14, 10))
        let suggestion = Planner.suggest(plan: ["a"], index: index, meetings: [meeting], rules: rules, now: now, ignoreMeetings: true)
        XCTAssertEqual(suggestion.action?.id, "a")
        XCTAssertNil(suggestion.nextMeeting)
    }
}
