import SwiftData
import SwiftUI

/// La semaine en chiffres : une bande de quatre chiffres clés, puis le temps de focus et les meilleures
/// heures (sur quatre semaines), le focus par projet et les interruptions.
struct StatsView: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \FocusSession.startedAt) private var sessions: [FocusSession]
    @Query(sort: \DayPlan.day) private var plans: [DayPlan]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var weekOffset = 0
    /// Faux le temps de découvrir la courbe et de faire pousser les barres : à l'arrivée et à chaque semaine.
    @State private var drawn = false

    var body: some View {
        let now = Date.now
        let reference = Stats.calendar.date(byAdding: .weekOfYear, value: weekOffset, to: now) ?? now
        let week = Stats.week(containing: reference)
        let numbers = WeekNumbers(week: week, isCurrent: weekOffset == 0, now: now, sessions: sessions.map(\.fact), plans: plans) { model.absence(on: $0) != nil }

        ScrollView {
            VStack(spacing: DoneSpace.s16) {
                MetricStrip(metrics: [
                    .init("Tâches faites", "\(numbers.checked)"),
                    .init("Pomodoros", "\(numbers.pomodoros)"),
                    .init("Par jour travaillé", numbers.pomodorosPerDay),
                    .init("Plans bouclés", "\(numbers.finished)"),
                ])
                // Les deux graphiques, puis les deux listes : dans une rangée, la même hauteur.
                pair { focusCard(numbers) } trailing: { hoursCard(numbers) }
                pair { projectsCard(numbers) } trailing: { interruptionsCard(numbers) }
            }
            .padding(.leading, 40)
            .padding(.trailing, 28)
            .padding(.top, DoneSpace.s12)
            .padding(.bottom, DoneSpace.s24)
        }
        .scrollIndicators(.never)
        .navigationTitle("Stats")
        .navigationSubtitle("\(weekTitle), \(Format.weekRange(week).lowercased())")
        .toolbar { WeekNavigation(offset: $weekOffset, resetTitle: "Cette semaine", canGoForward: weekOffset < 0) }
        // La courbe se découvre à l'arrivée et quand on change de semaine : deux gestes de la personne.
        .task(id: weekOffset) {
            var reset = Transaction()
            reset.disablesAnimations = true
            withTransaction(reset) { drawn = false }
            try? await Task.sleep(for: .milliseconds(30))
            withAnimation(DoneMotion.motion(DoneMotion.draw, reduced: reduceMotion)) { drawn = true }
        }
    }

    private var weekTitle: String {
        switch weekOffset {
        case 0: "Cette semaine"
        case -1: "La semaine dernière"
        default: "Il y a \(-weekOffset) semaines"
        }
    }

    private func pair(@ViewBuilder leading: () -> some View, @ViewBuilder trailing: () -> some View) -> some View {
        HStack(alignment: .top, spacing: DoneSpace.s16) {
            leading().frame(maxWidth: .infinity)
            trailing().frame(maxWidth: .infinity)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Groupes

    /// Le focus de la semaine, l'écart avec celle d'avant, et la courbe des quatre dernières. À droite de
    /// l'en-tête, la série en cours.
    private func focusCard(_ numbers: WeekNumbers) -> some View {
        GroupCard(title: "Temps de focus", detail: "4 semaines") {
            if numbers.streak > 1 {
                Text("\(numbers.streak) jours d'affilée")
                    .doneText(.caption)
                    .foregroundStyle(DoneColor.accentText)
                    .help("Jours d'affilée avec au moins un pomodoro. Les week-ends et les congés ne coupent pas la série.")
            }
        } content: {
            VStack(alignment: .leading, spacing: DoneSpace.s16) {
                KeyFigure(value: numbers.total > 0 ? Format.minutes(numbers.total) : "0 min", unit: weekTitle.lowercased(), detail: numbers.comparison)
                FocusCurve(days: numbers.curve, drawn: drawn)
            }
        }
    }

    /// Les pomodoros par jour et par heure, et les deux heures d'affilée les plus concentrées.
    private func hoursCard(_ numbers: WeekNumbers) -> some View {
        GroupCard(title: "Tes meilleures heures", detail: "4 semaines") {
            VStack(alignment: .leading, spacing: DoneSpace.s16) {
                KeyFigure(
                    value: numbers.bestHours.map { "\($0.lowerBound) h à \($0.upperBound) h" } ?? "Aucune",
                    detail: numbers.bestHours == nil ? "Pas encore de session sur ces quatre semaines." : "C'est là que tu te concentres le plus."
                )
                SlotMap(slots: numbers.slots)
            }
        }
    }

    private func projectsCard(_ numbers: WeekNumbers) -> some View {
        GroupCard(title: "Par projet", detail: weekTitle.lowercased()) {
            if numbers.projects.isEmpty {
                emptyLine
            } else {
                let longest = numbers.projects.map(\.minutes).max() ?? 1
                VStack(spacing: DoneSpace.s12) {
                    ForEach(numbers.projects) { project in
                        MeterRow(label: project.name, value: Format.minutes(project.minutes), fraction: project.minutes / max(longest, 1), grown: drawn)
                    }
                }
            }
        }
    }

    /// Le nombre d'interruptions, les sessions sans interruption, puis une barre par raison.
    private func interruptionsCard(_ numbers: WeekNumbers) -> some View {
        GroupCard(title: "Interruptions", detail: weekTitle.lowercased()) {
            if numbers.facts.isEmpty {
                emptyLine
            } else {
                VStack(alignment: .leading, spacing: DoneSpace.s12) {
                    KeyFigure(
                        value: "\(numbers.interruptions)",
                        detail: "\(plural(numbers.calmSessions, "session")) sur \(numbers.facts.count) sans interruption."
                    )
                    let reasons = numbers.reasons.filter { $0.count > 0 }
                    let most = Double(reasons.map(\.count).max() ?? 1)
                    ForEach(reasons) { reason in
                        MeterRow(label: reason.reason.label, value: "\(reason.count)", fraction: Double(reason.count) / most, grown: drawn)
                    }
                }
            }
        }
    }

    private var emptyLine: some View {
        Text(weekOffset == 0 ? "Pas encore de session cette semaine." : "Aucune session cette semaine-là.")
            .doneText(.body)
            .foregroundStyle(DoneColor.textSecondary)
    }
}

/// Les chiffres d'une semaine, calculés une fois pour tout l'écran.
private struct WeekNumbers {
    let isCurrent: Bool
    let facts: [SessionFact]
    let total: Double
    /// La semaine d'avant : en entier pour une semaine passée, jusqu'au même moment pour la semaine en cours.
    let previousTotal: Double
    let checked: Int
    /// Nombre de jours où le plan a été bouclé : tout ce qui était prévu a été coché.
    let finished: Int
    let pomodoros: Int
    let pomodorosPerDay: String
    let streak: Int
    let projects: [Stats.ProjectFocus]
    let reasons: [Stats.ReasonCount]
    let interruptions: Int
    let calmSessions: Int
    /// Les quatre semaines qui finissent avec celle-ci : focus par jour, pomodoros par créneau.
    let curve: [Stats.DayFocus]
    let slots: [[Int]]
    let bestHours: Range<Int>?

    init(week: DateInterval, isCurrent: Bool, now: Date, sessions all: [SessionFact], plans: [DayPlan], isDayOff: (Date) -> Bool) {
        let calendar = Stats.calendar
        self.isCurrent = isCurrent
        facts = all.filter { week.contains($0.startedAt) }
        total = Stats.totalMinutes(facts)
        let previousStart = calendar.date(byAdding: .weekOfYear, value: -1, to: week.start) ?? week.start
        let previousEnd = isCurrent ? (calendar.date(byAdding: .weekOfYear, value: -1, to: now) ?? week.start) : week.start
        previousTotal = Stats.totalMinutes(all.filter { $0.startedAt >= previousStart && $0.startedAt < previousEnd })
        checked = facts.filter { $0.outcome == .done }.count
        finished = Set(plans
            .filter { week.contains($0.day) && DayAgenda.isPlanFinished(plan: $0.taskIDs, done: $0.doneIDs) { _ in true } }
            .map { calendar.startOfDay(for: $0.day) }).count
        let days = Stats.byDay(facts, in: week)
        pomodoros = days.reduce(0) { $0 + $1.pomodoros }
        pomodorosPerDay = Stats.perWorkedDay(days)
        streak = Stats.streak(all, through: isCurrent ? now : week.end.addingTimeInterval(-1), isDayOff: isDayOff)
        projects = Self.grouped(Stats.byProject(facts))
        reasons = Stats.interruptions(facts)
        interruptions = reasons.reduce(0) { $0 + $1.count }
        calmSessions = facts.filter(\.interruptions.isEmpty).count
        let period = Stats.fourWeeks(endingWith: week)
        let recent = all.filter { period.contains($0.startedAt) }
        curve = Stats.curve(recent, in: period, now: now)
        slots = Stats.slots(recent)
        bestHours = Stats.bestHours(Stats.byHour(recent))
    }

    /// Six projets au plus ; au-delà, le reste dans « Autres projets ».
    private static func grouped(_ projects: [Stats.ProjectFocus]) -> [Stats.ProjectFocus] {
        guard projects.count > 6 else { return projects }
        let rest = projects.dropFirst(5).reduce(0) { $0 + $1.minutes }
        return Array(projects.prefix(5)) + [Stats.ProjectFocus(name: "Autres projets", minutes: rest)]
    }

    var comparison: String {
        Stats.comparison(total: total, previous: previousTotal, isCurrent: isCurrent)
    }
}

// MARK: Pièces

/// Le chiffre d'un groupe, et ce qu'il veut dire dessous.
private struct KeyFigure: View {
    let value: String
    var unit: String?
    let detail: String

    var body: some View {
        VStack(alignment: .leading, spacing: DoneSpace.s2) {
            HStack(alignment: .firstTextBaseline, spacing: DoneSpace.s6) {
                Text(value)
                    .doneText(.numericL)
                    .foregroundStyle(DoneColor.textPrimary)
                if let unit {
                    Text(unit)
                        .doneText(.body)
                        .foregroundStyle(DoneColor.textSecondary)
                }
            }
            Text(detail)
                .doneText(.caption)
                .foregroundStyle(DoneColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .lineLimit(2)
    }
}

/// Une barre proportionnelle : le nom à gauche, la valeur à droite. Elle pousse avec la courbe.
private struct MeterRow: View {
    let label: String
    let value: String
    let fraction: Double
    let grown: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: DoneSpace.s6) {
            HStack {
                Text(label)
                    .doneText(.caption)
                    .foregroundStyle(DoneColor.textPrimary)
                    .lineLimit(1)
                Spacer()
                Text(value)
                    .doneText(.numericS)
                    .foregroundStyle(DoneColor.textSecondary)
            }
            ProgressBar(fraction: grown || reduceMotion ? fraction : 0)
                .opacity(grown || !reduceMotion ? 1 : 0)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Le temps de focus jour par jour : une courbe de 2,5 et son aire à 10 %, trois filets, le lundi de
/// chaque semaine dessous. Au survol, un point suit le jour le plus proche et une bulle de verre dit sa
/// valeur. Le trait se découvre de gauche à droite.
private struct FocusCurve: View {
    let days: [Stats.DayFocus]
    let drawn: Bool
    @State private var hovered: Int?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private static let height: CGFloat = 150

    var body: some View {
        let top = Stats.curveTop(days)
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .trailing, spacing: 0) {
                Text(Format.minutes(top))
                Spacer(minLength: 0)
                Text(Format.minutes(top / 2))
                Spacer(minLength: 0)
                Text("0")
            }
            .doneText(.micro)
            .foregroundStyle(DoneColor.textSecondary)
            .fixedSize(horizontal: true, vertical: false)
            // Chaque graduation est centrée sur son filet.
            .frame(height: Self.height + 14)
            .padding(.vertical, -7)
            VStack(alignment: .leading, spacing: DoneSpace.s8) {
                GeometryReader { proxy in
                    plot(points: points(top: top, in: proxy.size), in: proxy.size)
                }
                .frame(height: Self.height)
                weekLabels
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary)
    }

    private func plot(points: [CGPoint], in size: CGSize) -> some View {
        VStack(spacing: 0) {
            gridLine
            Spacer(minLength: 0)
            gridLine
            Spacer(minLength: 0)
            gridLine
        }
        .overlay {
            ZStack {
                CurveShape(points: points, isClosed: true)
                    .fill(DoneColor.stateActive.opacity(0.1))
                CurveShape(points: points, isClosed: false)
                    .stroke(DoneColor.stateActive, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            }
            .mask {
                Rectangle()
                    .padding(-DoneSpace.s4)
                    .scaleEffect(x: drawn || reduceMotion ? 1 : 0, y: 1, anchor: .leading)
            }
            .opacity(drawn || !reduceMotion ? 1 : 0)
        }
        .overlay(alignment: .topLeading) {
            if let hovered, points.indices.contains(hovered) {
                Circle()
                    .fill(DoneColor.stateActive)
                    .overlay(Circle().strokeBorder(DoneColor.surfaceDefault, lineWidth: 2.5))
                    .frame(width: 12, height: 12)
                    .offset(x: points[hovered].x - 6, y: points[hovered].y - 6)
            }
        }
        .overlay(alignment: .topLeading) {
            if let hovered, points.indices.contains(hovered) {
                bubble(for: days[hovered], at: points[hovered], width: size.width)
            }
        }
        .contentShape(Rectangle())
        .onContinuousHover { phase in
            switch phase {
            case .active(let location):
                hovered = points.indices.min { abs(points[$0].x - location.x) < abs(points[$1].x - location.x) }
            case .ended:
                hovered = nil
            }
        }
    }

    private var gridLine: some View {
        Rectangle()
            .fill(DoneColor.borderSubtle)
            .frame(height: 1)
    }

    /// « Mar. 15 déc., 2 h 55 », au-dessus du point, sans sortir de la courbe sur les côtés.
    private func bubble(for day: Stats.DayFocus, at point: CGPoint, width: CGFloat) -> some View {
        Text("\(Format.weekdayShort(day.day)). \(Format.shortDate(day.day)), \(day.minutes > 0 ? Format.minutes(day.minutes) : "aucun focus")")
            .font(.sans(12, .semibold).monospacedDigit())
            .foregroundStyle(DoneColor.textPrimary)
            .padding(.horizontal, DoneSpace.s12)
            .frame(height: 26)
            .fixedSize()
            .doneGlass(in: Capsule(style: .continuous))
            .allowsHitTesting(false)
            .alignmentGuide(.leading) { bubble in
                bubble.width / 2 - min(max(point.x, bubble.width / 2), width - bubble.width / 2)
            }
            .alignmentGuide(.top) { bubble in bubble.height + 14 - point.y }
    }

    /// Sous la courbe, la date du premier jour de chaque semaine.
    private var weekLabels: some View {
        let starts = days.indices.filter { $0 == 0 || !Stats.calendar.isDate(days[$0].day, equalTo: days[$0 - 1].day, toGranularity: .weekOfYear) }
        return GeometryReader { proxy in
            ZStack(alignment: .topLeading) {
                ForEach(starts, id: \.self) { index in
                    Text(Format.shortDate(days[index].day))
                        .doneText(.micro)
                        .foregroundStyle(DoneColor.textSecondary)
                        .fixedSize()
                        // La semaine commencée aujourd'hui tombe au bout : sa date reste dans la carte.
                        .offset(x: min(x(index, in: proxy.size.width), proxy.size.width - 44))
                }
            }
        }
        .frame(height: 14)
    }

    private func x(_ index: Int, in width: CGFloat) -> CGFloat {
        days.count > 1 ? width * CGFloat(index) / CGFloat(days.count - 1) : 0
    }

    private func points(top: Double, in size: CGSize) -> [CGPoint] {
        days.indices.map { index in
            CGPoint(x: x(index, in: size.width), y: size.height * (1 - days[index].minutes / top))
        }
    }

    private var summary: String {
        let most = days.map(\.minutes).max() ?? 0
        guard most > 0 else { return "Aucun focus sur ces quatre semaines" }
        return "Temps de focus par jour sur quatre semaines, jusqu'à \(Format.minutes(most))"
    }
}

/// Une ligne brisée d'un jour à l'autre ; fermée, l'aire entre elle et le bas.
private struct CurveShape: Shape {
    let points: [CGPoint]
    let isClosed: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        guard let first = points.first, let last = points.last else { return path }
        path.move(to: first)
        for point in points.dropFirst() { path.addLine(to: point) }
        if isClosed {
            path.addLine(to: CGPoint(x: last.x, y: rect.maxY))
            path.addLine(to: CGPoint(x: first.x, y: rect.maxY))
            path.closeSubpath()
        }
        return path
    }
}

/// Carte des créneaux : une case par jour et par heure, de plus en plus foncée d'aucun à quatre
/// pomodoros. Le week-end n'y est que s'il a servi. La valeur s'affiche au survol.
private struct SlotMap: View {
    let slots: [[Int]]

    private static let shades = [DoneColor.chart0, DoneColor.chart1, DoneColor.chart2, DoneColor.chart3, DoneColor.chart4]
    private static let days = ["lun.", "mar.", "mer.", "jeu.", "ven.", "sam.", "dim."]
    private static let gap: CGFloat = 3
    private static let dayWidth: CGFloat = 30

    var body: some View {
        let hours = Array(Stats.slotHours(slots))
        let days = slots.indices.filter { $0 < 5 || slots[$0].contains { $0 > 0 } }
        VStack(alignment: .leading, spacing: Self.gap) {
            HStack(spacing: Self.gap) {
                Color.clear.frame(width: Self.dayWidth, height: 14)
                ForEach(hours, id: \.self) { hour in
                    // Une heure sur deux : la place manque pour toutes.
                    Text(hour.isMultiple(of: 2) ? "\(hour) h" : " ")
                        .fixedSize()
                        .frame(minWidth: 0, maxWidth: .infinity)
                }
            }
            ForEach(days, id: \.self) { day in
                HStack(spacing: Self.gap) {
                    Text(Self.days[day])
                        .frame(width: Self.dayWidth, alignment: .leading)
                    ForEach(hours, id: \.self) { hour in
                        RoundedRectangle(cornerRadius: DoneRadius.xs, style: .continuous)
                            .fill(Self.shade(slots[day][hour]))
                            .frame(maxWidth: .infinity)
                            .frame(height: 26)
                            .help("\(Self.days[day]) à \(hour) h, \(plural(slots[day][hour], "pomodoro"))")
                    }
                }
            }
            HStack(spacing: Self.gap) {
                Text("0")
                    .padding(.trailing, DoneSpace.s2)
                ForEach(Self.shades.indices, id: \.self) { level in
                    RoundedRectangle(cornerRadius: DoneRadius.xs, style: .continuous)
                        .fill(Self.shades[level])
                        .frame(width: 26, height: 14)
                }
                Text("4 pomodoros ou plus")
                    .padding(.leading, DoneSpace.s2)
            }
            .padding(.top, DoneSpace.s6)
        }
        .doneText(.micro)
        .foregroundStyle(DoneColor.textSecondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Pomodoros par jour et par heure sur quatre semaines")
    }

    private static func shade(_ count: Int) -> Color {
        shades[min(count, shades.count - 1)]
    }
}

/// « 1 réunion », « 3 réunions ».
func plural(_ count: Int, _ singular: String, _ pluralForm: String? = nil) -> String {
    "\(count) \(count > 1 ? (pluralForm ?? singular + "s") : singular)"
}
