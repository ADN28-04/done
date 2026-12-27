import SwiftUI

/// Rituel du matin : choisir et ordonner les tâches du jour. En tête, le titre et « Bilan du soir » ; à
/// gauche les candidates, à droite le plan et les prochaines réunions, en groupes ; en bas, « Chercher une
/// autre tâche… », puis « Fermer » et « Valider le plan ».
struct PlanView: View {
    @Environment(AppModel.self) private var model
    var onValidate: () -> Void
    /// Ferme la feuille sans enregistrer (Échap).
    var onClose: () -> Void = {}

    @State private var draft: [String] = []
    @State private var loaded = false
    @State private var showPicker = false
    @State private var hovered: String?
    @State private var dropTarget: String?
    @State private var showReview = false

    private var planSize: Int { model.rules.planSize }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: DoneSpace.s4) {
                    Text("Plan du jour")
                        .doneText(.displayM)
                        .foregroundStyle(DoneColor.textPrimary)
                    Text("Choisis \(planSize) tâche\(planSize > 1 ? "s" : ""), dans l'ordre. Le reste attendra.")
                        .doneText(.body)
                        .foregroundStyle(DoneColor.textSecondary)
                }
                Spacer()
                if model.todayPlan != nil {
                    Button(model.reviewDoneToday ? "Revoir le bilan" : "Bilan du soir") { showReview = true }
                        .buttonStyle(DoneButtonStyle(compact: true))
                }
            }
            HStack(alignment: .top, spacing: DoneSpace.s16) {
                candidateCard
                VStack(spacing: DoneSpace.s16) {
                    planCard
                    // Les trois prochaines : le plan garde la place de ses lignes.
                    MeetingsCard(limit: 3)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(.top, DoneSpace.s16)
            .frame(maxHeight: .infinity)
            // Les actions de la feuille, sur une seule ligne.
            HStack(spacing: DoneSpace.s8) {
                Button("Chercher une autre tâche…") { showPicker = true }
                    .buttonStyle(DoneButtonStyle(kind: .plain))
                    .disabled(draft.count >= Rules.maxPlanSize)
                Spacer()
                if !doneText.isEmpty {
                    Text(doneText)
                        .doneText(.caption)
                        .foregroundStyle(DoneColor.textSecondary)
                        .padding(.trailing, DoneSpace.s8)
                }
                Button("Fermer", action: onClose)
                    .buttonStyle(DoneButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button("Valider le plan", action: validate)
                    .buttonStyle(DoneButtonStyle(kind: .primary))
                    .keyboardShortcut(.defaultAction)
                    .disabled(draft.isEmpty)
            }
            .padding(.top, DoneSpace.s16)
        }
        .padding(DoneSpace.s24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear {
            if !loaded {
                // Sans plan aujourd'hui, on part des tâches reportées par le bilan de la veille.
                draft = model.planIDs.isEmpty ? model.carriedOverIDs : model.planIDs
                loaded = true
            }
        }
        .onChange(of: model.store.tasks) {
            // Retire les tâches cochées ou supprimées entre-temps.
            draft.removeAll { model.index[$0] == nil }
        }
        .sheet(isPresented: $showPicker) {
            TaskPickerView(title: "Ajouter une tâche au plan") { add($0.id) }
                .environment(model)
        }
        .sheet(isPresented: $showReview) {
            ReviewSheet()
                .environment(model)
                .modelContext(model.context)
        }
    }

    private func validate() {
        model.savePlan(draft)
        onValidate()
    }

    // MARK: Candidates

    private var candidateCard: some View {
        let candidates = model.candidates.filter { !draft.contains($0.id) }
        return GroupCard(title: "Candidates", detail: candidates.isEmpty ? nil : plural(candidates.count, "tâche"), hasRows: true) {
            if candidates.isEmpty {
                VStack(spacing: DoneSpace.s6) {
                    Text(model.index.all.isEmpty ? "Aucune tâche pour l'instant" : "Plus aucune candidate")
                        .doneText(.bodyStrong)
                        .foregroundStyle(DoneColor.textPrimary)
                    Text(model.index.all.isEmpty ? "Ajoute-les dans l'Inbox, ou avec ⌘N." : "Les tâches P1 et P2 et celles qui arrivent à échéance sont déjà dans le plan. Les autres sont dans « Chercher une autre tâche ».")
                        .doneText(.body)
                        .foregroundStyle(DoneColor.textSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 280)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(candidates) { task in
                            candidateRow(task)
                        }
                    }
                }
                .scrollIndicators(.never)
            }
        }
    }

    /// Le titre sur toute la largeur, puis la liste et les détails ; le + l'ajoute au plan.
    private func candidateRow(_ task: TodoTask) -> some View {
        let isFull = draft.count >= Rules.maxPlanSize
        return HStack(spacing: DoneSpace.s12) {
            TaskRowContent(task: task)
            Button {
                add(task.id)
            } label: {
                Image(systemName: "plus")
            }
            .buttonStyle(DoneIconButtonStyle(compact: true))
            .disabled(isFull)
            .help(isFull ? "Le plan compte déjà \(Rules.maxPlanSize) tâches" : "Ajouter au plan")
            .accessibilityLabel("Ajouter \(task.title) au plan")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, DoneSpace.s4)
        .frame(minHeight: 46)
        .doneRow(RowState(hovered: hovered == task.id))
        .contentShape(Rectangle())
        .onHover { inside in setHovered(task.id, inside) }
        .draggable(task.id)
    }

    // MARK: Aujourd'hui

    private var planCard: some View {
        GroupCard(title: "Aujourd'hui", detail: "\(draft.count) sur \(planSize)", hasRows: true) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(draft.enumerated()), id: \.element) { offset, id in
                        planRow(id, position: offset + 1)
                    }
                    if draft.count < planSize {
                        ForEach(draft.count..<planSize, id: \.self) { index in
                            emptySlot(position: index + 1)
                                .padding(.top, DoneSpace.s4)
                        }
                    }
                    if draft.count > planSize {
                        Text("Au-delà de \(planSize), les suivantes attendront.")
                            .doneText(.caption)
                            .foregroundStyle(DoneColor.textSecondary)
                            .padding(.horizontal, 10)
                            .padding(.top, DoneSpace.s4)
                    }
                }
            }
            .scrollIndicators(.never)
        }
    }

    /// Une place du plan : sa tuile (pleine jusqu'à la taille conseillée), la tâche, et une croix au survol.
    /// La ligne se glisse sur une autre pour changer l'ordre.
    @ViewBuilder
    private func planRow(_ id: String, position: Int) -> some View {
        let isHovered = hovered == id
        HStack(spacing: DoneSpace.s12) {
            NumberTile(position: position, isFilled: position <= planSize)
            Group {
                if let task = model.index[id] {
                    TaskRowContent(task: task, flag: model.carriedOverIDs.contains(id) ? "Reportée" : nil)
                } else {
                    Text("Tâche terminée ou introuvable")
                        .doneText(.body)
                        .foregroundStyle(DoneColor.textSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                draft.removeAll { $0 == id }
            } label: {
                Image(systemName: "xmark")
            }
            .buttonStyle(DoneIconButtonStyle(compact: true, bare: true))
            .opacity(isHovered ? 1 : 0)
            .help("Retirer du plan")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, DoneSpace.s4)
        .frame(minHeight: 46)
        .doneRow(RowState(hovered: isHovered))
        .overlay(
            RoundedRectangle(cornerRadius: DoneRadius.md, style: .continuous)
                .strokeBorder(DoneColor.focusRing, lineWidth: dropTarget == id ? 3 : 0)
        )
        .contentShape(Rectangle())
        .onHover { inside in setHovered(id, inside) }
        .draggable(id)
        .dropDestination(for: String.self) { items, _ in
            for item in items { place(item, onto: id) }
            return true
        } isTargeted: { targeted in
            dropTarget = targeted ? id : (dropTarget == id ? nil : dropTarget)
        }
        .help("Glisser pour changer l'ordre")
        .contextMenu {
            Button("Monter") { shift(id, by: -1) }
                .disabled(position == 1)
            Button("Descendre") { shift(id, by: 1) }
                .disabled(position == draft.count)
            Divider()
            Button("Retirer du plan") { draft.removeAll { $0 == id } }
        }
    }

    /// Place libre, en pointillé, en attendant une tâche.
    private func emptySlot(position: Int) -> some View {
        HStack(spacing: DoneSpace.s12) {
            NumberTile(position: position, isFilled: false)
            Text("Ajoute une \(position == 1 ? "1re" : "\(position)e") tâche depuis les candidates")
                .doneText(.body)
                .foregroundStyle(DoneColor.textSecondary)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .frame(height: 46)
        .overlay(
            RoundedRectangle(cornerRadius: DoneRadius.md, style: .continuous)
                .strokeBorder(DoneColor.stateWaiting, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
        )
        .contentShape(Rectangle())
        .dropDestination(for: String.self) { items, _ in
            items.forEach(add)
            return true
        }
    }

    // MARK: Aides

    private var doneText: String {
        let done = model.todayPlan?.doneIDs.count ?? 0
        switch done {
        case 0: return ""
        case 1: return "1 tâche terminée aujourd'hui"
        default: return "\(done) tâches terminées aujourd'hui"
        }
    }

    private func setHovered(_ id: String, _ inside: Bool) {
        if inside {
            hovered = id
        } else if hovered == id {
            hovered = nil
        }
    }

    private func add(_ id: String) {
        guard !draft.contains(id), draft.count < Rules.maxPlanSize, model.index[id] != nil else { return }
        draft.append(id)
    }

    /// Dépose une tâche à la place d'une autre : avant si elle remonte, après si elle descend.
    private func place(_ id: String, onto target: String) {
        guard id != target, let to = draft.firstIndex(of: target) else { return }
        if let from = draft.firstIndex(of: id) {
            draft.remove(at: from)
            draft.insert(id, at: to)
        } else if draft.count < Rules.maxPlanSize, model.index[id] != nil {
            draft.insert(id, at: to)
        }
    }

    private func shift(_ id: String, by offset: Int) {
        guard let from = draft.firstIndex(of: id) else { return }
        let to = from + offset
        guard draft.indices.contains(to) else { return }
        draft.swapAt(from, to)
    }
}

/// Tuile numérotée de 24, rayon xs : la place dans le plan. Pleine pour les tâches retenues, en contour
/// sinon ; sur une ligne choisie, déjà bleue, le fond et le chiffre s'échangent.
struct NumberTile: View {
    let position: Int
    var isFilled = true
    @Environment(\.rowState) private var rowState

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DoneRadius.xs, style: .continuous)
        let isSelected = rowState == .selected
        Text("\(position)")
            .font(.sans(13, .semibold).monospacedDigit())
            .foregroundStyle(isFilled ? (isSelected ? DoneColor.actionPrimary : DoneColor.actionOnPrimary) : DoneColor.textSecondary)
            .frame(width: 24, height: 24)
            .background(isFilled ? (isSelected ? DoneColor.actionOnPrimary : DoneColor.actionPrimary) : Color.clear, in: shape)
            .overlay {
                if !isFilled {
                    shape.strokeBorder(DoneColor.borderDefault, lineWidth: 1)
                }
            }
    }
}
