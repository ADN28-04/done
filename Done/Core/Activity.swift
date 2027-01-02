import Foundation

/// Ce qui s'est passé dans Done sur une période, pour que Claude reprenne le fil : tâches cochées et leur
/// phrase, blocages, temps de focus, notes modifiées, brouillons corrigés, réunions. Tout se déduit de ce
/// qui est déjà enregistré.
enum Activity {
    /// Les sessions restent dans la base locale de l'app, que seul Done ouvre : il en publie une copie pour le
    /// connecteur, sur cette durée.
    static let keptDays = 60
    /// Sans début demandé, on ne remonte pas au-delà.
    static let longestDefault = 14

    /// Une session de focus terminée, sans titre : la tâche se relit dans `tasks.json`, et une tâche supprimée
    /// n'y laisse pas son nom.
    struct Session: Codable, Equatable {
        var taskID: String
        var rootTaskID: String
        var projectID: String?
        var startedAt: Date
        var seconds: Int
        /// Raisons des interruptions (`InterruptionReason`), une par interruption.
        var interruptions: [String] = []

        init(taskID: String, rootTaskID: String, projectID: String?, startedAt: Date, focusedSeconds: Double, interruptions: [InterruptionReason] = []) {
            self.taskID = taskID
            self.rootTaskID = rootTaskID
            self.projectID = projectID?.isEmpty == false ? projectID : nil
            // À la seconde, comme dans le fichier : relue, la session est identique et le fichier n'est pas réécrit.
            self.startedAt = Date(timeIntervalSinceReferenceDate: startedAt.timeIntervalSinceReferenceDate.rounded(.down))
            seconds = max(0, Int(focusedSeconds.rounded()))
            self.interruptions = interruptions.map(\.rawValue)
        }
    }

    /// Le contenu d'`activity.json`.
    struct Log: Codable, Equatable {
        var sessions: [Session] = []
    }

    // MARK: Période

    /// Le premier jour dont l'app publie encore les sessions.
    static func oldest(now: Date, calendar: Calendar = .current) -> Date {
        let today = calendar.startOfDay(for: now)
        return calendar.date(byAdding: .day, value: -keptDays, to: today) ?? today
    }

    /// Sans début demandé : depuis le jour ouvré précédent, ou depuis la dernière mise à jour d'un « Où on en
    /// est » si elle est plus ancienne, pour que rien ne se perde entre deux passages.
    static func defaultSince(lastStatus: Date?, isOff: (Date) -> Bool = { _ in false }, now: Date, calendar: Calendar = .current) -> Date {
        let today = calendar.startOfDay(for: now)
        func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: -offset, to: today) ?? today }
        let oldest = day(longestDefault)
        let worked = (1...longestDefault).lazy.map(day).first { !calendar.isDateInWeekend($0) && !isOff($0) } ?? oldest
        guard let lastStatus, lastStatus < worked else { return worked }
        return max(lastStatus, oldest)
    }

    // MARK: Rapport

    struct Report {
        let since: Date
        let until: Date
        /// Cochées, les plus récentes d'abord.
        var finished: [TodoTask] = []
        /// Ouvertes, avec du focus ou une note de reprise sur la période.
        var inProgress: [TodoTask] = []
        /// Ouvertes et bloquées aujourd'hui, quelle que soit la date du blocage.
        var blocked: [TodoTask] = []
        /// Tâches principales créées sur la période et encore ouvertes.
        var added: [TodoTask] = []
        /// Notes créées ou modifiées, hors brouillons.
        var notes: [Note] = []
        /// Brouillons de Claude corrigés par la personne.
        var editedDrafts: [Note] = []
        /// Tâches dont le brouillon a été jeté.
        var declined: [TodoTask] = []
        /// Réunions commencées sur la période. Done ne garde pas celles des semaines passées.
        var meetings: [Meeting] = []
        /// Projets qui ont bougé, dans l'ordre des listes.
        var projects: [Project] = []
        var sessions: [Session] = []

        var focusMinutes: Int { sessions.reduce(0) { $0 + $1.seconds } / 60 }

        /// Minutes passées sur la tâche, étapes comprises.
        func focusMinutes(on task: TodoTask) -> Int {
            sessions.filter { $0.taskID == task.id || $0.rootTaskID == task.id }.reduce(0) { $0 + $1.seconds } / 60
        }

        func interruptions() -> [InterruptionReason: Int] {
            sessions.flatMap(\.interruptions).reduce(into: [:]) { counts, raw in
                counts[InterruptionReason(rawValue: raw) ?? .other, default: 0] += 1
            }
        }
    }

    /// `notes` : celles que Claude peut lire. Avec `projectID`, seulement ce projet et ses sous-projets, sans
    /// les réunions, qui n'ont pas de projet.
    static func report(
        store: TaskStore,
        notes: [Note],
        resume: ResumeNotes,
        log: Log,
        since: Date,
        until: Date,
        projectID: String? = nil
    ) -> Report {
        let family = projectID.map(store.projectFamily)
        func inScope(_ project: String?) -> Bool {
            guard let family else { return true }
            return project.map(family.contains) ?? false
        }
        func inPeriod(_ date: Date) -> Bool { date >= since && date <= until }

        var report = Report(since: since, until: until)
        report.sessions = log.sessions.filter { inPeriod($0.startedAt) && inScope(project(of: $0, in: store)) }
        report.finished = store.finished(since: since, until: until).filter { inScope($0.projectID) }

        let open = store.openTasks.filter { inScope($0.projectID) }.sorted(by: Planner.priorityOrder)
        let worked = Set(report.sessions.map(\.taskID))
        report.blocked = open.filter(\.isBlocked)
        report.inProgress = open.filter { task in
            guard !task.isBlocked, !store.isReserved(task) else { return false }
            return worked.contains(task.id) || resume[task.id].map { inPeriod($0.writtenAt) } ?? false
        }
        report.added = open.filter { $0.parentID == nil && inPeriod($0.createdAt) }
        report.declined = store.tasks.filter { task in
            inScope(task.projectID) && !store.isReserved(task) && task.draftDeclinedAt.map(inPeriod) ?? false
        }

        let changed = notes.filter { inPeriod($0.updatedAt) }.sorted { $0.updatedAt > $1.updatedAt }
        // Une page de projet dont seul « Où on en est » a bougé : c'est Claude qui vient de l'écrire.
        report.notes = changed.filter { $0.kind != .draft && inScope($0.projectID) && !ProjectStatus.isLastChange(of: $0) }
        report.editedDrafts = changed.filter { note in
            note.kind == .draft && ClaudeDraft.isEdited(note) && inScope(note.taskIDs.first.flatMap { store[$0]?.projectID })
        }
        if family == nil {
            report.meetings = store.meetings.filter { inPeriod($0.start) }.sorted { $0.start < $1.start }
        }

        var moved = Set(report.sessions.compactMap { project(of: $0, in: store) })
        moved.formUnion((report.finished + report.inProgress + report.added).compactMap(\.projectID))
        moved.formUnion(report.blocked.filter { task in resume[task.id].map { inPeriod($0.writtenAt) } ?? false }.compactMap(\.projectID))
        moved.formUnion(report.notes.compactMap(\.projectID))
        report.projects = store.topLevelProjects
            .flatMap { [$0] + store.subprojects(of: $0.id) }
            .filter { moved.contains($0.id) }
        return report
    }

    /// Le projet où se trouve la tâche aujourd'hui ; celui de la session si la tâche a été supprimée.
    static func project(of session: Session, in store: TaskStore) -> String? {
        guard let task = store[session.taskID] ?? store[session.rootTaskID] else { return session.projectID }
        return task.projectID
    }
}
