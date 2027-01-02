import XCTest
@testable import DoneCore

/// Le connecteur sur un espace en mémoire, sans fichier.
private final class MemoryWorkspace: ConnectorWorkspace {
    var store = TaskStore()
    var notes: [Note] = []
    var snapshot: PlanSnapshot?
    var request: PlanRequest?
    var resume = ResumeNotes()
    var log = Activity.Log()

    func loadTasks() throws -> TaskStore { store }

    func updateTasks<T>(_ change: (inout TaskStore) throws -> T) throws -> T {
        var copy = store
        let result = try change(&copy)
        store = copy
        return result
    }

    func loadNotes() -> [Note] { notes }

    func writeNote(_ note: Note) throws {
        notes.removeAll { $0.id == note.id }
        notes.append(note)
    }

    func planSnapshot() -> PlanSnapshot? { snapshot }
    func planRequest() -> PlanRequest? { request }
    func requestPlan(_ request: PlanRequest) throws { self.request = request }
    func resumeNotes() -> ResumeNotes { resume }
    func activityLog() -> Activity.Log { log }
}

final class ConnectorTests: XCTestCase {
    private let now = day(14, 9)
    private var workspace: MemoryWorkspace!
    private var tools: ConnectorTools!

    override func setUp() {
        super.setUp()
        workspace = MemoryWorkspace()
        let now = self.now
        tools = ConnectorTools(workspace: workspace, clock: { now })
    }

    private func failure(_ name: String, _ arguments: [String: JSONValue]) -> String? {
        do {
            _ = try tools.call(name, arguments)
            return nil
        } catch let failure as ToolFailure {
            return failure.message
        } catch {
            return "\(error)"
        }
    }

    // MARK: Catalogue

    func testNoToolDeletes() {
        let names = ConnectorTools.catalog.map(\.name)
        XCTAssertEqual(names.count, 25)
        XCTAssertEqual(Set(names).count, names.count, "noms uniques")
        for name in names {
            XCTAssertFalse(name.contains("delete") || name.contains("remove") || name.contains("trash"), "« \(name) » ne doit rien supprimer")
        }
        for tool in ConnectorTools.catalog {
            XCTAssertEqual(tool.listing["annotations"]?["destructiveHint"], .bool(false))
        }
    }

    func testEveryCatalogToolIsHandled() {
        for name in ConnectorTools.catalog.map(\.name) {
            XCTAssertFalse(failure(name, [:])?.hasPrefix("Outil inconnu") ?? false, "« \(name) » manque dans ConnectorTools.call")
        }
    }

    // MARK: Protocole

    func testInitializeAndList() throws {
        let server = tools.server
        let reply = try XCTUnwrap(server.respond(to: #"{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18"}}"#))
        let message = try JSONValue.parse(reply)
        XCTAssertEqual(message["result"]?["protocolVersion"], .string("2025-06-18"))
        XCTAssertEqual(message["result"]?["serverInfo"]?["name"], .string("done"))
        XCTAssertFalse(message["result"]?["instructions"]?.string?.isEmpty ?? true)

        let list = try JSONValue.parse(try XCTUnwrap(server.respond(to: #"{"jsonrpc":"2.0","id":2,"method":"tools/list"}"#)))
        XCTAssertEqual(list["result"]?["tools"]?.array?.count, 25)
    }

    func testNotificationsGetNoReplyAndErrorsAreReported() throws {
        let server = tools.server
        XCTAssertNil(server.respond(to: #"{"jsonrpc":"2.0","method":"notifications/initialized"}"#))
        let unknown = try JSONValue.parse(try XCTUnwrap(server.respond(to: #"{"jsonrpc":"2.0","id":3,"method":"inconnue"}"#)))
        XCTAssertEqual(unknown["error"]?["code"], .int(-32601))
        let broken = try JSONValue.parse(try XCTUnwrap(server.respond(to: "{pas du json")))
        XCTAssertEqual(broken["error"]?["code"], .int(-32700))
    }

    func testToolFailureReachesClaudeAsError() throws {
        let reply = try XCTUnwrap(tools.server.respond(to: #"{"jsonrpc":"2.0","id":4,"method":"tools/call","params":{"name":"complete_task","arguments":{"id":"absente"}}}"#))
        let message = try JSONValue.parse(reply)
        XCTAssertEqual(message["result"]?["isError"], .bool(true))
    }

    // MARK: Outils

    func testCreateThenCompleteTask() throws {
        workspace.store.addProject(named: "Refonte", id: "p")
        _ = try tools.call("create_task", [
            "title": "Préparer le bilan",
            "project": "refonte",
            "priority": "p1",
            "tags": ["Run"],
            "steps": ["Chiffres", "Rédaction"],
        ])
        let task = try XCTUnwrap(workspace.store.tasks.first { $0.parentID == nil })
        XCTAssertEqual(task.projectID, "p")
        XCTAssertEqual(task.priority, 1)
        XCTAssertEqual(task.tags, ["Run"])
        XCTAssertEqual(workspace.store.siblings(parentID: task.id, projectID: nil).map(\.title), ["Chiffres", "Rédaction"])

        _ = try tools.call("complete_task", ["id": .string(task.id)])
        XCTAssertFalse(workspace.store[task.id]?.isOpen ?? true)
        XCTAssertNotNil(failure("complete_task", ["id": .string(task.id)]), "déjà cochée")
    }

    // MARK: À retenir, activité, où on en est

    func testTakeawayIsWrittenWithTheCheck() throws {
        workspace.store.tasks = [
            TodoTask(id: "a", title: "Maquette"),
            TodoTask(id: "b", title: "Textes"),
            TodoTask(id: "c", title: "Salaires", claudePrepares: false),
        ]
        workspace.resume.set("Relus avec le studio", for: "b", at: now)
        XCTAssertNotNil(failure("update_task", ["id": "a", "takeaway": "Trop tôt"]), "pas sur une tâche ouverte")
        let checked = try tools.call("complete_task", ["id": "a", "takeaway": "Version 2 validée"])
        XCTAssertEqual(checked["takeaway"], .string("Version 2 validée"))
        _ = try tools.call("complete_task", ["id": "b"])
        XCTAssertEqual(workspace.store["b"]?.takeaway, "Relus avec le studio", "la note de reprise du jour n'est pas perdue")

        XCTAssertNotNil(failure("complete_task", ["id": "c", "takeaway": "Envoyés"]))
        XCTAssertTrue(workspace.store["c"]?.isOpen ?? false, "rien n'est coché quand la phrase est refusée")
        _ = try tools.call("complete_task", ["id": "c"])
        workspace.store.setTakeaway("Montants envoyés", for: "c")
        XCTAssertNotNil(failure("update_task", ["id": "c", "takeaway": "Autre"]))

        _ = try tools.call("update_task", ["id": "a", "takeaway": "Version 3 validée"])
        XCTAssertEqual(workspace.store["a"]?.takeaway, "Version 3 validée")
        let today = try XCTUnwrap(try tools.call("get_overview", [:])["done_today"]?.array)
        XCTAssertTrue(today.contains { $0["takeaway"] == .string("Version 3 validée") })
        XCTAssertFalse(today.contains { $0["takeaway"] == .string("Montants envoyés") })
        XCTAssertEqual(try tools.call("list_tasks", ["status": "done", "query": "version validee"])["count"], .int(1))
        XCTAssertEqual(try tools.call("list_tasks", ["status": "done", "query": "montants"])["count"], .int(0))
    }

    func testActivityTellsWhatHappened() throws {
        workspace.store.addProject(named: "Refonte", id: "p")
        workspace.store.tasks = [
            TodoTask(id: "a", title: "Maquette", projectID: "p", createdAt: day(1), completedAt: day(11, 16)),
            TodoTask(id: "b", title: "Visuels", projectID: "p", isBlocked: true, createdAt: day(1)),
            TodoTask(id: "c", title: "Salaires", claudePrepares: false, takeaway: "secret", createdAt: day(1), completedAt: day(11, 17)),
            TodoTask(id: "d", title: "Budget", isBlocked: true, claudePrepares: false, createdAt: day(1)),
            TodoTask(id: "e", title: "Réponse", createdAt: day(1)),
        ]
        workspace.store.setTakeaway("Validée", for: "a")
        workspace.resume.set(Planner.blockedNote("accès manquant"), for: "b", at: day(11, 15))
        workspace.resume.set(Planner.blockedNote("secret"), for: "d", at: day(11, 15))
        workspace.log.sessions = [
            Activity.Session(taskID: "a", rootTaskID: "a", projectID: "p", startedAt: day(11, 14), focusedSeconds: 1500, interruptions: [.meeting]),
            Activity.Session(taskID: "c", rootTaskID: "c", projectID: nil, startedAt: day(11, 10), focusedSeconds: 600),
        ]
        var draft = Note(id: "dr", kind: .draft, title: "Brouillon", body: ClaudeDraft(state: .ready, text: "Bonjour, c'est corrigé").body, taskIDs: ["e"], date: day(11, 8))
        draft.updatedAt = day(11, 9)
        workspace.notes = [
            draft,
            Note(id: "n", title: "Point studio", body: "Livraison mardi", projectID: "p", createdAt: day(11, 11), updatedAt: day(11, 11)),
            Note(id: "s", title: "Grille", body: "secret", taskIDs: ["c"], createdAt: day(11, 11), updatedAt: day(11, 11)),
        ]

        let activity = try tools.call("get_activity", [:])
        XCTAssertEqual(activity["since"], .string("2026-12-11T00:00"), "lundi : depuis vendredi")
        let done = try XCTUnwrap(activity["done"]?.array)
        XCTAssertEqual(done.map { $0["title"] }, [.string("Salaires"), .string("Maquette")])
        XCTAssertEqual(done[1]["takeaway"], .string("Validée"))
        XCTAssertEqual(done[1]["focus_minutes"], .int(25))
        XCTAssertEqual(done[0]["private"], .bool(true))
        XCTAssertNil(done[0]["focus_minutes"])
        XCTAssertEqual(activity["blocked"]?.array?.first { $0["id"] == .string("b") }?["reason"], .string("accès manquant"))
        XCTAssertEqual(activity["edited_drafts"]?.array?.first?["text"], .string("Bonjour, c'est corrigé"))
        XCTAssertEqual(activity["notes"]?.array?.map { $0["id"] }, [.string("n")])
        XCTAssertEqual(activity["focus"]?["minutes"], .int(35))
        XCTAssertEqual(activity["focus"]?["interruptions"]?["Réunion"], .int(1))
        XCTAssertEqual(activity["projects"]?.array?.map { $0["name"] }, [.string("Refonte")])
        XCTAssertFalse(activity.compact.contains("secret"), "rien du contenu des tâches réservées")

        XCTAssertNotNil(failure("get_activity", ["since": "2026-12-20"]))
        XCTAssertEqual(try tools.call("get_activity", ["since": "2026-01-01"])["since"], .string(ConnectorFormat.stamp(Activity.oldest(now: now))))
    }

    func testProjectStatusReplacesOnlyItsSection() throws {
        workspace.store.addProject(named: "Refonte", id: "p")
        let first = try tools.call("update_project_status", ["project": "refonte", "text": "Maquette validée."])
        XCTAssertNil(first["previous_status"])
        let page = try XCTUnwrap(workspace.notes.first)
        XCTAssertEqual(page.kind, .project)
        XCTAssertEqual(page.statusAt, now)
        XCTAssertTrue(page.body.hasSuffix("## Objectif\n\n## Contexte\n\n## Liens utiles\n"))

        let second = try tools.call("update_project_status", ["project": "p", "text": "En test."])
        XCTAssertEqual(second["previous_status"], .string("Maquette validée."))
        XCTAssertEqual(workspace.notes.count, 1, "une seule page par projet")
        let listed = try tools.call("list_projects", [:])["projects"]?.array?.first
        XCTAssertEqual(listed?["status"], .string("En test."))
        XCTAssertEqual(listed?["status_updated_at"], .string("2026-12-14T09:00"))
        XCTAssertNil(listed?["page_edited_since"])

        workspace.notes[0].updatedAt = now.addingTimeInterval(60)
        XCTAssertEqual(try tools.call("list_projects", [:])["projects"]?.array?.first?["page_edited_since"], .bool(true))

        XCTAssertNotNil(failure("update_project_status", ["project": "p", "text": "  "]))
        XCTAssertNotNil(failure("update_project_status", ["project": "p", "text": "## Où on en est"]))
        XCTAssertNotNil(failure("update_project_status", ["project": "p", "text": .string(String(repeating: "a", count: 2000))]))
        XCTAssertEqual(ProjectStatus.text(in: workspace.notes[0].body), "En test.", "un refus ne change rien")

        workspace.store.tasks = [TodoTask(id: "c", title: "Salaires", claudePrepares: false)]
        workspace.notes[0].taskIDs = ["c"]
        XCTAssertNotNil(failure("update_project_status", ["project": "p", "text": "Suite."]))
        XCTAssertNil(try tools.call("list_projects", [:])["projects"]?.array?.first?["status"])
    }

    func testStepRefusesTags() throws {
        workspace.store.addTask(title: "Refonte", projectID: nil, id: "a")
        XCTAssertNotNil(failure("create_task", ["title": "Maquette", "parent_id": "a", "tags": ["Run"]]))
    }

    func testPlanRequestIsCappedAndChecked() throws {
        for id in ["a", "b", "c", "d", "e", "f"] {
            workspace.store.addTask(title: "Tâche \(id)", projectID: nil, id: id)
        }
        XCTAssertNotNil(failure("set_today_plan", ["task_ids": ["a", "b", "c", "d", "e", "f"]]), "cinq tâches au plus")
        XCTAssertNotNil(failure("set_today_plan", ["task_ids": ["absente"]]))

        _ = try tools.call("set_today_plan", ["task_ids": ["a", "b"]])
        XCTAssertEqual(workspace.request?.taskIDs, ["a", "b"])
        XCTAssertEqual(workspace.request?.day, Format.dayKey(now))
    }

    func testExpressNeverEntersPlan() throws {
        _ = try tools.call("create_task", ["title": "Répondre au mail", "kind": "express"])
        let express = try XCTUnwrap(workspace.store.tasks.first)
        XCTAssertEqual(express.kind, .express)
        XCTAssertNotNil(failure("set_today_plan", ["task_ids": .array([.string(express.id)])]), "une express n'entre pas dans le plan")
        XCTAssertNil(workspace.request)

        // Une express déjà dans un plan publié ne revient pas en ajoutant une tâche.
        workspace.store.addTask(title: "Préparer le bilan", projectID: nil, id: "t")
        workspace.snapshot = PlanSnapshot(day: Format.dayKey(now), taskIDs: [express.id], doneIDs: [])
        _ = try tools.call("set_today_plan", ["task_ids": ["t"], "mode": "append"])
        XCTAssertEqual(workspace.request?.taskIDs, ["t"])
    }

    // MARK: Brouillons

    private func addTask(_ title: String, id: String, notes: String = "", kind: TaskKind = .normal, due: Date? = nil, reserved: Bool = false) {
        workspace.store.addTask(title: title, projectID: nil, now: now, id: id)
        guard var task = workspace.store[id] else { return XCTFail("« \(title) » n'est pas créée") }
        task.notes = notes
        task.kind = kind
        task.due = due
        task.claudePrepares = !reserved
        workspace.store.update(task, now: now)
    }

    private func draftState(_ id: String) throws -> String? {
        try tools.call("get_task", ["id": .string(id)])["draft_state"]?.string
    }

    func testDraftIsWrittenOncePerTask() throws {
        addTask("Répondre au fournisseur", id: "a", notes: "Message collé")
        XCTAssertNil(try draftState("a"))
        _ = try tools.call("write_draft", ["task_id": "a", "text": "Bonjour,", "checks": ["Le délai"], "source": "le message collé"])
        let note = try XCTUnwrap(workspace.notes.first)
        XCTAssertEqual(note.kind, .draft)
        XCTAssertEqual(note.title, "Brouillon : Répondre au fournisseur")
        XCTAssertEqual(note.taskIDs, ["a"])
        XCTAssertEqual(ClaudeDraft(body: note.body), ClaudeDraft(text: "Bonjour,", checks: ["Le délai"], source: "le message collé"))
        XCTAssertEqual(try draftState("a"), "ready")
        XCTAssertEqual(try tools.call("get_task", ["id": "a"])["draft"]?["text"], .string("Bonjour,"))
        XCTAssertNil(try tools.call("get_task", ["id": "a"])["linked_notes"], "le brouillon n'est pas une note rattachée de plus")

        _ = try tools.call("write_draft", ["task_id": "a", "question": "Quel délai annoncer ?"])
        XCTAssertEqual(workspace.notes.count, 1, "un seul brouillon par tâche")
        XCTAssertEqual(workspace.notes.first?.id, note.id)
        XCTAssertEqual(workspace.notes.first?.title, note.title)
        XCTAssertEqual(try draftState("a"), "question")
        XCTAssertEqual(workspace.store["a"]?.isOpen, true)
        XCTAssertEqual(workspace.store["a"]?.notes, "Message collé")
    }

    func testDraftNeedsTextOrQuestion() {
        addTask("Répondre", id: "a")
        XCTAssertNotNil(failure("write_draft", ["task_id": "a"]))
        XCTAssertNotNil(failure("write_draft", ["task_id": "a", "text": "  ", "question": ""]))
        XCTAssertNotNil(failure("write_draft", ["task_id": "a", "text": "Bonjour", "question": "Qui ?"]))
        XCTAssertNotNil(failure("write_draft", ["task_id": "absente", "text": "Bonjour"]))
        workspace.store.complete("a", at: now)
        XCTAssertNotNil(failure("write_draft", ["task_id": "a", "text": "Bonjour"]), "tâche cochée")
        XCTAssertTrue(workspace.notes.isEmpty)
    }

    func testEditedDraftIsKept() throws {
        addTask("Répondre", id: "a")
        _ = try tools.call("write_draft", ["task_id": "a", "text": "Bonjour,"])
        workspace.notes[0].body = "Salut,"
        workspace.notes[0].updatedAt = now.addingTimeInterval(600)
        XCTAssertEqual(try draftState("a"), "edited")
        XCTAssertNotNil(failure("write_draft", ["task_id": "a", "text": "Bonjour à tous,"]))
        XCTAssertEqual(workspace.notes[0].body, "Salut,")

        _ = try tools.call("write_draft", ["task_id": "a", "text": "Bonjour à tous,", "requested": true])
        XCTAssertEqual(workspace.notes.map(\.body), ["Bonjour à tous,"])
    }

    func testDeclinedDraftDoesNotComeBack() throws {
        addTask("Répondre", id: "a")
        workspace.store.declineDraft("a", at: now)
        XCTAssertEqual(try draftState("a"), "declined")
        XCTAssertNotNil(failure("write_draft", ["task_id": "a", "text": "Bonjour,"]))
        XCTAssertTrue(workspace.notes.isEmpty)
        _ = try tools.call("write_draft", ["task_id": "a", "text": "Bonjour,", "requested": true])
        XCTAssertEqual(try draftState("a"), "ready")
    }

    func testDraftsStayOutOfOrdinaryNotes() throws {
        addTask("Répondre", id: "a")
        _ = try tools.call("write_draft", ["task_id": "a", "text": "Bonjour,"])
        XCTAssertEqual(try tools.call("list_notes", [:])["count"], .int(0))
        XCTAssertEqual(try tools.call("list_notes", ["kind": "draft"])["count"], .int(1))
        let id = JSONValue.string(workspace.notes[0].id)
        XCTAssertNotNil(failure("update_note", ["note": id, "body": "Autre"]), "un brouillon passe par write_draft")
        XCTAssertNotNil(failure("create_note", ["kind": "draft", "title": "Brouillon"]))
        XCTAssertEqual(workspace.notes.map(\.body), ["Bonjour,"])
    }

    func testOverviewShowsExpressAndWhatIsPrepared() throws {
        addTask("Répondre au mail", id: "e", kind: .express, due: day(14))
        addTask("Envoyer le bilan", id: "d", due: day(14))
        addTask("Relire le contrat", id: "p")
        workspace.snapshot = PlanSnapshot(day: Format.dayKey(now), taskIDs: ["p"], doneIDs: [])
        _ = try tools.call("write_draft", ["task_id": "e", "text": "Bonjour,"])
        let overview = try tools.call("get_overview", [:])
        XCTAssertEqual(overview["express"]?.array?.compactMap { $0["id"]?.string }, ["e"])
        XCTAssertEqual(overview["express"]?.array?.first?["draft_state"], .string("ready"))
        XCTAssertEqual(overview["due_or_late"]?.array?.compactMap { $0["id"]?.string }, ["d"], "une express n'y est pas deux fois")
        XCTAssertEqual(overview["plan"]?["tasks"]?.array?.compactMap { $0["id"]?.string }, ["p"])
        XCTAssertNil(overview["plan"]?["tasks"]?.array?.first?["draft_state"])
    }

    // MARK: Tâches réservées

    /// Le mot « secret » n'est que dans ce que la personne réserve : aucun outil de lecture ne doit le rendre.
    func testReservedTaskShowsOnlyItsTitle() throws {
        addTask("Entretien annuel", id: "a", notes: "secret des notes", due: day(14), reserved: true)
        workspace.store.addTask(title: "Relire", projectID: nil, parentID: "a", now: now, id: "a1")
        var step = try XCTUnwrap(workspace.store["a1"])
        step.notes = "secret de l'étape"
        workspace.store.update(step, now: now)
        workspace.resume.set("secret de reprise", for: "a", at: now)
        workspace.notes = [
            Note(id: "n", title: "Note secret", body: "secret", taskIDs: ["a"], updatedAt: now),
            Note(id: "b", kind: .draft, title: "Brouillon secret", body: "secret", taskIDs: ["a1"], date: now, updatedAt: now),
            Note(id: "j", kind: .journal, title: "Journal secret", body: "secret", taskIDs: ["a"], date: now, updatedAt: now),
        ]
        let reads: [(String, [String: JSONValue])] = [
            ("get_overview", [:]), ("list_tasks", [:]), ("list_tasks", ["status": "all"]), ("get_task", ["id": "a"]), ("get_task", ["id": "a1"]),
            ("list_projects", [:]), ("get_calendar", [:]), ("list_notes", [:]), ("list_notes", ["kind": "draft"]), ("list_notes", ["task_id": "a"]),
            ("update_task", ["id": "a", "priority": 2]),
        ]
        for (name, arguments) in reads {
            let reply = try tools.call(name, arguments).pretty
            XCTAssertFalse(reply.contains("secret"), "\(name) \(arguments) montre une note réservée")
        }
        let task = try tools.call("get_task", ["id": "a"])
        XCTAssertEqual(task["title"], .string("Entretien annuel"))
        XCTAssertEqual(task["due"], .string("2026-12-14"), "de quoi planifier")
        XCTAssertEqual(task["private"], .bool(true))
        XCTAssertNil(task["notes"])

        XCTAssertEqual(try tools.call("list_tasks", ["query": "secret"])["count"], .int(0), "la recherche ne trahit pas les notes")
        XCTAssertEqual(try tools.call("list_tasks", ["query": "entretien"])["count"], .int(1))
        for reference in ["n", "Note secret", "b", "j"] {
            XCTAssertNotNil(failure("read_note", ["note": .string(reference)]))
            XCTAssertNotNil(failure("update_note", ["note": .string(reference), "append": "x"]))
        }
        let journal = try XCTUnwrap(failure("create_note", ["kind": "journal"]))
        XCTAssertFalse(journal.contains("secret"), "le refus ne donne pas le titre")
    }

    func testReservedTaskIsNotPrepared() throws {
        addTask("Entretien annuel", id: "a", notes: "À moi", reserved: true)
        workspace.store.addTask(title: "Relire", projectID: nil, parentID: "a", now: now, id: "a1")
        XCTAssertNotNil(failure("write_draft", ["task_id": "a", "text": "Bonjour"]))
        XCTAssertNotNil(failure("write_draft", ["task_id": "a", "text": "Bonjour", "requested": true]), "même sur demande : le choix se change dans Done")
        XCTAssertNotNil(failure("write_draft", ["task_id": "a1", "text": "Bonjour"]))
        XCTAssertNotNil(failure("create_note", ["title": "Préparation", "task_ids": ["a"]]))
        XCTAssertNotNil(failure("update_task", ["id": "a", "notes": "Autre"]), "Claude effacerait des notes qu'il ne voit pas")
        XCTAssertNotNil(failure("update_task", ["id": "a", "append_notes": "Autre"]))
        XCTAssertEqual(workspace.store["a"]?.notes, "À moi")
        XCTAssertTrue(workspace.notes.isEmpty)

        _ = try tools.call("update_task", ["id": "a", "priority": 1])
        XCTAssertEqual(workspace.store["a"]?.priority, 1, "elle se planifie comme une autre")
    }

    // MARK: Plan partagé

    func testAcceptedPlanKeepsOpenTasksOnce() {
        let request = PlanRequest(day: "2026-12-14", taskIDs: ["a", "a", "closed", "b", "c", "d", "e", "f"], requestedAt: now)
        let open: Set<String> = ["a", "b", "c", "d", "e", "f"]
        XCTAssertEqual(SharedPlan.accepted(request, openIDs: open, today: "2026-12-14"), ["a", "b", "c", "d", "e"])
        XCTAssertNil(SharedPlan.accepted(request, openIDs: open, today: "2026-12-15"), "une demande d'un autre jour ne compte pas")
    }

    func testPendingRequestWinsOverPublishedPlan() {
        let snapshot = PlanSnapshot(day: "2026-12-14", taskIDs: ["a"], doneIDs: ["z"])
        let request = PlanRequest(day: "2026-12-14", taskIDs: ["b"], requestedAt: now)
        let current = SharedPlan.current(snapshot: snapshot, request: request, day: "2026-12-14")
        XCTAssertEqual(current.taskIDs, ["b"])
        XCTAssertEqual(current.doneIDs, ["z"])
        XCTAssertTrue(current.pending)
        XCTAssertEqual(SharedPlan.current(snapshot: snapshot, request: nil, day: "2026-12-15").taskIDs, [], "le plan d'hier ne compte pas")
    }
}
