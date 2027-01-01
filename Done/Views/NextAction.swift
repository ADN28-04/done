import SwiftUI

/// La tête de Ma journée : ce qu'il y a à faire maintenant, et le minuteur. Posée sur le fond, sans
/// groupe, c'est l'élément le plus fort de l'écran. Lancer le focus reste ici : la ligne du haut passe en
/// braise, l'anneau se remplit, les boutons changent, et le reste de la page ne bouge pas.
///
/// Pendant une session : en focus, en pause, interrompu, pause. Sinon, selon la journée : la prochaine
/// action, le bilan du soir, un jour d'absence, pas de plan, plan terminé ou bloqué, pas le temps avant
/// une réunion.
struct NextAction: View {
    @Environment(AppModel.self) private var model
    @Environment(FocusEngine.self) private var engine
    let suggestion: Suggestion
    let now: Date
    /// Fin du bloc de travail en cours, quand la proposition en vient.
    let blockEnd: Date?
    /// Augmente quand le plan du jour se boucle : l'éclat autour de l'anneau.
    let planBursts: Int
    /// On écrit dans la barre de saisie : ⌘ Entrée y ouvre la saisie complète, et ne coche pas la tâche.
    let isCapturing: Bool
    @Binding var ignoreMeetings: Bool
    let openPlan: () -> Void
    let openInbox: () -> Void
    /// Ouvre ce que Claude a préparé pour la tâche.
    let openDraft: (TodoTask) -> Void
    /// « Bloqué… » : la feuille est tenue par la page, pour rester ouverte si le minuteur sonne.
    let onBlocked: () -> Void

    @State private var customMinutes: MinutesOverride?
    @State private var showDurations = false
    @State private var showPicker = false
    @State private var showReasons = false
    @State private var showUrgent = false
    @State private var showReview = false
    @State private var breakdownTask: TodoTask?
    /// « Plus tard » sur le bilan du soir : le jour où l'on a choisi d'attendre.
    @State private var reviewLaterDay: String?
    /// Jour d'absence : on peut quand même demander une tâche, ce jour-là.
    @State private var workAnywayDay: String?
    @FocusState private var noteFocused: Bool

    private struct MinutesOverride {
        let taskID: String
        let minutes: Int
    }

    /// Ce que montre la tête.
    private enum Stage {
        /// En focus ou en pause.
        case session(FocusEngine.Current)
        case interrupted(FocusEngine.Current, InterruptionReason)
        /// Le minuteur a sonné, ou la tâche est cochée : la carte de fin est par-dessus la page.
        case ended(FocusEngine.Current)
        case onBreak
        case review
        case absent(Absence)
        case ready(action: TodoTask, root: TodoTask)
        case planFinished
        case noPlan
        case emptyList
        case allBlocked
        case noTime
    }

    private var currentStage: Stage {
        switch engine.phase {
        case .idle:
            break
        case .focusing, .paused:
            if let current = engine.current { return .session(current) }
        case .interrupted(let reason):
            if let current = engine.current { return .interrupted(current, reason) }
        case .awaitingOutcome:
            if let current = engine.current { return .ended(current) }
        case .onBreak:
            return .onBreak
        }
        let today = Format.dayKey(now)
        if model.isReviewDue && reviewLaterDay != today { return .review }
        if let absence = model.absence(on: now), workAnywayDay != today { return .absent(absence) }
        switch suggestion.status {
        case .ready:
            guard let action = suggestion.action, let root = suggestion.planTask else { return .noPlan }
            return .ready(action: action, root: root)
        case .planEmpty:
            if model.isPlanFinished { return .planFinished }
            return model.index.all.isEmpty ? .emptyList : .noPlan
        case .allBlocked:
            return .allBlocked
        case .noTimeBeforeMeeting:
            return .noTime
        }
    }

    var body: some View {
        let stage = currentStage
        let text = heading(for: stage)
        HStack(spacing: DoneSpace.s32) {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(text.eyebrow)
                        .font(.sans(13, .semibold).monospacedDigit())
                        .foregroundStyle(text.isFocusing ? DoneColor.accentText : DoneColor.textSecondary)
                        // Au lancement, la ligne passe en braise.
                        .animation(DoneMotion.arrive, value: text.isFocusing)
                    Text(text.title)
                        .doneText(.displayXL)
                        .foregroundStyle(DoneColor.textPrimary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, DoneSpace.s2)
                        .help(text.title)
                    if let line = text.line {
                        HStack(alignment: .firstTextBaseline, spacing: DoneSpace.s12) {
                            Text(line)
                                .doneText(.callout)
                                .foregroundStyle(DoneColor.textSecondary)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                            if let task = drafted(in: stage), let draft = model.draft(for: task.id) {
                                DraftSign(state: draft.state, isLarge: true) { openDraft(task) }
                            }
                        }
                        .padding(.top, DoneSpace.s4)
                    }
                }
                // Au changement de tâche, le texte monte de 8. Lancer le focus garde le même texte.
                .doneArrive(rise: 8)
                .id(text.key)
                remarks(for: stage)
                HStack(spacing: DoneSpace.s8) {
                    actions(for: stage)
                }
                .padding(.top, 18)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            ring(for: stage)
        }
        .frame(minHeight: 184)
        .padding(.trailing, 28)
        .sheet(isPresented: $showPicker) {
            TaskPickerView(title: "Changer de tâche") { model.putFirst($0.id) }
                .environment(model)
        }
        .sheet(isPresented: $showUrgent) {
            TaskPickerView(title: "Tâche urgente à mettre en tête du plan") { task in
                model.putFirst(task.id)
                engine.stop(as: .interrupted)
            }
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

    // MARK: Texte

    private struct Heading {
        /// Change avec la tâche : c'est ce qui fait remonter le texte.
        let key: String
        /// La ligne du haut : « Prochaine action, à 11:30 », « En focus ».
        let eyebrow: String
        var isFocusing = false
        let title: String
        var line: String?
    }

    private func heading(for stage: Stage) -> Heading {
        switch stage {
        case .session(let current):
            let focusing = engine.phase == .focusing
            return Heading(
                key: current.action.id,
                eyebrow: focusing ? "En focus" : "En pause",
                isFocusing: focusing,
                title: current.action.title,
                line: line(of: current)
            )
        case .interrupted(let current, let reason):
            return Heading(
                key: current.action.id,
                eyebrow: "Interrompu, \(reason.label.lowercased()), depuis \(Format.clock(interruptionDuration))",
                title: current.action.title,
                line: line(of: current)
            )
        case .ended(let current):
            return Heading(
                key: current.action.id,
                eyebrow: engine.checkedAction == nil ? "Pomodoro terminé" : "Étape terminée",
                title: current.action.title,
                line: line(of: current)
            )
        case .onBreak:
            return Heading(
                key: "pause",
                eyebrow: engine.breakIsMandatory ? "Pause avant la tâche suivante" : "Pause",
                title: "Lève les yeux de l'écran",
                line: model.nextUp(suggestion).map { "Ensuite : \($0)" }
            )
        case .review:
            return Heading(
                key: "bilan",
                eyebrow: "Bilan du soir",
                title: "C'est l'heure du bilan",
                line: "Regarde ce qui est fait, choisis ce qui revient demain."
            )
        case .absent(let absence):
            return Heading(
                key: "absence",
                eyebrow: absence.title,
                title: "Jour de congé",
                line: "Done ne propose rien aujourd'hui."
            )
        case .ready(let action, let root):
            return Heading(
                key: action.id,
                eyebrow: model.nextActionLabel(suggestion, blockEnd: blockEnd, now: now),
                title: action.title,
                line: model.actionLine(action, root: root, minutes: minutes(for: action))
            )
        case .planFinished:
            let done = model.todayPlan?.doneIDs.count ?? 0
            return Heading(
                key: "terminé",
                eyebrow: "Plan du jour, \(done) sur \(done)",
                title: "Tout le plan est fait",
                line: "Tu peux t'arrêter là, ou ajouter une tâche."
            )
        case .noPlan:
            return Heading(
                key: "sans plan",
                eyebrow: "Plan du jour",
                title: "Pas encore de plan",
                line: "Choisis tes \(model.rules.planSize) tâches les plus importantes. Ça prend moins de deux minutes."
            )
        case .emptyList:
            return Heading(
                key: "liste vide",
                eyebrow: "Plan du jour",
                title: "Ta liste est vide",
                line: "Note ce que tu as à faire dans la barre du bas, ou avec ⌘N, puis choisis par quoi commencer."
            )
        case .allBlocked:
            let count = model.planIDs.compactMap { model.index[$0] }.count
            return Heading(
                key: "bloqué",
                eyebrow: "Plan du jour",
                title: "Tout le plan attend",
                line: count > 1 ? "Aucune des \(count) tâches ne peut avancer pour l'instant." : "Cette tâche ne peut pas avancer pour l'instant."
            )
        case .noTime:
            let available = suggestion.minutesBeforeMeeting ?? 0
            return Heading(
                key: "réunion",
                eyebrow: suggestion.nextMeeting.map { "Réunion à \(Format.time($0.start))" } ?? "Réunion à venir",
                title: suggestion.nextMeeting?.title ?? "Réunion",
                line: "Il reste \(Format.minutes(Double(available))) avant. Aucune tâche du plan ne tient dans ce temps."
            )
        }
    }

    /// La tâche dont le signe suit la ligne : l'action, sinon la tâche dont elle est une étape.
    private func drafted(in stage: Stage) -> TodoTask? {
        switch stage {
        case .ready(let action, let root):
            return [action, root].first { model.draft(for: $0.id) != nil }
        case .session(let current), .interrupted(let current, _):
            return [current.action, current.root].first { model.draft(for: $0.id) != nil }
        default:
            return nil
        }
    }

    private func line(of current: FocusEngine.Current) -> String {
        model.actionLine(current.action, root: current.root, minutes: Int((current.planned / 60).rounded()))
    }

    /// La durée proposée, ou celle choisie d'un clic sur l'anneau.
    private func minutes(for action: TodoTask) -> Int {
        guard let customMinutes, customMinutes.taskID == action.id else { return suggestion.minutes }
        return customMinutes.minutes
    }

    private var interruptionDuration: TimeInterval {
        guard let since = engine.interruptedAt else { return 0 }
        return max(0, engine.now.timeIntervalSince(since))
    }

    /// Minutes de pause dues avant de lancer cette tâche, s'il y en a.
    private func pauseDue(before root: TodoTask) -> Int? {
        engine.needsBreak(before: root, now: now) ? engine.breakDue?.remainingMinutes(now: now) : nil
    }

    // MARK: Remarques

    /// Sous le titre : la note de reprise, pourquoi cette tâche, la pause due ou obligatoire. Pendant une
    /// interruption, le champ « Où tu en es ? ».
    @ViewBuilder
    private func remarks(for stage: Stage) -> some View {
        switch stage {
        case .session(let current):
            resumeNote(of: current.action)
        case .interrupted(let current, _):
            ResumeNoteField(taskID: current.action.id, focused: $noteFocused)
                .frame(maxWidth: 420)
                .padding(.top, DoneSpace.s12)
        case .ready(let action, let root):
            resumeNote(of: action)
            if let note = suggestion.note {
                remark(note)
            }
            if let pause = pauseDue(before: root) {
                remark("Tu changes de tâche : \(pause) min de pause d'abord.")
            }
        case .onBreak where engine.breakIsMandatory:
            remark("Tu changes de tâche : la pause va jusqu'au bout.")
        default:
            EmptyView()
        }
    }

    @ViewBuilder
    private func resumeNote(of action: TodoTask) -> some View {
        if let note = model.resumeNote(for: action.id) {
            remark("Où tu en étais : \(note.text)")
        }
    }

    private func remark(_ text: String) -> some View {
        Text(text)
            .doneText(.body)
            .foregroundStyle(DoneColor.textPrimary)
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, DoneSpace.s8)
    }

    // MARK: Boutons

    @ViewBuilder
    private func actions(for stage: Stage) -> some View {
        switch stage {
        case .session:
            sessionActions
        case .interrupted:
            Button("Reprendre") { engine.resume() }
                .buttonStyle(DoneButtonStyle(kind: .primary))
            Button("Choisir autre chose") { engine.stop(as: .interrupted) }
                .buttonStyle(DoneButtonStyle())
            Button("Tâche urgente…") { showUrgent = true }
                .buttonStyle(DoneButtonStyle())
                .help("Mettre une tâche urgente en tête du plan")
        case .ended:
            EmptyView()
        case .onBreak:
            if !engine.breakIsMandatory {
                Button("Passer la pause") { engine.skipBreak() }
                    .buttonStyle(DoneButtonStyle())
            }
        case .review:
            Button("Faire le bilan") { showReview = true }
                .buttonStyle(DoneButtonStyle(kind: .primary))
            Button("Plus tard") { reviewLaterDay = Format.dayKey(now) }
                .buttonStyle(DoneButtonStyle())
        case .absent:
            Button("Travailler quand même") { workAnywayDay = Format.dayKey(now) }
                .buttonStyle(DoneButtonStyle())
        case .ready(let action, let root):
            readyActions(action, root: root)
        case .planFinished:
            Button("Ajouter au plan", action: openPlan)
                .buttonStyle(DoneButtonStyle())
        case .noPlan:
            Button("Préparer le plan", action: openPlan)
                .buttonStyle(DoneButtonStyle(kind: .primary))
        case .emptyList:
            Button("Ouvrir l'Inbox", action: openInbox)
                .buttonStyle(DoneButtonStyle())
        case .allBlocked:
            Button("Revoir le plan", action: openPlan)
                .buttonStyle(DoneButtonStyle(kind: .primary))
            Button("Faire une pause") { engine.takeBreak(minutes: model.rules.shortBreakMinutes) }
                .buttonStyle(DoneButtonStyle())
        case .noTime:
            noTimeActions
        }
    }

    @ViewBuilder
    private func readyActions(_ action: TodoTask, root: TodoTask) -> some View {
        if let pause = pauseDue(before: root) {
            Button("Démarrer la pause, \(pause) min") {
                engine.takeBreak(minutes: pause, mandatory: true)
            }
            .buttonStyle(DoneButtonStyle(kind: .primary))
        } else {
            Button {
                engine.start(action: action, root: root, minutes: minutes(for: action))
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
    }

    @ViewBuilder
    private var sessionActions: some View {
        if engine.phase == .paused {
            Button("Reprendre") { engine.resume() }
                .buttonStyle(DoneButtonStyle(kind: .primary))
        } else {
            Button("Pause") { engine.pause() }
                .buttonStyle(DoneButtonStyle(kind: .primary))
        }
        // Fini avant la sonnerie : on coche tout de suite, la carte de fin propose la suite.
        Button("C'est fait") {
            engine.finishEarly()
            engine.markDone()
        }
        .buttonStyle(DoneButtonStyle())
        .keyboardShortcut(isCapturing ? nil : KeyboardShortcut(.return, modifiers: .command))
        .help("Cocher la tâche (⌘↩)")
        Button("Interrompre…") { showReasons = true }
            .buttonStyle(DoneButtonStyle())
            .popover(isPresented: $showReasons, arrowEdge: .bottom) {
                ReasonMenu { reason in
                    showReasons = false
                    engine.interrupt(reason)
                }
            }
        Button("Bloqué…", action: onBlocked)
            .buttonStyle(DoneButtonStyle())
            .help("Laisser cette étape ouverte, marquée bloquée, et passer à la suite")
        if engine.canExtend {
            Button("+ \(Rules.extensionStepMinutes) min") { engine.extend() }
                .buttonStyle(DoneButtonStyle(kind: .plain))
                .help("\(Rules.maxExtensionMinutes) minutes de plus au maximum par session")
        }
    }

    @ViewBuilder
    private var noTimeActions: some View {
        let available = suggestion.minutesBeforeMeeting ?? 0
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

    // MARK: Anneau

    private struct RingState {
        let tone: TimerRing.Tone
        var fraction = 0.0
        var time = ""
        var caption = ""
    }

    /// Un seul anneau d'un état à l'autre : c'est ce qui le laisse partir, changer de couleur et se fermer.
    /// Avant de lancer, un clic dessus change la durée. Rien quand il n'y a ni action ni minuteur.
    @ViewBuilder
    private func ring(for stage: Stage) -> some View {
        if let state = ringState(for: stage) {
            let isReady = state.tone == .ready
            Button { showDurations = true } label: {
                TimerRing(tone: state.tone, fraction: state.fraction, time: state.time, caption: state.caption, bursts: planBursts)
            }
            .buttonStyle(DonePressStyle())
            .help("Changer la durée")
            .allowsHitTesting(isReady)
            .accessibilityRemoveTraits(isReady ? [] : .isButton)
            .popover(isPresented: $showDurations, arrowEdge: .bottom) {
                if case .ready(let action, _) = stage {
                    durations(for: action, current: minutes(for: action))
                }
            }
        }
    }

    private func ringState(for stage: Stage) -> RingState? {
        switch stage {
        case .ready(let action, _):
            return RingState(tone: .ready, time: Format.clock(TimeInterval(minutes(for: action) * 60)), caption: "Prêt")
        case .session:
            let paused = engine.phase == .paused
            return sessionRing(paused ? .paused : .focus, caption: paused ? "En pause" : "Focus")
        case .interrupted:
            return sessionRing(.paused, caption: "Interrompu")
        case .ended:
            return sessionRing(.focus, caption: "Fini")
        case .onBreak:
            return RingState(tone: .onBreak, fraction: engine.breakElapsedFraction, time: Format.clock(engine.breakRemaining), caption: "Pause")
        case .planFinished:
            return RingState(tone: .finished)
        case .review, .absent, .noPlan, .emptyList, .allBlocked, .noTime:
            return nil
        }
    }

    private func sessionRing(_ tone: TimerRing.Tone, caption: String) -> RingState {
        RingState(tone: tone, fraction: engine.elapsedFraction, time: Format.clock(engine.remaining), caption: caption)
    }

    private func durations(for action: TodoTask, current: Int) -> some View {
        VStack(alignment: .leading, spacing: DoneSpace.s2) {
            ForEach(Self.durationOptions(including: current), id: \.self) { value in
                Button {
                    customMinutes = MinutesOverride(taskID: action.id, minutes: value)
                    showDurations = false
                } label: {
                    Text("\(value) min")
                        .font(value == current ? .sans(13, .bold) : .done(.body))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .buttonStyle(DoneButtonStyle(kind: .plain, fullWidth: true, compact: true))
            }
        }
        .padding(DoneSpace.s8)
        .frame(width: 120)
    }

    private static func durationOptions(including minutes: Int) -> [Int] {
        Array(Set([5, 10, 15, 20, 25, 30, 40, 45, 50, 60, 75, 90, minutes])).sorted()
    }
}
