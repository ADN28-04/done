import AppKit
import SwiftUI

/// La journée à plat, dans Ma journée : les heures en colonnes, et trois rangées, réunions, travail et
/// pomodoros faits. Elle va de 8 h à 18 h, et s'élargit pour montrer ce qui dépasse. Un clic sur une
/// réunion ou un bloc ouvre sa fiche dessous (`BlockCard`) ; on les glisse pour changer l'heure et on étire
/// leur bord droit pour la durée, au quart d'heure, jamais vers le passé. Une tâche déposée y prend un bloc
/// de travail d'un pomodoro ; un clic ailleurs, aujourd'hui ou plus tard, vise un créneau libre (`FreeSlot`).
///
/// Un bloc trop étroit pour son texte l'écrit à sa droite, quand la place est libre : un pomodoro de
/// 25 min garde ainsi un titre lisible. Deux éléments qui se chevauchent se rangent l'un sous l'autre.
struct DayStrip: View {
    /// Colonne des noms de rangée.
    private static let namesWidth: CGFloat = 84
    /// Heures, au-dessus des rangées.
    private static let headHeight: CGFloat = 22
    private static let pomodorosHeight: CGFloat = 30
    /// Largeur à partir de laquelle un bloc porte son titre et « 14:00 à 15:30 ».
    private static let readableWidth: CGFloat = 92
    /// Place à droite d'un bloc étroit à partir de laquelle son titre s'y écrit.
    private static let labelRoom: CGFloat = 64

    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let day: Date
    let now: Date
    /// Toutes les sessions enregistrées ; la vue garde celles du jour.
    let sessions: [FocusSession]
    /// Ce que demande une fiche ouverte ici : la vue qui porte la grille le présente en feuille.
    let onRequest: (GridRequest) -> Void

    /// Le bloc dont la fiche est ouverte.
    @State private var openID: String?
    /// Le créneau libre visé. Gardé pendant que sa fiche se referme.
    @State private var slot: Date?
    @State private var isSlotOpen = false
    /// Réunion ou bloc en train d'être glissé ou étiré : la dernière position connue du geste.
    @State private var drag: StripDrag?
    /// Vrai tant qu'un geste dure ; revient seul à faux, même quand macOS l'annule (voir `DayTimeline`).
    @GestureState private var gestureActive = false
    /// Une tâche glissée survole la grille.
    @State private var dropTargeted = false

    private struct StripDrag {
        enum Mode { case move, resize }
        let id: String
        let mode: Mode
        let minutes: Double
        let hours: Range<Int>
    }

    /// Une rangée : ses éléments, et la place de chacun quand ils se chevauchent.
    private struct Rank {
        let items: [TimelineItem]
        let lanes: [String: WorkWeek.Lane]
        let laneCount: Int

        init(_ items: [TimelineItem]) {
            self.items = items
            let lanes = WorkWeek.lanes(items.map { WorkWeek.Slot(id: $0.id, start: $0.start, end: $0.end) })
            self.lanes = lanes
            laneCount = max(1, lanes.values.map(\.count).max() ?? 1)
        }

        /// 44 ; avec des chevauchements, 26 par place.
        var height: CGFloat { laneCount == 1 ? 44 : 8 + CGFloat(laneCount) * 26 }

        /// Haut et hauteur d'un élément dans la rangée.
        func slot(of item: TimelineItem) -> (top: CGFloat, height: CGFloat) {
            guard let lane = lanes[item.id], lane.count > 1 else { return (4, height - 9) }
            return (4 + CGFloat(lane.index) * 26, 24)
        }
    }

    /// Correspondance entre les heures et la largeur de la grille.
    private struct Scale {
        let day: Date
        let hours: Range<Int>
        let width: CGFloat

        var hourWidth: CGFloat { max(width, 1) / CGFloat(max(hours.count, 1)) }

        private var start: Date {
            Calendar.current.date(bySettingHour: hours.lowerBound, minute: 0, second: 0, of: day) ?? day
        }

        /// Position d'une heure, bornée à la grille.
        func x(_ date: Date) -> CGFloat {
            let minutes = date.timeIntervalSince(start) / 60
            return CGFloat(min(max(minutes, 0), Double(hours.count) * 60) / 60) * hourWidth
        }

        /// L'heure sous un point, `margin` minutes au moins avant la fin de la grille.
        func date(at x: CGFloat, margin: Int) -> Date {
            let minutes = min(max(Double(x / hourWidth) * 60, 0), Double(hours.count * 60 - margin))
            return start.addingTimeInterval(minutes * 60)
        }
    }

    /// Ce qu'on voit d'une réunion ou d'un bloc.
    private struct Face {
        let tone: DayBlock.Tone
        let title: String
        var repeats = false
        var isStruck = false
    }

    var body: some View {
        let items = TimelineItem.all(on: day, in: model.store, sessions: sessions, now: now)
        let hours = DayAgenda.hours(covering: items.map(\.range), on: day, now: now)
        let meetings = Rank(items.filter(\.isMeeting))
        let work = Rank(items.filter(\.isWork))
        let focus = items.filter { !$0.isEditable }
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                name("Réunions", height: meetings.height)
                name("Travail", height: work.height)
                name("Pomodoros", height: Self.pomodorosHeight)
            }
            .padding(.top, Self.headHeight)
            .frame(width: Self.namesWidth, alignment: .leading)
            GeometryReader { proxy in
                grid(scale: Scale(day: day, hours: hours, width: proxy.size.width), meetings: meetings, work: work, focus: focus)
            }
        }
        .frame(height: Self.headHeight + meetings.height + work.height + Self.pomodorosHeight)
        // Un geste annulé par macOS n'appelle pas sa fin : on la déclenche quand il retombe.
        .onChange(of: gestureActive) { _, active in
            if !active { finishGesture() }
        }
    }

    private func name(_ text: String, height: CGFloat) -> some View {
        Text(text)
            .doneText(.caption)
            .foregroundStyle(DoneColor.textSecondary)
            .frame(height: height)
    }

    // MARK: Grille

    private func grid(scale: Scale, meetings: Rank, work: Rank, focus: [TimelineItem]) -> some View {
        let calendar = Calendar.current
        let isToday = calendar.isDate(day, inSameDayAs: now)
        let isPast = calendar.startOfDay(for: day) < calendar.startOfDay(for: now)
        let workTop = Self.headHeight + meetings.height
        let focusTop = workTop + work.height
        let height = focusTop + Self.pomodorosHeight
        return ZStack(alignment: .topLeading) {
            Rectangle()
                .fill(dropTargeted ? DoneColor.stateActiveTint : (model.absence(on: day) != nil ? DoneColor.bgSunken : Color.clear))
                .frame(height: height - Self.headHeight)
                .offset(y: Self.headHeight)
            hourLines(scale: scale, height: height)
            ForEach([Self.headHeight, workTop, focusTop], id: \.self) { top in
                Hairline()
                    .offset(y: top)
            }
            // Changer de jour fait monter les blocs de 8.
            ZStack(alignment: .topLeading) {
                blocks(meetings, top: Self.headHeight, scale: scale)
                blocks(work, top: workTop, scale: scale)
                ForEach(focus) { item in
                    pomodoro(item, scale: scale)
                        .offset(x: scale.x(item.start), y: focusTop + 11)
                }
                // Assez large pour son heure, même quand la demi-heure ne l'est pas.
                FreeSlot(start: slot ?? day, isOpen: $isSlotOpen, cardEdge: .bottom, open: request)
                    .frame(width: max(scale.hourWidth / 2 - 2, 48), height: work.height - 9)
                    .offset(x: scale.x(slot ?? day), y: workTop + 4)
                    .zIndex(1)
            }
            // Une tâche calée se pose dans son créneau, et un bloc retiré s'efface.
            .animation(DoneMotion.motion(DoneMotion.settle, reduced: reduceMotion), value: (meetings.items + work.items).map(\.id))
            .frame(width: scale.width, height: height, alignment: .topLeading)
            .doneArrive(rise: 8)
            .id(Format.dayKey(day))
            if isToday {
                nowLine(height: height - Self.headHeight + 4)
                    .offset(x: scale.x(now) - 4, y: Self.headHeight - 4)
            }
        }
        .frame(width: scale.width, height: height, alignment: .topLeading)
        .contentShape(Rectangle())
        .onTapGesture(coordinateSpace: .local) { location in
            guard !isPast else { return }
            slot = halfHour(scale.date(at: location.x, margin: 30))
            isSlotOpen = true
        }
        // Une tâche déposée sur la grille y prend un bloc de travail, au quart d'heure.
        .dropDestination(for: String.self) { ids, location in
            let date = scale.date(at: location.x, margin: TimelineEdit.step)
            let start = TimelineEdit.snapped(date, dayStart: calendar.startOfDay(for: day))
            guard start >= TimelineEdit.currentQuarter(now) else { return false }
            var added = false
            for id in ids where model.addWorkBlock(taskID: id, start: start) != nil {
                added = true
            }
            return added
        } isTargeted: { dropTargeted = $0 }
    }

    /// Un filet par heure et son heure au-dessus ; une heure sur deux quand elles se serrent.
    private func hourLines(scale: Scale, height: CGFloat) -> some View {
        ForEach(Array(scale.hours), id: \.self) { hour in
            let index = hour - scale.hours.lowerBound
            let x = CGFloat(index) * scale.hourWidth
            Rectangle()
                .fill(DoneColor.borderSubtle)
                .frame(width: 1, height: height - Self.headHeight)
                .offset(x: x, y: Self.headHeight)
            if scale.hourWidth >= 40 || index.isMultiple(of: 2) {
                Text("\(hour):00")
                    .font(.done(.micro).monospacedDigit())
                    .foregroundStyle(DoneColor.textSecondary)
                    .fixedSize()
                    .offset(x: x)
            }
        }
    }

    /// Un pomodoro fait : un trait braise de 8.
    private func pomodoro(_ item: TimelineItem, scale: Scale) -> some View {
        Capsule()
            .fill(DoneColor.pomodoroFocus)
            .frame(width: max(scale.x(item.end) - scale.x(item.start), DoneSpace.s8), height: DoneSpace.s8)
            .help(focusText(item))
            .accessibilityLabel(focusText(item))
    }

    private func focusText(_ item: TimelineItem) -> String {
        guard case .focus(let title, let minutes) = item.kind else { return "" }
        return "\(title) : \(Format.minutes(minutes)) de focus"
    }

    /// Heure courante : un point de 8 et un trait de 1,5 en braise.
    private func nowLine(height: CGFloat) -> some View {
        VStack(spacing: 0) {
            Circle()
                .fill(DoneColor.accent)
                .frame(width: 8, height: 8)
            Rectangle()
                .fill(DoneColor.accent)
                .frame(width: 1.5)
        }
        .frame(width: 8, height: height)
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Il est \(Format.time(now))")
    }

    // MARK: Blocs

    private func blocks(_ rank: Rank, top: CGFloat, scale: Scale) -> some View {
        ForEach(rank.items) { item in
            if let look = face(of: item) {
                // Pendant un geste, l'élément se dessine à sa nouvelle place.
                let edit = editing(item)
                let range = edit?.range ?? item.range
                let slot = rank.slot(of: item)
                let x = scale.x(range.start)
                let width = max(scale.x(range.end) - x - 2, 10)
                let free = freeWidth(after: range, item: item, in: rank, scale: scale)
                let isOutside = width < Self.readableWidth && free >= Self.labelRoom
                block(item, face: look, range: range, isAllowed: edit?.isAllowed, showsText: !isOutside, width: width, height: slot.height, scale: scale)
                    .frame(width: width, height: slot.height)
                    .offset(x: x, y: top + slot.top)
                    .zIndex(edit == nil ? 0 : 2)
                    .transition(.gridBlock(CGRect(x: x, y: top + slot.top, width: width, height: slot.height), reduced: reduceMotion))
                if isOutside {
                    outsideLabel(look, start: range.start, isSingleLine: slot.height < 30)
                        .frame(width: min(free - DoneSpace.s12, 180), height: slot.height, alignment: .leading)
                        .offset(x: x + width + DoneSpace.s6, y: top + slot.top)
                        .opacity(edit?.isAllowed == false ? 0.5 : 1)
                }
            }
        }
    }

    private func block(_ item: TimelineItem, face: Face, range: DateInterval, isAllowed: Bool?, showsText: Bool, width: CGFloat, height: CGFloat, scale: Scale) -> some View {
        let shape = RoundedRectangle(cornerRadius: DoneRadius.sm, style: .continuous)
        let slot = Format.range(range.start, range.end)
        let detail = width >= Self.readableWidth ? slot : Format.time(range.start)
        return DayBlock(
            tone: face.tone,
            title: showsText ? face.title : "",
            detail: showsText ? detail : "",
            repeats: face.repeats && showsText,
            isStruck: face.isStruck,
            fillsHeight: true,
            singleLine: height < 30,
            isFlat: true
        )
        .clipShape(shape)
        .modifier(EditableBlock(
            shape: shape,
            handleEdge: .trailing,
            edit: isAllowed,
            gesture: moveGesture(item, scale: scale),
            handle: resizeHandle(item, scale: scale),
            isOpen: isOpen(item),
            cardEdge: .bottom,
            card: BlockCard(item: item, open: request).environment(model)
        ))
        .help("\(face.title), \(slot). Glisser pour déplacer, étirer le bord droit pour la durée.")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(face.title), \(slot)")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { openID = item.id }
    }

    /// Le titre d'un bloc étroit et son heure, à sa droite. Un clic dessus passe à la grille.
    private func outsideLabel(_ face: Face, start: Date, isSingleLine: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(face.title)
                .strikethrough(face.isStruck)
                .font(.sans(12, .semibold))
                .foregroundStyle(face.tone == .past ? DoneColor.textSecondary : DoneColor.textPrimary)
            if !isSingleLine {
                Text(Format.time(start))
                    .font(.done(.micro).monospacedDigit())
                    .foregroundStyle(DoneColor.textSecondary)
            }
        }
        .lineLimit(1)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func face(of item: TimelineItem) -> Face? {
        switch item.kind {
        case .meeting(let meeting):
            return Face(tone: meeting.end <= now ? .past : .meeting, title: meeting.title, repeats: meeting.seriesID != nil)
        case .work(let workBlock, let task):
            let tone = TimelineItem.tone(of: workBlock, task: task, in: model.store, now: now)
            return Face(tone: tone, title: task.title, isStruck: !task.isOpen)
        case .focus:
            return nil
        }
    }

    // MARK: Fiches

    private func isOpen(_ item: TimelineItem) -> Binding<Bool> {
        Binding(
            get: { openID == item.id },
            set: { open in
                if open {
                    openID = item.id
                } else if openID == item.id {
                    openID = nil
                }
            }
        )
    }

    /// Une action de la fiche : elle se referme, puis la feuille demandée s'ouvre au tour suivant.
    private func request(_ request: GridRequest) {
        openID = nil
        isSlotOpen = false
        Task { onRequest(request) }
    }

    /// Place libre à droite d'une plage, jusqu'à l'élément suivant de la rangée ou au bord de la grille.
    private func freeWidth(after range: DateInterval, item: TimelineItem, in rank: Rank, scale: Scale) -> CGFloat {
        let next = rank.items
            .filter { $0.id != item.id && $0.start >= range.end }
            .map { scale.x($0.start) }
            .min()
        return (next ?? scale.width) - scale.x(range.end)
    }

    // MARK: Glisser et étirer

    /// Le geste en cours sur cet élément : la plage visée, ou celle d'origine si le geste vise le passé.
    private func editing(_ item: TimelineItem) -> (range: DateInterval, isAllowed: Bool)? {
        guard let drag, drag.id == item.id else { return nil }
        if let range = target(of: item, drag) { return (range, true) }
        return (item.range, false)
    }

    private func target(of item: TimelineItem, _ drag: StripDrag) -> DateInterval? {
        switch drag.mode {
        case .move:
            return TimelineEdit.moved(item.range, byMinutes: drag.minutes, days: 0, firstHour: drag.hours.lowerBound, lastHour: drag.hours.upperBound, now: now)
        case .resize:
            return TimelineEdit.resized(item.range, byMinutes: drag.minutes, lastHour: drag.hours.upperBound, now: now)
        }
    }

    /// Mesuré dans l'espace de la fenêtre : l'élément bouge sous la souris sans fausser le geste.
    private func moveGesture(_ item: TimelineItem, scale: Scale) -> AnyGesture<DragGesture.Value> {
        AnyGesture(
            DragGesture(minimumDistance: 4, coordinateSpace: .global)
                .onChanged { value in
                    drag = StripDrag(id: item.id, mode: .move, minutes: Double(value.translation.width / scale.hourWidth) * 60, hours: scale.hours)
                }
                .updating($gestureActive) { _, active, _ in active = true }
                .onEnded { _ in finishGesture() }
        )
    }

    /// Bord droit d'un élément : on l'étire pour changer sa durée.
    private func resizeHandle(_ item: TimelineItem, scale: Scale) -> AnyView {
        AnyView(
            Color.clear
                .frame(width: DoneSpace.s6)
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    switch phase {
                    case .active:
                        NSCursor.resizeLeftRight.set()
                    case .ended:
                        if drag?.mode != .resize { NSCursor.arrow.set() }
                    }
                }
                .highPriorityGesture(
                    DragGesture(minimumDistance: 1, coordinateSpace: .global)
                        .onChanged { value in
                            NSCursor.resizeLeftRight.set()
                            drag = StripDrag(id: item.id, mode: .resize, minutes: Double(value.translation.width / scale.hourWidth) * 60, hours: scale.hours)
                        }
                        .updating($gestureActive) { _, active, _ in active = true }
                        .onEnded { _ in finishGesture() }
                )
                .accessibilityHidden(true)
        )
    }

    /// Fin du geste, qu'il soit relâché ou annulé. Appelée aussi quand `gestureActive` retombe ; la seconde
    /// fois, il n'y a plus rien à faire.
    private func finishGesture() {
        guard let drag else { return }
        self.drag = nil
        if drag.mode == .resize { NSCursor.arrow.set() }
        let items = TimelineItem.all(on: day, in: model.store, sessions: [], now: now)
        guard let item = items.first(where: { $0.id == drag.id }), let range = target(of: item, drag) else { return }
        item.move(to: range, in: model)
    }

    /// La demi-heure en cours à `date`.
    private func halfHour(_ date: Date) -> Date {
        let dayStart = Calendar.current.startOfDay(for: day)
        let minutes = Int(date.timeIntervalSince(dayStart) / 60)
        return dayStart.addingTimeInterval(Double(minutes / 30 * 30) * 60)
    }
}
