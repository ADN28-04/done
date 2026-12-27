import AppKit
import SwiftData
import SwiftUI

/// Libellé de la barre de menus : une image « template » du système, qui prend la couleur de la
/// barre de menus, jamais celle de Done. Mini-anneau de 16, qui se remplit comme celui de Ma journée, et
/// temps restant en chiffres à chasse fixe. Au repos, une fois le plan du jour bouclé, un soleil remplace le
/// glyphe de Done.
struct MenuBarLabel: View {
    let engine: FocusEngine
    let model: AppModel

    var body: some View {
        switch engine.phase {
        case .idle:
            if model.isPlanFinished {
                Image(systemName: "sun.max")
                    .accessibilityLabel("Done, plan du jour terminé")
            } else {
                Image("DoneGlyph")
            }
        case .focusing:
            Text("\(MiniRing.image(fraction: engine.elapsedFraction)) \(engine.menuBarText)")
                .monospacedDigit()
        case .awaitingOutcome:
            Text("\(MiniRing.image(fraction: 1)) \(engine.menuBarText)")
        case .paused, .interrupted:
            Text("\(Image(systemName: "pause.fill")) \(engine.menuBarText)")
                .monospacedDigit()
        case .onBreak:
            Text("\(Image(systemName: "cup.and.saucer.fill")) \(engine.menuBarText)")
                .monospacedDigit()
        }
    }
}

/// Mini-anneau de 16 points, rendu en image « template » : la part écoulée, depuis midi.
private struct MiniRing: View {
    let fraction: Double

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.black.opacity(0.3), lineWidth: 2)
            Circle()
                .trim(from: 0, to: max(0, min(1, fraction)))
                .stroke(Color.black, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding(1)
        .frame(width: 16, height: 16)
    }

    @MainActor
    static func image(fraction: Double) -> Image {
        let renderer = ImageRenderer(content: MiniRing(fraction: fraction))
        renderer.scale = 2
        guard let image = renderer.nsImage else { return Image("DoneGlyph") }
        image.isTemplate = true
        return Image(nsImage: image)
    }
}

/// Panneau ouvert au clic sur l'icône, 320 de large, sur bgCanvas : Ma journée en réduction. La date ; la
/// saisie en pilule ; un groupe qui dit quoi faire maintenant (prochaine action, session, pause, fin de
/// pomodoro), avec les mêmes textes, le même anneau et les mêmes boutons que la page ; l'avancée du plan ;
/// Ouvrir Done et Quitter.
struct MenuBarView: View {
    @Environment(AppModel.self) private var model
    @Environment(FocusEngine.self) private var engine
    @Environment(\.openWindow) private var openWindow
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query(sort: \FocusSession.startedAt) private var sessions: [FocusSession]
    @State private var title = ""
    @State private var projectID: String?
    /// « Ajoutée à l'Inbox », à la place du texte. Effacée dès qu'on retape, ou en fermant le panneau.
    @State private var confirmation: String?
    @FocusState private var captureFocused: Bool

    var body: some View {
        // Toutes les 30 s, pour la proposition et la prochaine réunion ; le minuteur suit le moteur.
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let now = context.date
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: DoneSpace.s12) {
                    dateLine(now)
                    capture
                    card(now: now)
                    today(now: now)
                        .padding(.top, DoneSpace.s2)
                }
                .padding(.horizontal, DoneSpace.s16)
                .padding(.vertical, 14)
                Hairline()
                footer
            }
        }
        .frame(width: 320)
        .foregroundStyle(DoneColor.textPrimary)
        .background(DoneColor.bgCanvas)
        .onAppear { captureFocused = true }
        .onDisappear { confirmation = nil }
    }

    // MARK: Date et saisie

    /// « Lundi 9 novembre », et la semaine à la suite, comme l'en-tête d'un groupe.
    private func dateLine(_ now: Date) -> some View {
        let day = Format.longDay(now)
        let week = Calendar(identifier: .iso8601).component(.weekOfYear, from: now)
        return HStack(alignment: .firstTextBaseline, spacing: DoneSpace.s6) {
            Text(day.prefix(1).uppercased() + day.dropFirst())
                .doneText(.title)
            Text("semaine \(week)")
                .doneText(.body)
                .foregroundStyle(DoneColor.textSecondary)
        }
        .lineLimit(1)
    }

    /// Une pilule de 40 sur surfaceDefault. Entrée ajoute dans la liste choisie, et le champ reste prêt pour
    /// la suivante. Dessous, ce que Done reconnaît, puis la liste et « Détails… ».
    private var capture: some View {
        let isEmpty = title.trimmingCharacters(in: .whitespaces).isEmpty
        let shape = Capsule(style: .continuous)
        return VStack(alignment: .leading, spacing: DoneSpace.s8) {
            HStack(spacing: DoneSpace.s8) {
                Image(systemName: "plus")
                    .font(.system(size: 14, weight: .medium))
                ZStack(alignment: .leading) {
                    TextField(confirmation == nil ? "Ce que tu as à faire" : "", text: $title)
                        .textFieldStyle(.plain)
                        .font(.done(.body))
                        .focused($captureFocused)
                        .onSubmit(add)
                        .accessibilityLabel("Nouvelle tâche")
                    if let confirmation, isEmpty {
                        Label(confirmation, systemImage: "checkmark")
                            .font(.done(.bodyStrong))
                            .lineLimit(1)
                            .allowsHitTesting(false)
                            .transition(.opacity)
                    }
                }
                Button(action: add) {
                    Image(systemName: "arrow.up")
                }
                .buttonStyle(DoneSendButtonStyle(side: 28))
                .disabled(isEmpty)
                .help("Ajouter (Entrée)")
            }
            .padding(.leading, 14)
            .padding(.trailing, DoneSpace.s6)
            .frame(height: 40)
            .background(DoneColor.surfaceDefault, in: shape)
            .overlay {
                if captureFocused {
                    shape.strokeBorder(DoneColor.focusRing, lineWidth: 2)
                }
            }
            QuickEntryHint(entry: QuickEntry.parse(title), isInline: true)
                .padding(.leading, 14)
            HStack(spacing: DoneSpace.s8) {
                ListMenu(projectID: $projectID)
                Spacer(minLength: 0)
                // Ouvre la saisie complète, avec le titre et la liste déjà choisis.
                Button("Détails…") {
                    QuickCapturePanel.shared.show(prefill: TaskDraft(title: title, projectID: projectID))
                    title = ""
                }
                .buttonStyle(DoneButtonStyle(kind: .plain, compact: true))
                .help("Saisir la priorité, le type, l'échéance, les notes et les étapes")
            }
            .padding(.leading, 14)
        }
        .onChange(of: title) {
            if !title.isEmpty { confirmation = nil }
        }
    }

    private func add() {
        let draft = TaskDraft(title: title, projectID: projectID).applying(QuickEntry.parse(title))
        guard let task = model.addTask(draft) else { return }
        title = ""
        withAnimation(DoneMotion.motion(DoneMotion.appear, reduced: reduceMotion)) {
            confirmation = model.addedMessage(for: task)
        }
    }

    // MARK: Maintenant

    /// Un seul groupe, qui change avec la phase du minuteur, comme la tête de Ma journée.
    private func card(now: Date) -> some View {
        VStack(alignment: .leading, spacing: DoneSpace.s12) {
            switch engine.phase {
            case .idle:
                idleContent(now: now)
            case .focusing, .paused, .interrupted:
                sessionContent
            case .onBreak:
                breakContent(now: now)
            case .awaitingOutcome:
                outcomeContent(now: now)
            }
        }
        .padding(DoneSpace.s16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .doneCard()
    }

    private func proposal(now: Date) -> WorkBlockPlan.Proposal {
        WorkBlockPlan.propose(store: model.store, index: model.index, plan: model.planIDs, meetings: model.meetingsToday, rules: model.rules, now: now)
    }

    /// La ligne du haut, le titre et sa ligne de contexte : le même ordre que la tête de Ma journée.
    private func statement(_ label: String?, isActive: Bool = false, title: String, line: String? = nil, isBesideRing: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: DoneSpace.s2) {
            if let label {
                Eyebrow(text: label, color: isActive ? DoneColor.accentText : DoneColor.textSecondary)
                    .lineLimit(isBesideRing ? 2 : 1)
            }
            Text(title)
                .doneText(isBesideRing ? .title : .displayM)
                .lineLimit(3)
                .help(title)
            if let line {
                Text(line)
                    .doneText(.caption)
                    .foregroundStyle(DoneColor.textSecondary)
                    .lineLimit(3)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Au repos : la prochaine action (ou la tâche du bloc en cours) et « Lancer le focus » ; sinon ce qui
    /// manque (plan, temps) et où le régler.
    @ViewBuilder
    private func idleContent(now: Date) -> some View {
        let proposal = proposal(now: now)
        let suggestion = proposal.suggestion
        if let absence = model.absence(on: now) {
            statement(absence.title, title: "Jour de congé", line: "Done ne propose rien aujourd'hui.")
        } else {
            switch suggestion.status {
            case .ready:
                if let action = suggestion.action, let root = suggestion.planTask {
                    readyContent(action: action, root: root, proposal: proposal, now: now)
                }
            case .planEmpty where model.isPlanFinished:
                let done = model.todayPlan?.doneIDs.count ?? 0
                HStack(spacing: DoneSpace.s16) {
                    statement("Plan du jour, \(done) sur \(done)", title: "Tout le plan est fait", line: "Tu peux t'arrêter là.", isBesideRing: true)
                    TimerRing(tone: .finished, size: .panel)
                }
                Button("Ajouter au plan", action: openPlan)
                    .buttonStyle(DoneButtonStyle(fullWidth: true))
            case .planEmpty:
                statement("Plan du jour", title: "Pas encore de plan", line: "Choisis les tâches du jour dans Done.")
                Button("Choisir le plan", action: openPlan)
                    .buttonStyle(DoneButtonStyle(kind: .primary, fullWidth: true))
            case .allBlocked:
                statement("Plan du jour", title: "Tout le plan attend", line: "Les tâches du plan sont bloquées ou prévues plus tard.")
                Button("Revoir le plan", action: openPlan)
                    .buttonStyle(DoneButtonStyle(kind: .primary, fullWidth: true))
            case .noTimeBeforeMeeting:
                statement(
                    suggestion.nextMeeting.map { "Réunion à \(Format.time($0.start))" } ?? "Réunion à venir",
                    title: suggestion.nextMeeting?.title ?? "Réunion",
                    line: suggestion.minutesBeforeMeeting.map { "Il reste \(Format.minutes(Double($0))) avant : trop court pour un pomodoro." }
                        ?? "Trop court avant pour un pomodoro."
                )
            }
        }
    }

    @ViewBuilder
    private func readyContent(action: TodoTask, root: TodoTask, proposal: WorkBlockPlan.Proposal, now: Date) -> some View {
        let suggestion = proposal.suggestion
        let pause = engine.needsBreak(before: root, now: now) ? engine.breakDue?.remainingMinutes(now: now) : nil
        statement(
            model.nextActionLabel(suggestion, blockEnd: proposal.blockEnd, now: now),
            title: action.title,
            line: model.actionLine(action, root: root, minutes: suggestion.minutes)
        )
        // La session démarre ici ; Done reste en arrière-plan. `start` lance la pause due, s'il y en a une.
        if let pause {
            Text("Tu changes de tâche : \(pause) min de pause d'abord.")
                .doneText(.caption)
                .fixedSize(horizontal: false, vertical: true)
            Button("Démarrer la pause, \(pause) min") { engine.start(suggestion, now: .now) }
                .buttonStyle(DoneButtonStyle(kind: .primary, fullWidth: true))
        } else {
            Button {
                engine.start(suggestion, now: .now)
            } label: {
                Label("Lancer le focus", systemImage: "play.fill")
            }
            .buttonStyle(DoneButtonStyle(kind: .primary, fullWidth: true))
        }
        if let meeting = meetingLine(now: now) {
            HStack(spacing: DoneSpace.s6) {
                Image(systemName: "calendar")
                    .font(.system(size: 11, weight: .regular))
                Text(meeting)
                    .doneText(.caption)
                    .lineLimit(1)
            }
            .foregroundStyle(DoneColor.textSecondary)
        }
    }

    /// La réunion en cours, ou la prochaine si elle commence dans l'heure.
    private func meetingLine(now: Date) -> String? {
        let meetings = model.meetingsToday
        if let ongoing = meetings.first(where: { $0.contains(now) }) {
            return "« \(ongoing.title) » jusqu'à \(Format.time(ongoing.end))"
        }
        if let next = meetings.first(where: { $0.start > now && $0.start.timeIntervalSince(now) <= 3600 }) {
            return "« \(next.title) » à \(Format.time(next.start)), dans \(Format.minutes(next.start.timeIntervalSince(now) / 60))"
        }
        return nil
    }

    /// En session : la tâche, l'anneau de 96, Pause (ou Reprendre) et C'est fait.
    @ViewBuilder
    private var sessionContent: some View {
        if let current = engine.current {
            let focusing = engine.phase == .focusing
            HStack(spacing: DoneSpace.s16) {
                statement(
                    sessionLabel,
                    isActive: focusing,
                    title: current.action.title,
                    line: model.actionLine(current.action, root: current.root, minutes: Int((current.planned / 60).rounded())),
                    isBesideRing: true
                )
                TimerRing(
                    tone: focusing ? .focus : .paused,
                    fraction: engine.elapsedFraction,
                    time: Format.clock(engine.remaining),
                    caption: focusing ? "Focus" : "En pause",
                    size: .panel
                )
            }
            HStack(spacing: DoneSpace.s8) {
                if focusing {
                    Button("Pause") { engine.pause() }
                        .buttonStyle(DoneButtonStyle(kind: .primary, fullWidth: true))
                } else {
                    Button("Reprendre") { engine.resume() }
                        .buttonStyle(DoneButtonStyle(kind: .primary, fullWidth: true))
                }
                // Fini avant la sonnerie : la suite se choisit dans Done.
                Button("C'est fait") {
                    engine.finishEarly()
                    engine.markDone()
                }
                .buttonStyle(DoneButtonStyle(fullWidth: true))
            }
        }
    }

    private var sessionLabel: String {
        switch engine.phase {
        case .focusing: "En focus"
        case .interrupted(let reason): "Interrompu, \(reason.label.lowercased())"
        default: "En pause"
        }
    }

    /// Pause : l'anneau en bleu, ce qui vient ensuite, et « Passer la pause » quand elle n'est pas obligatoire.
    @ViewBuilder
    private func breakContent(now: Date) -> some View {
        HStack(spacing: DoneSpace.s16) {
            statement(
                engine.breakIsMandatory ? "Pause avant la suite" : "Pause",
                title: "Lève les yeux de l'écran",
                line: model.nextUp(proposal(now: now).suggestion).map { "Ensuite : \($0)" },
                isBesideRing: true
            )
            TimerRing(tone: .onBreak, fraction: engine.breakElapsedFraction, time: Format.clock(engine.breakRemaining), caption: "Pause", size: .panel)
        }
        if !engine.breakIsMandatory {
            Button("Passer la pause") { engine.skipBreak() }
                .buttonStyle(DoneButtonStyle(fullWidth: true))
        }
    }

    /// Fin de pomodoro, dans le même ordre que la carte de Ma journée : la pause, cocher, 5 min de plus.
    /// « Bloqué… » et « Arrêter là » restent dans Done, comme la suite d'une étape cochée avant la fin.
    @ViewBuilder
    private func outcomeContent(now: Date) -> some View {
        if let checked = engine.checkedAction {
            statement(nil, title: "Étape terminée", line: "« \(checked.title) » est cochée. La suite se choisit dans Done.")
            Button("Ouvrir Done", action: openDone)
                .buttonStyle(DoneButtonStyle(kind: .primary, fullWidth: true))
        } else if let current = engine.current {
            let pomodoros = Stats.pomodoros(sessions.map(\.fact), on: now)
            HStack(spacing: DoneSpace.s16) {
                statement(
                    pomodoros > 0 ? "\(Format.ordinal(pomodoros)) pomodoro aujourd'hui" : nil,
                    isActive: true,
                    title: "Pomodoro terminé",
                    line: "\(Format.minutes(engine.stepElapsed / 60)) sur « \(current.action.title) »",
                    isBesideRing: true
                )
                TimerRing(tone: .finished, size: .panel)
            }
            VStack(spacing: DoneSpace.s8) {
                Button("Faire une pause de \(engine.breakMinutesAfterSession) min") { engine.takeBreakAfterSession() }
                    .buttonStyle(DoneButtonStyle(kind: .primary, fullWidth: true))
                HStack(spacing: DoneSpace.s8) {
                    Button("Cocher la tâche") { engine.markDone() }
                        .buttonStyle(DoneButtonStyle(fullWidth: true))
                    if engine.canExtend {
                        Button("+ \(Rules.extensionStepMinutes) min") { engine.extend() }
                            .buttonStyle(DoneButtonStyle())
                    }
                }
            }
        }
    }

    // MARK: Plan du jour et pied

    /// L'avancée du plan et le focus du jour ; la barre passe en braise une fois le plan bouclé.
    private func today(now: Date) -> some View {
        let focus = DayTimeline.focusMinutes(on: now, in: sessions)
        let done = (model.todayPlan?.doneIDs ?? []).compactMap { model.store[$0] }.filter { !$0.isOpen }.count
        let open = model.planIDs.compactMap { model.store[$0] }.filter(\.isOpen).count
        let total = done + open
        return VStack(alignment: .leading, spacing: DoneSpace.s8) {
            HStack(spacing: DoneSpace.s8) {
                Text(total == 0 ? "Pas de plan aujourd'hui" : "Plan du jour, \(done) sur \(total)")
                    .font(.sans(12, .medium).monospacedDigit())
                Spacer(minLength: DoneSpace.s4)
                Text("\(focus > 0 ? Format.minutes(focus) : "0 min") de focus")
                    .font(.done(.numericS))
                    .foregroundStyle(DoneColor.textSecondary)
            }
            .lineLimit(1)
            if total > 0 {
                ProgressBar(
                    fraction: Double(done) / Double(total),
                    color: done == total ? DoneColor.accent : DoneColor.stateActive
                )
            }
        }
        .padding(.horizontal, DoneSpace.s2)
    }

    private var footer: some View {
        HStack {
            Button(action: openDone) {
                HStack(spacing: DoneSpace.s6) {
                    Text("Ouvrir Done")
                    KeyCap(key: "⌘O")
                }
            }
            .buttonStyle(DoneButtonStyle(kind: .plain, compact: true))
            .keyboardShortcut("o")
            Spacer()
            Button { SystemBridge.quit() } label: {
                HStack(spacing: DoneSpace.s6) {
                    Text("Quitter")
                    KeyCap(key: "⌘Q")
                }
            }
            .buttonStyle(DoneButtonStyle(kind: .plain, compact: true))
            .keyboardShortcut("q")
        }
        .padding(.horizontal, DoneSpace.s8)
        .padding(.vertical, DoneSpace.s6)
    }

    // MARK: Ouvrir Done

    private func openDone() {
        openWindow(id: "main")
        SystemBridge.bringToFront()
    }

    /// Ouvre Done sur Ma journée, avec le Plan du jour.
    private func openPlan() {
        model.requestPlan()
        openDone()
    }
}
