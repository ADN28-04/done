import Foundation

/// Les outils du connecteur Claude. Claude lit tout, sauf le contenu des tâches réservées
/// (`TaskStore.isReserved`) ; il crée et modifie tâches, projets, étiquettes, notes, brouillons, réunions,
/// absences et plan du jour. Il ne supprime jamais rien.
struct ConnectorTools {
    let workspace: any ConnectorWorkspace
    let clock: () -> Date

    init(workspace: any ConnectorWorkspace, clock: @escaping () -> Date = { .now }) {
        self.workspace = workspace
        self.clock = clock
    }

    private var calendar: Calendar { .current }

    var server: MCPServer {
        MCPServer(name: "done", version: "1.0", instructions: Self.instructions, tools: Self.catalog) { name, arguments in
            try call(name, arguments)
        }
    }

    func call(_ name: String, _ values: [String: JSONValue]) throws -> JSONValue {
        let args = ToolArguments(values)
        switch name {
        case "get_overview": return try overview()
        case "get_activity": return try activity(args)
        case "list_tasks": return try listTasks(args)
        case "get_task": return try getTask(args)
        case "list_projects": return try listProjects()
        case "get_calendar": return try calendarDays(args)
        case "list_notes": return try listNotes(args)
        case "read_note": return try readNote(args)
        case "create_task": return try createTask(args)
        case "update_task": return try updateTask(args)
        case "complete_task": return try completeTask(args)
        case "reopen_task": return try reopenTask(args)
        case "create_project": return try createProject(args)
        case "update_project": return try updateProject(args)
        case "update_project_status": return try updateProjectStatus(args)
        case "rename_tag": return try renameTag(args)
        case "create_note": return try createNote(args)
        case "update_note": return try updateNote(args)
        case "write_draft": return try writeDraft(args)
        case "add_meeting": return try addMeeting(args)
        case "update_meeting": return try updateMeeting(args)
        case "add_work_block": return try addWorkBlock(args)
        case "update_work_block": return try updateWorkBlock(args)
        case "set_absence": return try setAbsence(args)
        case "set_today_plan": return try setTodayPlan(args)
        default: throw ToolFailure("Outil inconnu : \(name)")
        }
    }

    // MARK: Lecture

    /// Les notes que Claude peut lire : pas celles d'une tâche réservée.
    func readableNotes(in store: TaskStore) -> [Note] {
        workspace.loadNotes().filter { !store.isReserved($0) }
    }

    private func overview() throws -> JSONValue {
        let store = try workspace.loadTasks()
        let notes = readableNotes(in: store)
        let now = clock()
        let today = Format.dayKey(now)
        let plan = SharedPlan.current(snapshot: workspace.planSnapshot(), request: workspace.planRequest(), day: today)
        var fields: [String: JSONValue] = [
            "today": .string(today),
            "weekday": .string(Format.longDay(now)),
            "time": .string(Format.time(now)),
        ]
        if let absence = store.absence(on: now) { fields["absence"] = .string(absence.title) }
        func entry(_ task: TodoTask) -> JSONValue {
            .object(taskFields(task, in: store, now: now).merging(preparation(task, in: store, notes: notes)) { $1 })
        }
        var planFields: [String: JSONValue] = [
            "tasks": .array(plan.taskIDs.compactMap { store[$0] }.map(entry)),
            "max_size": .int(Rules.maxPlanSize),
        ]
        if !plan.doneIDs.isEmpty {
            planFields["done"] = .array(plan.doneIDs.compactMap { store[$0] }.map(taskRef))
        }
        if plan.pending { planFields["waiting_for_done_app"] = true }
        fields["plan"] = .object(planFields)
        // Comme sur Ma journée : les express à part, avec ou sans échéance.
        let due = DayAgenda.dueOrLate(in: store.openTasks, plan: plan.taskIDs, today: now).sorted(by: Planner.priorityOrder)
        fields["due_or_late"] = .array(due.map(entry))
        let express = DayAgenda.express(in: store.openTasks)
        if !express.isEmpty { fields["express"] = .array(express.prefix(50).map(entry)) }
        fields["meetings_today"] = .array(store.meetings(on: now).map { meetingFields($0, notes: notes, store: store) })
        let blocks = store.workBlocks(on: now)
        if !blocks.isEmpty { fields["work_blocks_today"] = .array(blocks.map { workBlockFields($0, store: store) }) }
        let done = DayAgenda.doneToday(in: store.tasks, today: now)
        if !done.isEmpty {
            fields["done_today"] = .array(done.prefix(30).map { task in
                guard !task.takeaway.isEmpty, !store.isReserved(task) else { return taskRef(task) }
                return ["id": .string(task.id), "title": .string(task.title), "takeaway": .string(task.takeaway)]
            })
        }
        let topLevel = store.openTasks.filter { $0.parentID == nil }
        fields["inbox_open"] = .int(topLevel.filter { store.contains($0, in: .inbox) }.count)
        fields["open_tasks"] = .int(topLevel.count)
        if let journal = notes.first(where: { $0.kind == .journal && ($0.date.map { calendar.isDate($0, inSameDayAs: now) } ?? false) }) {
            fields["journal_note"] = noteRef(journal)
        }
        return .object(fields)
    }

    private func listTasks(_ args: ToolArguments) throws -> JSONValue {
        let store = try workspace.loadTasks()
        let now = clock()
        var lists: [TaskList] = []
        if let reference = try args.string("project"), !reference.isEmpty {
            lists.append(ConnectorFormat.isInbox(reference) ? .inbox : .project(try ConnectorFormat.project(reference, in: store).id))
        }
        if let name = try args.string("tag"), !name.isEmpty {
            lists.append(.tag(try ConnectorFormat.tag(name, in: store)))
        }
        if try args.bool("inbox") == true { lists.append(.inbox) }
        let status = try args.string("status") ?? "open"
        guard ["open", "done", "all"].contains(status) else {
            throw ToolFailure("« status » vaut open, done ou all.")
        }
        let dueBefore = try args.string("due_before").map { try ConnectorFormat.day($0, field: "due_before", now: now) }
        let doneSince = try args.string("done_since").map { try ConnectorFormat.day($0, field: "done_since", now: now) }
        let words = (try args.string("query") ?? "").split(whereSeparator: \.isWhitespace).map(String.init)
        let limit = min(max(try args.int("limit") ?? 100, 1), 500)

        var tasks = store.tasks.filter { $0.parentID == nil }
        switch status {
        case "open": tasks = tasks.filter(\.isOpen)
        case "done": tasks = tasks.filter { !$0.isOpen }
        default: break
        }
        for list in lists {
            tasks = tasks.filter { store.contains($0, in: list) }
        }
        if let dueBefore {
            tasks = tasks.filter { $0.due.map { $0 <= dueBefore } ?? false }
        }
        if let doneSince {
            tasks = tasks.filter { $0.completedAt.map { $0 >= doneSince } ?? false }
        }
        if !words.isEmpty {
            tasks = tasks.filter { task in
                let text = searchableText(task, in: store)
                return words.allSatisfy { text.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
            }
        }
        let notes = readableNotes(in: store)
        let open = tasks.filter(\.isOpen).sorted(by: Planner.priorityOrder)
        let closed = tasks.filter { !$0.isOpen }.sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
        let ordered = open + closed
        var fields: [String: JSONValue] = [
            "count": .int(ordered.count),
            "tasks": .array(ordered.prefix(limit).map { listEntry($0, in: store, notes: notes, now: now) }),
        ]
        if ordered.count > limit { fields["truncated"] = true }
        return .object(fields)
    }

    private func getTask(_ args: ToolArguments) throws -> JSONValue {
        let store = try workspace.loadTasks()
        let id = try args.required("id")
        guard let task = store[id] else { throw ToolFailure("Tâche introuvable : \(id). Cherche-la avec list_tasks.") }
        return taskDetail(task, in: store, notes: workspace.loadNotes())
    }

    private func listProjects() throws -> JSONValue {
        let store = try workspace.loadTasks()
        let notes = readableNotes(in: store)
        let topLevel = store.openTasks.filter { $0.parentID == nil }
        func openCount(_ list: TaskList) -> Int {
            topLevel.filter { store.contains($0, in: list) }.count
        }
        func entry(_ project: Project) -> [String: JSONValue] {
            var fields: [String: JSONValue] = [
                "id": .string(project.id),
                "name": .string(project.name),
                "open_tasks": .int(openCount(.project(project.id))),
            ]
            fields.merge(statusFields(of: project.id, notes: notes)) { $1 }
            return fields
        }
        let projects: [JSONValue] = store.topLevelProjects.map { project in
            var fields = entry(project)
            let children = store.subprojects(of: project.id)
            if !children.isEmpty { fields["subprojects"] = .array(children.map { .object(entry($0)) }) }
            return .object(fields)
        }
        let tags: [JSONValue] = store.tags.map { ["name": .string($0), "open_tasks": .int(openCount(.tag($0)))] }
        return ["inbox_open": .int(openCount(.inbox)), "projects": .array(projects), "tags": .array(tags)]
    }

    private func calendarDays(_ args: ToolArguments) throws -> JSONValue {
        let store = try workspace.loadTasks()
        let notes = readableNotes(in: store)
        let now = clock()
        let start = try args.string("start").map { try ConnectorFormat.day($0, field: "start", now: now) } ?? calendar.startOfDay(for: now)
        let count = min(max(try args.int("days") ?? 7, 1), 31)
        let days: [JSONValue] = (0..<count).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: start) else { return nil }
            var fields: [String: JSONValue] = [
                "date": .string(Format.dayKey(day)),
                "weekday": .string(Format.longDay(day)),
            ]
            if let absence = store.absence(on: day) { fields["absence"] = .string(absence.title) }
            let meetings = store.meetings(on: day)
            if !meetings.isEmpty { fields["meetings"] = .array(meetings.map { meetingFields($0, notes: notes, store: store) }) }
            let blocks = store.workBlocks(on: day)
            if !blocks.isEmpty { fields["work_blocks"] = .array(blocks.map { workBlockFields($0, store: store) }) }
            let due = WorkWeek.dueTasks(on: day, in: store.openTasks, today: now).sorted(by: Planner.priorityOrder)
            if !due.isEmpty { fields["due"] = .array(due.map { .object(taskFields($0, in: store, now: now)) }) }
            return .object(fields)
        }
        return ["days": .array(days)]
    }

    private func listNotes(_ args: ToolArguments) throws -> JSONValue {
        // Sans le fichier des tâches, rien ne dit quelles notes sont réservées : l'erreur remonte.
        let store = try workspace.loadTasks()
        var notes = readableNotes(in: store)
        if let kind = try ConnectorFormat.noteKind(args.string("kind")) {
            notes = notes.filter { $0.kind == kind }
        } else {
            notes = notes.filter { $0.kind != .draft }
        }
        if let reference = try args.string("project"), !reference.isEmpty {
            let family = store.projectFamily(try ConnectorFormat.project(reference, in: store).id)
            notes = notes.filter { $0.projectID.map(family.contains) ?? false }
        }
        if let tag = try args.string("tag"), !tag.isEmpty {
            let wanted = RemindersInbox.matchKey(tag)
            notes = notes.filter { $0.tags.contains { RemindersInbox.matchKey($0) == wanted } }
        }
        if let taskID = try args.string("task_id"), !taskID.isEmpty {
            notes = notes.filter { $0.taskIDs.contains(taskID) }
        }
        let words = (try args.string("query") ?? "").split(whereSeparator: \.isWhitespace).map(String.init)
        if !words.isEmpty {
            notes = notes.filter { note in
                let text = note.title + "\n" + note.body + "\n" + note.tags.joined(separator: " ")
                return words.allSatisfy { text.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
            }
        }
        let limit = min(max(try args.int("limit") ?? 50, 1), 300)
        notes.sort { $0.updatedAt > $1.updatedAt }
        var fields: [String: JSONValue] = [
            "count": .int(notes.count),
            "notes": .array(notes.prefix(limit).map { noteSummary($0, store: store) }),
        ]
        if notes.count > limit { fields["truncated"] = true }
        return .object(fields)
    }

    private func readNote(_ args: ToolArguments) throws -> JSONValue {
        let store = try workspace.loadTasks()
        let notes = readableNotes(in: store)
        let note = try findNote(args.required("note"), in: notes)
        return noteDetail(note, notes: notes, store: store)
    }

    // MARK: Tâches

    private func createTask(_ args: ToolArguments) throws -> JSONValue {
        let title = try args.required("title")
        let notes = (try args.string("notes") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let priority = try ConnectorFormat.priority(args.values["priority"])
        let kind = try ConnectorFormat.kind(args.string("kind"))
        let now = clock()
        let due = try args.string("due").flatMap { text -> Date? in
            text.trimmingCharacters(in: .whitespaces).isEmpty ? nil : try ConnectorFormat.day(text, field: "due", now: now)
        }
        let tags = try args.strings("tags") ?? []
        let steps = try args.strings("steps") ?? []
        let projectReference = try args.string("project")
        let parentID = try args.string("parent_id").flatMap { $0.isEmpty ? nil : $0 }
        let recurrence = try Self.recurrence(args.string("repeat")) ?? nil

        let (task, store) = try workspace.updateTasks { (store: inout TaskStore) throws -> (TodoTask, TaskStore) in
            if let parentID {
                guard let parent = store[parentID] else { throw ToolFailure("Tâche parente introuvable : \(parentID).") }
                guard parent.isOpen else { throw ToolFailure("La tâche parente est cochée : rouvre-la d'abord avec reopen_task.") }
                guard tags.isEmpty else { throw ToolFailure("Une étape ne porte pas d'étiquette : seules les tâches principales en ont.") }
                guard recurrence == nil else { throw ToolFailure("Une étape ne se répète pas : seules les tâches principales le peuvent.") }
                guard var step = store.addTask(title: title, projectID: nil, parentID: parent.id, now: now) else {
                    throw ToolFailure("« title » est obligatoire.")
                }
                step.notes = notes
                step.priority = priority ?? step.priority
                step.kind = kind ?? step.kind
                step.due = due
                store.update(step)
                for title in steps {
                    store.addTask(title: title, projectID: nil, parentID: step.id, now: now)
                }
                return (store[step.id] ?? step, store)
            }
            var draft = TaskDraft()
            draft.title = title
            draft.notes = notes
            if let projectReference, !projectReference.isEmpty, !ConnectorFormat.isInbox(projectReference) {
                draft.projectID = try ConnectorFormat.project(projectReference, in: store).id
            }
            draft.priority = priority ?? draft.priority
            draft.kind = kind ?? draft.kind
            draft.due = due
            draft.tags = tags
            draft.steps = steps
            draft.recurrence = recurrence
            guard let created = store.addTask(draft, now: now) else { throw ToolFailure("« title » est obligatoire.") }
            return (created, store)
        }
        return taskDetail(task, in: store, notes: [])
    }

    private func updateTask(_ args: ToolArguments) throws -> JSONValue {
        let id = try args.required("id")
        let now = clock()
        let title = try args.string("title")
        let notes = try args.string("notes")
        let extra = try args.string("append_notes")?.trimmingCharacters(in: .whitespacesAndNewlines)
        let projectReference = try args.string("project")
        let priority = try ConnectorFormat.priority(args.values["priority"])
        let kind = try ConnectorFormat.kind(args.string("kind"))
        let dueText = try args.string("due")
        let tags = try args.strings("tags")
        let blocked = try args.bool("blocked")
        let recurrence = try Self.recurrence(args.string("repeat"))
        let takeaway = try args.string("takeaway")

        let (task, store) = try workspace.updateTasks { (store: inout TaskStore) throws -> (TodoTask, TaskStore) in
            guard var task = store[id] else { throw ToolFailure("Tâche introuvable : \(id). Cherche-la avec list_tasks.") }
            if notes != nil || extra?.isEmpty == false, store.isReserved(task) {
                throw Self.reserved(task, "ses notes ne se modifient que dans Done")
            }
            if let takeaway {
                guard !store.isReserved(task) else { throw Self.reserved(task, "sa phrase s'écrit dans Done") }
                guard !task.isOpen else { throw ToolFailure("« \(task.title) » est encore ouverte : sa phrase s'écrit quand elle est cochée (complete_task).") }
                task.takeaway = takeaway
            }
            if let title {
                guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ToolFailure("« title » ne peut pas être vide.") }
                task.title = title
            }
            if let notes { task.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines) }
            if let extra, !extra.isEmpty {
                task.notes = task.notes.isEmpty ? extra : task.notes + "\n\n" + extra
            }
            if let projectReference {
                guard task.parentID == nil else {
                    throw ToolFailure("Une étape suit le projet de sa tâche : change le projet de la tâche principale.")
                }
                if projectReference.trimmingCharacters(in: .whitespaces).isEmpty || ConnectorFormat.isInbox(projectReference) {
                    task.projectID = nil
                } else {
                    task.projectID = try ConnectorFormat.project(projectReference, in: store).id
                }
            }
            if let priority { task.priority = priority }
            if let kind { task.kind = kind }
            if let dueText {
                task.due = dueText.trimmingCharacters(in: .whitespaces).isEmpty ? nil : try ConnectorFormat.day(dueText, field: "due", now: now)
            }
            if let tags {
                guard task.parentID == nil || tags.isEmpty else {
                    throw ToolFailure("Une étape ne porte pas d'étiquette : seules les tâches principales en ont.")
                }
                task.tags = tags
            }
            if let recurrence {
                guard task.parentID == nil || recurrence == nil else {
                    throw ToolFailure("Une étape ne se répète pas : seules les tâches principales le peuvent.")
                }
                task.recurrence = recurrence
            }
            store.update(task, now: now)
            if let blocked { store.setBlocked(id, blocked) }
            return (store[id] ?? task, store)
        }
        return taskDetail(task, in: store, notes: workspace.loadNotes())
    }

    private func completeTask(_ args: ToolArguments) throws -> JSONValue {
        let id = try args.required("id")
        let takeaway = Takeaway.clean(try args.string("takeaway") ?? "")
        let now = clock()
        let resume = workspace.resumeNotes()
        let (task, store) = try workspace.updateTasks { (store: inout TaskStore) throws -> (TodoTask, TaskStore) in
            guard let task = store[id] else { throw ToolFailure("Tâche introuvable : \(id).") }
            guard task.isOpen else { throw ToolFailure("« \(task.title) » est déjà cochée.") }
            guard takeaway.isEmpty || !store.isReserved(task) else { throw Self.reserved(task, "sa phrase s'écrit dans Done") }
            store.complete(id, at: now, resume: resume)
            if !takeaway.isEmpty { store.setTakeaway(takeaway, for: id) }
            return (store[id] ?? task, store)
        }
        return taskDetail(task, in: store, notes: [])
    }

    private func reopenTask(_ args: ToolArguments) throws -> JSONValue {
        let id = try args.required("id")
        let (task, store) = try workspace.updateTasks { (store: inout TaskStore) throws -> (TodoTask, TaskStore) in
            guard let task = store[id] else { throw ToolFailure("Tâche introuvable : \(id).") }
            guard !task.isOpen else { throw ToolFailure("« \(task.title) » est déjà ouverte.") }
            store.reopen(id)
            return (store[id] ?? task, store)
        }
        return taskDetail(task, in: store, notes: workspace.loadNotes())
    }

    private func setTodayPlan(_ args: ToolArguments) throws -> JSONValue {
        let ids = try args.strings("task_ids") ?? []
        let mode = try args.string("mode") ?? "replace"
        guard ["replace", "append"].contains(mode) else { throw ToolFailure("« mode » vaut replace ou append.") }
        let store = try workspace.loadTasks()
        for id in ids {
            guard let task = store[id] else { throw ToolFailure("Tâche introuvable : \(id).") }
            guard task.isOpen else { throw ToolFailure("« \(task.title) » est cochée : elle ne peut pas entrer dans le plan.") }
            guard task.kind != .express else {
                throw ToolFailure("« \(task.title) » est une express : elle se coche sur Ma journée, hors du plan du jour.")
            }
        }
        let now = clock()
        let today = Format.dayKey(now)
        var plan: [String] = []
        if mode == "append" {
            let current = SharedPlan.current(snapshot: workspace.planSnapshot(), request: workspace.planRequest(), day: today)
            plan = current.taskIDs.filter { id in store[id].map { $0.isOpen && $0.kind != .express } ?? false }
        }
        for id in ids where !plan.contains(id) {
            plan.append(id)
        }
        guard !plan.isEmpty else { throw ToolFailure("Donne au moins une tâche dans « task_ids ».") }
        guard plan.count <= Rules.maxPlanSize else {
            throw ToolFailure("Le plan du jour tient en \(Rules.maxPlanSize) tâches au plus ; celui-ci en aurait \(plan.count).")
        }
        try workspace.requestPlan(PlanRequest(day: today, taskIDs: plan, requestedAt: now))
        return [
            "day": .string(today),
            "plan": .array(plan.compactMap { store[$0] }.map { .object(taskFields($0, in: store, now: now)) }),
            "info": "Done applique ce plan dès qu'il est ouvert, en quelques instants s'il l'est déjà.",
        ]
    }

    // MARK: Projets et étiquettes

    private func createProject(_ args: ToolArguments) throws -> JSONValue {
        let name = try args.required("name")
        let parentReference = try args.string("parent")
        let (project, store) = try workspace.updateTasks { (store: inout TaskStore) throws -> (Project, TaskStore) in
            var parentID: String?
            if let parentReference, !parentReference.trimmingCharacters(in: .whitespaces).isEmpty {
                let parent = try ConnectorFormat.project(parentReference, in: store)
                guard parent.parentID == nil else {
                    throw ToolFailure("« \(store.projectPath(parent.id) ?? parent.name) » est déjà un sous-projet : un seul niveau de sous-projets.")
                }
                parentID = parent.id
            }
            let key = RemindersInbox.matchKey(name)
            if let existing = store.projects.first(where: { $0.parentID == parentID && RemindersInbox.matchKey($0.name) == key }) {
                throw ToolFailure("Ce projet existe déjà : « \(store.projectPath(existing.id) ?? existing.name) » (\(existing.id)).")
            }
            guard let created = store.addProject(named: name, parentID: parentID) else { throw ToolFailure("« name » est obligatoire.") }
            return (created, store)
        }
        return projectFields(project, in: store)
    }

    private func updateProject(_ args: ToolArguments) throws -> JSONValue {
        let reference = try args.required("project")
        let name = try args.string("name")
        let parentReference = try args.string("parent")
        let (project, store) = try workspace.updateTasks { (store: inout TaskStore) throws -> (Project, TaskStore) in
            let project = try ConnectorFormat.project(reference, in: store)
            if let name {
                guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ToolFailure("« name » ne peut pas être vide.") }
                store.renameProject(project.id, to: name)
            }
            if let parentReference {
                let trimmed = parentReference.trimmingCharacters(in: .whitespaces)
                let parentID = trimmed.isEmpty ? nil : try ConnectorFormat.project(trimmed, in: store).id
                if parentID != project.parentID {
                    store.moveProject(project.id, under: parentID)
                    guard store.project(project.id)?.parentID == parentID else {
                        throw ToolFailure("Rangement refusé : un seul niveau de sous-projets. Un projet qui a des sous-projets reste au premier niveau, et un sous-projet n'en reçoit pas.")
                    }
                }
            }
            return (store.project(project.id) ?? project, store)
        }
        return projectFields(project, in: store)
    }

    private func renameTag(_ args: ToolArguments) throws -> JSONValue {
        let from = try args.required("from")
        let to = try args.required("to")
        let (name, count) = try workspace.updateTasks { (store: inout TaskStore) throws -> (String, Int) in
            let old = try ConnectorFormat.tag(from, in: store)
            let count = store.tasks.filter { $0.tags.contains(old) }.count
            store.renameTag(old, to: to)
            return (old, count)
        }
        return ["renamed": .string(name), "to": .string(to), "tasks": .int(count)]
    }

    // MARK: Notes

    private func createNote(_ args: ToolArguments) throws -> JSONValue {
        let notes = workspace.loadNotes()
        let store = try workspace.loadTasks()
        let now = clock()
        var kind = try ConnectorFormat.noteKind(args.string("kind")) ?? .note
        guard kind != .draft else { throw ToolFailure("Un brouillon s'écrit avec write_draft, pour une tâche.") }
        var projectID: String?
        if let reference = try args.string("project"), !reference.isEmpty {
            projectID = try ConnectorFormat.project(reference, in: store).id
        }
        let taskIDs = try existingTaskIDs(args.strings("task_ids") ?? [], in: store)
        var date = try args.string("date").flatMap { text -> Date? in
            text.isEmpty ? nil : try ConnectorFormat.dayOrMoment(text, field: "date", now: now)
        }
        var title = (try args.string("title") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        var body = try args.string("body") ?? ""
        var meetingID: String?
        if let id = try args.string("meeting_id"), !id.isEmpty {
            guard let meeting = store.meetings.first(where: { $0.id == id }) else { throw ToolFailure("Réunion introuvable : \(id).") }
            if let existing = notes.first(where: { $0.kind == .meeting && $0.meetingID == id }) {
                throw Self.alreadyThere("Cette réunion a déjà sa note", existing, in: store)
            }
            kind = .meeting
            meetingID = id
            if title.isEmpty { title = NoteTemplates.meetingTitle(meeting) }
            if body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { body = NoteTemplates.meetingBody(meeting) }
            date = date ?? meeting.start
        }
        switch kind {
        case .project:
            guard let projectID else { throw ToolFailure("Une page de projet demande « project ».") }
            if let page = notes.first(where: { $0.kind == .project && $0.projectID == projectID }) {
                throw Self.alreadyThere("Ce projet a déjà sa page", page, in: store)
            }
            if title.isEmpty { title = store.projectPath(projectID) ?? "Projet" }
            if body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { body = NoteTemplates.projectPage }
        case .journal:
            let day = calendar.startOfDay(for: date ?? now)
            if let existing = notes.first(where: { $0.kind == .journal && ($0.date.map { calendar.isDate($0, inSameDayAs: day) } ?? false) }) {
                throw Self.alreadyThere("La note de ce jour existe déjà", existing, in: store)
            }
            date = day
            if title.isEmpty { title = NoteTemplates.journalTitle(day) }
        default:
            break
        }
        guard !title.isEmpty else { throw ToolFailure("« title » est obligatoire.") }
        let note = Note(
            kind: kind,
            title: NoteLinks.uniqueTitle(title, among: notes),
            body: body,
            projectID: projectID,
            tags: TaskStore.normalizedTags(try args.strings("tags") ?? [], known: notes.flatMap(\.tags)),
            taskIDs: taskIDs,
            date: date,
            meetingID: meetingID,
            createdAt: now,
            updatedAt: now
        )
        try workspace.writeNote(note)
        return noteDetail(note, notes: readableNotes(in: store), store: store)
    }

    private func updateNote(_ args: ToolArguments) throws -> JSONValue {
        let store = try workspace.loadTasks()
        // Toutes les notes pour un titre unique et une page par projet, les notes lisibles pour le reste.
        let notes = workspace.loadNotes()
        var note = try findNote(args.required("note"), in: notes.filter { !store.isReserved($0) })
        guard note.kind != .draft else { throw ToolFailure("Un brouillon se remplace avec write_draft, pour sa tâche.") }
        if let title = try args.string("title") {
            guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw ToolFailure("« title » ne peut pas être vide.") }
            note.title = NoteLinks.uniqueTitle(title, among: notes, excluding: note.id)
        }
        if let body = try args.string("body") { note.body = body }
        if let extra = try args.string("append")?.trimmingCharacters(in: .newlines), !extra.trimmingCharacters(in: .whitespaces).isEmpty {
            let current = note.body.trimmingCharacters(in: .newlines)
            note.body = current.isEmpty ? extra : current + "\n\n" + extra
        }
        if let kind = try ConnectorFormat.noteKind(args.string("kind")), kind != note.kind {
            guard NoteKind.creatable.contains(kind), NoteKind.creatable.contains(note.kind) else {
                throw ToolFailure("Une page de projet et une note du jour gardent leur type ; les autres notes passent de note à meeting, decision, person ou reference.")
            }
            note.kind = kind
        }
        if let reference = try args.string("project") {
            if reference.trimmingCharacters(in: .whitespaces).isEmpty {
                guard note.kind != .project else { throw ToolFailure("Une page de projet reste rattachée à un projet.") }
                note.projectID = nil
            } else {
                let projectID = try ConnectorFormat.project(reference, in: store).id
                if note.kind == .project, let page = notes.first(where: { $0.kind == .project && $0.projectID == projectID && $0.id != note.id }) {
                    throw Self.alreadyThere("Ce projet a déjà sa page", page, in: store)
                }
                note.projectID = projectID
            }
        }
        if let tags = try args.strings("tags") {
            note.tags = TaskStore.normalizedTags(tags, known: notes.filter { $0.id != note.id }.flatMap(\.tags))
        }
        if let ids = try args.strings("task_ids") {
            note.taskIDs = try existingTaskIDs(ids, in: store)
        }
        if let text = try args.string("date") {
            note.date = text.isEmpty ? nil : try ConnectorFormat.dayOrMoment(text, field: "date", now: clock())
        }
        note.updatedAt = clock()
        try workspace.writeNote(note)
        return noteDetail(note, notes: readableNotes(in: store), store: store)
    }

    private static func alreadyThere(_ what: String, _ note: Note, in store: TaskStore) -> ToolFailure {
        guard !store.isReserved(note) else { return ToolFailure("\(what), rattachée à une tâche réservée : elle se lit dans Done.") }
        return ToolFailure("\(what) : « \(note.title) » (\(note.id)). Complète-la avec update_note.")
    }

    // MARK: Brouillons

    /// Écrit ou remplace ce que Claude a préparé pour une tâche. Un texte retouché ou un brouillon jeté ne
    /// revient que si la personne le demande (`requested`).
    private func writeDraft(_ args: ToolArguments) throws -> JSONValue {
        let store = try workspace.loadTasks()
        let id = try args.required("task_id")
        guard let task = store[id] else { throw ToolFailure("Tâche introuvable : \(id). Cherche-la avec list_tasks.") }
        guard task.isOpen else { throw ToolFailure("« \(task.title) » est cochée : il n'y a plus rien à préparer.") }
        guard !store.isReserved(task) else { throw Self.reserved(task, "elle ne reçoit pas de brouillon") }
        let text = (try args.string("text") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let question = (try args.string("question") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.isEmpty != question.isEmpty else {
            throw ToolFailure("Donne « text » (la réponse prête à relire) ou « question » (ce qui te manque pour l'écrire), l'un des deux.")
        }
        let draft = ClaudeDraft(
            state: text.isEmpty ? .question : .ready,
            text: text.isEmpty ? question : text,
            checks: try args.strings("checks") ?? [],
            source: try args.string("source") ?? ""
        )
        let notes = workspace.loadNotes()
        let current = ClaudeDraft.note(for: id, in: notes)
        if try args.bool("requested") != true {
            if let current, ClaudeDraft.isEdited(current) {
                throw ToolFailure("Le brouillon de « \(task.title) » a été retouché dans Done : laisse-le tel quel, sauf si on te demande de le refaire (requested).")
            }
            if current == nil, let declined = task.draftDeclinedAt {
                throw ToolFailure("Un brouillon de « \(task.title) » a été jeté le \(Format.dayAndMonth(declined)) : n'en refais pas, sauf si on te le demande (requested).")
            }
        }
        let now = clock()
        var note = current ?? Note(kind: .draft, title: "", taskIDs: [id], createdAt: now)
        note.title = NoteLinks.uniqueTitle(ClaudeDraft.title(for: task), among: notes, excluding: note.id)
        note.body = draft.body
        note.date = now
        note.updatedAt = now
        try workspace.writeNote(note)
        return [
            "task": taskRef(task),
            "draft": draftFields(note),
            "info": "La personne le relit dans Done. Rien n'est envoyé, et la tâche reste ouverte.",
        ]
    }

    private static func reserved(_ task: TodoTask, _ consequence: String) -> ToolFailure {
        ToolFailure("« \(task.title) » est réservée (« Préparée par Claude » est coupé dans Done) : \(consequence).")
    }

    // MARK: Réunions et absences

    private func addMeeting(_ args: ToolArguments) throws -> JSONValue {
        let title = try args.required("title")
        let start = try ConnectorFormat.moment(args.required("start"), field: "start")
        let end: Date
        if let text = try args.string("end"), !text.isEmpty {
            end = try ConnectorFormat.moment(text, field: "end")
        } else if let minutes = try args.int("duration_minutes") {
            end = start.addingTimeInterval(TimeInterval(minutes) * 60)
        } else {
            throw ToolFailure("Donne « end » ou « duration_minutes ».")
        }
        try checkMeetingTimes(start: start, end: end)
        var recurrence: Recurrence?
        if let raw = try args.string("repeat"), !raw.isEmpty {
            guard let rule = Recurrence(raw: raw) else {
                throw ToolFailure("Répétition inconnue : \(raw). Formes : daily, weekdays, weekly ou weekly:2,5, biweekly, monthly ou monthly:15.")
            }
            recurrence = rule
        }
        var until: Date?
        if let text = try args.string("repeat_until"), !text.isEmpty {
            guard recurrence != nil else { throw ToolFailure("repeat_until va avec repeat.") }
            guard let day = Format.date(fromDayKey: text) else { throw ToolFailure("repeat_until : un jour au format AAAA-MM-JJ.") }
            guard day >= Calendar.current.startOfDay(for: start) else { throw ToolFailure("repeat_until vient avant le début de la réunion.") }
            until = day
        }
        let now = clock()
        let (meeting, store) = try workspace.updateTasks { (store: inout TaskStore) throws -> (Meeting, TaskStore) in
            let created: Meeting?
            if let recurrence {
                created = store.addMeetingSeries(title: title, start: start, end: end, recurrence: recurrence, until: until, now: now)
            } else {
                created = store.addMeeting(title: title, start: start, end: end)
            }
            guard let created else { throw ToolFailure("La fin doit venir après le début.") }
            return (created, store)
        }
        return meetingFields(meeting, notes: [], store: store)
    }

    private func updateMeeting(_ args: ToolArguments) throws -> JSONValue {
        let id = try args.required("id")
        let title = try args.string("title")
        let start = try args.string("start").map { try ConnectorFormat.moment($0, field: "start") }
        let end = try args.string("end").map { try ConnectorFormat.moment($0, field: "end") }
        let meeting = try workspace.updateTasks { (store: inout TaskStore) throws -> Meeting in
            guard var meeting = store.meetings.first(where: { $0.id == id }) else { throw ToolFailure("Réunion introuvable : \(id).") }
            if let title { meeting.title = title }
            if let start {
                // Sans nouvelle fin, la réunion garde sa durée.
                if end == nil { meeting.end = start.addingTimeInterval(meeting.end.timeIntervalSince(meeting.start)) }
                meeting.start = start
            }
            if let end { meeting.end = end }
            try checkMeetingTimes(start: meeting.start, end: meeting.end)
            store.updateMeeting(meeting)
            return store.meetings.first { $0.id == id } ?? meeting
        }
        return meetingFields(meeting, notes: workspace.loadNotes())
    }

    // MARK: Blocs de travail

    private func addWorkBlock(_ args: ToolArguments) throws -> JSONValue {
        let taskID = try args.required("task_id")
        let start = try ConnectorFormat.moment(args.required("start"), field: "start")
        var end: Date?
        if let text = try args.string("end"), !text.isEmpty {
            end = try ConnectorFormat.moment(text, field: "end")
        } else if let minutes = try args.int("duration_minutes") {
            end = start.addingTimeInterval(TimeInterval(minutes) * 60)
        }
        if let end { try checkMeetingTimes(start: start, end: end) }
        let rules = Rules.current
        let (block, store) = try workspace.updateTasks { (store: inout TaskStore) throws -> (WorkBlock, TaskStore) in
            guard let task = store[taskID] else { throw ToolFailure("Tâche introuvable : \(taskID).") }
            guard task.isOpen else { throw ToolFailure("La tâche « \(task.title) » est déjà faite.") }
            guard let created = store.addWorkBlock(taskID: taskID, start: start, end: end, rules: rules) else {
                throw ToolFailure("La fin doit venir après le début.")
            }
            return (created, store)
        }
        return workBlockFields(block, store: store)
    }

    private func updateWorkBlock(_ args: ToolArguments) throws -> JSONValue {
        let id = try args.required("id")
        let start = try args.string("start").map { try ConnectorFormat.moment($0, field: "start") }
        let end = try args.string("end").map { try ConnectorFormat.moment($0, field: "end") }
        let (block, store) = try workspace.updateTasks { (store: inout TaskStore) throws -> (WorkBlock, TaskStore) in
            guard var block = store.workBlocks.first(where: { $0.id == id }) else { throw ToolFailure("Bloc introuvable : \(id).") }
            if let start {
                // Sans nouvelle fin, le bloc garde sa durée.
                if end == nil { block.end = start.addingTimeInterval(block.end.timeIntervalSince(block.start)) }
                block.start = start
            }
            if let end { block.end = end }
            try checkMeetingTimes(start: block.start, end: block.end)
            store.updateWorkBlock(block)
            return (block, store)
        }
        return workBlockFields(block, store: store)
    }

    private func workBlockFields(_ block: WorkBlock, store: TaskStore) -> JSONValue {
        var fields: [String: JSONValue] = [
            "id": .string(block.id),
            "task_id": .string(block.taskID),
            "start": .string(ConnectorFormat.stamp(block.start)),
            "end": .string(ConnectorFormat.stamp(block.end)),
        ]
        if let task = store[block.taskID] {
            fields["task_title"] = .string(task.title)
            if !task.isOpen { fields["task_done"] = true }
        }
        return .object(fields)
    }

    private func checkMeetingTimes(start: Date, end: Date) throws {
        guard end > start else { throw ToolFailure("La fin doit venir après le début.") }
        guard end >= Stats.week(containing: clock()).start else {
            throw ToolFailure("Done ne garde pas les réunions des semaines passées.")
        }
    }

    private func setAbsence(_ args: ToolArguments) throws -> JSONValue {
        let now = clock()
        let day = try ConnectorFormat.day(args.required("date"), field: "date", now: now)
        let label = try args.string("label") ?? ""
        let absence = try workspace.updateTasks { (store: inout TaskStore) throws -> Absence? in
            store.setAbsence(on: day, title: label)
            return store.absence(on: day)
        }
        return ["date": .string(Format.dayKey(day)), "label": .string(absence?.title ?? label), "weekday": .string(Format.longDay(day))]
    }

    // MARK: Mise en forme

    private func taskRef(_ task: TodoTask) -> JSONValue {
        ["id": .string(task.id), "title": .string(task.title)]
    }

    private func taskFields(_ task: TodoTask, in store: TaskStore, now: Date) -> [String: JSONValue] {
        var fields: [String: JSONValue] = [
            "id": .string(task.id),
            "title": .string(task.title),
            "priority": .string("P\(task.priority)"),
        ]
        if let path = store.projectPath(task.projectID), let projectID = task.projectID {
            fields["project"] = .string(path)
            fields["project_id"] = .string(projectID)
        } else if task.parentID == nil, task.tags.isEmpty {
            fields["inbox"] = true
        }
        if let parentID = task.parentID { fields["parent_id"] = .string(parentID) }
        if task.kind != .normal { fields["kind"] = .string(task.kind.rawValue) }
        if let due = task.due {
            fields["due"] = .string(Format.dayKey(due))
            if task.isOpen, due < calendar.startOfDay(for: now) { fields["late"] = true }
        }
        if !task.tags.isEmpty { fields["tags"] = .array(task.tags.map { .string($0) }) }
        if let recurrence = task.recurrence {
            fields["repeat"] = .string(recurrence.raw)
            fields["repeat_label"] = .string(recurrence.label)
        }
        if task.isBlocked { fields["blocked"] = true }
        if let done = task.completedAt { fields["done_at"] = .string(ConnectorFormat.stamp(done)) }
        if !task.takeaway.isEmpty, !store.isReserved(task) { fields["takeaway"] = .string(task.takeaway) }
        return fields
    }

    private func children(of id: String, in store: TaskStore) -> [TodoTask] {
        store.tasks.filter { $0.parentID == id }.sorted { $0.position < $1.position }
    }

    /// Où en est la préparation d'une tâche ouverte : réservée, brouillon prêt ou retouché, question
    /// posée, brouillon jeté. Rien quand tout reste à faire.
    private func preparation(_ task: TodoTask, in store: TaskStore, notes: [Note]) -> [String: JSONValue] {
        if store.isReserved(task) { return ["private": true] }
        guard task.isOpen else { return [:] }
        if let note = ClaudeDraft.note(for: task.id, in: notes) {
            let state = ClaudeDraft(body: note.body).state
            return ["draft_state": .string(ClaudeDraft.isEdited(note) ? "edited" : state.rawValue)]
        }
        return task.draftDeclinedAt == nil ? [:] : ["draft_state": "declined"]
    }

    /// Une tâche dans une liste : notes en extrait, étapes ouvertes.
    private func listEntry(_ task: TodoTask, in store: TaskStore, notes: [Note], now: Date) -> JSONValue {
        var fields = taskFields(task, in: store, now: now).merging(preparation(task, in: store, notes: notes)) { $1 }
        if !task.notes.isEmpty, !store.isReserved(task) { fields["notes"] = .string(ConnectorFormat.excerpt(task.notes, 240)) }
        let steps = children(of: task.id, in: store)
        let open = steps.filter(\.isOpen)
        if !open.isEmpty { fields["open_steps"] = .array(open.map(taskRef)) }
        if steps.count > open.count { fields["done_steps"] = .int(steps.count - open.count) }
        return .object(fields)
    }

    /// Une tâche en entier : notes, étapes cochées comprises, parente, brouillon, notes rattachées, note de
    /// reprise. D'une tâche réservée, seulement ce qui sert à planifier, et le titre de ses étapes.
    private func taskDetail(_ task: TodoTask, in store: TaskStore, notes: [Note]) -> JSONValue {
        let now = clock()
        let isReserved = store.isReserved(task)
        var fields = taskFields(task, in: store, now: now).merging(preparation(task, in: store, notes: notes)) { $1 }
        if !isReserved { fields["notes"] = .string(task.notes) }
        fields["created_at"] = .string(ConnectorFormat.stamp(task.createdAt))
        fields["steps"] = .array(children(of: task.id, in: store).map { step in
            var stepFields = taskFields(step, in: store, now: now)
            stepFields["project"] = nil
            stepFields["project_id"] = nil
            stepFields["parent_id"] = nil
            if store.isReserved(step) { stepFields["private"] = true } else if !step.notes.isEmpty { stepFields["notes"] = .string(step.notes) }
            let sub = children(of: step.id, in: store).count
            if sub > 0 { stepFields["steps_count"] = .int(sub) }
            return .object(stepFields)
        })
        if let parentID = task.parentID, let parent = store[parentID] {
            fields["parent"] = taskRef(parent)
        }
        guard !isReserved else { return .object(fields) }
        if let note = ClaudeDraft.note(for: task.id, in: notes) { fields["draft"] = draftFields(note) }
        let linked = notes.filter { $0.taskIDs.contains(task.id) && $0.kind != .draft && !store.isReserved($0) }
        if !linked.isEmpty { fields["linked_notes"] = .array(linked.map(noteRef)) }
        if let resume = workspace.resumeNotes()[task.id] { fields["resume_note"] = .string(resume.text) }
        return .object(fields)
    }

    private func projectFields(_ project: Project, in store: TaskStore) -> JSONValue {
        var fields: [String: JSONValue] = [
            "id": .string(project.id),
            "name": .string(project.name),
            "path": .string(store.projectPath(project.id) ?? project.name),
        ]
        if let parentID = project.parentID { fields["parent_id"] = .string(parentID) }
        return .object(fields)
    }

    func meetingFields(_ meeting: Meeting, notes: [Note], store: TaskStore? = nil) -> JSONValue {
        var fields: [String: JSONValue] = [
            "id": .string(meeting.id),
            "title": .string(meeting.title),
            "start": .string(ConnectorFormat.stamp(meeting.start)),
            "end": .string(ConnectorFormat.stamp(meeting.end)),
        ]
        // Occurrence d'une réunion récurrente : la répétition de sa série.
        if let series = store?.series(of: meeting), let rule = series.recurrence {
            fields["repeat"] = .string(rule.raw)
            fields["repeat_label"] = .string(rule.label)
            if let last = series.lastDay { fields["repeat_until"] = .string(last) }
        }
        if let note = notes.first(where: { $0.kind == .meeting && $0.meetingID == meeting.id }) {
            fields["note_id"] = .string(note.id)
        }
        return .object(fields)
    }

    private func draftFields(_ note: Note) -> JSONValue {
        let draft = ClaudeDraft(body: note.body)
        var fields: [String: JSONValue] = [
            "note_id": .string(note.id),
            draft.state == .question ? "question" : "text": .string(draft.text),
        ]
        if let written = note.date { fields["written_at"] = .string(ConnectorFormat.stamp(written)) }
        if ClaudeDraft.isEdited(note) { fields["edited_at"] = .string(ConnectorFormat.stamp(note.updatedAt)) }
        if !draft.checks.isEmpty { fields["checks"] = .array(draft.checks.map { .string($0) }) }
        if !draft.source.isEmpty { fields["source"] = .string(draft.source) }
        return .object(fields)
    }

    private func noteRef(_ note: Note) -> JSONValue {
        ["id": .string(note.id), "title": .string(note.title), "kind": .string(note.kind.rawValue)]
    }

    private func noteFields(_ note: Note, store: TaskStore) -> [String: JSONValue] {
        var fields: [String: JSONValue] = [
            "id": .string(note.id),
            "title": .string(note.title),
            "kind": .string(note.kind.rawValue),
            "updated_at": .string(ConnectorFormat.stamp(note.updatedAt)),
        ]
        if let projectID = note.projectID {
            fields["project_id"] = .string(projectID)
            if let path = store.projectPath(projectID) { fields["project"] = .string(path) }
        }
        if !note.tags.isEmpty { fields["tags"] = .array(note.tags.map { .string($0) }) }
        if let date = note.date {
            fields["date"] = .string(note.kind == .journal ? Format.dayKey(date) : ConnectorFormat.stamp(date))
        }
        if let meetingID = note.meetingID { fields["meeting_id"] = .string(meetingID) }
        return fields
    }

    private func noteSummary(_ note: Note, store: TaskStore) -> JSONValue {
        var fields = noteFields(note, store: store)
        if !note.body.isEmpty { fields["excerpt"] = .string(ConnectorFormat.excerpt(note.body, 200)) }
        if !note.taskIDs.isEmpty { fields["task_ids"] = .array(note.taskIDs.map { .string($0) }) }
        return .object(fields)
    }

    /// Une note en entier : contenu, tâches rattachées, liens [[Titre]] sortants et notes qui la citent.
    private func noteDetail(_ note: Note, notes: [Note], store: TaskStore) -> JSONValue {
        var fields = noteFields(note, store: store)
        fields["body"] = .string(note.body)
        fields["created_at"] = .string(ConnectorFormat.stamp(note.createdAt))
        if !note.taskIDs.isEmpty {
            fields["tasks"] = .array(note.taskIDs.map { id -> JSONValue in
                guard let task = store[id] else { return ["id": .string(id)] }
                return ["id": .string(id), "title": .string(task.title), "done": .bool(!task.isOpen)]
            })
        }
        let links = NoteLinks.titles(in: note.body)
        if !links.isEmpty {
            fields["links"] = .array(links.map { title -> JSONValue in
                guard let target = NoteLinks.resolve(title, in: notes) else { return ["title": .string(title), "missing": true] }
                return ["title": .string(title), "id": .string(target.id)]
            })
        }
        let backlinks = NoteLinks.backlinks(to: note, in: notes)
        if !backlinks.isEmpty { fields["backlinks"] = .array(backlinks.map(noteRef)) }
        return .object(fields)
    }

    /// `nil` : rien de demandé ; `.some(nil)` : retirer la répétition (chaîne vide).
    private static func recurrence(_ text: String?) throws -> Recurrence?? {
        guard let text else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty { return .some(nil) }
        guard let value = Recurrence(raw: trimmed) else {
            throw ToolFailure("« repeat » vaut daily, weekdays, weekly ou weekly:<jours> (1 = dimanche, 2 = lundi… 7 = samedi, par exemple weekly:2,5), biweekly, monthly ou monthly:<jour du mois>, ou une chaîne vide pour arrêter la répétition.")
        }
        return .some(value)
    }

    private func searchableText(_ task: TodoTask, in store: TaskStore) -> String {
        let steps = store.descendants(of: task.id).compactMap { store[$0]?.title }
        // Trouver une tâche réservée par ses notes dirait ce qu'elles contiennent.
        let isReserved = store.isReserved(task)
        return ([task.title, isReserved ? "" : task.notes, isReserved ? "" : task.takeaway, store.projectPath(task.projectID) ?? ""] + task.tags + steps).joined(separator: "\n")
    }

    private func findNote(_ reference: String, in notes: [Note]) throws -> Note {
        if let note = notes.first(where: { $0.id == reference }) ?? NoteLinks.resolve(reference, in: notes) {
            return note
        }
        throw ToolFailure("Note introuvable : « \(reference) ». Cherche-la avec list_notes.")
    }

    private func existingTaskIDs(_ ids: [String], in store: TaskStore) throws -> [String] {
        var result: [String] = []
        for id in ids where !result.contains(id) {
            guard let task = store[id] else { throw ToolFailure("Tâche introuvable : \(id).") }
            guard !store.isReserved(task) else { throw Self.reserved(task, "ses notes s'écrivent dans Done") }
            result.append(id)
        }
        return result
    }
}
