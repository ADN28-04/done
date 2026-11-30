import SwiftData
import SwiftUI

/// Ma journée (⌘1), l'écran d'arrivée, en trois cartes pour peu de charge mentale (maquette validée :
/// `docs/design/mymind/maquettes/ma-journee-simplifiee.html`). La salutation en haut ; à gauche,
/// Maintenant (la prochaine action) puis Aujourd'hui (le plan, les express, une ligne pour les
/// échéances hors plan) ; à droite, la journée heure par heure ; la barre de saisie en bas. La
/// recherche n'apparaît qu'avec ⌘K. Le clavier des listes (↑ ↓, Espace, ↩) parcourt le plan puis les express.
struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(FocusEngine.self) private var engine
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query(sort: \FocusSession.startedAt) private var sessions: [FocusSession]
    @AppStorage(SettingsKey.firstName) private var firstName = ""
    /// ⌘K : la recherche apparaît et prend le focus.
    @Binding var searchRequested: Bool
    let open: (RootView.Screen) -> Void

    @State private var ignoreMeetings = false
    @State private var showPlan = false
    @State private var editing: TodoTask?
    @State private var meetingRequest: MeetingRequest?
    @State private var planDropTarget = false
    /// « + 3 autres » : toutes les express, au lieu des cinq plus anciennes.
    @State private var showAllExpress = false
    /// Augmente quand le plan du jour se boucle : l'éclat au bout de sa barre.
    @State private var planBursts = 0
    /// Créneau cliqué sur la ligne de temps : réunion ou bloc de travail.
    @State private var slotChoice: SlotChoice?
    @State private var blockPick: SlotChoice?
    @State private var openedBlock: WorkBlock?
    @FocusState private var listFocused: Bool
    @State private var selectedID: String?
    @State private var hovered: String?

    private static let spacing: CGFloat = 16
    /// Express montrées avant « + N autres ».
    private static let expressShown = 5

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let now = context.date
            // Pendant un bloc de travail, sa tâche passe en tête, pour au plus ce qui reste du bloc.
            let proposal = WorkBlockPlan.propose(
                store: model.store,
                index: model.index,
                plan: model.planIDs,
                meetings: model.meetingsToday,
                rules: model.rules,
                now: now,
                ignoreMeetings: ignoreMeetings
            )
            let suggestion = proposal.suggestion
            let plan = model.planIDs.compactMap { model.store[$0] }.filter(\.isOpen)
            // Une échéance déjà posée sur la ligne de temps (bloc de travail à venir) n'apparaît pas deux fois.
            let scheduled = model.store.scheduledTaskIDs(at: now)
            let due = DayAgenda.dueOrLate(in: model.index.all, plan: model.planIDs, today: now).filter { !scheduled.contains($0.id) }
            let allExpress = DayAgenda.express(in: model.index.all)
            let express = showAllExpress ? allExpress : Array(allExpress.prefix(Self.expressShown))
            let order = (plan + express).map(\.id)
            VStack(alignment: .leading, spacing: DoneSpace.s20) {
                header(now: now, openTasks: plan.count, express: allExpress.count)
                    // Les résultats de la recherche passent par-dessus les cartes.
                    .zIndex(1)
                GeometryReader { proxy in
                    ScrollView {
                        grid(size: proxy.size, now: now, suggestion: suggestion, plan: plan, express: express, hiddenExpress: allExpress.count - express.count, due: due)
                    }
                    .scrollIndicators(.never)
                    .scrollClipDisabled()
                }
                .focusable()
                .focusEffectDisabled()
                .focused($listFocused)
                .onKeyPress(keys: [.upArrow, .downArrow]) { press in
                    selectedID = ListSelection.step(selectedID, by: press.key == .upArrow ? -1 : 1, in: order)
                    return .handled
                }
                .onKeyPress(.space) {
                    guard let selectedID, let task = model.store[selectedID] else { return .ignored }
                    toggle(task)
                    return .handled
                }
                .onKeyPress(.return) {
                    guard let selectedID, let task = model.store[selectedID] else { return .ignored }
                    editing = task
                    return .handled
                }
                .onChange(of: order) { old, new in
                    selectedID = ListSelection.keep(selectedID, old: old, new: new)
                }
                // Aucune ligne n'est choisie d'office : la première flèche choisit la première (ou la dernière).
                .onChange(of: model.isPlanFinished) { _, finished in
                    if finished { planBursts += 1 }
                }
                // Demandé depuis la barre de menus, fenêtre ouverte ou non.
                .onChange(of: model.planRequested, initial: true) { _, requested in
                    guard requested else { return }
                    model.planRequested = false
                    showPlan = true
                }
                HomeCaptureBar()
            }
            .padding(.horizontal, 36)
            .padding(.top, 30)
            .padding(.bottom, DoneSpace.s20)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        // À l'ouverture, les cartes ont le focus : les raccourcis des listes marchent tout de suite.
        .onAppear {
            listFocused = true
            // La semaine a pu avancer : les réunions récurrentes de la semaine prochaine arrivent.
            model.refreshMeetingSeries()
        }
        .sheet(isPresented: $showPlan) {
            PlanSheet()
                .environment(model)
        }
        .sheet(item: $editing) { task in
            TaskEditorSheet(taskID: task.id)
                .environment(model)
        }
        .sheet(item: $meetingRequest) { request in
            MeetingSheet(meeting: request.meeting, start: request.start, end: request.end, title: request.title)
                .environment(model)
        }
        .slotChoice($slotChoice) { start in
            meetingRequest = MeetingRequest(start: start, end: start.addingTimeInterval(3600))
        } pickTask: { start in
            blockPick = SlotChoice(start: start)
        }
        .sheet(item: $blockPick) { pick in
            TaskPickerView(title: "Bloquer du temps pour une tâche") { task in
                model.addWorkBlock(taskID: task.id, start: pick.start)
            }
            .environment(model)
        }
        .sheet(item: $openedBlock) { block in
            WorkBlockSheet(blockID: block.id)
                .environment(model)
        }
    }

    // MARK: En-tête

    private func header(now: Date, openTasks: Int, express: Int) -> some View {
        let calendar = Calendar.current
        let meetings = model.meetingsToday
        let noon = calendar.date(bySettingHour: 12, minute: 0, second: 0, of: now) ?? now
        let facts = DaySummary.Facts(
            absence: model.absence(on: now)?.title,
            openTasks: openTasks,
            express: express,
            hasPlan: model.todayPlan != nil,
            planFinished: model.isPlanFinished,
            meetingsLeft: meetings.filter { $0.end > now }.count,
            afternoonFree: calendar.component(.hour, from: now) < 12 && !meetings.contains { $0.end > noon }
        )
        let name = DaySummary.firstName(setting: firstName, fullName: NSFullUserName())
        let context = DayGreeting.Context(
            lastOpen: model.previousOpen,
            absence: model.absence(on: now) != nil,
            backFromLeave: previousWorkday(before: now).map { model.absence(on: $0) != nil } ?? false,
            meetings: meetings.count,
            planFinished: model.isPlanFinished
        )
        let salutation = DayGreeting.salutation(
            at: now,
            context: context,
            previous: model.greetingMemory.avoid(today: Format.dayKey(now)),
            name: name
        )
        return HStack(alignment: .top, spacing: DoneSpace.s16) {
            Greeting(
                date: now,
                salutation: salutation,
                summary: DaySummary.sentence(DaySummary.sentence(facts, at: now), after: salutation)
            )
            // Retenue pour ne pas la répéter demain.
            .task(id: salutation) { model.rememberGreeting(salutation, on: now) }
            Spacer(minLength: DoneSpace.s16)
            // Rien tant qu'on ne cherche pas : ⌘K fait apparaître la recherche.
            GlobalSearchBox(focusRequest: $searchRequested, hidesWhenIdle: true)
        }
    }

    /// Le jour ouvré d'avant : la veille, ou le vendredi un lundi.
    private func previousWorkday(before date: Date) -> Date? {
        let calendar = Calendar.current
        var day = calendar.startOfDay(for: date)
        for _ in 0..<7 {
            guard let previous = calendar.date(byAdding: .day, value: -1, to: day) else { return nil }
            day = previous
            if (2...6).contains(calendar.component(.weekday, from: day)) { return day }
        }
        return nil
    }

    // MARK: Grille

    /// À gauche, Maintenant (à sa hauteur) puis Aujourd'hui (le reste, qui défile) ; à droite, la
    /// journée sur toute la hauteur. Colonnes 1,55 / 1.
    private func grid(size: CGSize, now: Date, suggestion: Suggestion, plan: [TodoTask], express: [TodoTask], hiddenExpress: Int, due: [TodoTask]) -> some View {
        let spacing = Self.spacing
        let right = max((size.width - spacing) / 2.55, 320)
        let height = max(size.height, 460)
        return HStack(alignment: .top, spacing: spacing) {
            VStack(spacing: spacing) {
                nextActionCard(suggestion: suggestion, now: now)
                    .fixedSize(horizontal: false, vertical: true)
                todayCard(plan: plan, express: express, hiddenExpress: hiddenExpress, due: due, now: now)
                    .frame(maxHeight: .infinity)
            }
            .frame(maxWidth: .infinity)
            timelineCard(now: now, suggestion: suggestion)
                .frame(width: right)
        }
        .frame(height: height)
    }

    // MARK: 1. Prochaine action

    private func nextActionCard(suggestion: Suggestion, now: Date) -> some View {
        let proposal = WorkBlockPlan.propose(
            store: model.store,
            index: model.index,
            plan: model.planIDs,
            meetings: model.meetingsToday,
            rules: model.rules,
            now: now,
            ignoreMeetings: ignoreMeetings
        )
        return NextActionCard(
            suggestion: suggestion,
            now: now,
            blockEnd: proposal.blockEnd,
            ignoreMeetings: $ignoreMeetings,
            openPlan: { showPlan = true },
            openInbox: { open(.lists(.inbox)) }
        )
    }

    /// Lance la prochaine action proposée, ou la pause due avant de changer de tâche.
    private func startNext(_ suggestion: Suggestion, now: Date) {
        engine.start(suggestion, now: now)
    }

    // MARK: 2. Ligne de temps

    private func timelineCard(now: Date, suggestion: Suggestion) -> some View {
        let hour = Calendar.current.component(.hour, from: now)
        // De l'heure courante moins une jusqu'à 19:00 (ou un peu plus tard le soir).
        let first = min(max(hour - 1, 0), 21)
        let last = min(max(DayTimeline.lastHour, first + 2), 23)
        let hourHeight: CGFloat = 40
        return WidgetCard(title: "Ma journée", link: "Calendrier", onLink: { open(.calendar) }) {
            ScrollView {
                HStack(alignment: .top, spacing: 0) {
                    HourLabels(hourHeight: hourHeight, firstHour: first, lastHour: last, now: now)
                        .frame(width: 46)
                    DayTimeline(
                        day: now,
                        now: now,
                        hourHeight: hourHeight,
                        sessions: sessions,
                        firstHour: first,
                        lastHour: last,
                        showsFreeSlots: true,
                        onFreeSlot: suggestion.status == .ready ? { _ in startNext(suggestion, now: now) } : nil,
                        onWorkBlock: { openedBlock = $0 }
                    ) { meeting in
                        meetingRequest = MeetingRequest(meeting: meeting)
                    } onSlot: { start in
                        slotChoice = SlotChoice(start: start)
                    }
                    .frame(maxWidth: .infinity)
                    .overlay(alignment: .leading) {
                        Rectangle().fill(DoneColor.borderSubtle).frame(width: 1)
                    }
                }
                .frame(height: hourHeight * CGFloat(last - first))
                .padding(.vertical, DoneSpace.s8)
            }
            .scrollIndicators(.never)
        }
    }

    // MARK: 3. Aujourd'hui

    /// Le plan du jour (sa barre, ses tâches sans puces), puis les express, puis une ligne pour les
    /// échéances hors plan, qui ouvre le Plan du jour.
    private func todayCard(plan: [TodoTask], express: [TodoTask], hiddenExpress: Int, due: [TodoTask], now: Date) -> some View {
        let doneTasks = (model.todayPlan?.doneIDs ?? []).compactMap { model.store[$0] }.filter { !$0.isOpen }
        let total = doneTasks.count + plan.count
        return WidgetCard(title: "Aujourd'hui", link: total == 0 ? "Choisir le plan" : "Modifier le plan", onLink: { showPlan = true }) {
            VStack(alignment: .leading, spacing: DoneSpace.s12) {
                if total > 0 {
                    // La barre avance à chaque tâche cochée ; quand elle se remplit, un petit éclat à son bout.
                    // Le compte à droite dit ce qu'elle mesure, même vide.
                    HStack(spacing: DoneSpace.s12) {
                        ProgressBar(fraction: Double(doneTasks.count) / Double(total))
                            .animation(DoneMotion.motion(DoneMotion.arrive, reduced: reduceMotion), value: doneTasks.count)
                            .overlay(alignment: .trailing) {
                                SunBurst(count: planBursts, distance: 18, scale: 0.55)
                            }
                        Text("\(doneTasks.count) sur \(total)")
                            .doneText(.numericS)
                            .foregroundStyle(DoneColor.textSecondary)
                            .fixedSize()
                            .accessibilityLabel("\(doneTasks.count) tâches faites sur \(total)")
                    }
                }
                if plan.isEmpty, model.isPlanFinished {
                    NoticeBox(text: "Plan du jour terminé. Tout ce qui était prévu est fait.", tone: .success)
                }
                if total == 0 {
                    emptyLine("Pas encore de plan : choisis les tâches du jour.")
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: DoneSpace.s2) {
                        ForEach(doneTasks) { task in
                            doneRow(task)
                        }
                        ForEach(Array(plan.enumerated()), id: \.element.id) { index, task in
                            row(task, number: index + 1)
                                // Glissée sur la ligne de temps, elle y prend un bloc de travail.
                                .draggable(task.id)
                        }
                        if !express.isEmpty {
                            expressSection(express, hidden: hiddenExpress, now: now)
                        }
                    }
                    .animation(DoneMotion.motion(DoneMotion.travel, reduced: reduceMotion), value: plan.map(\.id) + doneTasks.map(\.id) + express.map(\.id))
                }
                .scrollIndicators(.never)
                if !due.isEmpty {
                    outsidePlanLine(due, now: now)
                }
            }
        }
        .overlay {
            RoundedRectangle(cornerRadius: DoneRadius.lg, style: .continuous)
                .strokeBorder(DoneColor.focusRing, lineWidth: planDropTarget ? 2 : 0)
        }
        // Une tâche glissée depuis une liste rejoint le plan (jamais une express).
        .dropDestination(for: String.self) { ids, _ in
            ids.forEach { model.addToPlan($0) }
            return !ids.isEmpty
        } isTargeted: { planDropTarget = $0 }
    }

    /// Les express, sous le plan : un éclair braise, « moins de 5 min, sans minuteur », leur nombre ;
    /// une ligne par express, la plus ancienne d'abord, « depuis 3 j » quand elle traîne.
    private func expressSection(_ express: [TodoTask], hidden: Int, now: Date) -> some View {
        VStack(alignment: .leading, spacing: DoneSpace.s2) {
            Hairline()
                .padding(.vertical, DoneSpace.s8)
            HStack(spacing: DoneSpace.s6) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(DoneColor.accent)
                Eyebrow(text: "Express")
                Text("moins de 5 min, sans minuteur")
                    .doneText(.caption)
                    .foregroundStyle(DoneColor.textSecondary)
                Spacer(minLength: DoneSpace.s8)
                Text("\(express.count + hidden)")
                    .doneText(.numericS)
                    .foregroundStyle(DoneColor.textSecondary)
            }
            .padding(.horizontal, DoneSpace.s2)
            .padding(.bottom, DoneSpace.s4)
            ForEach(express) { task in
                expressRow(task, now: now)
            }
            if hidden > 0 {
                Button("+ \(hidden) autre\(hidden > 1 ? "s" : "")") { showAllExpress = true }
                    .buttonStyle(DoneButtonStyle(kind: .plain, compact: true))
                    .padding(.leading, 30)
            } else if showAllExpress && express.count > Self.expressShown {
                Button("Moins") { showAllExpress = false }
                    .buttonStyle(DoneButtonStyle(kind: .plain, compact: true))
                    .padding(.leading, 30)
            }
        }
    }

    /// Une express : la case, le titre, son ancienneté si elle traîne. Un clic ouvre sa fiche.
    private func expressRow(_ task: TodoTask, now: Date) -> some View {
        let finishing = model.finishing.contains(task.id)
        return HStack(spacing: DoneSpace.s12) {
            TaskCheckbox(isDone: finishing, bursts: true) { toggle(task) }
            TaskTitle(title: task.title, isFinishing: finishing, style: .body)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let age = DayAgenda.expressAge(task, now: now) {
                Text(age)
                    .doneText(.numericS)
                    .foregroundStyle(DoneColor.textSecondary)
                    .fixedSize()
            }
        }
        .padding(.horizontal, DoneSpace.s12)
        .padding(.vertical, DoneSpace.s6)
        .frame(minHeight: 34)
        .background(rowBackground(task.id), in: RoundedRectangle(cornerRadius: DoneRadius.md, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture {
            selectedID = task.id
            listFocused = true
            editing = task
        }
        .onHover { inside in
            if inside {
                hovered = task.id
            } else if hovered == task.id {
                hovered = nil
            }
        }
        .zIndex(finishing ? 1 : 0)
        .transition(taskRowTransition(reduced: reduceMotion))
    }

    /// « Hors plan : 2 échéances aujourd'hui et 1 en retard », et « Voir », qui ouvre le Plan du jour.
    private func outsidePlanLine(_ due: [TodoTask], now: Date) -> some View {
        let late = due.filter { $0.due.map { Format.isOverdue($0, now: now) } ?? false }.count
        let today = due.count - late
        var parts: [String] = []
        if today > 0 { parts.append("\(today) échéance\(today > 1 ? "s" : "") aujourd'hui") }
        if late > 0 { parts.append("\(late) en retard") }
        return VStack(spacing: DoneSpace.s8) {
            Hairline()
            HStack(spacing: DoneSpace.s8) {
                Image(systemName: "calendar")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(DoneColor.textSecondary)
                Text("Hors plan : " + parts.joined(separator: " et "))
                    .doneText(.caption)
                    .foregroundStyle(DoneColor.textSecondary)
                    .lineLimit(1)
                Spacer(minLength: DoneSpace.s8)
                Button("Voir") { showPlan = true }
                    .buttonStyle(.plain)
                    .font(.sans(12, .semibold))
                    .foregroundStyle(DoneColor.stateActiveText)
                    .help("Ouvrir le Plan du jour")
            }
        }
    }

    private func doneRow(_ task: TodoTask) -> some View {
        HStack(spacing: DoneSpace.s12) {
            TaskCheckbox(isDone: true) { model.reopen(task) }
            TaskTitle(title: task.title, isFinishing: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            StateChip(kind: .doneToday, title: "Fait")
        }
        .padding(.horizontal, DoneSpace.s12)
        .frame(minHeight: 40)
    }

    // MARK: Lignes

    private func row(_ task: TodoTask, number: Int? = nil) -> some View {
        let finishing = model.finishing.contains(task.id)
        // Deux étages : le titre sur toute la largeur de la carte, puis sa liste. La case et le numéro
        // restent sur la première ligne du titre.
        return HStack(alignment: .top, spacing: DoneSpace.s12) {
            TaskCheckbox(isDone: finishing, bursts: true) { toggle(task) }
                .frame(height: 20)
            if let number {
                NumberTile(position: number)
                    .frame(height: 20)
            }
            // Sans puces : dans le plan, l'ordre et le titre suffisent.
            TaskRowContent(task: task, isFinishing: finishing, stacked: true, showsChips: false)
        }
        .padding(.horizontal, DoneSpace.s12)
        .padding(.vertical, DoneSpace.s8)
        .frame(minHeight: 48)
        .background(rowBackground(task.id), in: RoundedRectangle(cornerRadius: DoneRadius.md, style: .continuous))
        .contentShape(Rectangle())
        .onTapGesture {
            selectedID = task.id
            listFocused = true
            editing = task
        }
        .onHover { inside in
            if inside {
                hovered = task.id
            } else if hovered == task.id {
                hovered = nil
            }
        }
        // Les pétales passent par-dessus les lignes voisines.
        .zIndex(finishing ? 1 : 0)
        .transition(taskRowTransition(reduced: reduceMotion))
    }

    /// Ligne choisie au clavier en surface.selected, survol en surface.hover.
    private func rowBackground(_ id: String) -> Color {
        if listFocused, selectedID == id { return DoneColor.surfaceSelected }
        return hovered == id ? DoneColor.surfaceHover : Color.clear
    }

    /// Cocher laisse une seconde à la ligne pour le montrer ; recliquer pendant ce temps annule.
    private func toggle(_ task: TodoTask) {
        if model.finishing.contains(task.id) {
            model.cancelFinishing(task.id)
        } else {
            model.completeSoon(task)
        }
    }

    private func emptyLine(_ text: String) -> some View {
        Text(text)
            .doneText(.callout)
            .foregroundStyle(DoneColor.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: Carte widget

/// Carte widget de Ma journée : étiquette à gauche (avec un accessoire éventuel), lien à droite en
/// stateActiveText qui ouvre l'écran complet, puis le contenu. Marges 22 × 20, rayon lg, shadowCard.
struct WidgetCard<Accessory: View, Content: View>: View {
    let title: String
    var link: String?
    var onLink: () -> Void = {}
    @ViewBuilder let accessory: Accessory
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: DoneSpace.s12) {
            HStack(spacing: DoneSpace.s8) {
                Eyebrow(text: title)
                accessory
                Spacer(minLength: DoneSpace.s8)
                if let link {
                    Button(link, action: onLink)
                        .buttonStyle(.plain)
                        .font(.sans(12, .semibold))
                        .foregroundStyle(DoneColor.stateActiveText)
                }
            }
            .frame(minHeight: 22)
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(.horizontal, 22)
        .padding(.vertical, DoneSpace.s20)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .doneCard()
    }
}

extension WidgetCard where Accessory == EmptyView {
    init(title: String, link: String? = nil, onLink: @escaping () -> Void = {}, @ViewBuilder content: () -> Content) {
        self.title = title
        self.link = link
        self.onLink = onLink
        self.accessory = EmptyView()
        self.content = content()
    }
}

// MARK: Prochaine action

/// Carte « Maintenant » : l'étape proposée en displayL, sa tâche, l'anneau de la durée
/// (un clic la change), « Lancer le focus », « Découper… », et le temps libre avant la prochaine
/// réunion. Selon la journée : bilan du soir, jour de congé, pas de plan, plan terminé ou bloqué,
/// pas le temps avant une réunion.
private struct NextActionCard: View {
    @Environment(AppModel.self) private var model
    @Environment(FocusEngine.self) private var engine
    let suggestion: Suggestion
    let now: Date
    /// Fin du bloc de travail en cours, quand la proposition en vient.
    let blockEnd: Date?
    @Binding var ignoreMeetings: Bool
    let openPlan: () -> Void
    let openInbox: () -> Void

    @State private var customMinutes: MinutesOverride?
    @State private var showDurations = false
    @State private var showPicker = false
    @State private var breakdownTask: TodoTask?
    @State private var showReview = false
    /// « Plus tard » sur le bilan du soir : la prochaine action revient jusqu'à la prochaine ouverture.
    @State private var reviewLater = false
    /// Jour d'absence : on peut quand même demander une tâche.
    @State private var workAnyway = false

    private struct MinutesOverride {
        let taskID: String
        let minutes: Int
    }

    var body: some View {
        Group {
            if model.isReviewDue && !reviewLater {
                review
            } else if let absence = model.absence(on: now), !workAnyway {
                absent(absence)
            } else {
                switch suggestion.status {
                case .ready:
                    ready
                case .planEmpty:
                    planEmpty
                case .allBlocked:
                    allBlocked
                case .noTimeBeforeMeeting:
                    noTime
                }
            }
        }
        .sheet(isPresented: $showPicker) {
            TaskPickerView(title: "Changer de tâche") { model.putFirst($0.id) }
                .environment(model)
        }
        .sheet(item: $breakdownTask) { task in
            BreakdownSheet(task: task)
                .environment(model)
        }
        .sheet(isPresented: $showReview) {
            ReviewSheet()
                .environment(model)
                .modelContext(model.context)
        }
    }

    // MARK: Prête

    @ViewBuilder
    private var ready: some View {
        if let action = suggestion.action, let root = suggestion.planTask {
            let minutes = customMinutes.flatMap { $0.taskID == action.id ? $0.minutes : nil } ?? suggestion.minutes
            let pause = engine.needsBreak(before: root, now: now) ? engine.breakDue?.remainingMinutes(now: now) : nil
            WidgetCard(title: "Maintenant") {
                positionChip
            } content: {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .top, spacing: DoneSpace.s16) {
                        VStack(alignment: .leading, spacing: DoneSpace.s8) {
                            Text(action.title)
                                .doneText(.displayL)
                                .foregroundStyle(DoneColor.textPrimary)
                                .lineLimit(3)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(contextLine(action: action, root: root))
                                .doneText(.callout)
                                .foregroundStyle(DoneColor.textSecondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        durationRing(minutes: minutes, action: action, root: root)
                    }
                    if let resume = model.resumeNote(for: action.id) {
                        Text("Où tu en étais : \(resume.text)")
                            .doneText(.callout)
                            .foregroundStyle(DoneColor.textSecondary)
                            .lineLimit(2)
                            .padding(.top, DoneSpace.s8)
                    }
                    if let note = suggestion.note {
                        Text(note)
                            .doneText(.callout)
                            .foregroundStyle(DoneColor.stateActiveText)
                            .lineLimit(2)
                            .padding(.top, DoneSpace.s8)
                    }
                    Spacer(minLength: DoneSpace.s12)
                    if let pause {
                        Text("Tu changes de tâche : \(pause) min de pause d'abord.")
                            .doneText(.callout)
                            .foregroundStyle(DoneColor.stateActiveText)
                            .padding(.bottom, DoneSpace.s8)
                    }
                    HStack(alignment: .bottom, spacing: DoneSpace.s8) {
                        if let pause {
                            Button("Démarrer la pause · \(pause) min") {
                                engine.takeBreak(minutes: pause, mandatory: true)
                            }
                            .buttonStyle(DoneButtonStyle(kind: .primary))
                        } else {
                            Button {
                                engine.start(action: action, root: root, minutes: minutes)
                            } label: {
                                Label("Lancer le focus", systemImage: "play.fill")
                            }
                            .buttonStyle(DoneButtonStyle(kind: .primary))
                        }
                        if Planner.canBreakDown(action: action, root: root) {
                            Button("Découper…") { breakdownTask = action }
                                .buttonStyle(DoneButtonStyle())
                                .help(Planner.needsBreakdown(action: action, root: root, in: model.index)
                                    ? "Cette tâche n'a pas encore de sous-tâche"
                                    : "Ajouter une étape plus petite sous cette action")
                        }
                        // Deux boutons ronds à icône, nommés au survol : changer de tâche, passer.
                        Button { showPicker = true } label: {
                            Image(systemName: "arrow.left.arrow.right")
                        }
                        .buttonStyle(DoneIconButtonStyle())
                        .help("Changer de tâche…")
                        .accessibilityLabel("Changer de tâche")
                        if suggestion.position > 0 {
                            Button { model.skip(root.id) } label: {
                                Image(systemName: "forward.end")
                            }
                            .buttonStyle(DoneIconButtonStyle())
                            .help("Passer : la mettre en fin de plan")
                            .accessibilityLabel("Passer, la mettre en fin de plan")
                        }
                        Spacer(minLength: DoneSpace.s8)
                        freeTime
                    }
                }
            }
        }
    }

    /// « • Tâche 1 sur 3 », « Hors plan », ou « Bloc jusqu'à 15:00 », en accentText sur accentTint.
    private var positionChip: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(DoneColor.accent)
                .frame(width: 5, height: 5)
            Text(positionText)
        }
        .font(.sans(12, .semibold))
        .foregroundStyle(DoneColor.accentText)
        .padding(.horizontal, DoneSpace.s8)
        .frame(height: 22)
        .background(DoneColor.accentTint, in: Capsule(style: .continuous))
        .fixedSize()
    }

    private var positionText: String {
        if let blockEnd { return "Bloc jusqu'à \(Format.time(blockEnd))" }
        return suggestion.position > 0 ? "Tâche \(suggestion.position) sur \(suggestion.planCount)" : "Hors plan"
    }

    /// La tâche de l'étape et sa place (« étape 2 sur 5 »), ou la liste de la tâche.
    private func contextLine(action: TodoTask, root: TodoTask) -> String {
        model.actionContext(action, root: root)
    }

    /// Anneau de 86 en braise, la durée au centre ; un clic propose une autre durée.
    private func durationRing(minutes: Int, action: TodoTask, root: TodoTask) -> some View {
        let kind = action.kind == .normal ? root.kind : action.kind
        return Button {
            showDurations = true
        } label: {
            ZStack {
                ProgressRing(fraction: 1, color: DoneColor.pomodoroFocus, lineWidth: 6)
                VStack(spacing: 0) {
                    Text("\(minutes):00")
                        .font(.sans(19, .semibold).monospacedDigit())
                        .foregroundStyle(DoneColor.textPrimary)
                    Text(kind == .normal ? "Session" : kind.label)
                        .doneText(.caption)
                        .foregroundStyle(DoneColor.textSecondary)
                }
            }
            .frame(width: 86, height: 86)
            .contentShape(Circle())
        }
        .buttonStyle(DonePressStyle(scale: 0.96))
        .help("Changer la durée")
        .popover(isPresented: $showDurations, arrowEdge: .bottom) {
            VStack(alignment: .leading, spacing: DoneSpace.s2) {
                ForEach(Self.durationOptions(including: minutes), id: \.self) { value in
                    Button {
                        customMinutes = MinutesOverride(taskID: action.id, minutes: value)
                        showDurations = false
                    } label: {
                        Text("\(value) min")
                            .font(value == minutes ? .sans(13, .bold) : .done(.body))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(DoneButtonStyle(kind: .plain, fullWidth: true, compact: true))
                }
            }
            .padding(DoneSpace.s8)
            .frame(width: 120)
        }
    }

    private static func durationOptions(including minutes: Int) -> [Int] {
        Array(Set([5, 10, 15, 20, 25, 30, 40, 45, 50, 60, 75, 90, minutes])).sorted()
    }

    /// « Avant 14:00 · 1 h 20 de libre », ou la réunion en cours.
    @ViewBuilder
    private var freeTime: some View {
        let meetings = model.meetingsToday
        if let ongoing = meetings.first(where: { $0.contains(now) }) {
            VStack(alignment: .trailing, spacing: 0) {
                Text("En réunion")
                    .doneText(.caption)
                    .foregroundStyle(DoneColor.textSecondary)
                Text("jusqu'à \(Format.time(ongoing.end))")
                    .font(.sans(13, .semibold))
                    .foregroundStyle(DoneColor.textPrimary)
            }
        } else if let next = meetings.first(where: { $0.start > now }) {
            VStack(alignment: .trailing, spacing: 0) {
                Text("Avant \(Format.time(next.start))")
                    .doneText(.caption)
                    .foregroundStyle(DoneColor.textSecondary)
                (Text(Format.minutes(next.start.timeIntervalSince(now) / 60))
                    .font(.sans(13, .bold))
                    .foregroundStyle(DoneColor.textPrimary)
                    + Text(" de libre")
                    .font(.done(.callout))
                    .foregroundStyle(DoneColor.textSecondary))
            }
            .help("Prochaine réunion : \(next.title)")
        }
    }

    // MARK: Autres états

    private var review: some View {
        WidgetCard(title: "Bilan du soir") {
            message(
                "C'est l'heure du bilan du soir",
                "Regarde ce qui est fait, choisis ce qui revient demain."
            ) {
                Button("Faire le bilan") { showReview = true }
                    .buttonStyle(DoneButtonStyle(kind: .primary))
                Button("Plus tard") { reviewLater = true }
                    .buttonStyle(DoneButtonStyle(kind: .plain))
            }
        }
    }

    private func absent(_ absence: Absence) -> some View {
        WidgetCard(title: "Maintenant") {
            message("Jour de congé", "\(absence.title). Done ne propose rien aujourd'hui.") {
                Button("Travailler quand même") { workAnyway = true }
                    .buttonStyle(DoneButtonStyle())
            }
        }
    }

    @ViewBuilder
    private var planEmpty: some View {
        if model.isPlanFinished {
            WidgetCard(title: "Maintenant") {
                message("Plan du jour terminé", "Tout ce qui était prévu est fait.") {
                    Button("Ajouter au plan", action: openPlan)
                        .buttonStyle(DoneButtonStyle())
                }
            }
        } else if model.index.all.isEmpty {
            WidgetCard(title: "Maintenant") {
                message("Ta liste est vide", "Note ce que tu as à faire dans la barre du bas, ou avec ⌘N, puis choisis par quoi commencer.") {
                    Button("Ouvrir l'Inbox", action: openInbox)
                        .buttonStyle(DoneButtonStyle())
                }
            }
        } else {
            WidgetCard(title: "Maintenant") {
                message(
                    "Pas encore de plan pour aujourd'hui",
                    "Choisis tes \(model.rules.planSize) tâches les plus importantes. Ça prend moins de deux minutes."
                ) {
                    Button("Préparer le plan", action: openPlan)
                        .buttonStyle(DoneButtonStyle(kind: .primary))
                }
            }
        }
    }

    private var allBlocked: some View {
        let count = model.planIDs.compactMap { model.index[$0] }.count
        return WidgetCard(title: "Maintenant") {
            message(
                "Ton plan est bloqué pour l'instant",
                count > 1 ? "Aucune des \(count) tâches ne peut avancer pour l'instant." : "Cette tâche ne peut pas avancer pour l'instant."
            ) {
                Button("Revoir le plan", action: openPlan)
                    .buttonStyle(DoneButtonStyle(kind: .primary))
                Button("Faire une pause") { engine.takeBreak(minutes: model.rules.shortBreakMinutes) }
                    .buttonStyle(DoneButtonStyle())
            }
        }
    }

    private var noTime: some View {
        let available = suggestion.minutesBeforeMeeting ?? 0
        let title = suggestion.nextMeeting.map { "\($0.title) à \(Format.time($0.start))" } ?? "Réunion à venir"
        return WidgetCard(title: "Maintenant") {
            message(title, "Il reste \(Format.minutes(Double(available))). Aucune tâche du plan ne tient dans ce temps.") {
                if let preparation = suggestion.preparation {
                    Button(preparation.title) {
                        engine.start(action: preparation, root: model.index.root(of: preparation), minutes: max(5, available))
                    }
                    .buttonStyle(DoneButtonStyle(kind: .primary))
                }
                Button("Faire une pause") { engine.takeBreak(minutes: max(1, available)) }
                    .buttonStyle(DoneButtonStyle())
                Button("Ignorer la réunion") { ignoreMeetings = true }
                    .buttonStyle(DoneButtonStyle(kind: .plain))
            }
        }
    }

    /// Un état sans action proposée : un titre, une phrase, des boutons en bas.
    private func message<Actions: View>(_ title: String, _ text: String, @ViewBuilder actions: () -> Actions) -> some View {
        VStack(alignment: .leading, spacing: DoneSpace.s8) {
            Text(title)
                .doneText(.displayM)
                .foregroundStyle(DoneColor.textPrimary)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
            Text(text)
                .doneText(.callout)
                .foregroundStyle(DoneColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: DoneSpace.s12)
            HStack(spacing: DoneSpace.s8) {
                actions()
            }
        }
    }
}

// MARK: Feuille du plan

/// « Modifier » du plan du jour : l'écran Plan du jour, en feuille.
private struct PlanSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        PlanView(onValidate: { dismiss() }, onClose: { dismiss() })
            .frame(width: 1000, height: 680)
            .background(DoneColor.bgCanvas)
    }
}
