import AppKit
import SwiftData
import SwiftUI

/// Une réunion à créer sur un créneau, ou à modifier.
struct MeetingRequest: Identifiable {
    let id = UUID()
    var meeting: Meeting?
    var start: Date?
    var end: Date?
    /// Titre déjà saisi, pour une nouvelle réunion (barre de saisie).
    var title = ""
}

/// Un élément d'une grille horaire : réunion, bloc de travail, ou session de focus passée. Partagé par la
/// colonne du calendrier (`DayTimeline`) et la journée à plat de Ma journée (`DayStrip`).
struct TimelineItem: Identifiable {
    enum Kind {
        case meeting(Meeting)
        case work(WorkBlock, task: TodoTask)
        case focus(title: String, minutes: Double)
    }

    let id: String
    let start: Date
    let end: Date
    let kind: Kind

    var range: DateInterval { DateInterval(start: start, end: max(start, end)) }

    var isMeeting: Bool {
        if case .meeting = kind { return true }
        return false
    }

    var isWork: Bool {
        if case .work = kind { return true }
        return false
    }

    /// Réunions et blocs se glissent et s'étirent ; le focus passé, non.
    var isEditable: Bool { isMeeting || isWork }

    /// Ce qu'il y a un jour : le focus d'une minute ou plus, les blocs de travail, puis les réunions.
    /// `sessions` : toutes les sessions enregistrées, dont on garde celles du jour.
    static func all(on day: Date, in store: TaskStore, sessions: [FocusSession], now: Date) -> [TimelineItem] {
        let meetings = store.meetings(on: day).map {
            TimelineItem(id: "meeting-" + $0.id, start: $0.start, end: $0.end, kind: .meeting($0))
        }
        let work = store.workBlocks(on: day).compactMap { block -> TimelineItem? in
            guard let task = store[block.taskID] else { return nil }
            return TimelineItem(id: "work-" + block.id, start: block.start, end: block.end, kind: .work(block, task: task))
        }
        let focus = sessions
            .filter { Calendar.current.isDate($0.startedAt, inSameDayAs: day) }
            .compactMap { session -> TimelineItem? in
                let end = session.endedAt ?? (session.outcome == .inProgress ? now : session.startedAt.addingTimeInterval(session.focusedSeconds))
                guard end.timeIntervalSince(session.startedAt) >= 60 else { return nil }
                return TimelineItem(
                    id: "focus-\(session.startedAt.timeIntervalSince1970)",
                    start: session.startedAt,
                    end: end,
                    kind: .focus(title: session.rootTitle, minutes: session.focusedSeconds / 60)
                )
            }
        return focus + work + meetings
    }

    /// Le bloc en cours ou le prochain, un seul, ressort en bleu plein ; passé ou fait, il s'efface.
    static func tone(of block: WorkBlock, task: TodoTask, in store: TaskStore, now: Date) -> DayBlock.Tone {
        if !task.isOpen || block.end <= now { return .past }
        return store.nextWorkBlock(now: now)?.id == block.id ? .next : .planned
    }

    /// Fin d'un geste : la réunion ou le bloc prend sa nouvelle plage, si elle a changé.
    @MainActor
    func move(to range: DateInterval, in model: AppModel) {
        guard range.start != start || range.end != end else { return }
        switch kind {
        case .meeting(var meeting):
            meeting.start = range.start
            meeting.end = range.end
            model.updateMeeting(meeting)
        case .work(var workBlock, _):
            workBlock.start = range.start
            workBlock.end = range.end
            model.updateWorkBlock(workBlock)
        case .focus:
            break
        }
    }
}

/// Colonne d'un jour, de 8 h à 19 h par défaut, en aplats : réunions en gris, blocs de travail en bleu
/// clair (le prochain en bleu plein), focus déjà fait en gris avec une pastille braise, heure courante
/// en braise. Un clic sur une réunion ou un bloc ouvre sa fiche à côté (`BlockCard`) ;
/// on les glisse pour changer l'heure (ou le jour, au calendrier) et on étire leur bord bas pour la
/// durée, au quart d'heure, jamais vers le passé. Une tâche déposée sur la grille y prend un bloc de
/// travail d'un pomodoro. Un clic ailleurs, aujourd'hui ou plus tard, vise un créneau libre (`FreeSlot`) :
/// y caler une tâche, ou y mettre une réunion.
/// Blocs au rayon sm ; un bloc trop bas pour deux lignes tient sur une. Sert au calendrier ; Ma journée
/// montre la même chose à plat (`DayStrip`).
struct DayTimeline: View {
    static let firstHour = 8
    static let lastHour = 19
    /// La grille s'étire sur la hauteur libre ; en dessous de 60 par heure, elle défile.
    static let minHourHeight: CGFloat = 60

    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let day: Date
    let now: Date
    let hourHeight: CGFloat
    /// Toutes les sessions enregistrées ; la colonne garde celles du jour.
    let sessions: [FocusSession]
    /// Première et dernière heure de la colonne.
    var firstHour = DayTimeline.firstHour
    var lastHour = DayTimeline.lastHour
    /// Jours vers lesquels on peut glisser une réunion ou un bloc, en écart avec ce jour : les autres jours
    /// de la semaine affichée.
    var moveDays: ClosedRange<Int> = 0...0
    /// Un élément de la colonne est en train d'être glissé : le calendrier passe la colonne devant ses voisines.
    var onDragging: (Bool) -> Void = { _ in }
    /// Calendrier : hauteur (dans la fenêtre) du haut de la grille visible. Un bloc de travail glissé
    /// au-dessus quitte la grille et rend sa tâche aux échéances du jour visé (`onReturnToDue`).
    var liftThreshold: CGFloat?
    /// Le jour dont les échéances recevraient le bloc soulevé, ou nil quand il revient sur la grille.
    var onLiftTarget: (Date?) -> Void = { _ in }
    /// Bloc lâché au-dessus de la grille : sa tâche revient aux échéances de ce jour.
    var onReturnToDue: (WorkBlock, Date) -> Void = { _, _ in }
    /// Ce que demande une fiche ouverte ici : la vue qui porte la grille le présente en feuille.
    let onRequest: (GridRequest) -> Void

    /// Le bloc dont la fiche est ouverte.
    @State private var openID: String?
    /// Le créneau libre visé. Gardé pendant que sa fiche se referme.
    @State private var slot: Date?
    @State private var isSlotOpen = false
    /// Réunion ou bloc en train d'être glissé ou étiré : la dernière position connue du geste.
    @State private var drag: TimelineDrag?
    /// Vrai tant qu'un geste dure. Revient seul à faux à la fin du geste, même quand macOS l'annule
    /// sans prévenir : la dernière position est alors enregistrée, et rien ne reste sélectionné.
    @GestureState private var gestureActive = false
    /// Une tâche glissée survole la grille.
    @State private var dropTargeted = false

    private struct TimelineDrag {
        enum Mode { case move, resize }
        let id: String
        let mode: Mode
        var minutes: Double = 0
        var days = 0
        /// Bloc de travail soulevé au-dessus de la grille, vers les échéances.
        var lifted = false
    }

    /// Hauteur d'une heure pour remplir `available`, sans descendre sous le minimum.
    static func hourHeight(fitting available: CGFloat) -> CGFloat {
        max(minHourHeight, (available / CGFloat(lastHour - firstHour)).rounded(.down))
    }

    static func focusMinutes(on day: Date, in sessions: [FocusSession]) -> Double {
        sessions
            .filter { Calendar.current.isDate($0.startedAt, inSameDayAs: day) }
            .reduce(0) { $0 + $1.focusedSeconds } / 60
    }

    var body: some View {
        let isToday = Calendar.current.isDate(day, inSameDayAs: now)
        let isPast = Calendar.current.startOfDay(for: day) < Calendar.current.startOfDay(for: now)
        let dayBlocks = items()
        let lanes = WorkWeek.lanes(dayBlocks.map { WorkWeek.Slot(id: $0.id, start: $0.start, end: $0.end) })
        GeometryReader { proxy in
            let width = proxy.size.width
            ZStack(alignment: .topLeading) {
                Rectangle()
                    .fill(dropTargeted ? DoneColor.stateActiveTint : (model.absence(on: day) != nil ? DoneColor.bgSunken : Color.clear))
                ForEach(1..<max(lastHour - firstHour, 2), id: \.self) { index in
                    Rectangle()
                        .fill(DoneColor.borderSubtle)
                        .frame(height: 1)
                        .offset(y: CGFloat(index) * hourHeight)
                }
                ForEach(dayBlocks) { block in
                    let lane = lanes[block.id] ?? WorkWeek.Lane(index: 0, count: 1)
                    let laneWidth = (width - 6) / CGFloat(lane.count)
                    // Pendant un geste, l'élément se dessine à sa nouvelle place (et dans la colonne visée).
                    let edit = editing(block)
                    let top = y(of: edit?.range.start ?? block.start)
                    let height = max(y(of: edit?.range.end ?? block.end) - top - 2, 14)
                    let left = 3 + laneWidth * CGFloat(lane.index) + CGFloat(edit?.days ?? 0) * width
                    let frame = CGRect(x: left, y: top + 1, width: max(laneWidth - 2, 0), height: height)
                    blockView(block, width: width)
                        .frame(width: frame.width, height: frame.height)
                        .offset(x: frame.minX, y: frame.minY)
                        .zIndex(edit == nil ? 0 : 2)
                        .transition(.gridBlock(frame, reduced: reduceMotion))
                }
                FreeSlot(start: slot ?? day, isOpen: $isSlotOpen, cardEdge: .trailing, open: request)
                    .frame(width: max(width - 8, 0), height: hourHeight / 2 - 2)
                    .offset(x: 3, y: y(of: slot ?? day) + 1)
                    .zIndex(1)
                if isToday {
                    nowLine
                        .offset(y: y(of: now) - 4)
                }
            }
            // Une tâche calée se pose dans son créneau, et un bloc retiré s'efface.
            .animation(DoneMotion.motion(DoneMotion.settle, reduced: reduceMotion), value: dayBlocks.map(\.id))
            .contentShape(Rectangle())
            .onTapGesture(coordinateSpace: .local) { location in
                guard !isPast else { return }
                slot = time(at: location.y)
                isSlotOpen = true
            }
            // Une tâche déposée sur la grille y prend un bloc de travail, au quart d'heure.
            .dropDestination(for: String.self) { ids, location in
                let start = quarter(at: location.y)
                guard start >= TimelineEdit.currentQuarter(now) else { return false }
                var added = false
                for id in ids where model.addWorkBlock(taskID: id, start: start) != nil {
                    added = true
                }
                return added
            } isTargeted: { dropTargeted = $0 }
        }
        // Un geste annulé par macOS n'appelle pas sa fin : on la déclenche quand il retombe.
        .onChange(of: gestureActive) { _, active in
            if !active { finishGesture() }
        }
    }

    @ViewBuilder
    private func blockView(_ block: TimelineItem, width: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: DoneRadius.sm, style: .continuous)
        let edit = editing(block)
        // Le créneau visé pendant le geste, ou celui de l'élément.
        let shown = edit.map(\.range) ?? block.range
        let detail = Format.range(shown.start, shown.end)
        // Deux lignes demandent 38 de haut.
        let singleLine = CGFloat(shown.duration / 3600) * hourHeight < 40
        switch block.kind {
        case .meeting(let meeting):
            MeetingBlock(meeting: placed(meeting, at: shown), now: now, detail: detail, fillsHeight: true, singleLine: singleLine)
                .clipShape(shape)
                .modifier(EditableBlock(
                    shape: shape,
                    edit: edit.map { ($0.isAllowed) },
                    gesture: moveGesture(block, width: width),
                    handle: resizeHandle(block),
                    isOpen: isOpen(block),
                    cardEdge: .trailing,
                    card: BlockCard(item: block, open: request).environment(model)
                ))
                .help("\(meeting.title), \(Format.range(meeting.start, meeting.end)). Glisser pour déplacer, étirer le bas pour la durée.")
        case .work(let workBlock, let task):
            DayBlock(tone: TimelineItem.tone(of: workBlock, task: task, in: model.store, now: now), title: task.title, detail: detail, isStruck: !task.isOpen, fillsHeight: true, singleLine: singleLine)
                .clipShape(shape)
                .modifier(EditableBlock(
                    shape: shape,
                    edit: edit.map { ($0.isAllowed) },
                    gesture: moveGesture(block, width: width),
                    handle: resizeHandle(block),
                    isOpen: isOpen(block),
                    cardEdge: .trailing,
                    card: BlockCard(item: block, open: request).environment(model)
                ))
                .help("Bloc de travail : \(task.title), \(Format.range(workBlock.start, workBlock.end)). Glisser pour déplacer, étirer le bas pour la durée.")
        case .focus(let title, let minutes):
            DayBlock(tone: .past, title: title, detail: Format.minutes(minutes), isFocus: true, fillsHeight: true, singleLine: singleLine)
                .clipShape(shape)
                .accessibilityLabel("\(title) : \(Format.minutes(minutes)) de focus")
                // Un clic sur du focus passé tombe sur la colonne, comme un créneau libre.
                .allowsHitTesting(false)
        }
    }

    // MARK: Fiches

    private func isOpen(_ block: TimelineItem) -> Binding<Bool> {
        Binding(
            get: { openID == block.id },
            set: { open in
                if open {
                    openID = block.id
                } else if openID == block.id {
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

    /// La réunion au créneau visé pendant un geste : sa fin et son état suivent la souris.
    private func placed(_ meeting: Meeting, at range: DateInterval) -> Meeting {
        var moved = meeting
        moved.start = range.start
        moved.end = range.end
        return moved
    }

    // MARK: Glisser et étirer

    /// Le geste en cours sur cet élément : la plage visée (celle d'origine si le geste vise le passé),
    /// et le décalage en jours. Un bloc soulevé vers les échéances reste à son heure, pâle, dans la
    /// colonne du jour visé.
    private func editing(_ block: TimelineItem) -> (range: DateInterval, days: Int, isAllowed: Bool)? {
        guard block.isEditable, let drag, drag.id == block.id else { return nil }
        let original = block.range
        if drag.lifted { return (original, drag.days, false) }
        if let range = target(of: block, drag) {
            return (range, drag.mode == .move ? drag.days : 0, true)
        }
        return (original, 0, false)
    }

    /// La plage d'un élément à la fin du geste ; nil si le geste vise un moment interdit.
    private func target(of block: TimelineItem, _ drag: TimelineDrag) -> DateInterval? {
        let original = block.range
        switch drag.mode {
        case .move:
            return TimelineEdit.moved(original, byMinutes: drag.minutes, days: drag.days, firstHour: firstHour, lastHour: lastHour, now: now)
        case .resize:
            return TimelineEdit.resized(original, byMinutes: drag.minutes, lastHour: lastHour, now: now)
        }
    }

    /// Glisser un élément : vers le haut ou le bas pour l'heure, sur le côté pour un autre jour.
    /// Mesuré dans l'espace de la fenêtre : l'élément bouge sous le doigt sans fausser le geste.
    /// Au calendrier, un bloc de travail poussé au-dessus de la grille rejoint les échéances du jour.
    private func moveGesture(_ block: TimelineItem, width: CGFloat) -> AnyGesture<DragGesture.Value> {
        AnyGesture(
            DragGesture(minimumDistance: 4, coordinateSpace: .global)
                .onChanged { value in
                    let columns = Int((value.translation.width / max(width, 1)).rounded())
                    let days = min(max(columns, moveDays.lowerBound), moveDays.upperBound)
                    if drag == nil { onDragging(true) }
                    var lifted = false
                    if case .work = block.kind, let liftThreshold, value.location.y < liftThreshold {
                        lifted = true
                    }
                    drag = TimelineDrag(id: block.id, mode: .move, minutes: Double(value.translation.height / hourHeight) * 60, days: days, lifted: lifted)
                    onLiftTarget(lifted ? targetDay(of: block, days: days) : nil)
                }
                .updating($gestureActive) { _, active, _ in active = true }
                .onEnded { _ in finishGesture() }
        )
    }

    /// Le jour visé par un geste de `days` colonnes.
    private func targetDay(of block: TimelineItem, days: Int) -> Date {
        let start = Calendar.current.startOfDay(for: block.start)
        return Calendar.current.date(byAdding: .day, value: days, to: start) ?? start
    }

    /// Bord bas d'un élément : on l'étire pour changer sa durée. Le curseur de redimensionnement est
    /// posé tant que la souris est sur le bord, et la flèche revient dès qu'elle le quitte ou qu'on
    /// relâche (`set` plutôt qu'une pile : il ne peut pas rester coincé).
    private func resizeHandle(_ block: TimelineItem) -> AnyView {
        AnyView(
            Color.clear
                .frame(height: 8)
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    switch phase {
                    case .active:
                        NSCursor.resizeUpDown.set()
                    case .ended:
                        if drag?.mode != .resize { NSCursor.arrow.set() }
                    }
                }
                .highPriorityGesture(
                    DragGesture(minimumDistance: 1, coordinateSpace: .global)
                        .onChanged { value in
                            if drag == nil { onDragging(true) }
                            NSCursor.resizeUpDown.set()
                            drag = TimelineDrag(id: block.id, mode: .resize, minutes: Double(value.translation.height / hourHeight) * 60)
                        }
                        .updating($gestureActive) { _, active, _ in active = true }
                        .onEnded { _ in finishGesture() }
                )
                .accessibilityHidden(true)
        )
    }

    /// Fin du geste, qu'il soit relâché ou annulé : la réunion ou le bloc prend sa nouvelle plage, si
    /// elle est permise et a changé ; le curseur et la sélection reviennent à l'état de repos. Appelée
    /// au relâchement et quand `gestureActive` retombe ; la seconde fois, il n'y a plus rien à faire.
    private func finishGesture() {
        guard let drag else { return }
        self.drag = nil
        onDragging(false)
        onLiftTarget(nil)
        if drag.mode == .resize { NSCursor.arrow.set() }
        guard let block = items().first(where: { $0.id == drag.id }) else { return }
        // Bloc lâché au-dessus de la grille : sa tâche revient aux échéances du jour visé.
        if drag.lifted, case .work(let workBlock, _) = block.kind {
            onReturnToDue(workBlock, targetDay(of: block, days: drag.days))
            return
        }
        guard let range = target(of: block, drag) else { return }
        block.move(to: range, in: model)
    }

    /// Heure courante : un point de 8 et un trait de 1,5 en braise.
    private var nowLine: some View {
        HStack(spacing: 0) {
            Circle()
                .fill(DoneColor.accent)
                .frame(width: 8, height: 8)
            Rectangle()
                .fill(DoneColor.accent)
                .frame(height: 1.5)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func items() -> [TimelineItem] {
        TimelineItem.all(on: day, in: model.store, sessions: sessions, now: now)
    }

    /// Position verticale d'une heure dans la grille, bornée à la plage affichée.
    private func y(of date: Date) -> CGFloat {
        // Compté depuis le jour de `date` : une réunion glissée vers un autre jour garde son heure.
        let start = Calendar.current.date(bySettingHour: firstHour, minute: 0, second: 0, of: date) ?? day
        let minutes = date.timeIntervalSince(start) / 60
        let total = Double(lastHour - firstHour) * 60
        return CGFloat(min(max(minutes, 0), total) / 60) * hourHeight
    }

    /// L'heure sous un point de la grille, au quart d'heure le plus proche : où commence un bloc déposé.
    private func quarter(at y: CGFloat) -> Date {
        let start = Calendar.current.date(bySettingHour: firstHour, minute: 0, second: 0, of: day) ?? day
        let minutes = max(0, min(Double(y / hourHeight) * 60, Double(lastHour - firstHour) * 60 - Double(TimelineEdit.step)))
        return TimelineEdit.snapped(start.addingTimeInterval(minutes * 60), dayStart: Calendar.current.startOfDay(for: day))
    }

    /// L'heure sous un point de la grille, à la demi-heure inférieure.
    private func time(at y: CGFloat) -> Date {
        let minutes = Int((Double(y / hourHeight) * 60).rounded(.down))
        let rounded = min(max(minutes / 30 * 30, 0), (lastHour - firstHour) * 60 - 30)
        let start = Calendar.current.date(bySettingHour: firstHour, minute: 0, second: 0, of: day) ?? day
        return start.addingTimeInterval(Double(rounded) * 60)
    }
}

/// Heures de la grille, alignées à droite, chacune servant d'ancre de défilement (`id` = l'heure).
/// Avec `now`, l'heure courante s'inscrit en accentText à sa hauteur, et l'heure pleine trop proche
/// s'efface.
struct HourLabels: View {
    let hourHeight: CGFloat
    var firstHour = DayTimeline.firstHour
    var lastHour = DayTimeline.lastHour
    /// L'heure courante, si elle est dans la colonne affichée aujourd'hui.
    var now: Date?

    var body: some View {
        let nowY = now.flatMap(y(of:))
        VStack(alignment: .trailing, spacing: 0) {
            ForEach(firstHour..<max(lastHour, firstHour + 1), id: \.self) { hour in
                let hourY = CGFloat(hour - firstHour) * hourHeight
                Text("\(hour):00")
                    .font(.done(.numericS))
                    .foregroundStyle(DoneColor.textSecondary)
                    .opacity(nowY.map { abs($0 - hourY) < 14 } == true ? 0 : 1)
                    .offset(y: -8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(.trailing, DoneSpace.s8)
                    .frame(height: hourHeight)
                    .id(hour)
            }
        }
        .overlay(alignment: .topTrailing) {
            if let now, let nowY {
                Text(Format.time(now))
                    .font(.done(.numericS))
                    .foregroundStyle(DoneColor.accentText)
                    .padding(.trailing, DoneSpace.s8)
                    .offset(y: nowY - 8)
            }
        }
    }

    /// Hauteur de `date` dans la colonne, ou nil hors de la plage.
    private func y(of date: Date) -> CGFloat? {
        let calendar = Calendar.current
        guard let start = calendar.date(bySettingHour: firstHour, minute: 0, second: 0, of: date) else { return nil }
        let minutes = date.timeIntervalSince(start) / 60
        guard minutes >= 0, minutes <= Double(lastHour - firstHour) * 60 else { return nil }
        return CGFloat(minutes / 60) * hourHeight
    }
}

/// Ce qui rend un élément d'une grille modifiable : un clic ouvre sa fiche à côté de lui (contour focusRing
/// tant qu'elle est ouverte), on le glisse pour le déplacer, on tire son bord de fin pour l'étirer (en bas
/// dans une colonne, à droite dans la journée à plat). Pendant un geste, contour focusRing et ombre ; pâle
/// s'il vise le passé.
struct EditableBlock<Handle: View, Card: View>: ViewModifier {
    let shape: RoundedRectangle
    var handleEdge = Alignment.bottom
    /// Pendant un geste : vrai si la plage visée est permise.
    let edit: Bool?
    let gesture: AnyGesture<DragGesture.Value>
    let handle: Handle
    @Binding var isOpen: Bool
    /// Le côté où s'ouvre la fiche. macOS en prend un autre si la place manque.
    let cardEdge: Edge
    let card: Card

    func body(content: Content) -> some View {
        content
            .overlay {
                if isOpen || edit == true {
                    shape.strokeBorder(DoneColor.focusRing, lineWidth: 3)
                }
            }
            // Un geste vers un moment interdit (le passé) : l'élément pâlit et ne bougera pas.
            .opacity(edit.map { $0 ? 1 : 0.5 } ?? 1)
            .shadow(color: edit == nil ? .clear : DoneColor.shadowControl, radius: 6, y: 2)
            .contentShape(shape)
            .onTapGesture { isOpen = true }
            .gesture(gesture)
            .overlay(alignment: handleEdge) { handle }
            .popover(isPresented: $isOpen, arrowEdge: cardEdge) { card }
    }
}
