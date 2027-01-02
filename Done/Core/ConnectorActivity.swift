import Foundation

/// Ce qui tient Claude au courant d'une fois sur l'autre : `get_activity`, ce qui s'est passé dans Done, et
/// « Où on en est », sa mémoire de chaque projet, sur la page du projet.
extension ConnectorTools {
    // MARK: Activité

    func activity(_ args: ToolArguments) throws -> JSONValue {
        let store = try workspace.loadTasks()
        let notes = readableNotes(in: store)
        let resume = workspace.resumeNotes()
        let now = clock()
        var projectID: String?
        if let reference = try args.string("project"), !reference.isEmpty {
            projectID = try ConnectorFormat.project(reference, in: store).id
        }
        let since: Date
        if let text = try args.string("since"), !text.isEmpty {
            since = max(try ConnectorFormat.dayOrMoment(text, field: "since", now: now), Activity.oldest(now: now))
            guard since <= now else { throw ToolFailure("« since » est dans le futur.") }
        } else {
            let lastStatus = notes.filter { $0.kind == .project }.compactMap(\.statusAt).max()
            since = Activity.defaultSince(lastStatus: lastStatus, isOff: { store.absence(on: $0) != nil }, now: now)
        }
        let report = Activity.report(store: store, notes: notes, resume: resume, log: workspace.activityLog(), since: since, until: now, projectID: projectID)

        var truncated = false
        func list<T>(_ items: [T], limit: Int, _ entry: (T) -> JSONValue) -> JSONValue? {
            if items.count > limit { truncated = true }
            return items.isEmpty ? nil : .array(items.prefix(limit).map(entry))
        }
        // D'une tâche réservée, le titre, le projet et la date : ni phrase, ni raison, ni temps passé.
        func entry(_ task: TodoTask, _ details: [String: JSONValue?] = [:]) -> JSONValue {
            var fields: [String: JSONValue] = ["id": .string(task.id), "title": .string(task.title)]
            if let path = store.projectPath(task.projectID) { fields["project"] = .string(path) }
            if let parent = task.parentID.flatMap({ store[$0] }) { fields["step_of"] = .string(parent.title) }
            if task.kind == .express { fields["kind"] = .string(task.kind.rawValue) }
            if let done = task.completedAt { fields["done_at"] = .string(ConnectorFormat.stamp(done)) }
            if store.isReserved(task) {
                fields["private"] = true
            } else {
                for (key, value) in details { fields[key] = value }
            }
            return .object(fields)
        }
        func focus(_ task: TodoTask) -> JSONValue? {
            let minutes = report.focusMinutes(on: task)
            return minutes > 0 ? .int(minutes) : nil
        }

        var fields: [String: JSONValue] = [
            "since": .string(ConnectorFormat.stamp(since)),
            "until": .string(ConnectorFormat.stamp(now)),
        ]
        fields["done"] = list(report.finished, limit: 80) { task in
            entry(task, ["takeaway": task.takeaway.isEmpty ? nil : .string(task.takeaway), "focus_minutes": focus(task)])
        }
        fields["in_progress"] = list(report.inProgress, limit: 40) { task in
            entry(task, ["resume_note": resume[task.id].map { .string($0.text) }, "focus_minutes": focus(task)])
        }
        fields["blocked"] = list(report.blocked, limit: 40) { task in
            let note = resume[task.id]
            return entry(task, [
                "reason": note.map { .string(Planner.blockedReason($0.text)) },
                "noted_at": note.map { .string(ConnectorFormat.stamp($0.writtenAt)) },
            ])
        }
        fields["added"] = list(report.added, limit: 40) { entry($0) }
        fields["notes"] = list(report.notes, limit: 30) { note in
            var summary: [String: JSONValue] = [
                "id": .string(note.id),
                "title": .string(note.title),
                "kind": .string(note.kind.rawValue),
                "updated_at": .string(ConnectorFormat.stamp(note.updatedAt)),
                "excerpt": .string(ConnectorFormat.excerpt(note.body, 200)),
            ]
            if note.createdAt >= since { summary["new"] = true }
            if let path = store.projectPath(note.projectID) { summary["project"] = .string(path) }
            return .object(summary)
        }
        fields["edited_drafts"] = list(report.editedDrafts, limit: 15) { note in
            let text = ClaudeDraft(body: note.body).text
            return [
                "task": note.taskIDs.first.flatMap { store[$0] }.map { entry($0) } ?? .null,
                "text": .string(text.count > 1500 ? String(text.prefix(1500)) + "…" : text),
            ]
        }
        fields["declined_drafts"] = list(report.declined, limit: 20) { entry($0) }
        fields["meetings"] = list(report.meetings, limit: 40) { meetingFields($0, notes: notes) }
        fields["projects"] = list(report.projects, limit: 40) { project in
            let summary: [String: JSONValue] = ["id": .string(project.id), "name": .string(store.projectPath(project.id) ?? project.name)]
            return .object(summary.merging(statusFields(of: project.id, notes: notes)) { $1 })
        }
        if !report.sessions.isEmpty {
            let interruptions = report.interruptions().map { ($0.key.label, JSONValue.int($0.value)) }
            fields["focus"] = .object([
                "minutes": .int(report.focusMinutes),
                "sessions": .int(report.sessions.count),
                "interruptions": interruptions.isEmpty ? nil : .object(Dictionary(uniqueKeysWithValues: interruptions)),
            ].compactMapValues { $0 })
        }
        if truncated { fields["truncated"] = true }
        return .object(fields)
    }

    // MARK: Où on en est

    /// La page d'un projet et son « Où on en est », quand ils existent.
    func statusFields(of projectID: String, notes: [Note]) -> [String: JSONValue] {
        guard let page = notes.first(where: { $0.kind == .project && $0.projectID == projectID }) else { return [:] }
        var fields: [String: JSONValue] = ["page_note_id": .string(page.id)]
        guard let status = ProjectStatus.text(in: page.body) else { return fields }
        fields["status"] = .string(status)
        if let written = page.statusAt {
            fields["status_updated_at"] = .string(ConnectorFormat.stamp(written))
            if !ProjectStatus.isLastChange(of: page) { fields["page_edited_since"] = true }
        }
        return fields
    }

    /// Remplace « Où on en est » en tête de la page du projet, créée au besoin. Le reste de la page ne bouge
    /// pas, et l'ancien texte revient dans la réponse.
    func updateProjectStatus(_ args: ToolArguments) throws -> JSONValue {
        let reference = try args.required("project")
        let text = try args.required("text")
        guard text.count <= ProjectStatus.maxLength else {
            throw ToolFailure("« \(ProjectStatus.title) » tient en quelques lignes : \(ProjectStatus.maxLength) caractères au plus, ce texte en a \(text.count).")
        }
        let store = try workspace.loadTasks()
        let project = try ConnectorFormat.project(reference, in: store)
        let path = store.projectPath(project.id) ?? project.name
        let notes = workspace.loadNotes()
        let now = clock()
        let current = notes.first { $0.kind == .project && $0.projectID == project.id }
        if let current, store.isReserved(current) {
            throw ToolFailure("La page de « \(path) » est rattachée à une tâche réservée : elle se modifie dans Done.")
        }
        var page = current ?? Note(
            kind: .project,
            title: NoteLinks.uniqueTitle(path, among: notes),
            body: NoteTemplates.projectPage,
            projectID: project.id,
            createdAt: now
        )
        let previous = ProjectStatus.text(in: page.body)
        page.body = ProjectStatus.writing(text, in: page.body)
        guard let status = ProjectStatus.text(in: page.body) else { throw ToolFailure("« text » est obligatoire.") }
        page.statusAt = now
        page.updatedAt = now
        try workspace.writeNote(page)
        var fields: [String: JSONValue] = [
            "project": .string(path),
            "project_id": .string(project.id),
            "page_note_id": .string(page.id),
            "status": .string(status),
            "status_updated_at": .string(ConnectorFormat.stamp(now)),
        ]
        if let previous, previous != status { fields["previous_status"] = .string(previous) }
        return .object(fields)
    }
}
