import XCTest
@testable import DoneCore

final class TaskStoreTests: XCTestCase {
    // MARK: Ajout

    func testDraftCreatesTaskWithStepsInOrder() throws {
        var store = TaskStore()
        let project = try XCTUnwrap(store.addProject(named: "Refonte"))
        var draft = TaskDraft(title: "  Préparer le bilan  ")
        draft.projectID = project.id
        draft.priority = 1
        draft.tags = ["Run", " run ", ""]
        draft.steps = ["Rassembler les chiffres", "  ", "Rédiger"]

        let task = try XCTUnwrap(store.addTask(draft, now: day(14)))

        XCTAssertEqual(task.title, "Préparer le bilan")
        XCTAssertEqual(task.priority, 1)
        XCTAssertEqual(task.tags, ["Run"], "étiquettes nettoyées, sans doublon ni vide")
        let steps = store.siblings(parentID: task.id, projectID: nil)
        XCTAssertEqual(steps.map(\.title), ["Rassembler les chiffres", "Rédiger"], "étapes vides ignorées")
        XCTAssertTrue(steps.allSatisfy { $0.projectID == project.id }, "une étape suit le projet de sa parente")
    }

    func testEmptyTitleAddsNothing() {
        var store = TaskStore()
        XCTAssertNil(store.addTask(TaskDraft(title: "   ")))
        XCTAssertTrue(store.tasks.isEmpty)
    }

    func testUnknownProjectFallsBackToInbox() throws {
        var store = TaskStore()
        let task = try XCTUnwrap(store.addTask(title: "Relire la spec", projectID: "inconnu"))
        XCTAssertNil(task.projectID)
        XCTAssertTrue(store.contains(task, in: .inbox))
    }

    // MARK: Listes

    /// Deux projets, dont un avec un sous-projet, une tâche avec étiquette et une dans l'Inbox.
    private func storeWithLists() throws -> (store: TaskStore, site: Project, home: Project, hiring: Project) {
        var store = TaskStore()
        let site = try XCTUnwrap(store.addProject(named: "Site"))
        let home = try XCTUnwrap(store.addProject(named: "Accueil", parentID: site.id))
        let hiring = try XCTUnwrap(store.addProject(named: "Recrutement"))
        store.addTask(title: "Maquette", projectID: home.id)
        store.addTask(title: "Idée", projectID: nil)
        store.addTask(TaskDraft(title: "Reporting", tags: ["Run"]))
        store.addTask(title: "Cadrage", projectID: site.id)
        return (store, site, home, hiring)
    }

    func testAllTasksAreGroupedByProject() throws {
        let (store, site, home, _) = try storeWithLists()
        let groups = store.groups(of: store.tasks, in: .all)

        XCTAssertEqual(groups.map(\.project?.id), [nil, site.id, home.id], "sans projet d'abord, puis l'ordre des projets, sans ceux qui sont vides")
        XCTAssertEqual(groups.map { $0.tasks.map(\.title) }, [["Idée", "Reporting"], ["Cadrage"], ["Maquette"]])
        XCTAssertTrue(store.tasks.allSatisfy { store.contains($0, in: .all) })
    }

    func testProjectShowsItsSubprojectsEvenEmpty() throws {
        let (store, site, home, hiring) = try storeWithLists()
        let shown = store.tasks.filter { store.contains($0, in: .project(site.id)) }
        XCTAssertEqual(store.groups(of: shown, in: .project(site.id)).map(\.project?.id), [nil, home.id])
        XCTAssertEqual(store.groups(of: [], in: .project(site.id)).map(\.project?.id), [home.id], "pas de premier groupe vide au-dessus d'un sous-projet")
        XCTAssertEqual(store.groups(of: [], in: .project(hiring.id)), [TaskGroup(project: nil, tasks: [])])
        XCTAssertEqual(store.groups(of: shown, in: .inbox).count, 1)
    }

    func testFilingIntoAllTasksChangesNothing() throws {
        let (store, _, _, _) = try storeWithLists()
        var after = store
        after.file(try XCTUnwrap(store.tasks.first { $0.title == "Maquette" }).id, into: .all)
        XCTAssertEqual(after, store)
    }

    func testInboxHoldsOnlyTasksWithoutProjectOrTag() throws {
        var store = TaskStore()
        var tagged = try XCTUnwrap(store.addTask(title: "Reporting", projectID: nil))
        tagged.tags = ["Run"]
        store.update(tagged)
        let plain = try XCTUnwrap(store.addTask(title: "Idée", projectID: nil))

        XCTAssertFalse(store.contains(store[tagged.id]!, in: .inbox))
        XCTAssertTrue(store.contains(store[tagged.id]!, in: .tag("Run")))
        XCTAssertTrue(store.contains(plain, in: .inbox))
    }

    func testStepNeverCarriesTagsOrRecurrence() throws {
        var store = TaskStore()
        let parent = try XCTUnwrap(store.addTask(title: "Refonte", projectID: nil))
        var step = try XCTUnwrap(store.addTask(title: "Maquette", projectID: nil, parentID: parent.id))
        step.tags = ["Run"]
        step.recurrence = .daily
        store.update(step)
        XCTAssertEqual(store[step.id]?.tags, [])
        XCTAssertNil(store[step.id]?.recurrence)
    }

    // MARK: Projets

    func testSubprojectsStayOnOneLevel() throws {
        var store = TaskStore()
        let project = try XCTUnwrap(store.addProject(named: "Refonte"))
        let sub = try XCTUnwrap(store.addProject(named: "Mobile", parentID: project.id))
        let tooDeep = try XCTUnwrap(store.addProject(named: "Trop profond", parentID: sub.id))
        let other = try XCTUnwrap(store.addProject(named: "Autre"))

        XCTAssertEqual(sub.parentID, project.id)
        XCTAssertNil(tooDeep.parentID, "un sous-projet ne contient pas de sous-projet")
        XCTAssertEqual(store.projectPath(sub.id), "Refonte › Mobile")

        store.moveProject(project.id, under: other.id)
        XCTAssertNil(store.project(project.id)?.parentID, "un projet qui a des sous-projets ne descend pas")
    }

    func testProjectListCoversItsSubprojects() throws {
        var store = TaskStore()
        let project = try XCTUnwrap(store.addProject(named: "Refonte"))
        let sub = try XCTUnwrap(store.addProject(named: "Mobile", parentID: project.id))
        let task = try XCTUnwrap(store.addTask(title: "Bannière", projectID: sub.id))
        XCTAssertTrue(store.contains(task, in: .project(project.id)))
        XCTAssertTrue(store.contains(task, in: .project(sub.id)))
    }

    func testMovingTaskToAnotherProjectTakesItsSteps() throws {
        var store = TaskStore()
        let first = try XCTUnwrap(store.addProject(named: "Refonte"))
        let second = try XCTUnwrap(store.addProject(named: "Catalogue"))
        var draft = TaskDraft(title: "Page d'accueil")
        draft.projectID = first.id
        draft.steps = ["Maquette", "Textes"]
        var task = try XCTUnwrap(store.addTask(draft))

        task.projectID = second.id
        store.update(task)

        let steps = store.siblings(parentID: task.id, projectID: nil)
        XCTAssertEqual(steps.count, 2)
        XCTAssertTrue(steps.allSatisfy { $0.projectID == second.id })
    }

    // MARK: Cocher et rouvrir

    func testCompletingTaskCompletesItsSteps() throws {
        var store = TaskStore()
        var draft = TaskDraft(title: "Page d'accueil")
        draft.steps = ["Maquette", "Textes"]
        let task = try XCTUnwrap(store.addTask(draft))

        store.complete(task.id, at: day(14, 16))

        XCTAssertTrue(store.tasks.allSatisfy { $0.completedAt == day(14, 16) })
    }

    func testReopeningStepReopensItsParent() throws {
        var store = TaskStore()
        var draft = TaskDraft(title: "Page d'accueil")
        draft.steps = ["Maquette"]
        let task = try XCTUnwrap(store.addTask(draft))
        let step = try XCTUnwrap(store.siblings(parentID: task.id, projectID: nil).first)
        store.complete(task.id, at: day(14))

        store.reopen(step.id)

        XCTAssertTrue(store[step.id]?.isOpen == true)
        XCTAssertTrue(store[task.id]?.isOpen == true)
    }

    func testRecurringTaskLeavesNextOccurrenceAfterToday() throws {
        var store = TaskStore()
        var draft = TaskDraft(title: "Reporting")
        draft.due = day(14)
        draft.recurrence = .weekly([2])
        draft.steps = ["Exporter les chiffres"]
        let task = try XCTUnwrap(store.addTask(draft, now: day(14)))
        let step = try XCTUnwrap(store.siblings(parentID: task.id, projectID: nil).first)
        store.complete(step.id, at: day(14))

        // Le reporting du lundi coché mercredi revient lundi prochain.
        store.complete(task.id, at: day(16))

        let nextID = try XCTUnwrap(store[task.id]?.nextOccurrenceID)
        let next = try XCTUnwrap(store[nextID])
        XCTAssertEqual(next.due, startOf(day(21)))
        XCTAssertEqual(next.title, "Reporting")
        XCTAssertTrue(next.isOpen)
        let nextSteps = store.siblings(parentID: nextID, projectID: nil)
        XCTAssertEqual(nextSteps.map(\.title), ["Exporter les chiffres"])
        XCTAssertTrue(nextSteps.allSatisfy(\.isOpen), "les étapes reviennent ouvertes")
    }

    func testReopeningRecurringTaskRemovesUntouchedOccurrence() throws {
        var store = TaskStore()
        var draft = TaskDraft(title: "Reporting")
        draft.due = day(14)
        draft.recurrence = .weekly([2])
        let task = try XCTUnwrap(store.addTask(draft, now: day(14)))
        store.complete(task.id, at: day(14))
        XCTAssertEqual(store.tasks.count, 2)

        store.reopen(task.id)

        XCTAssertEqual(store.tasks.count, 1)
        XCTAssertNil(store[task.id]?.nextOccurrenceID)
    }

    func testRecurringTaskWithoutDueGetsFirstDate() throws {
        var store = TaskStore()
        var draft = TaskDraft(title: "Revue de la semaine")
        draft.recurrence = .weekly([6])
        let task = try XCTUnwrap(store.addTask(draft, now: day(14)))
        XCTAssertEqual(task.due, startOf(day(18)), "une tâche récurrente a toujours une échéance")
    }

    // MARK: Ordre

    func testShiftMovesAmongOpenSiblings() throws {
        var store = TaskStore()
        for title in ["A", "B", "C"] {
            store.addTask(title: title, projectID: nil, id: title)
        }
        store.shift("C", by: -1)
        XCTAssertEqual(store.siblings(parentID: nil, projectID: nil).map(\.id), ["A", "C", "B"])
        store.shift("A", by: 1)
        XCTAssertEqual(store.siblings(parentID: nil, projectID: nil).map(\.id), ["C", "A", "B"])
        store.shift("B", by: 1)
        XCTAssertEqual(store.siblings(parentID: nil, projectID: nil).map(\.id), ["C", "A", "B"], "rien après la dernière")
    }

    // MARK: Étiquettes

    func testNormalizedTagsKeepKnownSpelling() {
        XCTAssertEqual(TaskStore.normalizedTags([" shop", "SHOP", "Run", ""], known: ["Shop"]), ["Shop", "Run"])
    }

    func testRenamingTagMergesWithExistingOne() throws {
        var store = TaskStore()
        var first = try XCTUnwrap(store.addTask(title: "A", projectID: nil))
        first.tags = ["Run Shop"]
        store.update(first)
        var second = try XCTUnwrap(store.addTask(title: "B", projectID: nil))
        second.tags = ["Run", "Run Shop"]
        store.update(second)

        store.renameTag("Run Shop", to: "run")

        XCTAssertEqual(store[first.id]?.tags, ["Run"])
        XCTAssertEqual(store[second.id]?.tags, ["Run"], "les deux étiquettes se fondent")
    }

    // MARK: Fichier

    func testOldFileOpensWithDefaults() throws {
        let json = #"{"tasks":[{"id":"a","title":"Ancienne tâche","priority":9,"kind":"inconnu","due":"2026-12-14"}]}"#
        let store = try JSONDecoder().decode(TaskStore.self, from: Data(json.utf8))
        let task = try XCTUnwrap(store["a"])
        XCTAssertEqual(task.priority, 4, "priorité ramenée entre 1 et 4")
        XCTAssertEqual(task.kind, .normal)
        XCTAssertEqual(task.due, startOf(day(14)), "échéance lue comme une clé de jour")
        XCTAssertEqual(task.notes, "")
        XCTAssertEqual(task.tags, [])
        XCTAssertFalse(task.isBlocked)
        XCTAssertTrue(store.projects.isEmpty)
        XCTAssertTrue(store.meetings.isEmpty)
        XCTAssertTrue(store.workBlocks.isEmpty)
    }

    func testStoreSurvivesRoundTrip() throws {
        var store = TaskStore()
        let project = try XCTUnwrap(store.addProject(named: "Refonte"))
        var draft = TaskDraft(title: "Reporting")
        draft.projectID = project.id
        draft.kind = .express
        draft.due = day(14)
        draft.recurrence = .weekdays
        draft.tags = ["Run"]
        draft.steps = ["Exporter"]
        store.addTask(draft, now: day(14))
        store.addMeeting(title: "Point équipe", start: day(14, 10), end: day(14, 11))
        store.setAbsence(on: day(25), title: "Noël")

        let data = try JSONEncoder().encode(store)
        let decoded = try JSONDecoder().decode(TaskStore.self, from: data)

        XCTAssertEqual(decoded, store)
    }

    // MARK: Réunions et absences

    func testMeetingNeedsEndAfterStart() {
        var store = TaskStore()
        XCTAssertNil(store.addMeeting(title: "Point", start: day(14, 10), end: day(14, 10)))
        XCTAssertEqual(store.addMeeting(title: "  ", start: day(14, 10), end: day(14, 11))?.title, "Réunion")
    }

    func testAbsenceIsKeptByDay() {
        var store = TaskStore()
        store.setAbsence(on: day(25, 15), title: "")
        XCTAssertEqual(store.absence(on: day(25, 8))?.title, "Absence")
        store.setAbsence(on: day(25), title: "Noël")
        XCTAssertEqual(store.absences.count, 1)
        XCTAssertEqual(store.absence(on: day(25))?.title, "Noël")
    }
}
