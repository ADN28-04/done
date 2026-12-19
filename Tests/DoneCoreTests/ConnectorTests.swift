import XCTest
@testable import DoneCore

/// Le connecteur sur un espace en mémoire, sans fichier.
private final class MemoryWorkspace: ConnectorWorkspace {
    var store = TaskStore()
    var notes: [Note] = []
    var snapshot: PlanSnapshot?
    var request: PlanRequest?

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
    func resumeNote(for taskID: String) -> String? { nil }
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
        XCTAssertEqual(names.count, 22)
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
        XCTAssertEqual(list["result"]?["tools"]?.array?.count, 22)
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
