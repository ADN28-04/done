import Foundation

/// Les tâches cochées d'une période, minuteur ou non : ce que Stats compte et détaille. Elles viennent de
/// `tasks.json` ; les sessions n'y ajoutent que le temps passé.
extension Stats {
    /// Comment une tâche a été faite, dans l'ordre des barres et de la légende.
    enum Effort: CaseIterable {
        /// Au moins une session de focus, sur elle ou sur une de ses étapes.
        case timed
        /// Cochée d'un coup, sans session.
        case untimed
        /// Une express, qui se fait sans minuteur.
        case express

        var label: String {
            switch self {
            case .timed: "avec minuteur"
            case .untimed: "sans minuteur"
            case .express: "express"
            }
        }
    }

    struct FinishedTask: Identifiable, Equatable {
        let id: String
        let title: String
        /// Son projet, sinon sa première étiquette, sinon l'Inbox (`groupName(of:in:)`).
        let group: String
        let finishedAt: Date
        let effort: Effort
        /// Tout le focus passé dessus, étapes comprises, même avant la période.
        let minutes: Double
        /// « À retenir », vide le plus souvent.
        var takeaway = ""
        /// Faux quand la tâche a été supprimée depuis : il n'en reste que sa session.
        var exists = true
    }

    /// Un jour, ce qui y a été coché et le focus de la journée.
    struct FinishedDay: Identifiable {
        var id: Date { day }
        let day: Date
        let tasks: [FinishedTask]
        let minutes: Double

        func count(_ effort: Effort) -> Int { tasks.filter { $0.effort == effort }.count }
    }

    /// Un projet ou une étiquette : les tâches cochées et le focus de la période.
    struct GroupTotal: Identifiable, Equatable {
        var id: String { name }
        let name: String
        let tasks: Int
        let minutes: Double
    }

    /// Les tâches et étapes cochées de `start` à `end` (exclu), dans l'ordre où elles l'ont été. Une étape
    /// cochée d'office avec sa tâche ne compte pas à part (`TaskStore.finished`). Une tâche cochée pendant
    /// une session puis supprimée compte encore : la session en garde le titre.
    static func finished(in store: TaskStore, sessions: [SessionFact], from start: Date, before end: Date) -> [FinishedTask] {
        var minutes: [String: Double] = [:]
        for session in sessions {
            for id in Set([session.taskID, session.rootTaskID]) { minutes[id, default: 0] += session.focusedSeconds / 60 }
        }
        var finished = store.finished(since: start, until: end).compactMap { task -> FinishedTask? in
            guard let date = task.completedAt, date < end else { return nil }
            let spent = minutes[task.id] ?? 0
            return FinishedTask(
                id: task.id,
                title: task.title,
                group: groupName(of: task, in: store),
                finishedAt: date,
                effort: spent > 0 ? .timed : (task.kind == .express ? .express : .untimed),
                minutes: spent,
                takeaway: task.takeaway
            )
        }
        var known = Set(store.tasks.map(\.id))
        for session in sessions.sorted(by: { $0.finishedAt > $1.finishedAt })
        where session.outcome == .done && session.finishedAt >= start && session.finishedAt < end {
            guard !session.taskID.isEmpty, known.insert(session.taskID).inserted else { continue }
            finished.append(FinishedTask(
                id: session.taskID,
                title: session.title,
                group: groupName(of: session, in: store),
                finishedAt: session.finishedAt,
                effort: .timed,
                minutes: minutes[session.taskID] ?? 0,
                exists: false
            ))
        }
        return finished.sorted { $0.finishedAt < $1.finishedAt }
    }

    /// La semaine jour par jour, jusqu'à aujourd'hui. Un week-end sans rien n'y est pas ; un jour ouvré
    /// vide, si. `focus` vient de `byDay`.
    static func finishedDays(_ tasks: [FinishedTask], focus: [DayFocus], now: Date) -> [FinishedDay] {
        focus.filter { $0.day <= now }.compactMap { focus in
            let items = tasks.filter { calendar.isDate($0.finishedAt, inSameDayAs: focus.day) }
            if items.isEmpty, focus.sessions == 0, calendar.isDateInWeekend(focus.day) { return nil }
            return FinishedDay(day: focus.day, tasks: items, minutes: focus.minutes)
        }
    }

    /// Tâches cochées et focus par projet ou étiquette : ceux où il s'est fait le plus de tâches d'abord,
    /// puis le plus de focus. Au-delà de `limit` lignes, le reste tient dans « Autres ».
    static func byGroup(_ tasks: [FinishedTask], sessions: [SessionFact], in store: TaskStore, limit: Int = 8) -> [GroupTotal] {
        let counts = Dictionary(grouping: tasks, by: \.group).mapValues(\.count)
        let minutes = Dictionary(grouping: sessions) { groupName(of: $0, in: store) }.mapValues(totalMinutes)
        let totals = Set(counts.keys).union(minutes.keys)
            .map { GroupTotal(name: $0, tasks: counts[$0] ?? 0, minutes: minutes[$0] ?? 0) }
            .filter { $0.tasks > 0 || $0.minutes > 0 }
            .sorted { ($1.tasks, $1.minutes, $0.name) < ($0.tasks, $0.minutes, $1.name) }
        guard totals.count > limit else { return totals }
        let rest = totals.dropFirst(limit - 1)
        return totals.prefix(limit - 1) + [GroupTotal(
            name: "Autres",
            tasks: rest.reduce(0) { $0 + $1.tasks },
            minutes: rest.reduce(0) { $0 + $1.minutes }
        )]
    }

    /// Où ranger une tâche : son projet (« Projet › Sous-projet »), sinon sa première étiquette, sinon
    /// l'Inbox. Une étape suit sa tâche.
    static func groupName(of task: TodoTask, in store: TaskStore) -> String {
        let root = store.rootTask(of: task)
        return store.projectPath(root.projectID) ?? root.tags.first ?? "Inbox"
    }

    /// Une session suit sa tâche, même rangée ailleurs depuis ; supprimée, le projet noté ce jour-là.
    private static func groupName(of session: SessionFact, in store: TaskStore) -> String {
        if let task = store[session.taskID] ?? store[session.rootTaskID] { return groupName(of: task, in: store) }
        return session.projectName.isEmpty ? "Inbox" : session.projectName
    }

    /// L'écart de tâches avec la semaine d'avant : « 3 de plus qu'à ce moment la semaine dernière. »
    static func comparison(tasks: Int, previous: Int, isCurrent: Bool) -> String {
        if tasks == 0 && previous == 0 {
            return isCurrent ? "Pas encore de tâche cochée cette semaine." : "Aucune tâche cochée cette semaine-là."
        }
        return comparison(
            difference: tasks == previous ? nil : "\(abs(tasks - previous))",
            isMore: tasks > previous,
            hasPrevious: previous > 0,
            isCurrent: isCurrent
        )
    }
}
