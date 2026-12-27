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

/// Fin du minuteur, ou action cochée en avance : carte de fin de pomodoro du design system (PomodoroDone),
/// posée au centre de Ma journée, qui reste visible dessous. Elle monte de 12 en arrivant ; l'anneau se referme, la coche se trace,
/// l'éclat part, puis la pastille de la série du jour rebondit. Rien ne se rejoue.
struct OutcomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(FocusEngine.self) private var engine
    @Query(sort: \FocusSession.startedAt) private var sessions: [FocusSession]
    /// On écrit dans la barre de saisie : Entrée est à elle, et ne coche pas la tâche.
    let isCapturing: Bool
    let onBlocked: () -> Void
    @FocusState private var noteFocused: Bool

    var body: some View {
        if let current = engine.current {
            VStack(alignment: .leading, spacing: 0) {
                if let checked = engine.checkedAction, let followUp = engine.followUp {
                    checkedContent(checked, followUp: followUp)
                } else {
                    sessionEnded(current)
                }
            }
            .padding(DoneSpace.s24)
            .frame(width: 520)
            .doneRaised()
            .doneArrive(rise: 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// Anneau qui se referme et titre de la carte ; pour un pomodoro terminé, la série du jour.
    private func header(_ title: String, subtitle: String, pomodoros: Int? = nil) -> some View {
        HStack(spacing: DoneSpace.s20) {
            ClosingRing()
            VStack(alignment: .leading, spacing: DoneSpace.s2) {
                Text(title)
                    .doneText(.displayM)
                    .foregroundStyle(DoneColor.textPrimary)
                Text(subtitle)
                    .doneText(.body)
                    .foregroundStyle(DoneColor.textSecondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                if let pomodoros, pomodoros > 0 {
                    PomodoroSeries(count: pomodoros)
                        .padding(.top, DoneSpace.s8)
                }
            }
        }
    }

    /// Minuteurs menés au bout aujourd'hui, celui qui vient de finir compris.
    private var pomodorosToday: Int {
        Stats.pomodoros(sessions.map(\.fact), on: .now)
    }

    // MARK: Étape cochée avant la fin

    @ViewBuilder
    private func checkedContent(_ checked: TodoTask, followUp: Planner.FollowUp) -> some View {
        header(title(for: followUp), subtitle: "« \(checked.title) » est cochée.")
        if let next = nextLine(for: followUp) {
            VStack(alignment: .leading, spacing: DoneSpace.s6) {
                Eyebrow(text: "Ensuite")
                Text(next.title)
                    .doneText(.title)
                    .foregroundStyle(DoneColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                if let steps = next.stepsAfter {
                    StepsBadge(stepsAfter: steps)
                }
            }
            .padding(DoneSpace.s16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DoneColor.bgSunken, in: RoundedRectangle(cornerRadius: DoneRadius.md, style: .continuous))
            .padding(.top, DoneSpace.s20)
        }
        HStack(spacing: DoneSpace.s8) {
            switch followUp {
            case .step:
                Button("Enchaîner · \(Format.clock(engine.remaining)) restantes") { engine.chainToNext() }
                    .buttonStyle(DoneButtonStyle(kind: .primary))
                    .keyboardShortcut(isCapturing ? nil : .defaultAction)
            case .closeRoot(let root):
                Button("Cocher « \(root.title) »") { engine.closeRoot() }
                    .buttonStyle(DoneButtonStyle(kind: .primary))
                    .keyboardShortcut(isCapturing ? nil : .defaultAction)
            case .switchTask:
                EmptyView()
            }
            Button("Pause d'abord") { engine.takeBreakAfterSession() }
                .buttonStyle(DoneButtonStyle())
            Button("Arrêter là") { engine.stop(as: .done) }
                .buttonStyle(DoneButtonStyle(kind: .plain))
        }
        .padding(.top, DoneSpace.s20)
        if case .closeRoot = followUp {
            Text("Ensuite, \(engine.breakMinutesAfterSession) min de pause avant la tâche suivante.")
                .doneText(.caption)
                .foregroundStyle(DoneColor.textSecondary)
                .padding(.top, DoneSpace.s12)
        }
    }

    private func title(for followUp: Planner.FollowUp) -> String {
        if case .closeRoot = followUp { return "Toutes les étapes sont faites" }
        return "Étape terminée"
    }

    private func nextLine(for followUp: Planner.FollowUp) -> (title: String, stepsAfter: Int?)? {
        guard case .step(let next) = followUp else { return nil }
        return (next.title, Planner.stepsAfter(next, in: model.index))
    }

    // MARK: Minuteur fini

    @ViewBuilder
    private func sessionEnded(_ current: FocusEngine.Current) -> some View {
        header("Pomodoro terminé", subtitle: "\(Format.minutes(engine.stepElapsed / 60)) sur « \(current.action.title) »", pomodoros: pomodorosToday)
        ResumeNoteField(taskID: current.action.id, placeholder: "Pas fini ? Note où tu en es pour reprendre plus vite", focused: $noteFocused)
            .padding(.top, DoneSpace.s20)
        HStack(spacing: DoneSpace.s8) {
            Button("Cocher la tâche") { engine.markDone() }
                .buttonStyle(DoneButtonStyle(kind: .primary))
                // Entrée dans le champ de note ou la barre de saisie ne coche pas la tâche.
                .keyboardShortcut(noteFocused || isCapturing ? nil : .defaultAction)
            if engine.canExtend {
                Button("Encore \(Rules.extensionStepMinutes) min") { engine.extend() }
                    .buttonStyle(DoneButtonStyle())
            }
            Button("Pause, puis je reprends") { engine.takeBreakAfterSession() }
                .buttonStyle(DoneButtonStyle())
        }
        .padding(.top, DoneSpace.s16)
        HStack(spacing: DoneSpace.s4) {
            Button("Bloqué…", action: onBlocked)
                .buttonStyle(DoneButtonStyle(kind: .plain))
                .help("Laisser cette étape ouverte, marquée bloquée, et passer à la suite")
            Button("Arrêter là") { engine.stop(as: .partial) }
                .buttonStyle(DoneButtonStyle(kind: .plain))
            Spacer(minLength: 0)
        }
        .padding(.top, DoneSpace.s8)
        if !engine.canExtend {
            Text("Déjà \(Rules.maxExtensionMinutes) min de plus : une pause avant de continuer.")
                .doneText(.caption)
                .foregroundStyle(DoneColor.textSecondary)
                .padding(.top, DoneSpace.s4)
        }
    }
}

/// Anneau de 56 de la carte de fin : 260 ms après l'arrivée de la carte, il se referme (de 85 % à
/// 100 %, en 520 ms), puis la coche se trace et huit pétales partent. Avec « Réduire les animations »,
/// il arrive déjà fermé et coché.
private struct ClosingRing: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var closed = false
    @State private var ticked = false
    @State private var bursts = 0

    var body: some View {
        ZStack {
            Circle()
                .stroke(DoneColor.pomodoroTrack, lineWidth: 6)
            Circle()
                .trim(from: 0, to: closed ? 1 : 0.85)
                .stroke(DoneColor.pomodoroFocus, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                .rotationEffect(.degrees(-90))
            CheckMarkShape()
                .trim(from: 0, to: ticked ? 1 : 0)
                .stroke(DoneColor.pomodoroFocus, style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                .frame(width: 20, height: 20)
        }
        .frame(width: 48, height: 48)
        .frame(width: 56, height: 56)
        .background {
            SunBurst(count: bursts, distance: 44)
        }
        .accessibilityHidden(true)
        .task {
            guard !reduceMotion else {
                closed = true
                ticked = true
                return
            }
            try? await Task.sleep(for: .milliseconds(260))
            withAnimation(.easeOut(duration: 0.52)) { closed = true }
            try? await Task.sleep(for: .milliseconds(520))
            withAnimation(DoneMotion.hover) { ticked = true }
            bursts += 1
        }
    }
}

/// Série du jour : une pastille braise (accent) par pomodoro fait (8 au plus), une pastille vide pour
/// le prochain, et la même chose en mots, en accentText. La pastille du pomodoro qui vient de finir
/// arrive en rebondissant, après l'éclat.
private struct PomodoroSeries: View {
    let count: Int
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    var body: some View {
        let dots = min(count, 8)
        HStack(spacing: DoneSpace.s6) {
            ForEach(0..<dots, id: \.self) { index in
                let isNew = index == dots - 1
                Circle()
                    .fill(DoneColor.accent)
                    .frame(width: 10, height: 10)
                    .scaleEffect(isNew && !shown ? 0.6 : 1)
                    .opacity(isNew && !shown ? 0 : 1)
            }
            if count < 8 {
                Circle()
                    .strokeBorder(DoneColor.borderDefault, lineWidth: 1.5)
                    .frame(width: 10, height: 10)
            }
            Text("\(Format.ordinal(count)) pomodoro aujourd'hui")
                .font(.sans(12, .semibold))
                .foregroundStyle(DoneColor.accentText)
                .padding(.leading, DoneSpace.s4)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(count) pomodoro\(count > 1 ? "s" : "") aujourd'hui")
        .task {
            guard !reduceMotion else {
                shown = true
                return
            }
            // Après l'arrivée de la carte, l'anneau, la coche et le départ de l'éclat.
            try? await Task.sleep(for: .milliseconds(940))
            withAnimation(DoneMotion.pop) { shown = true }
        }
    }
}

/// Repère dans une tâche découpée : combien d'étapes restent après celle-ci.
struct StepsBadge: View {
    let stepsAfter: Int

    var body: some View {
        Text(text)
            .font(.sans(12, .medium))
            .foregroundStyle(DoneColor.stateActiveText)
            .padding(.horizontal, DoneSpace.s8)
            .frame(height: 22)
            .background(DoneColor.stateActiveTint, in: RoundedRectangle(cornerRadius: DoneRadius.chip, style: .continuous))
            .fixedSize()
    }

    private var text: String {
        switch stepsAfter {
        case 0: "Dernière étape"
        case 1: "Encore 1 étape après celle-ci"
        default: "Encore \(stepsAfter) étapes après celle-ci"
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
