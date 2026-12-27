import SwiftData
import SwiftUI

/// Ma journée (⌘1), l'écran d'arrivée, en une page : la prochaine action et son minuteur (`NextAction`),
/// posés sur le fond ; la journée à plat (`DayStrip`) ; le plan du jour à côté des express. La salutation
/// et la phrase du jour sont dans la barre d'outils, la barre de saisie flotte en bas.
///
/// Une session de focus reste dans cette page : la tête change d'état, le reste continue de vivre. À la
/// fin, la carte de fin de pomodoro se pose par-dessus. Le clavier des listes (↑ ↓, Espace, ↩) parcourt le
/// plan puis les express ; sans ligne choisie, Espace met la session en pause ou la reprend.
struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(FocusEngine.self) private var engine
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query(sort: \FocusSession.startedAt) private var sessions: [FocusSession]
    @AppStorage(SettingsKey.firstName) private var firstName = ""
    let open: (RootView.Screen) -> Void

    @State private var ignoreMeetings = false
    @State private var showPlan = false
    @State private var showBlocked = false
    @State private var editing: TodoTask?
    @State private var meetingRequest: MeetingRequest?
    @State private var planDropTarget = false
    /// Le jour montré par la journée à plat : -1 hier, 0 aujourd'hui, 1 demain.
    @State private var dayOffset = 0
    /// « + 3 autres » : toutes les express, au lieu des cinq plus anciennes.
    @State private var showAllExpress = false
    /// Augmente quand le plan du jour se boucle : le grand éclat autour de l'anneau.
    @State private var planBursts = 0
    /// Créneau cliqué dans la journée : réunion ou bloc de travail.
    @State private var slotChoice: SlotChoice?
    @State private var blockPick: SlotChoice?
    @State private var openedBlock: WorkBlock?
    /// Le curseur est dans la barre de saisie : Entrée et ⌘ Entrée sont à elle.
    @State private var isCapturing = false
    /// La carte de fin est posée sur la page.
    @State private var showOutcome = false
    /// La phase d'avant, pour savoir si le minuteur vient de sonner sous nos yeux.
    @State private var lastPhase: FocusEngine.Phase?
    /// Moins de 900 de large : le plan et les express passent l'un sous l'autre.
    @State private var isNarrow = false
    @FocusState private var listFocused: Bool
    @State private var selectedID: String?
    @State private var hovered: String?

    /// Express montrées avant « + N autres ».
    private static let expressShown = 5

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            page(now: context.date)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .overlay {
            // Fin du minuteur, ou tâche cochée : la carte se pose par-dessus la page, sans la remplacer.
            if showOutcome, engine.phase == .awaitingOutcome {
                OutcomeView(isCapturing: isCapturing) { showBlocked = true }
            }
        }
        // Le minuteur vient de sonner : l'anneau de la page finit de se fermer, puis la carte monte. Une tâche
        // cochée d'un clic, ou un retour sur Ma journée, la montre tout de suite.
        .task(id: engine.phase) {
            let wasFocusing = lastPhase == .focusing
            lastPhase = engine.phase
            showOutcome = false
            guard engine.phase == .awaitingOutcome else { return }
            if wasFocusing, engine.checkedAction == nil, !reduceMotion {
                try? await Task.sleep(for: .seconds(DoneMotion.celebrate))
                guard !Task.isCancelled else { return }
            }
            showOutcome = true
        }
        // À l'ouverture, les listes ont le focus : leurs raccourcis marchent tout de suite.
        .onAppear {
            listFocused = true
            // La semaine a pu avancer : les réunions récurrentes de la semaine prochaine arrivent.
            model.refreshMeetingSeries()
        }
        .sheet(isPresented: $showPlan) {
            PlanSheet()
                .environment(model)
        }
        // Tenue ici : si le minuteur sonne pendant qu'on écrit la raison, la feuille reste ouverte.
        .sheet(isPresented: $showBlocked) {
            BlockedSheet()
                .environment(model)
                .environment(engine)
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

    // MARK: Page

    private func page(now: Date) -> some View {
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
        let plan = model.planIDs.compactMap { model.store[$0] }.filter(\.isOpen)
        // Une échéance déjà posée dans la journée (bloc de travail à venir) n'apparaît pas deux fois.
        let scheduled = model.store.scheduledTaskIDs(at: now)
        let due = DayAgenda.dueOrLate(in: model.index.all, plan: model.planIDs, today: now).filter { !scheduled.contains($0.id) }
        let allExpress = DayAgenda.express(in: model.index.all)
        let express = showAllExpress ? allExpress : Array(allExpress.prefix(Self.expressShown))
        let order = (plan + express).map(\.id)
        let greeting = salutation(at: now)
        return ScrollView {
            VStack(alignment: .leading, spacing: DoneSpace.s16) {
                NextAction(
                    suggestion: proposal.suggestion,
                    now: now,
                    blockEnd: proposal.blockEnd,
                    planBursts: planBursts,
                    isCapturing: isCapturing,
                    ignoreMeetings: $ignoreMeetings,
                    openPlan: { showPlan = true },
                    openInbox: { open(.lists(.inbox)) },
                    onBlocked: { showBlocked = true }
                )
                // Le clavier des listes s'arrête ici : dans la tête, une espace ou Entrée va à la note de reprise.
                VStack(alignment: .leading, spacing: DoneSpace.s16) {
                    dayCard(now: now)
                    groups(plan: plan, express: express, hiddenExpress: allExpress.count - express.count, due: due, next: proposal.suggestion.planTask?.id, now: now)
                }
                .focusable()
                .focusEffectDisabled()
                .focused($listFocused)
                .onKeyPress(keys: [.upArrow, .downArrow]) { press in
                    selectedID = ListSelection.step(selectedID, by: press.key == .upArrow ? -1 : 1, in: order)
                    return .handled
                }
                .onKeyPress(.space) {
                    if let selectedID, let task = model.store[selectedID] {
                        toggle(task)
                        return .handled
                    }
                    return togglePause()
                }
                .onKeyPress(.return) {
                    // La carte de fin de pomodoro prend Entrée pour son bouton.
                    guard engine.phase != .awaitingOutcome, let selectedID, let task = model.store[selectedID] else { return .ignored }
                    editing = task
                    return .handled
                }
                .onChange(of: order) { old, new in
                    // Aucune ligne n'est choisie d'office : la première flèche choisit la première (ou la dernière).
                    selectedID = ListSelection.keep(selectedID, old: old, new: new)
                }
            }
            .padding(.leading, 40)
            .padding(.trailing, 28)
            .padding(.top, DoneSpace.s12)
            .padding(.bottom, DoneSpace.s16)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .scrollIndicators(.never)
        .onGeometryChange(for: Bool.self) { $0.size.width < 900 } action: { isNarrow = $0 }
        .onChange(of: model.isPlanFinished) { _, finished in
            if finished { planBursts += 1 }
        }
        // La note de reprise disparaît avec l'interruption : le clavier revient aux listes.
        .onChange(of: engine.phase) {
            if !isCapturing { listFocused = true }
        }
        // Demandé depuis la barre de menus, fenêtre ouverte ou non.
        .onChange(of: model.planRequested, initial: true) { _, requested in
            guard requested else { return }
            model.planRequested = false
            showPlan = true
        }
        // La saisie flotte au bas de la page, qui défile dessous.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HomeCaptureBar { isCapturing = $0 }
                .padding(.horizontal, 28)
                .padding(.bottom, 18)
                .frame(maxWidth: .infinity)
        }
        .navigationTitle(DaySummary.title(greeting))
        .navigationSubtitle(DaySummary.subtitle(summary(now: now, openTasks: plan.count, express: allExpress.count)))
        // Retenue pour ne pas la répéter demain.
        .task(id: greeting) { model.rememberGreeting(greeting, on: now) }
    }

    /// Espace sans ligne choisie : pause ou reprise de la session en cours.
    private func togglePause() -> KeyPress.Result {
        switch engine.phase {
        case .focusing: engine.pause()
        case .paused: engine.resume()
        default: return .ignored
        }
        return .handled
    }

    // MARK: Barre d'outils

    /// La phrase de faits, sous la salutation.
    private func summary(now: Date, openTasks: Int, express: Int) -> String {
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
        return DaySummary.sentence(facts, at: now)
    }

    /// Le titre : la salutation du moment, jamais celle de la veille.
    private func salutation(at now: Date) -> String {
        let context = DayGreeting.Context(
            lastOpen: model.previousOpen,
            absence: model.absence(on: now) != nil,
            backFromLeave: previousWorkday(before: now).map { model.absence(on: $0) != nil } ?? false,
            meetings: model.meetingsToday.count,
            planFinished: model.isPlanFinished
        )
        return DayGreeting.salutation(
            at: now,
            context: context,
            previous: model.greetingMemory.avoid(today: Format.dayKey(now)),
            name: DaySummary.firstName(setting: firstName, fullName: NSFullUserName())
        )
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

    // MARK: La journée

    private func dayCard(now: Date) -> some View {
        let day = Calendar.current.date(byAdding: .day, value: dayOffset, to: now) ?? now
        let date = Format.longDay(day)
        return GroupCard(
            title: date.prefix(1).uppercased() + date.dropFirst(),
            detail: DayAgenda.headline(for: day, meetings: model.store.meetings(on: day), absence: model.absence(on: day)?.title, now: now)
        ) {
            DoneSegmented(selection: $dayOffset, options: [(value: -1, title: "Hier"), (value: 0, title: "Aujourd'hui"), (value: 1, title: "Demain")])
        } content: {
            DayStrip(
                day: day,
                now: now,
                sessions: sessions,
                onMeeting: { meetingRequest = MeetingRequest(meeting: $0) },
                onWorkBlock: { openedBlock = $0 },
                onSlot: { slotChoice = SlotChoice(start: $0) }
            )
        }
    }

    // MARK: Plan du jour et express

    /// Le plan, et les express à sa droite (300), à la même hauteur ; l'un sous l'autre quand la fenêtre est
    /// étroite. Sans express, le plan prend toute la largeur.
    @ViewBuilder
    private func groups(plan: [TodoTask], express: [TodoTask], hiddenExpress: Int, due: [TodoTask], next: String?, now: Date) -> some View {
        if express.isEmpty {
            planCard(plan, due: due, next: next, now: now)
        } else if isNarrow {
            planCard(plan, due: due, next: next, now: now)
            expressCard(express, hidden: hiddenExpress, now: now)
        } else {
            HStack(alignment: .top, spacing: DoneSpace.s16) {
                planCard(plan, due: due, next: next, now: now)
                expressCard(express, hidden: hiddenExpress, now: now)
                    .frame(width: 300)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Les tâches faites, puis celles qui restent, avec leur heure prévue ; au pied, les échéances hors plan.
    private func planCard(_ plan: [TodoTask], due: [TodoTask], next: String?, now: Date) -> some View {
        let done = (model.todayPlan?.doneIDs ?? []).compactMap { model.store[$0] }.filter { !$0.isOpen }
        let total = done.count + plan.count
        return GroupCard(
            title: "Plan du jour",
            detail: total == 0 ? nil : "\(done.count) sur \(total) \(total > 1 ? "faites" : "faite")",
            hasRows: true
        ) {
            Button(total == 0 ? "Choisir" : "Modifier") { showPlan = true }
                .buttonStyle(DoneButtonStyle(compact: true))
                .help("Ouvrir le Plan du jour")
        } content: {
            VStack(alignment: .leading, spacing: 0) {
                if total == 0 {
                    Text("Pas encore de plan : choisis les tâches du jour.")
                        .doneText(.body)
                        .foregroundStyle(DoneColor.textSecondary)
                        .padding(.horizontal, 10)
                        .frame(minHeight: 28)
                }
                ForEach(done) { task in
                    finishedRow(task)
                }
                ForEach(plan) { task in
                    taskRow(task) { finishing in
                        TaskRowContent(
                            task: task,
                            layout: .plan,
                            isFinishing: finishing,
                            when: model.store.plannedStart(of: task.id, on: now, now: now).map(Format.time),
                            isNext: task.id == next
                        )
                    }
                    // Glissée dans la journée, elle y prend un bloc de travail.
                    .draggable(task.id)
                }
                if !due.isEmpty {
                    outsidePlanLine(due, now: now)
                }
            }
            .animation(DoneMotion.motion(DoneMotion.travel, reduced: reduceMotion), value: (done + plan).map(\.id))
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

    /// Une ligne par express, la plus ancienne d'abord, « depuis 3 j » quand elle traîne.
    private func expressCard(_ express: [TodoTask], hidden: Int, now: Date) -> some View {
        GroupCard(title: "Express", detail: "moins de 5 min", hasRows: true) {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(express) { task in
                    taskRow(task) { finishing in
                        TaskRowContent(task: task, layout: .express, isFinishing: finishing, when: DayAgenda.expressAge(task, now: now))
                    }
                }
                if hidden > 0 {
                    Button("+ \(hidden) autre\(hidden > 1 ? "s" : "")") { showAllExpress = true }
                        .buttonStyle(DoneButtonStyle(kind: .plain, compact: true))
                } else if showAllExpress && express.count > Self.expressShown {
                    Button("Moins") { showAllExpress = false }
                        .buttonStyle(DoneButtonStyle(kind: .plain, compact: true))
                }
            }
            .animation(DoneMotion.motion(DoneMotion.travel, reduced: reduceMotion), value: express.map(\.id))
        }
    }

    /// « Hors plan : 1 en retard et 2 échéances aujourd'hui », et « Voir », qui ouvre le Plan du jour.
    private func outsidePlanLine(_ due: [TodoTask], now: Date) -> some View {
        let late = due.filter { $0.due.map { Format.isOverdue($0, now: now) } ?? false }.count
        let today = due.count - late
        var parts: [String] = []
        if late > 0 { parts.append("\(late) en retard") }
        if today > 0 { parts.append("\(today) échéance\(today > 1 ? "s" : "") aujourd'hui") }
        return HStack(spacing: DoneSpace.s8) {
            Text("Hors plan : " + parts.joined(separator: " et "))
                .doneText(.caption)
                .foregroundStyle(DoneColor.textSecondary)
                .lineLimit(1)
            Button("Voir") { showPlan = true }
                .buttonStyle(.plain)
                .font(.sans(12, .medium))
                .foregroundStyle(DoneColor.stateActiveText)
                .help("Ouvrir le Plan du jour")
        }
        .padding(.horizontal, 10)
        .frame(minHeight: 28)
    }

    // MARK: Lignes

    /// Une tâche faite : barrée, « Fait » au bout. Un clic sur sa case la rouvre.
    private func finishedRow(_ task: TodoTask) -> some View {
        HStack(spacing: DoneSpace.s12) {
            TaskCheckbox(isDone: true, title: task.title) { model.reopen(task) }
            TaskRowContent(task: task, layout: .plan, isFinishing: true)
        }
        .padding(.horizontal, 10)
        .frame(minHeight: 46)
    }

    /// Une ligne du plan ou une express : sa case, son contenu, un clic ouvre sa fiche.
    private func taskRow<Content: View>(_ task: TodoTask, @ViewBuilder content: (Bool) -> Content) -> some View {
        let finishing = model.finishing.contains(task.id)
        return HStack(spacing: DoneSpace.s12) {
            TaskCheckbox(isDone: finishing, bursts: true, title: task.title) { toggle(task) }
            content(finishing)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, DoneSpace.s4)
        .frame(minHeight: 46)
        .doneRow(RowState(hovered: hovered == task.id, selected: listFocused && selectedID == task.id))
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

    /// Cocher laisse une seconde à la ligne pour le montrer ; recliquer pendant ce temps annule.
    private func toggle(_ task: TodoTask) {
        if model.finishing.contains(task.id) {
            model.cancelFinishing(task.id)
        } else {
            model.completeSoon(task)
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
