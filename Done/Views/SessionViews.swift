import SwiftData
import SwiftUI

/// Liste des raisons d'interruption, présentée comme un menu.
struct ReasonMenu: View {
    let onPick: (InterruptionReason) -> Void
    @State private var hovered: InterruptionReason?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(InterruptionReason.allCases) { reason in
                Button { onPick(reason) } label: {
                    Text(reason.label)
                        .doneText(.body)
                        .foregroundStyle(hovered == reason ? DoneColor.actionOnPrimary : DoneColor.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, DoneSpace.s8)
                        .frame(height: 28)
                        .background(hovered == reason ? DoneColor.actionPrimary : Color.clear, in: RoundedRectangle(cornerRadius: DoneRadius.sm, style: .continuous))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { inside in hovered = inside ? reason : (hovered == reason ? nil : hovered) }
            }
        }
        .padding(5)
        .frame(width: 200)
    }
}

/// Fin de pomodoro, ou étape cochée en avance (composant PomodoroDone du design system) : une carte de verre
/// de 300, au centre de Ma journée, qui reste visible dessous. L'anneau de la page vient de se fermer ; la
/// carte monte de 40 en rebond, la coche se trace et l'éclat part. Rien ne se rejoue.
///
/// La pause est l'action principale (Entrée), parce qu'elle ne coche rien ; ⌘ Entrée coche la tâche, comme
/// pendant la session. Sur le verre, tout le texte est en textPrimary.
struct OutcomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(FocusEngine.self) private var engine
    @Query(sort: \FocusSession.startedAt) private var sessions: [FocusSession]
    /// On écrit dans la barre de saisie : Entrée est à elle, et ne lance pas la pause.
    let isCapturing: Bool
    let onBlocked: () -> Void
    @FocusState private var noteFocused: Bool
    @FocusState private var takeawayFocus: String?

    var body: some View {
        if let current = engine.current {
            VStack(spacing: 0) {
                ClosedRing()
                if let checked = engine.checkedAction, let followUp = engine.followUp {
                    checkedContent(checked, followUp: followUp)
                } else {
                    sessionEnded(current)
                }
            }
            .multilineTextAlignment(.center)
            .foregroundStyle(DoneColor.textPrimary)
            .padding(.horizontal, 18)
            .padding(.top, 26)
            .padding(.bottom, 18)
            .frame(width: 300)
            .doneRaised()
            .doneArrive(rise: 40, scale: 0.9, animation: DoneMotion.settle)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// Le titre, la durée et la tâche.
    @ViewBuilder
    private func heading(_ title: String, _ detail: String) -> some View {
        Text(title)
            .doneText(.displayM)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 14)
        Text(detail)
            .doneText(.body)
            .lineLimit(3)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, DoneSpace.s4)
    }

    /// Entrée, sauf quand on écrit dans un champ de la carte ou la barre de saisie.
    private var mainShortcut: KeyboardShortcut? {
        noteFocused || takeawayFocus != nil || isCapturing ? nil : .defaultAction
    }

    // MARK: Pomodoro terminé

    @ViewBuilder
    private func sessionEnded(_ current: FocusEngine.Current) -> some View {
        let pomodoros = Stats.pomodoros(sessions.map(\.fact), on: .now)
        heading("Pomodoro terminé", "\(Format.minutes(engine.stepElapsed / 60)) sur « \(current.action.title) »")
        if pomodoros > 0 {
            Text("\(Format.ordinal(pomodoros)) pomodoro aujourd'hui")
                .font(.sans(12, .semibold))
                .foregroundStyle(DoneColor.accentText)
                .padding(.top, DoneSpace.s6)
        }
        // Un seul champ : cochée, la tâche garde cette ligne ; laissée ouverte, elle la réaffiche au retour.
        ResumeNoteField(taskID: current.action.id, placeholder: "À retenir, ou où tu en es", focused: $noteFocused)
            .help("Si tu coches, ce que tu viens d'écrire reste avec la tâche. Sinon, tu le retrouves en y revenant.")
            .padding(.top, 18)
        VStack(spacing: DoneSpace.s8) {
            Button("Faire une pause de \(engine.breakMinutesAfterSession) min") { engine.takeBreakAfterSession() }
                .buttonStyle(DoneButtonStyle(kind: .primary, fullWidth: true))
                .keyboardShortcut(mainShortcut)
            Button("Cocher la tâche") { engine.markDone() }
                .buttonStyle(DoneButtonStyle(fullWidth: true))
                .keyboardShortcut(isCapturing ? nil : KeyboardShortcut(.return, modifiers: .command))
                .help("Cocher la tâche (⌘↩)")
            HStack(spacing: DoneSpace.s8) {
                if engine.canExtend {
                    Button("+ \(Rules.extensionStepMinutes) min") { engine.extend() }
                        .buttonStyle(DoneButtonStyle(fullWidth: true, compact: true))
                        .help("\(Rules.maxExtensionMinutes) minutes de plus au maximum par session")
                }
                Button("Bloqué…", action: onBlocked)
                    .buttonStyle(DoneButtonStyle(fullWidth: true, compact: true))
                    .help("Laisser cette étape ouverte, marquée bloquée, et passer à la suite")
                Button("Arrêter là") { engine.stop(as: .partial) }
                    .buttonStyle(DoneButtonStyle(fullWidth: true, compact: true))
                    .help("Revenir à Ma journée sans pause ; la tâche reste ouverte")
            }
        }
        .padding(.top, DoneSpace.s12)
        if !engine.canExtend {
            footnote("Déjà \(Rules.maxExtensionMinutes) min de plus : une pause avant de continuer.")
        }
    }

    // MARK: Étape cochée avant la fin

    @ViewBuilder
    private func checkedContent(_ checked: TodoTask, followUp: Planner.FollowUp) -> some View {
        heading(title(for: followUp), "« \(checked.title) » est cochée.")
        // Cochée en plein pomodoro, ou déjà décrite juste avant : la phrase s'écrit ou se relit ici.
        TakeawayField(taskID: checked.id, isFramed: true, focus: $takeawayFocus)
            .padding(.top, DoneSpace.s16)
        if let next = nextLine(for: followUp) {
            Text(next)
                .font(.sans(13, .medium))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, DoneSpace.s12)
        }
        VStack(spacing: DoneSpace.s8) {
            switch followUp {
            case .step:
                Button("Enchaîner, \(Format.clock(engine.remaining)) restantes") { engine.chainToNext() }
                    .buttonStyle(DoneButtonStyle(kind: .primary, fullWidth: true))
                    .keyboardShortcut(mainShortcut)
            case .closeRoot:
                Button("Cocher la tâche") { engine.closeRoot() }
                    .buttonStyle(DoneButtonStyle(kind: .primary, fullWidth: true))
                    .keyboardShortcut(mainShortcut)
            case .switchTask:
                EmptyView()
            }
            HStack(spacing: DoneSpace.s8) {
                Button("Pause d'abord") { engine.takeBreakAfterSession() }
                    .buttonStyle(DoneButtonStyle(fullWidth: true, compact: true))
                Button("Arrêter là") { engine.stop(as: .done) }
                    .buttonStyle(DoneButtonStyle(fullWidth: true, compact: true))
            }
        }
        .padding(.top, 18)
        if case .closeRoot = followUp {
            footnote("Puis \(engine.breakMinutesAfterSession) min de pause avant la tâche suivante.")
        }
    }

    private func title(for followUp: Planner.FollowUp) -> String {
        if case .closeRoot = followUp { return "Toutes les étapes sont faites" }
        return "Étape terminée"
    }

    /// « Ensuite : « Relire la page », puis encore 2 étapes. »
    private func nextLine(for followUp: Planner.FollowUp) -> String? {
        switch followUp {
        case .step(let next):
            switch Planner.stepsAfter(next, in: model.index) {
            case nil: return "Ensuite : « \(next.title) »."
            case 0?: return "Ensuite, la dernière étape : « \(next.title) »."
            case let count?: return "Ensuite : « \(next.title) », puis encore \(plural(count, "étape"))."
            }
        case .closeRoot(let root):
            return "Reste à cocher « \(root.title) »."
        case .switchTask:
            return nil
        }
    }

    private func footnote(_ text: String) -> some View {
        Text(text)
            .doneText(.caption)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, 10)
    }
}

/// Anneau de 64 de la carte de fin, déjà fermé : 260 ms après l'arrivée de la carte, la coche se trace, puis
/// l'éclat part. Avec « Réduire les animations », il arrive déjà coché.
private struct ClosedRing: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var ticked = false
    @State private var bursts = 0

    var body: some View {
        ZStack {
            ProgressRing(fraction: 1, lineWidth: 4.5)
            CheckMarkShape()
                .trim(from: 0, to: ticked ? 1 : 0)
                .stroke(DoneColor.textPrimary, style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
                .frame(width: 28, height: 28)
        }
        .frame(width: 60, height: 60)
        .frame(width: 64, height: 64)
        .background {
            SunBurst(count: bursts, distance: 84, scale: 1.6)
        }
        .accessibilityHidden(true)
        .task {
            guard !reduceMotion else {
                ticked = true
                return
            }
            try? await Task.sleep(for: .milliseconds(260))
            withAnimation(DoneMotion.move) { ticked = true }
            bursts += 1
        }
    }
}

/// Bloqué sur une étape : elle reste ouverte, marquée bloquée, avec la raison en note de reprise,
/// et Done passe à l'étape suivante de la même tâche.
struct BlockedSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(FocusEngine.self) private var engine
    @Environment(\.dismiss) private var dismiss
    @State private var reason = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Eyebrow(text: "Bloqué")
            if let current = engine.current {
                Text(current.action.title)
                    .doneText(.displayM)
                    .foregroundStyle(DoneColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, DoneSpace.s8)
                Text("Elle reste dans sa liste, marquée bloquée, et Done ne la propose plus. Quand c'est réglé, débloque-la depuis sa liste : ta raison s'affichera pour reprendre.")
                    .doneText(.body)
                    .foregroundStyle(DoneColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, DoneSpace.s6)
                TextField("Ce qui bloque, en une ligne", text: $reason)
                    .focused($focused)
                    .doneField(focused: focused)
                    .padding(.top, DoneSpace.s20)
                HStack(alignment: .firstTextBaseline, spacing: DoneSpace.s8) {
                    Eyebrow(text: "Ensuite")
                    Text(nextText(current))
                        .doneText(.body)
                        .foregroundStyle(DoneColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, DoneSpace.s16)
                HStack(spacing: DoneSpace.s8) {
                    Button("Annuler") { dismiss() }
                        .buttonStyle(DoneButtonStyle(kind: .plain))
                        .keyboardShortcut(.cancelAction)
                    Spacer()
                    Button("Laisser ouverte et passer à la suite", action: submit)
                        .buttonStyle(DoneButtonStyle(kind: .primary))
                        .keyboardShortcut(.defaultAction)
                        .disabled(reason.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(.top, DoneSpace.s24)
            }
        }
        .padding(DoneSpace.s24)
        .frame(width: 520)
        .background(DoneColor.bgCanvas)
        .onAppear { focused = true }
    }

    private func nextText(_ current: FocusEngine.Current) -> String {
        let pause = "\(engine.breakMinutesAfterSession) min de pause"
        switch Planner.followUp(blocking: current.action, root: current.root, in: model.index, rules: model.rules) {
        case .step(let next) where engine.remaining >= Rules.minChainSeconds:
            return "« \(next.title) », dans le temps qui reste (\(Format.clock(engine.remaining)))."
        case .step(let next):
            return "\(pause), puis « \(next.title) »."
        case .closeRoot, .switchTask:
            guard current.action.id != current.root.id else { return "\(pause), puis la tâche suivante du plan." }
            return "Plus d'étape ouverte dans « \(current.root.title) » : \(pause), puis la tâche suivante du plan."
        }
    }

    private func submit() {
        engine.markBlocked(reason: reason)
        dismiss()
    }
}
