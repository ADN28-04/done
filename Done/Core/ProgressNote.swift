import Foundation

/// Note d'avancement d'un projet, pour mettre à jour le Kanban Odoo : ce qui a bougé depuis la note
/// d'avancement précédente (ou sur sept jours), écrit en Markdown dans une note du projet, puis
/// copié en texte simple pour Odoo. Les express n'y figurent pas : ce sont des à-côtés.
enum ProgressNote {
    /// Sans note précédente, la période couvre les sept derniers jours.
    static let defaultDays = 7
    /// Prochaines actions citées dans « Ensuite ».
    static let nextCount = 3

    /// Une session de focus, réduite à ce que la note utilise.
    struct Session: Equatable {
        let projectID: String
        let startedAt: Date
        let focusedSeconds: Double
        var rootTaskID = ""
    }

    struct Report: Equatable {
        let since: Date
        /// Tâches et étapes cochées pendant la période.
        var done: [String] = []
        /// Tâches ouvertes qui ont avancé (une étape cochée, du focus), avec leurs étapes faites.
        var inProgress: [String] = []
        /// Tâches et étapes bloquées, avec la raison quand elle est notée.
        var blocked: [String] = []
        /// Les prochaines actions des tâches ouvertes, par priorité puis échéance.
        var next: [String] = []
        var focusMinutes: Double = 0

        var isEmpty: Bool { done.isEmpty && inProgress.isEmpty && blocked.isEmpty && next.isEmpty && focusMinutes == 0 }
    }

    /// Début de la période : la dernière note d'avancement du projet, sinon sept jours plus tôt.
    static func since(notes: [Note], projectID: String, now: Date, calendar: Calendar = .current) -> Date {
        let last = notes
            .filter { $0.kind == .progress && $0.projectID == projectID && $0.createdAt <= now }
            .map(\.createdAt)
            .max()
        return last ?? calendar.date(byAdding: .day, value: -defaultDays, to: now) ?? now
    }

    /// Ce qui a bougé dans le projet (sous-projets compris) entre `since` et `now`.
    static func report(
        projectID: String,
        store: TaskStore,
        sessions: [Session],
        since: Date,
        now: Date,
        rules: Rules,
        blockedReason: (String) -> String? = { _ in nil }
    ) -> Report {
        let family = store.projectFamily(projectID)
        let tasks = store.tasks.filter { task in
            task.kind != .express && task.projectID.map(family.contains) == true
        }
        let inPeriod: (Date) -> Bool = { $0 >= since && $0 <= now }
        var report = Report(since: since)

        // Fait : dans l'ordre où c'est arrivé.
        report.done = tasks
            .filter { $0.completedAt.map(inPeriod) == true }
            .sorted { ($0.completedAt ?? now) < ($1.completedAt ?? now) }
            .map { label($0, in: store) }

        let periodSessions = sessions.filter { family.contains($0.projectID) && inPeriod($0.startedAt) }
        report.focusMinutes = periodSessions.reduce(0) { $0 + $1.focusedSeconds } / 60

        // En cours : une tâche ouverte qui a avancé, avec ses étapes faites sur le total.
        let roots = tasks.filter { $0.parentID == nil && $0.isOpen }
        let worked = Set(periodSessions.map(\.rootTaskID))
        report.inProgress = roots
            .filter { root in
                worked.contains(root.id) || tasks.contains { $0.completedAt.map(inPeriod) == true && store.rootTask(of: $0).id == root.id && $0.id != root.id }
            }
            .sorted(by: Planner.priorityOrder)
            .map { root in
                let steps = tasks.filter { $0.parentID == root.id }
                guard !steps.isEmpty else { return root.title }
                let doneSteps = steps.filter { !$0.isOpen }.count
                return "\(root.title) : \(doneSteps) étape\(doneSteps > 1 ? "s" : "") sur \(steps.count)"
            }

        // Bloqué : la tâche ou l'étape, et ce qui bloque.
        report.blocked = tasks
            .filter { $0.isOpen && $0.isBlocked }
            .map { task in
                let reason = blockedReason(task.id)?.trimmingCharacters(in: .whitespacesAndNewlines)
                return reason.map { $0.isEmpty ? label(task, in: store) : "\(label(task, in: store)) : \($0)" } ?? label(task, in: store)
            }

        // Ensuite : la prochaine action des tâches ouvertes, les plus importantes d'abord.
        let index = TaskIndex(store.openTasks)
        report.next = roots
            .sorted(by: Planner.priorityOrder)
            .compactMap { root -> String? in
                guard let action = Planner.nextAction(for: root, in: index, rules: rules, now: now) else { return nil }
                var text = action.id == root.id ? root.title : "\(action.title) (\(root.title))"
                if let due = action.due ?? root.due { text += ", pour le \(Format.dayAndMonth(due))" }
                return text
            }
            .prefix(nextCount)
            .map { $0 }
        return report
    }

    /// « Maquette mobile (Refonte de la page d'accueil) » pour une étape, le titre pour une tâche.
    private static func label(_ task: TodoTask, in store: TaskStore) -> String {
        guard let parentID = task.parentID, let parent = store[parentID] else { return task.title }
        return "\(task.title) (\(parent.title))"
    }

    /// « Avancement · Refonte de la page d'accueil · 30 novembre ».
    static func title(projectName: String, now: Date) -> String {
        "Avancement · \(projectName) · \(Format.dayAndMonth(now))"
    }

    /// Le corps de la note : la période, puis Fait, En cours, Bloqué, Ensuite (les sections vides
    /// sont omises) et le temps passé.
    static func markdown(_ report: Report, now: Date, calendar: Calendar = .current) -> String {
        var lines = ["Depuis le \(Format.dayAndMonth(report.since))."]
        if report.done.isEmpty && report.inProgress.isEmpty {
            lines += ["", "Pas d'avancée notée sur la période."]
        }
        for (title, items) in [("Fait", report.done), ("En cours", report.inProgress), ("Bloqué", report.blocked), ("Ensuite", report.next)] where !items.isEmpty {
            lines += ["", "## \(title)"] + items.map { "- \($0)" }
        }
        if report.focusMinutes >= 1 {
            lines += ["", "Temps passé : \(Format.minutes(report.focusMinutes))."]
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// La version à coller dans Odoo : le titre, puis le texte sans la mise en forme Markdown
    /// (titres de section en clair, liens [[Titre]] réduits à leur titre, gras retiré).
    static func plainText(title: String, body: String) -> String {
        let lines = body.components(separatedBy: "\n").map { line -> String in
            var text = line
            while text.hasPrefix("#") { text.removeFirst() }
            if text.count < line.count { text = text.trimmingCharacters(in: .whitespaces) }
            text = text.replacingOccurrences(of: "[[", with: "").replacingOccurrences(of: "]]", with: "")
            text = text.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "__", with: "")
            return text
        }
        return ([title, ""] + lines).joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines) + "\n"
    }
}
