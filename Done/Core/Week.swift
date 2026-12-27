import Foundation

/// Semaine de travail du calendrier, du lundi au vendredi, et règles d'affichage.
enum WorkWeek {
    /// Les cinq jours ouvrés de la semaine qui contient `date`, chacun au début du jour.
    static func days(containing date: Date) -> [Date] {
        let monday = Stats.week(containing: date).start
        return (0..<5).compactMap { Stats.calendar.date(byAdding: .day, value: $0, to: monday) }
    }

    /// Du lundi au vendredi inclus, pour le titre (« Semaine du 2 au 6 novembre »).
    static func interval(containing date: Date) -> DateInterval {
        let days = days(containing: date)
        let end = Stats.calendar.date(byAdding: .day, value: 1, to: days.last ?? date) ?? date
        return DateInterval(start: days.first ?? date, end: end)
    }

    /// Les tâches ouvertes à montrer un jour : leur échéance, à partir d'aujourd'hui. Aujourd'hui reprend
    /// aussi les tâches en retard, pour les replacer ; un jour passé n'en montre aucune. Les retards
    /// d'abord, puis par priorité.
    static func dueTasks(on day: Date, in tasks: [TodoTask], today: Date, calendar: Calendar = .current) -> [TodoTask] {
        let dayStart = calendar.startOfDay(for: day)
        let todayStart = calendar.startOfDay(for: today)
        guard dayStart >= todayStart else { return [] }
        return tasks
            .filter { task in
                guard task.isOpen, let due = task.due else { return false }
                return dayStart == todayStart ? due <= todayStart : calendar.isDate(due, inSameDayAs: dayStart)
            }
            .sorted { a, b in
                let dueA = a.due ?? dayStart, dueB = b.due ?? dayStart
                if dueA != dueB { return dueA < dueB }
                if a.priority != b.priority { return a.priority < b.priority }
                return a.title.localizedStandardCompare(b.title) == .orderedAscending
            }
    }

    /// Colonne d'un événement parmi ceux qui se chevauchent : son rang et le nombre de colonnes du groupe.
    struct Lane: Equatable {
        let index: Int
        let count: Int
    }

    struct Slot {
        let id: String
        let start: Date
        let end: Date
    }

    /// Place côte à côte les événements qui se chevauchent. Un groupe réunit les événements liés de
    /// proche en proche ; chacun prend la première colonne libre (à début égal, le plus long d'abord),
    /// et tout le groupe partage la même largeur.
    static func lanes(_ slots: [Slot]) -> [String: Lane] {
        var result: [String: Lane] = [:]
        var group: [(id: String, lane: Int)] = []
        var laneEnds: [Date] = []
        var groupEnd = Date.distantPast

        func closeGroup() {
            for item in group { result[item.id] = Lane(index: item.lane, count: laneEnds.count) }
            group = []
            laneEnds = []
        }

        for slot in slots.sorted(by: { $0.start != $1.start ? $0.start < $1.start : $0.end > $1.end }) {
            if slot.start >= groupEnd { closeGroup() }
            let lane = laneEnds.firstIndex { $0 <= slot.start } ?? laneEnds.count
            if lane == laneEnds.count { laneEnds.append(slot.end) } else { laneEnds[lane] = slot.end }
            group.append((slot.id, lane))
            groupEnd = max(groupEnd, slot.end)
        }
        closeGroup()
        return result
    }
}

/// Ce que l'écran Aujourd'hui montre en plus du plan et des réunions.
enum DayAgenda {
    /// Plan du jour bouclé : au moins une tâche en est sortie cochée et il n'y reste aucune tâche
    /// ouverte. Un plan vidé sans rien cocher ne compte pas.
    static func isPlanFinished(plan: [String], done: [String], isOpen: (String) -> Bool) -> Bool {
        !done.isEmpty && !plan.contains(where: isOpen)
    }

    /// Échéances du jour et retards qui ne sont pas dans le plan, les retards d'abord.
    static func dueOrLate(in tasks: [TodoTask], plan: [String], today: Date) -> [TodoTask] {
        WorkWeek.dueTasks(on: today, in: tasks, today: today).filter { !plan.contains($0.id) && $0.kind != .express }
    }

    /// Express ouvertes, les plus anciennes d'abord : elles attendent le plus.
    static func express(in tasks: [TodoTask]) -> [TodoTask] {
        tasks.filter { $0.isOpen && $0.kind == .express }.sorted { $0.createdAt < $1.createdAt }
    }

    /// « depuis 3 j » pour une express notée il y a deux jours ou plus ; rien avant.
    static func expressAge(_ task: TodoTask, now: Date, calendar: Calendar = .current) -> String? {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: task.createdAt), to: calendar.startOfDay(for: now)).day ?? 0
        return days >= 2 ? "depuis \(days) j" : nil
    }

    /// Heures de la journée à plat : de 8 h à 18 h, élargies à ce qui dépasse et, aujourd'hui, à l'heure
    /// courante. Un élément qui déborde sur un autre jour va jusqu'au bord de celui-ci.
    static func hours(covering intervals: [DateInterval], on day: Date, now: Date, calendar: Calendar = .current) -> Range<Int> {
        var first = 8
        var last = 18
        func include(_ start: Date, _ end: Date) {
            let dayStart = calendar.startOfDay(for: day)
            guard let nextDay = calendar.date(byAdding: .day, value: 1, to: dayStart), end > dayStart, start < nextDay else { return }
            first = min(first, start < dayStart ? 0 : calendar.component(.hour, from: start))
            guard end < nextDay else {
                last = 24
                return
            }
            let minutes = calendar.component(.minute, from: end) + calendar.component(.second, from: end)
            last = max(last, calendar.component(.hour, from: end) + (minutes > 0 ? 1 : 0))
        }
        for interval in intervals { include(interval.start, interval.end) }
        if calendar.isDate(day, inSameDayAs: now) { include(now, now.addingTimeInterval(60)) }
        return first..<last
    }

    /// Ce qui suit la date en tête de la journée à plat : « prochaine réunion à 14:00 », « en réunion jusqu'à
    /// 15:30 » ; pour un autre jour, le nombre de réunions. Un jour d'absence donne son libellé.
    static func headline(for day: Date, meetings: [Meeting], absence: String?, now: Date, calendar: Calendar = .current) -> String {
        if let absence { return "absence : \(absence)" }
        guard !meetings.isEmpty else { return "aucune réunion" }
        guard calendar.isDate(day, inSameDayAs: now) else { return DaySummary.count(meetings.count, "réunion", "réunions") }
        if let ongoing = meetings.filter({ $0.contains(now) }).max(by: { $0.end < $1.end }) {
            return "en réunion jusqu'à \(Format.time(ongoing.end))"
        }
        if let next = meetings.filter({ $0.start > now }).min(by: { $0.start < $1.start }) {
            return "prochaine réunion à \(Format.time(next.start))"
        }
        return "plus de réunion aujourd'hui"
    }

    /// Tâches cochées dans la journée, les plus récentes d'abord.
    static func doneToday(in tasks: [TodoTask], today: Date, calendar: Calendar = .current) -> [TodoTask] {
        tasks
            .filter { $0.completedAt.map { calendar.isDate($0, inSameDayAs: today) } ?? false }
            .sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
    }
}
