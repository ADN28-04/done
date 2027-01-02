import SwiftData
import SwiftUI

// MARK: Découpage en étapes

/// Découpe une tâche en étapes, dans l'ordre, ajoutées comme sous-tâches.
struct BreakdownSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let task: TodoTask
    var onAdded: (TodoTask) -> Void = { _ in }

    /// Une ligne de la liste. L'identifiant garde le focus sur la bonne ligne.
    private struct Step: Identifiable, Equatable {
        let id = UUID()
        var text: String
    }

    @State private var steps = [Step(text: "")]
    @FocusState private var focusedStep: UUID?

    private static let rowHeight: CGFloat = 40

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Eyebrow(text: "Découper")
            Text("Quelles étapes pour finir cette tâche ?")
                .doneText(.displayM)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, DoneSpace.s8)
            Text(task.title)
                .doneText(.body)
                .foregroundStyle(DoneColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, DoneSpace.s6)
            stepsList
                .padding(.top, DoneSpace.s16)
            Text("Chaque étape tient en une session et commence par un verbe. Done te les propose une par une, dans cet ordre. Entrée ajoute une ligne.")
                .doneText(.caption)
                .foregroundStyle(DoneColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, DoneSpace.s8)
            HStack(spacing: DoneSpace.s8) {
                Spacer()
                Button("Annuler") { dismiss() }
                    .buttonStyle(DoneButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button(filledSteps.count > 1 ? "Ajouter \(filledSteps.count) étapes" : "Ajouter l'étape", action: save)
                    .buttonStyle(DoneButtonStyle(kind: .primary))
                    // Entrée sert à ajouter une ligne : l'ajout passe par ⌘ Entrée.
                    .keyboardShortcut(.return, modifiers: .command)
                    .help("⌘ Entrée")
                    .disabled(filledSteps.isEmpty)
            }
            .padding(.top, DoneSpace.s24)
        }
        .padding(DoneSpace.s24)
        .frame(width: 540)
        .background(DoneColor.bgCanvas)
        .onAppear { focusedStep = steps.first?.id }
    }

    private var stepsList: some View {
        VStack(alignment: .leading, spacing: DoneSpace.s8) {
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(Array(steps.enumerated()), id: \.element.id) { offset, step in
                        HStack(spacing: DoneSpace.s12) {
                            NumberTile(position: offset + 1)
                            TextField(offset == 0 ? "Ex. : lister les fiches à mettre à jour" : "Étape suivante", text: text(of: step.id))
                                .textFieldStyle(.plain)
                                .doneText(.body)
                                .focused($focusedStep, equals: step.id)
                                .onSubmit { insertStep(after: step.id) }
                            Button {
                                removeStep(step.id)
                            } label: {
                                Image(systemName: "xmark")
                            }
                            .buttonStyle(DoneIconButtonStyle(compact: true, bare: true))
                            .help("Retirer cette étape")
                            .opacity(steps.count > 1 ? 1 : 0)
                            .disabled(steps.count <= 1)
                        }
                        .padding(.horizontal, DoneSpace.s12)
                        .frame(height: Self.rowHeight)
                    }
                }
                .padding(DoneSpace.s4)
            }
            .scrollIndicators(.never)
            // Six lignes visibles, la liste défile au-delà.
            .frame(height: min(CGFloat(steps.count), 6) * Self.rowHeight + 8)
            .doneCard()
            Button {
                insertStep(after: steps.last?.id)
            } label: {
                Label("Ajouter une étape", systemImage: "plus")
            }
            .buttonStyle(DoneButtonStyle(kind: .plain, compact: true))
            .disabled(steps.count >= Rules.maxSteps)
        }
    }

    private var filledSteps: [String] {
        steps
            .map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    private func text(of id: UUID) -> Binding<String> {
        Binding(
            get: { steps.first { $0.id == id }?.text ?? "" },
            set: { value in
                if let index = steps.firstIndex(where: { $0.id == id }) {
                    steps[index].text = value
                }
            }
        )
    }

    private func insertStep(after id: UUID?) {
        guard steps.count < Rules.maxSteps else { return }
        let step = Step(text: "")
        let position = id.flatMap { id in steps.firstIndex { $0.id == id } }.map { $0 + 1 } ?? steps.count
        steps.insert(step, at: position)
        focusedStep = step.id
    }

    private func removeStep(_ id: UUID) {
        steps.removeAll { $0.id == id }
        if steps.isEmpty { steps = [Step(text: "")] }
    }

    private func save() {
        let created = model.addSubtasks(filledSteps, to: task)
        if let first = created.first { onAdded(first) }
        dismiss()
    }
}

// MARK: Bilan du soir

struct ReviewSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \FocusSession.startedAt) private var sessions: [FocusSession]

    @State private var decisions: [String: Review.Decision] = [:]
    @State private var breakdownTask: TodoTask?
    /// La tâche dont on écrit la phrase : Entrée est alors au champ, et ne termine pas la journée.
    @FocusState private var writing: String?

    var body: some View {
        let today = sessions.filter { Calendar.current.isDateInToday($0.startedAt) }
        let summary = Review.summary(today.map(\.fact), on: .now)
        let finished = model.store.finished(since: Calendar.current.startOfDay(for: .now), until: .now)
        let unfinished = Review.unfinished(plan: model.planIDs, index: model.index)

        VStack(alignment: .leading, spacing: 0) {
            Eyebrow(text: "Bilan du soir")
            Text("Ta journée")
                .doneText(.displayM)
                .padding(.top, DoneSpace.s8)
            MetricStrip(metrics: [
                .init("Temps de focus", summary.focusMinutes > 0 ? Format.minutes(summary.focusMinutes) : "0 min"),
                .init("Sessions", "\(summary.sessions)"),
                .init("Tâches faites", "\(finished.count)"),
                .init("Interruptions", "\(summary.interruptions)"),
            ])
            .padding(.top, DoneSpace.s16)

            ScrollView {
                VStack(alignment: .leading, spacing: DoneSpace.s16) {
                    if model.planIDs.isEmpty {
                        NoticeBox(text: "Pas de plan aujourd'hui : rien à reporter.")
                    } else if unfinished.isEmpty {
                        NoticeBox(text: "Tout le plan du jour est terminé.", tone: .success)
                    } else {
                        unfinishedCard(unfinished)
                    }
                    if !finished.isEmpty {
                        finishedCard(finished)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, DoneSpace.s16)
            }
            .scrollIndicators(.never)

            HStack(spacing: DoneSpace.s8) {
                Spacer()
                Button("Annuler") { dismiss() }
                    .buttonStyle(DoneButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button("Terminer la journée") {
                    model.completeReview(Review.carryOver(decisions, plan: unfinished.map(\.id), on: .now))
                    dismiss()
                }
                .buttonStyle(DoneButtonStyle(kind: .primary))
                .keyboardShortcut(writing == nil ? KeyboardShortcut.defaultAction : nil)
            }
        }
        .padding(DoneSpace.s24)
        .frame(width: 660, height: 620)
        .background(DoneColor.bgCanvas)
        .sheet(item: $breakdownTask) { task in
            BreakdownSheet(task: task, onAdded: { _ in decisions[task.id] = .tomorrow })
                .environment(model)
        }
    }

    /// Ce qui reste du plan : chaque tâche va à demain ou à plus tard.
    private func unfinishedCard(_ tasks: [TodoTask]) -> some View {
        GroupCard(title: "Pas terminé", detail: plural(tasks.count, "tâche"), hasRows: true) {
            VStack(alignment: .leading, spacing: DoneSpace.s4) {
                ForEach(tasks) { unfinishedRow($0) }
                Text("« Demain » remet la tâche dans le plan de demain matin. « Plus tard » la laisse dans ta liste, hors du plan.")
                    .doneText(.caption)
                    .foregroundStyle(DoneColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, DoneSpace.s8)
                    .padding(.vertical, DoneSpace.s4)
            }
        }
    }

    /// Tout ce qui a été coché aujourd'hui, avec sa phrase « À retenir », facultative et enregistrée au fil de
    /// la frappe. Les express viennent à la fin, sans phrase : leur titre suffit.
    private func finishedCard(_ tasks: [TodoTask]) -> some View {
        let express = tasks.filter { $0.kind == .express }
        return GroupCard(title: "Terminé aujourd'hui", detail: plural(tasks.count, "tâche")) {
            VStack(alignment: .leading, spacing: DoneSpace.s12) {
                ForEach(tasks.filter { $0.kind != .express }) { task in
                    finishedRow(task) {
                        TakeawayField(taskID: task.id, focus: $writing)
                    }
                }
                ForEach(express) { task in
                    finishedRow(task) { EmptyView() }
                }
            }
        }
    }

    private func finishedRow(_ task: TodoTask, @ViewBuilder below: () -> some View) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: DoneSpace.s8) {
            Image(systemName: "checkmark")
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(DoneColor.stateActiveText)
            VStack(alignment: .leading, spacing: DoneSpace.s2) {
                Text(task.title)
                    .doneText(.body)
                    .foregroundStyle(DoneColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                below()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func unfinishedRow(_ task: TodoTask) -> some View {
        // Deux étages : le choix (Demain, Plus tard…) à droite laisse peu de place au titre.
        HStack(spacing: DoneSpace.s12) {
            TaskRowContent(task: task)
            if Planner.needsBreakdown(action: task, root: task, in: model.index) {
                Button("Découper…") { breakdownTask = task }
                    .buttonStyle(DoneButtonStyle(kind: .plain, compact: true))
            }
            DoneSegmented(
                selection: Binding(
                    get: { decisions[task.id, default: .tomorrow] },
                    set: { decisions[task.id] = $0 }
                ),
                options: Review.Decision.allCases.map { (value: $0, title: $0.label) }
            )
        }
        .padding(.horizontal, DoneSpace.s8)
        .padding(.vertical, DoneSpace.s4)
        .frame(minHeight: 46)
    }
}
