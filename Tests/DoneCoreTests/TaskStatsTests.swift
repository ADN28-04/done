import XCTest
@testable import DoneCore

final class TaskStatsTests: XCTestCase {
    private let week = Stats.week(containing: day(16))

    private func finished(_ store: TaskStore, _ sessions: [SessionFact] = []) -> [Stats.FinishedTask] {
        Stats.finished(in: store, sessions: sessions, from: week.start, before: week.end)
    }

    func testEveryCheckedTaskCountsWithOrWithoutTimer() {
        var store = TaskStore()
        store.tasks = [
            TodoTask(id: "a", title: "Maquette", completedAt: day(14, 11)),
            TodoTask(id: "b", title: "Relire la page", completedAt: day(14, 10)),
            TodoTask(id: "c", title: "Répondre", kind: .express, completedAt: day(15, 9)),
            TodoTask(id: "d", title: "Ouverte"),
            TodoTask(id: "e", title: "La semaine d'avant", completedAt: day(11, 17)),
            TodoTask(id: "f", title: "La semaine d'après", completedAt: week.end),
        ]
        let tasks = finished(store, [session(at: day(14, 10), minutes: 50, task: "a"), session(at: day(10), minutes: 25, task: "a", outcome: .partial)])
        XCTAssertEqual(tasks.map(\.id), ["b", "a", "c"], "dans l'ordre où elles ont été cochées")
        XCTAssertEqual(tasks.map(\.effort), [.untimed, .timed, .express])
        XCTAssertEqual(tasks[1].minutes, 75, accuracy: 0.001, "tout le temps passé, même avant cette semaine")
    }

    func testStepsCountOnceAndGiveTheirTimeToTheTask() {
        var store = TaskStore()
        store.tasks = [
            TodoTask(id: "a", title: "Maquette"),
            TodoTask(id: "a1", title: "Croquis", parentID: "a", completedAt: day(14, 10)),
            TodoTask(id: "a2", title: "Relecture", parentID: "a"),
        ]
        store.complete("a", at: day(15, 11))
        let tasks = finished(store, [session(at: day(14, 9), minutes: 25, task: "a1", root: "a")])
        XCTAssertEqual(tasks.map(\.id), ["a1", "a"], "l'étape cochée d'office avec sa tâche ne compte pas à part")
        XCTAssertEqual(tasks.map(\.minutes), [25, 25])
        XCTAssertEqual(tasks.map(\.effort), [.timed, .timed])
    }

    func testDeletedTaskStillCountsThroughItsSession() {
        let sessions = [
            session(at: day(14, 10), minutes: 25, project: "", task: "x"),
            session(at: day(14, 15), minutes: 25, project: "", task: "x"),
            session(at: day(15, 15), minutes: 25, task: "y", outcome: .partial),
        ]
        let tasks = finished(TaskStore(), sessions)
        XCTAssertEqual(tasks.map(\.title), ["Tâche x"], "une seule fois, et pas une session sans coche")
        XCTAssertEqual(tasks.first?.exists, false)
        XCTAssertEqual(tasks.first?.group, "Inbox")

        var reopened = TaskStore()
        reopened.tasks = [TodoTask(id: "x", title: "Rouverte")]
        XCTAssertTrue(finished(reopened, sessions).isEmpty, "rouverte, elle n'est plus faite")
    }

    func testDaysRunUpToTodayWithoutEmptyWeekend() {
        var store = TaskStore()
        store.tasks = [
            TodoTask(id: "a", title: "Maquette", completedAt: day(14, 11)),
            TodoTask(id: "b", title: "Répondre", kind: .express, completedAt: day(14, 9)),
        ]
        func days(_ sessions: [SessionFact], now: Date) -> [Stats.FinishedDay] {
            Stats.finishedDays(finished(store, sessions), focus: Stats.byDay(sessions, in: week), now: now)
        }
        let current = days([session(at: day(15), minutes: 50)], now: day(16, 8))
        XCTAssertEqual(current.map(\.day), [day(14), day(15), day(16)].map(startOf))
        XCTAssertEqual(current[0].tasks.map(\.id), ["b", "a"])
        XCTAssertEqual(current[0].count(.express), 1)
        XCTAssertEqual(current[1].minutes, 50, accuracy: 0.001)
        XCTAssertTrue(current[1].tasks.isEmpty, "du focus sans tâche cochée se voit quand même")
        XCTAssertEqual(days([], now: day(28)).count, 5, "ni samedi ni dimanche")
        XCTAssertEqual(days([session(at: day(19), minutes: 25)], now: day(28)).count, 6, "un samedi travaillé y est")
    }

    func testGroupsFollowProjectThenTagThenInbox() {
        var store = TaskStore()
        store.projects = [Project(id: "p", name: "Refonte", position: 0), Project(id: "s", name: "Fiches", position: 0, parentID: "p")]
        store.tasks = [
            TodoTask(id: "a", title: "Maquette", projectID: "s", completedAt: day(14, 11)),
            TodoTask(id: "b", title: "Commande", tags: ["Run", "Stock"], completedAt: day(14, 12)),
            TodoTask(id: "c", title: "Relance", tags: ["Run"], completedAt: day(14, 13)),
            TodoTask(id: "d", title: "Appel", completedAt: day(15, 13)),
            TodoTask(id: "e", title: "En cours", projectID: "p"),
        ]
        let sessions = [
            session(at: day(14), minutes: 25, project: "Ancien nom", task: "a"),
            session(at: day(15), minutes: 50, project: "Ancien nom", task: "e"),
            session(at: day(15), minutes: 10, project: "Supprimé", task: "z", outcome: .partial),
        ]
        let groups = Stats.byGroup(finished(store, sessions), sessions: sessions, in: store)
        XCTAssertEqual(groups, [
            Stats.GroupTotal(name: "Run", tasks: 2, minutes: 0),
            Stats.GroupTotal(name: "Refonte › Fiches", tasks: 1, minutes: 25),
            Stats.GroupTotal(name: "Inbox", tasks: 1, minutes: 0),
            Stats.GroupTotal(name: "Refonte", tasks: 0, minutes: 50),
            Stats.GroupTotal(name: "Supprimé", tasks: 0, minutes: 10),
        ])
        let short = Stats.byGroup(finished(store, sessions), sessions: sessions, in: store, limit: 3)
        XCTAssertEqual(short.map(\.name), ["Run", "Refonte › Fiches", "Autres"])
        XCTAssertEqual(short.last, Stats.GroupTotal(name: "Autres", tasks: 1, minutes: 60))
    }

    func testTaskComparison() {
        XCTAssertEqual(Stats.comparison(tasks: 14, previous: 11, isCurrent: true), "3 de plus qu'à ce moment la semaine dernière.")
        XCTAssertEqual(Stats.comparison(tasks: 9, previous: 11, isCurrent: false), "2 de moins que la semaine d'avant.")
        XCTAssertEqual(Stats.comparison(tasks: 4, previous: 4, isCurrent: true), "Autant qu'à ce moment la semaine dernière.")
        XCTAssertEqual(Stats.comparison(tasks: 4, previous: 0, isCurrent: true), "Rien à ce moment la semaine dernière.")
        XCTAssertEqual(Stats.comparison(tasks: 0, previous: 0, isCurrent: true), "Pas encore de tâche cochée cette semaine.")
    }

    func testDayTitle() {
        XCTAssertEqual(Format.weekdayTitle(day(14)), "Lundi 14")
    }
}
