import Foundation

enum Stats {
    struct DayFocus: Identifiable {
        var id: Date { day }
        let day: Date
        let minutes: Double
        let sessions: Int
        /// Minuteurs menés au bout ce jour-là (`pomodoros(_:on:)`).
        var pomodoros = 0
    }

    struct ReasonCount: Identifiable {
        var id: String { reason.rawValue }
        let reason: InterruptionReason
        let count: Int
    }

    /// Semaines du lundi au dimanche.
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .iso8601)
        calendar.timeZone = .current
        return calendar
    }

    static func week(containing date: Date) -> DateInterval {
        calendar.dateInterval(of: .weekOfYear, for: date) ?? DateInterval(start: date, duration: 7 * 86_400)
    }

    // MARK: Pomodoros

    /// Pomodoros du jour : sessions dont le minuteur est allé au bout, rallonges comprises. Une tâche
    /// cochée avant la fin ou une session arrêtée ne compte pas. Une seconde de marge pour l'arrondi.
    static func pomodoros(_ sessions: [SessionFact], on day: Date) -> Int {
        sessions.filter { calendar.isDate($0.startedAt, inSameDayAs: day) && isPomodoro($0) }.count
    }

    static func isPomodoro(_ session: SessionFact) -> Bool {
        session.plannedSeconds > 0 && session.focusedSeconds >= session.plannedSeconds - 1
    }

    /// Série : jours d'affilée avec au moins un pomodoro, en remontant depuis `day`. Le jour même ne la
    /// casse pas (il n'est pas fini), ni un week-end ou un jour de congé sans pomodoro : ils ne comptent
    /// simplement pas.
    static func streak(_ sessions: [SessionFact], through day: Date, isDayOff: (Date) -> Bool = { _ in false }) -> Int {
        let calendar = Stats.calendar
        let days = Set(sessions.filter(isPomodoro).map { calendar.startOfDay(for: $0.startedAt) })
        guard let first = days.min() else { return 0 }
        var current = calendar.startOfDay(for: day)
        var count = 0
        var isFirst = true
        while current >= first {
            if days.contains(current) {
                count += 1
            } else if !isFirst && !calendar.isDateInWeekend(current) && !isDayOff(current) {
                break
            }
            isFirst = false
            guard let previous = calendar.date(byAdding: .day, value: -1, to: current) else { break }
            current = previous
        }
        return count
    }

    /// La moyenne sur les jours avec au moins une session, à une décimale : « 2,5 pomodoros par jour
    /// travaillé. » Rien sans pomodoro.
    static func perWorkedDay(_ days: [DayFocus]) -> String? {
        let worked = days.filter { $0.sessions > 0 }.count
        let pomodoros = days.reduce(0) { $0 + $1.pomodoros }
        guard worked > 0, pomodoros > 0 else { return nil }
        let average = (Double(pomodoros) / Double(worked) * 10).rounded() / 10
        let number = average == average.rounded() ? "\(Int(average))" : String(format: "%.1f", average).replacingOccurrences(of: ".", with: ",")
        return "\(number) pomodoro\(average >= 2 ? "s" : "") par jour travaillé."
    }

    // MARK: Focus

    /// L'écart avec la semaine d'avant : « 45 min de plus qu'à ce moment la semaine dernière » pour la
    /// semaine en cours (comparée jusqu'au même moment), « Autant que la semaine d'avant » pour une passée.
    static func comparison(total: Double, previous: Double, isCurrent: Bool) -> String {
        if total == 0 && previous == 0 {
            return isCurrent ? "Pas encore de focus cette semaine." : "Aucune session cette semaine-là."
        }
        let difference = total - previous
        return comparison(
            difference: abs(difference) < 1 ? nil : Format.minutes(abs(difference)),
            isMore: difference > 0,
            hasPrevious: previous > 0,
            isCurrent: isCurrent
        )
    }

    /// La phrase d'un écart, pour le focus comme pour les tâches ; sans écart, « Autant… ».
    static func comparison(difference: String?, isMore: Bool, hasPrevious: Bool, isCurrent: Bool) -> String {
        guard hasPrevious else { return isCurrent ? "Rien à ce moment la semaine dernière." : "Rien la semaine d'avant." }
        let reference = isCurrent ? "qu'à ce moment la semaine dernière" : "que la semaine d'avant"
        guard let difference else { return "Autant \(reference)." }
        return "\(difference) de \(isMore ? "plus" : "moins") \(reference)."
    }

    static func totalMinutes(_ sessions: [SessionFact]) -> Double {
        sessions.reduce(0) { $0 + $1.focusedSeconds } / 60
    }

    static func byDay(_ sessions: [SessionFact], in week: DateInterval) -> [DayFocus] {
        let calendar = Stats.calendar
        return (0..<7).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset, to: week.start) else { return nil }
            let items = sessions.filter { calendar.isDate($0.startedAt, inSameDayAs: day) }
            return DayFocus(day: day, minutes: totalMinutes(items), sessions: items.count, pomodoros: pomodoros(items, on: day))
        }
    }

    /// Les quatre semaines qui finissent avec `week` : la période des graphiques.
    static func fourWeeks(endingWith week: DateInterval) -> DateInterval {
        DateInterval(start: calendar.date(byAdding: .weekOfYear, value: -3, to: week.start) ?? week.start, end: week.end)
    }

    /// Le focus jour par jour, pour la courbe : de `period.start` à aujourd'hui au plus. Un week-end sans
    /// session n'y est pas, sinon la courbe retomberait à zéro chaque semaine ; un jour ouvré vide, si.
    static func curve(_ sessions: [SessionFact], in period: DateInterval, now: Date) -> [DayFocus] {
        let calendar = Stats.calendar
        let byDay = Dictionary(grouping: sessions) { calendar.startOfDay(for: $0.startedAt) }
        var days: [DayFocus] = []
        var day = calendar.startOfDay(for: period.start)
        while day < period.end, day <= now {
            let items = byDay[day] ?? []
            if !items.isEmpty || !calendar.isDateInWeekend(day) {
                days.append(DayFocus(day: day, minutes: totalMinutes(items), sessions: items.count, pomodoros: pomodoros(items, on: day)))
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        return days
    }

    /// Le haut de l'échelle de la courbe, en minutes : l'heure entière au-dessus du plus grand jour, une
    /// heure au moins.
    static func curveTop(_ days: [DayFocus]) -> Double {
        max(((days.map(\.minutes).max() ?? 0) / 60).rounded(.up), 1) * 60
    }

    // MARK: Heures

    /// Minutes de focus par heure de la journée (24 valeurs) : chaque session s'étale depuis son début.
    static func byHour(_ sessions: [SessionFact], calendar: Calendar = .current) -> [Double] {
        var minutes = Array(repeating: 0.0, count: 24)
        for session in sessions {
            var cursor = session.startedAt
            var left = session.focusedSeconds
            var steps = 0
            while left > 0, steps < 48, let hour = calendar.dateInterval(of: .hour, for: cursor) {
                let chunk = min(left, hour.end.timeIntervalSince(cursor))
                minutes[calendar.component(.hour, from: cursor)] += chunk / 60
                left -= chunk
                cursor = hour.end
                steps += 1
            }
        }
        return minutes
    }

    /// Les heures d'affilée les plus concentrées (deux par défaut) : 9..<11 pour « de 9 h à 11 h ».
    /// Rien sans focus ; la plus tôt en cas d'égalité ; une heure vide au bord de la plage en sort.
    static func bestHours(_ byHour: [Double], span: Int = 2) -> Range<Int>? {
        guard span > 0, byHour.count >= span else { return nil }
        var best: (start: Int, total: Double)?
        for start in 0...(byHour.count - span) {
            let total = byHour[start..<start + span].reduce(0, +)
            if total > (best?.total ?? 0) { best = (start, total) }
        }
        guard let best else { return nil }
        var lower = best.start
        var upper = best.start + span
        while upper - lower > 1, byHour[lower] == 0 { lower += 1 }
        while upper - lower > 1, byHour[upper - 1] == 0 { upper -= 1 }
        return lower..<upper
    }

    /// Pomodoros par créneau, pour la carte des meilleures heures : sept jours depuis lundi, 24 heures
    /// chacun. Un pomodoro compte dans l'heure où il a commencé.
    static func slots(_ sessions: [SessionFact]) -> [[Int]] {
        let calendar = Stats.calendar
        var slots = Array(repeating: Array(repeating: 0, count: 24), count: 7)
        for session in sessions where isPomodoro(session) {
            // Dimanche vaut 1 dans Calendar : lundi passe en tête.
            let weekday = (calendar.component(.weekday, from: session.startedAt) + 5) % 7
            slots[weekday][calendar.component(.hour, from: session.startedAt)] += 1
        }
        return slots
    }

    /// Les heures que montre la carte des créneaux : de 8 h à 18 h, élargies à celles qui ont un pomodoro.
    static func slotHours(_ slots: [[Int]]) -> Range<Int> {
        let used = (0..<24).filter { hour in slots.contains { $0[hour] > 0 } }
        return min(8, used.first ?? 8)..<max(18, (used.last ?? 17) + 1)
    }

    // MARK: Interruptions

    static func interruptions(_ sessions: [SessionFact]) -> [ReasonCount] {
        let all = sessions.flatMap(\.interruptions)
        return InterruptionReason.allCases.map { reason in
            ReasonCount(reason: reason, count: all.filter { $0 == reason }.count)
        }
    }
}
