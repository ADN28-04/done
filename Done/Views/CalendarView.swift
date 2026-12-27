import SwiftData
import SwiftUI

/// Semaine de travail, du lundi au vendredi. En haut de chaque jour, les tâches à caler : celles qui tombent
/// ce jour-là et n'ont pas encore de créneau, à glisser dans la grille ou sur un autre jour. Dessous, la
/// grille de 8 h à 19 h avec les réunions, les blocs de travail, le focus déjà fait et l'heure courante. Un
/// clic sur un bloc ouvre sa fiche ; le + d'un jour ajoute une réunion ou marque une absence.
struct CalendarView: View {
    @Environment(AppModel.self) private var model
    @Query(sort: \FocusSession.startedAt) private var sessions: [FocusSession]

    @State private var weekOffset = 0
    /// Une feuille demandée depuis la grille : tâche, note, réunion ou bloc.
    @State private var request: GridRequest?
    @State private var dropDay: Date?
    @State private var hoveredTask: String?
    /// Jour d'où part une réunion qu'on glisse : sa colonne passe devant les autres.
    @State private var draggingDay: Date?
    @State private var absenceDay: Date?
    @State private var absenceDraft = ""

    private static let gutter: CGFloat = 56
    /// Hauteur d'une tâche à caler, espacement compris.
    private static let dueRow: CGFloat = 30

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let now = context.date
            let days = WorkWeek.days(containing: reference(now))
            // La rangée « À caler » suit le jour le plus chargé, jusqu'à cinq tâches ; au-delà, elle défile.
            let busiest = days.map { dueTasks(on: $0, now: now).count }.max() ?? 0
            let dueHeight = min(max(CGFloat(busiest) * Self.dueRow + DoneSpace.s8, 40), 5 * Self.dueRow + DoneSpace.s8)
            VStack(alignment: .leading, spacing: 0) {
                row {
                    ForEach(days, id: \.self) { day in
                        dayHeader(day, now: now)
                    }
                }
                row {
                    ForEach(days, id: \.self) { day in
                        dueCell(day, now: now, height: dueHeight)
                    }
                } gutter: {
                    // Sur la même ligne que la première tâche, alignée sur les heures.
                    Text("À caler")
                        .doneText(.caption)
                        .foregroundStyle(DoneColor.textSecondary)
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.trailing, DoneSpace.s8)
                        .frame(maxWidth: .infinity, minHeight: 26, alignment: .trailing)
                        .padding(.top, DoneSpace.s4)
                        .help("Les tâches de chaque jour qui n'ont pas encore de créneau : glisse-les dans la grille")
                }
                Hairline()
                GeometryReader { space in
                    let hours = CGFloat(DayTimeline.lastHour - DayTimeline.firstHour)
                    let hourHeight = DayTimeline.hourHeight(fitting: space.size.height - 2 * DoneSpace.s8)
                    ScrollViewReader { proxy in
                        ScrollView {
                            row {
                                ForEach(days, id: \.self) { day in
                                    dayColumn(day, now: now, hourHeight: hourHeight, liftThreshold: space.frame(in: .global).minY)
                                }
                            } gutter: {
                                HourLabels(hourHeight: hourHeight, now: days.contains { Calendar.current.isDate($0, inSameDayAs: now) } ? now : nil)
                            }
                            .frame(height: hourHeight * hours)
                            .padding(.top, DoneSpace.s8)
                            .padding(.bottom, DoneSpace.s8)
                        }
                        .scrollIndicators(.never)
                        .onAppear {
                            let hour = Calendar.current.component(.hour, from: now) - 1
                            proxy.scrollTo(min(max(hour, DayTimeline.firstHour), DayTimeline.lastHour - 1), anchor: .top)
                        }
                    }
                }
            }
            .navigationSubtitle(summary(days: days, now: now))
        }
        .navigationTitle("Calendrier")
        .toolbar { WeekNavigation(offset: $weekOffset, resetTitle: "Aujourd'hui") }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.leading, DoneSpace.s16)
        .padding(.trailing, 28)
        .padding(.top, DoneSpace.s8)
        .gridSheets($request)
        // Les réunions récurrentes de la semaine affichée arrivent, même plusieurs semaines plus loin.
        .onAppear { fillShownWeek() }
        .onChange(of: weekOffset) { fillShownWeek() }
        // Une réunion vient de devenir récurrente, ou sa série a changé : la semaine affichée la reçoit aussi.
        .onChange(of: model.store.meetingSeries) { fillShownWeek() }
        .alert("Absence", isPresented: Binding(get: { absenceDay != nil }, set: { if !$0 { absenceDay = nil } })) {
            TextField("Par exemple Férié : Armistice", text: $absenceDraft)
            Button("Annuler", role: .cancel) { absenceDay = nil }
            Button("Enregistrer") {
                if let day = absenceDay { model.setAbsence(on: day, title: absenceDraft) }
                absenceDay = nil
            }
        } message: {
            Text("Ce jour-là, Done ne propose rien.")
        }
    }

    // MARK: Barre d'outils

    /// Sous le titre : « Du 14 au 20 décembre, 4 réunions, 7 tâches à caler, 2 h 10 de focus ».
    private func summary(days: [Date], now: Date) -> String {
        let meetings = days.reduce(0) { $0 + model.store.meetings(on: $1).count }
        let due = days.reduce(0) { $0 + dueTasks(on: $1, now: now).count }
        let focus = days.reduce(0) { $0 + focusMinutes(on: $1) }
        var parts = [Format.weekRange(WorkWeek.interval(containing: reference(now)))]
        if meetings > 0 { parts.append(plural(meetings, "réunion")) }
        if due > 0 { parts.append(plural(due, "tâche") + " à caler") }
        if focus > 0 { parts.append("\(Format.minutes(focus)) de focus") }
        return parts.joined(separator: ", ")
    }

    // MARK: Jours

    /// « lun. 14 », le jour courant dans un rond actionPrimary, puis l'absence ou le focus du jour.
    private func dayHeader(_ day: Date, now: Date) -> some View {
        let isToday = Calendar.current.isDate(day, inSameDayAs: now)
        let absence = model.absence(on: day)
        let focus = focusMinutes(on: day)
        return HStack(alignment: .top, spacing: DoneSpace.s4) {
            VStack(alignment: .leading, spacing: DoneSpace.s2) {
                HStack(spacing: DoneSpace.s6) {
                    Text(Format.weekdayShort(day))
                        .doneText(.body)
                        .foregroundStyle(DoneColor.textSecondary)
                    Text("\(Calendar.current.component(.day, from: day))")
                        .font(.sans(15, .semibold).monospacedDigit())
                        .foregroundStyle(isToday ? DoneColor.actionOnPrimary : DoneColor.textPrimary)
                        .frame(width: 28, height: 28)
                        .background {
                            if isToday { Circle().fill(DoneColor.actionPrimary) }
                        }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Format.longDay(day) + (isToday ? ", aujourd'hui" : ""))
                .accessibilityAddTraits(.isHeader)
                Group {
                    if let absence {
                        Label(absence.title, systemImage: "sun.max")
                    } else {
                        Text(focus > 0 ? "\(Format.minutes(focus)) de focus" : " ")
                    }
                }
                .doneText(.caption)
                .foregroundStyle(DoneColor.textSecondary)
                .lineLimit(1)
            }
            Spacer(minLength: 0)
            Menu {
                dayMenu(day, absence: absence, now: now)
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(DoneColor.textSecondary)
                    .frame(width: 28, height: 28)
                    .contentShape(Circle())
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .buttonStyle(.plain)
            .fixedSize()
            .help("Ajouter une réunion, marquer une absence")
            .accessibilityLabel("Ajouter au \(Format.longDay(day))")
        }
        .padding(.leading, DoneSpace.s8)
        .padding(.bottom, DoneSpace.s8)
        .contentShape(Rectangle())
        .contextMenu { dayMenu(day, absence: absence, now: now) }
    }

    @ViewBuilder
    private func dayMenu(_ day: Date, absence: Absence?, now: Date) -> some View {
        Button("Nouvelle réunion…") {
            let nine = Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: day) ?? day
            let start = Calendar.current.isDate(day, inSameDayAs: now) ? MeetingSheet.nextQuarter(after: now) : nine
            request = .newMeeting(at: start)
        }
        Divider()
        Button("Congé") { model.setAbsence(on: day, title: "Congé") }
        Button("Férié") { model.setAbsence(on: day, title: "Férié") }
        Button("Autre absence…") {
            absenceDraft = absence?.title ?? ""
            absenceDay = day
        }
        if absence != nil {
            Divider()
            Button("Retirer l'absence") { model.removeAbsence(on: day) }
        }
    }

    // MARK: À caler

    private func dueCell(_ day: Date, now: Date, height: CGFloat) -> some View {
        let tasks = dueTasks(on: day, now: now)
        return ScrollView {
            VStack(alignment: .leading, spacing: DoneSpace.s4) {
                ForEach(tasks) { task in
                    dueItem(task, now: now)
                }
            }
            .padding(DoneSpace.s4)
        }
        .scrollIndicators(.never)
        .frame(maxWidth: .infinity)
        .frame(height: height)
        .background(dropDay == day ? DoneColor.stateActiveTint : Color.clear, in: RoundedRectangle(cornerRadius: DoneRadius.sm, style: .continuous))
        .modifier(DayDrop(day: day, now: now, dropDay: $dropDay) { move($0, to: $1, now: $2) })
    }

    /// Une tâche à caler : son titre, et un triangle si elle est en retard. Sa priorité donne l'ordre.
    private func dueItem(_ task: TodoTask, now: Date) -> some View {
        let isLate = (task.due ?? now) < Calendar.current.startOfDay(for: now)
        let shape = RoundedRectangle(cornerRadius: DoneRadius.sm, style: .continuous)
        return HStack(spacing: DoneSpace.s6) {
            if isLate {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 11, weight: .medium))
                    .accessibilityLabel("En retard")
            }
            Text(task.title)
                .font(.sans(12, .medium))
                .lineLimit(1)
        }
        .foregroundStyle(isLate ? DoneColor.stateRiskText : DoneColor.textPrimary)
        .padding(.horizontal, DoneSpace.s8)
        .frame(maxWidth: .infinity, minHeight: 26, alignment: .leading)
        .background(hoveredTask == task.id ? DoneColor.surfaceHover : DoneColor.surfaceDefault, in: shape)
        .contentShape(shape)
        .onTapGesture { request = .task(task) }
        .onHover { inside in
            if inside {
                hoveredTask = task.id
            } else if hoveredTask == task.id {
                hoveredTask = nil
            }
        }
        .draggable(task.id)
        .help(dueHelp(task, isLate: isLate, now: now))
        .accessibilityAddTraits(.isButton)
    }

    /// « Relire trois fiches produit, P2, Boutique. En retard depuis hier. Glisse-la… »
    private func dueHelp(_ task: TodoTask, isLate: Bool, now: Date) -> String {
        let late = isLate ? " En retard, prévue \(Format.chipDate(task.due ?? now, now: now).lowercased())." : ""
        return "\(task.title), P\(task.priority), \(model.listName(for: task)).\(late) Glisse-la dans la grille pour la caler, ou sur un autre jour."
    }

    /// Les échéances d'un jour, sans les tâches qui ont déjà un bloc de travail à venir : posées sur la
    /// grille, elles n'apparaissent pas deux fois.
    private func dueTasks(on day: Date, now: Date) -> [TodoTask] {
        let scheduled = model.store.scheduledTaskIDs(at: now)
        return WorkWeek.dueTasks(on: day, in: model.index.all, today: now).filter { !scheduled.contains($0.id) }
    }

    /// Nouvelle échéance pour les tâches déposées. Pas de jour passé.
    private func move(_ ids: [String], to day: Date, now: Date) -> Bool {
        guard Calendar.current.startOfDay(for: day) >= Calendar.current.startOfDay(for: now) else { return false }
        for id in ids {
            guard var task = model.store[id] else { continue }
            task.due = day
            model.update(task)
        }
        return true
    }

    // MARK: Grille

    /// Une colonne de la grille. `liftThreshold` : le haut de la grille visible, dans la fenêtre ; un bloc
    /// de travail glissé au-dessus rejoint les tâches à caler du jour visé.
    private func dayColumn(_ day: Date, now: Date, hourHeight: CGFloat, liftThreshold: CGFloat) -> some View {
        // Une réunion se glisse vers les autres jours de la semaine affichée.
        let days = WorkWeek.days(containing: day)
        let index = days.firstIndex { Calendar.current.isDate($0, inSameDayAs: day) } ?? 0
        return DayTimeline(
            day: day,
            now: now,
            hourHeight: hourHeight,
            sessions: sessions,
            moveDays: (-index)...(days.count - 1 - index),
            onDragging: { dragging in draggingDay = dragging ? day : nil },
            liftThreshold: liftThreshold,
            onLiftTarget: { target in dropDay = target },
            onReturnToDue: { block, target in
                // La tâche prend ce jour pour échéance, et le bloc disparaît. Pas vers un jour passé.
                if move([block.taskID], to: target, now: .now) { model.deleteWorkBlock(block.id) }
            }
        ) { request = $0 }
        .frame(maxWidth: .infinity)
        .overlay(alignment: .leading) {
            Rectangle().fill(DoneColor.borderSubtle).frame(width: 1)
        }
        // Une tâche déposée sur la grille y prend un bloc de travail ; au-dessus, elle change de jour.
        // La colonne d'où part une réunion glissée passe devant les autres.
        .zIndex(draggingDay == day ? 1 : 0)
    }

    private func focusMinutes(on day: Date) -> Double {
        DayTimeline.focusMinutes(on: day, in: sessions)
    }

    /// Crée les occurrences des réunions récurrentes jusqu'à la fin de la semaine affichée.
    private func fillShownWeek() {
        model.refreshMeetingSeries(through: Stats.week(containing: reference(.now)).end)
    }

    /// Un jour de la semaine affichée.
    private func reference(_ now: Date) -> Date {
        // Le week-end, la semaine qui vient est plus utile que celle qui finit.
        let weekday = Calendar(identifier: .gregorian).component(.weekday, from: now)
        let base = weekday == 1 || weekday == 7 ? Stats.calendar.date(byAdding: .day, value: 2, to: now) ?? now : now
        return Stats.calendar.date(byAdding: .weekOfYear, value: weekOffset, to: base) ?? base
    }

    // MARK: Mise en page

    /// Une rangée alignée sur les colonnes des jours, avec la gouttière des heures à gauche.
    private func row<Days: View, Gutter: View>(@ViewBuilder days: () -> Days, @ViewBuilder gutter: () -> Gutter) -> some View {
        HStack(alignment: .top, spacing: 0) {
            gutter()
                .frame(width: Self.gutter, alignment: .topLeading)
            days()
        }
    }

    /// Sans gouttière : une marge vide, de hauteur nulle (un `Color.clear` seul prendrait toute la hauteur libre).
    private func row<Days: View>(@ViewBuilder days: () -> Days) -> some View {
        row(days: days) { Color.clear.frame(height: 0) }
    }
}

/// Dépose de tâches sur un jour : la tâche y prend son échéance.
private struct DayDrop: ViewModifier {
    let day: Date
    let now: Date
    @Binding var dropDay: Date?
    let move: ([String], Date, Date) -> Bool

    func body(content: Content) -> some View {
        content.dropDestination(for: String.self) { ids, _ in
            move(ids, day, now)
        } isTargeted: { targeted in
            if targeted {
                dropDay = day
            } else if dropDay == day {
                dropDay = nil
            }
        }
    }
}
