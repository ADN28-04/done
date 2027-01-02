import SwiftUI

/// Panneau de détail d'une tâche, à droite de Listes, dans l'inspecteur de macOS : on règle la tâche sans
/// quitter la liste. Rien à valider, chaque changement s'enregistre aussitôt ; le titre et les notes, une
/// demi-seconde après la dernière frappe, et quand on passe à autre chose.
///
/// La vue se crée pour une tâche (`.id(task.id)`). `task` est sa version à jour, relue à chaque changement.
struct TaskPanel: View {
    @Environment(AppModel.self) private var model
    let task: TodoTask
    let onBreakdown: () -> Void
    /// Ouvre ce que Claude a préparé pour la tâche.
    let onDraft: () -> Void
    let onDelete: () -> Void

    @State private var title: String
    @State private var notes: String
    /// Rouverte avec sa phrase « À retenir » : elle se relit et se corrige ici. Cochée, le panneau se referme.
    @State private var showsTakeaway: Bool
    @FocusState private var takeawayFocus: String?

    init(task: TodoTask, onBreakdown: @escaping () -> Void, onDraft: @escaping () -> Void, onDelete: @escaping () -> Void) {
        self.task = task
        self.onBreakdown = onBreakdown
        self.onDraft = onDraft
        self.onDelete = onDelete
        _title = State(initialValue: task.title)
        _notes = State(initialValue: task.notes)
        _showsTakeaway = State(initialValue: !task.takeaway.isEmpty)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DoneSpace.s16) {
                header
                if showsTakeaway {
                    VStack(alignment: .leading, spacing: DoneSpace.s8) {
                        Eyebrow(text: "À retenir")
                            .padding(.leading, DoneSpace.s2)
                        TakeawayField(taskID: task.id, isFramed: true, focus: $takeawayFocus)
                    }
                }
                // Une express se fait en passant : ni plan, ni découpage.
                if task.kind != .express {
                    actions
                }
                TaskDetailsCard(
                    projectID: binding(\.projectID),
                    tags: binding(\.tags),
                    priority: binding(\.priority),
                    kind: binding(\.kind),
                    due: due,
                    recurrence: binding(\.recurrence),
                    listLocked: task.parentID != nil,
                    isNarrow: true
                ) {
                    BlockedRow(isBlocked: binding(\.isBlocked))
                    PreparedRow(
                        isPrepared: binding(\.claudePrepares),
                        isReservedAbove: task.parentID.flatMap { model.store[$0] }.map { model.store.isReserved($0) } ?? false
                    )
                }
                if task.isBlocked, let note = model.resumeNote(for: task.id) {
                    Text(note.text)
                        .doneText(.caption)
                        .foregroundStyle(DoneColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, DoneSpace.s2)
                }
                VStack(alignment: .leading, spacing: DoneSpace.s8) {
                    Eyebrow(text: "Notes")
                        .padding(.leading, DoneSpace.s2)
                    NotesEditor(text: $notes, height: 112)
                }
                TaskStepsCard(task: task)
                TaskNotesList(taskID: task.id)
                Button("Supprimer…", action: onDelete)
                    .buttonStyle(DoneButtonStyle(kind: .plain, compact: true))
            }
            .padding(DoneSpace.s16)
        }
        .scrollIndicators(.never)
        .background(DoneColor.bgCanvas)
        // Une frappe relance l'attente ; la dernière s'enregistre.
        .task(id: [title, notes]) {
            try? await Task.sleep(for: .milliseconds(500))
            guard !Task.isCancelled else { return }
            saveText()
        }
        .onDisappear(perform: saveText)
        // Changés ailleurs (la fiche, le connecteur) : le panneau suit, sauf si l'on est en train d'écrire.
        .onChange(of: task.title) { old, new in
            if title == old { title = new }
        }
        .onChange(of: task.notes) { old, new in
            if notes == old { notes = new }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: DoneSpace.s6) {
            if let parent = task.parentID.flatMap({ model.store[$0] }) {
                Eyebrow(text: "Étape de « \(parent.title) »")
                    .lineLimit(1)
            }
            HStack(alignment: .top, spacing: DoneSpace.s12) {
                TaskCheckbox(isDone: model.finishing.contains(task.id), bursts: true, title: task.title) {
                    model.toggleSoon(task)
                }
                VStack(alignment: .leading, spacing: DoneSpace.s4) {
                    TextField("Titre", text: $title, axis: .vertical)
                        .textFieldStyle(.plain)
                        .font(.done(.displayM))
                        .foregroundStyle(DoneColor.textPrimary)
                        .lineLimit(1...6)
                        .onSubmit(saveText)
                    if let draft = model.draft(for: task.id) {
                        DraftSign(state: draft.state, open: onDraft)
                    }
                }
            }
        }
    }

    private var actions: some View {
        HStack(spacing: DoneSpace.s8) {
            if model.planIDs.contains(task.id) {
                StateChip(kind: .inPlan, title: "Dans le plan")
                    .frame(height: 28)
            } else {
                Button("Ajouter au plan") { model.addToPlan(task.id) }
                    .buttonStyle(DoneButtonStyle(compact: true))
                    .disabled(model.planIDs.count >= Rules.maxPlanSize)
            }
            Button("Découper…", action: onBreakdown)
                .buttonStyle(DoneButtonStyle(compact: true))
                .help("Découper en étapes")
        }
    }

    // MARK: Enregistrement

    private func binding<Value>(_ key: WritableKeyPath<TodoTask, Value>) -> Binding<Value> {
        Binding(
            get: { (model.store[task.id] ?? task)[keyPath: key] },
            set: { value in edit { $0[keyPath: key] = value } }
        )
    }

    /// Une tâche récurrente a toujours une échéance : la retirer arrête aussi la répétition.
    private var due: Binding<Date?> {
        Binding(
            get: { (model.store[task.id] ?? task).due },
            set: { value in
                edit {
                    $0.due = value
                    if value == nil { $0.recurrence = nil }
                }
            }
        )
    }

    /// Modifie la version à jour de la tâche. Sans changement, rien n'est réécrit.
    private func edit(_ change: (inout TodoTask) -> Void) {
        guard let before = model.store[task.id] else { return }
        var after = before
        change(&after)
        if after != before { model.update(after) }
    }

    /// Un titre vidé n'est pas enregistré : l'ancien reste.
    private func saveText() {
        let name = title.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        edit { task in
            if !name.isEmpty { task.title = name }
            task.notes = notes
        }
    }
}
