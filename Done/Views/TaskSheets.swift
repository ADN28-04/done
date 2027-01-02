import SwiftUI

// MARK: Fiche d'une tâche

/// Fiche d'une tâche : titre, notes, liste, priorité, type, échéance, blocage et étapes.
/// Les étapes s'ajoutent et se cochent tout de suite ; le reste attend « Enregistrer ».
struct TaskEditorSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let taskID: String

    @State private var draft: TodoTask?
    @State private var confirmDelete = false
    /// Le brouillon de Claude, ouvert par-dessus la fiche.
    @State private var showDraft = false
    /// Cochée depuis son brouillon : la fiche se ferme après lui.
    @State private var closesAfterDraft = false
    @FocusState private var takeawayFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let task = Binding($draft) {
                form(task)
            } else {
                Text("Cette tâche n'existe plus.")
                    .doneText(.body)
                    .foregroundStyle(DoneColor.textSecondary)
                HStack {
                    Spacer()
                    Button("Fermer") { dismiss() }
                        .buttonStyle(DoneButtonStyle())
                        .keyboardShortcut(.cancelAction)
                }
                .padding(.top, DoneSpace.s20)
            }
        }
        .padding(DoneSpace.s24)
        .frame(width: 600)
        .background(DoneColor.bgCanvas)
        .onAppear {
            if draft == nil { draft = model.store[taskID] }
        }
        // Répondre à Claude ou jeter son brouillon change la tâche pendant que la fiche est ouverte.
        .onChange(of: model.store[taskID]) { old, new in
            if let old, let new { draft?.followDraft(from: old, to: new) }
        }
        .sheet(isPresented: $showDraft, onDismiss: { if closesAfterDraft { dismiss() } }) {
            DraftSheet(taskID: taskID) { task in
                // D'abord ce qu'on a changé dans la fiche, puis la coche.
                if let draft { model.update(draft) }
                model.completeSoon(task)
                closesAfterDraft = true
            }
            .environment(model)
        }
    }

    @ViewBuilder
    private func form(_ task: Binding<TodoTask>) -> some View {
        let parent = task.wrappedValue.parentID.flatMap { model.store[$0] }
        Eyebrow(text: parent.map { "Étape de « \($0.title) »" } ?? model.projectName(task.wrappedValue.projectID))
        HStack(alignment: .firstTextBaseline, spacing: DoneSpace.s12) {
            TextField("Titre", text: task.title)
                .textFieldStyle(.plain)
                .font(.done(.displayM))
                .foregroundStyle(DoneColor.textPrimary)
                .onSubmit(save)
            if let prepared = model.draft(for: taskID) {
                DraftSign(state: prepared.state) { showDraft = true }
            }
        }
        .padding(.top, DoneSpace.s8)
        // Cochée, ou rouverte avec sa phrase.
        if !task.wrappedValue.isOpen || model.store[taskID]?.takeaway.isEmpty == false {
            VStack(alignment: .leading, spacing: DoneSpace.s8) {
                Eyebrow(text: "À retenir")
                    .padding(.leading, DoneSpace.s2)
                TextField("Ce que tu as fait, en une phrase", text: task.takeaway)
                    .focused($takeawayFocused)
                    .doneField(focused: takeawayFocused)
            }
            .padding(.top, DoneSpace.s12)
        }
        NotesEditor(text: task.notes)
            .padding(.top, DoneSpace.s12)

        TaskDetailsCard(
            projectID: task.projectID,
            tags: task.tags,
            priority: task.priority,
            kind: task.kind,
            due: task.due,
            recurrence: task.recurrence,
            listLocked: parent != nil
        ) {
            BlockedRow(isBlocked: task.isBlocked)
            PreparedRow(isPrepared: task.claudePrepares, isReservedAbove: parent.map { model.store.isReserved($0) } ?? false)
        }
        .padding(.top, DoneSpace.s16)
        if task.wrappedValue.isBlocked, let note = model.resumeNote(for: taskID) {
            Text(note.text)
                .doneText(.caption)
                .foregroundStyle(DoneColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, DoneSpace.s6)
                .padding(.top, DoneSpace.s8)
        }

        TaskStepsCard(task: task.wrappedValue)
            .padding(.top, DoneSpace.s20)

        TaskNotesList(taskID: taskID)
            .padding(.top, DoneSpace.s20)

        HStack(spacing: DoneSpace.s8) {
            Button("Supprimer…") { confirmDelete = true }
                .buttonStyle(DoneButtonStyle(kind: .plain))
            Spacer()
            Button("Annuler") { dismiss() }
                .buttonStyle(DoneButtonStyle())
                .keyboardShortcut(.cancelAction)
            Button("Enregistrer", action: save)
                .buttonStyle(DoneButtonStyle(kind: .primary))
                .keyboardShortcut(.return, modifiers: .command)
                .help("⌘ Entrée")
        }
        .padding(.top, DoneSpace.s24)
        .confirmationDialog("Supprimer « \(task.wrappedValue.title) » ?", isPresented: $confirmDelete) {
            Button("Supprimer", role: .destructive) {
                model.delete(task.wrappedValue)
                dismiss()
            }
        } message: {
            Text(model.index.children(of: taskID).isEmpty ? "C'est définitif." : "Ses étapes aussi. C'est définitif.")
        }
    }

    private func save() {
        if let draft { model.update(draft) }
        dismiss()
    }
}

// MARK: Détails partagés

/// Étapes d'une tâche : ajoutées et cochées tout de suite. Dans la fiche et le panneau de détail.
struct TaskStepsCard: View {
    @Environment(AppModel.self) private var model
    let task: TodoTask
    @State private var newStep = ""
    /// L'étape dont on relit le brouillon.
    @State private var drafting: TodoTask?
    @FocusState private var stepFocused: Bool

    var body: some View {
        let steps = model.index.children(of: task.id)
        return VStack(alignment: .leading, spacing: DoneSpace.s8) {
            Eyebrow(text: steps.isEmpty ? "Étapes" : plural(steps.count, "étape"))
                .padding(.leading, DoneSpace.s2)
            VStack(spacing: 0) {
                ForEach(steps) { step in
                    HStack(spacing: DoneSpace.s12) {
                        TaskCheckbox(isDone: model.finishing.contains(step.id), title: step.title) {
                            model.toggleSoon(step)
                        }
                        Text(step.title)
                            .doneText(.body)
                            .foregroundStyle(DoneColor.textPrimary)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        if let draft = model.draft(for: step.id) {
                            DraftSign(state: draft.state) { drafting = step }
                        }
                        if step.isBlocked {
                            StateChip(kind: .blocked, title: "Bloquée")
                        }
                    }
                    .padding(.horizontal, DoneSpace.s12)
                    .frame(height: 40)
                    Hairline().padding(.horizontal, DoneSpace.s12)
                }
                HStack(spacing: DoneSpace.s12) {
                    Image(systemName: "plus")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(DoneColor.stateActiveText)
                        .frame(width: 20)
                    TextField("Ajouter une étape", text: $newStep)
                        .textFieldStyle(.plain)
                        .font(.done(.body))
                        .focused($stepFocused)
                        .onSubmit(addStep)
                }
                .padding(.horizontal, DoneSpace.s12)
                .frame(height: 40)
            }
            .doneCard()
        }
        .sheet(item: $drafting) { step in
            DraftSheet(taskID: step.id) { model.completeSoon($0) }
                .environment(model)
        }
    }

    private func addStep() {
        guard model.addTask(newStep, projectID: task.projectID, parentID: task.id) != nil else { return }
        newStep = ""
        stepFocused = true
    }
}

/// La ligne « Bloquée » des détails d'une tâche existante.
struct BlockedRow: View {
    @Binding var isBlocked: Bool

    var body: some View {
        Hairline().padding(.horizontal, DoneSpace.s16)
        DetailRow("Bloquée") {
            Toggle("Bloquée", isOn: $isBlocked)
                .toggleStyle(.switch)
                .labelsHidden()
                .tint(DoneColor.stateActive)
        }
    }
}

/// La ligne « Préparée par Claude » des détails d'une tâche existante : coupée, Claude n'en lit pas les
/// notes et n'y écrit pas de brouillon.
struct PreparedRow: View {
    @Binding var isPrepared: Bool
    /// Coupé sur la tâche dont c'est une étape : l'étape suit.
    let isReservedAbove: Bool

    var body: some View {
        Hairline().padding(.horizontal, DoneSpace.s16)
        DetailRow("Préparée par Claude", note: note) {
            Toggle("Préparée par Claude", isOn: isReservedAbove ? .constant(false) : $isPrepared)
                .toggleStyle(.switch)
                .labelsHidden()
                .tint(DoneColor.stateActive)
                .disabled(isReservedAbove)
        }
    }

    private var note: String {
        if isReservedAbove { return "Coupé sur la tâche dont c'est une étape." }
        return isPrepared
            ? "Claude lit ses notes et peut écrire un brouillon."
            : "Claude n'en voit que le titre et de quoi planifier, jamais les notes."
    }
}

/// Détails communs à la fiche et à la capture : liste, étiquettes, priorité, type et échéance, dans
/// une carte. La fiche et le panneau de détail y ajoutent « Bloquée » et « Préparée par Claude ».
struct TaskDetailsCard<Extra: View>: View {
    @Environment(AppModel.self) private var model
    @Binding var projectID: String?
    @Binding var tags: [String]
    @Binding var priority: Int
    @Binding var kind: TaskKind
    @Binding var due: Date?
    /// Répétition : absente pour une étape.
    var recurrence: Binding<Recurrence?>?
    /// Une étape reste dans la liste de sa tâche et suit ses étiquettes.
    var listLocked = false
    /// Le panneau de détail : le type et l'échéance en menus, les étiquettes sous leur libellé.
    var isNarrow = false
    let extra: Extra

    init(
        projectID: Binding<String?>,
        tags: Binding<[String]>,
        priority: Binding<Int>,
        kind: Binding<TaskKind>,
        due: Binding<Date?>,
        recurrence: Binding<Recurrence?>? = nil,
        listLocked: Bool = false,
        isNarrow: Bool = false,
        @ViewBuilder extra: () -> Extra
    ) {
        _projectID = projectID
        _tags = tags
        _priority = priority
        _kind = kind
        _due = due
        self.recurrence = recurrence
        self.listLocked = listLocked
        self.isNarrow = isNarrow
        self.extra = extra()
    }

    var body: some View {
        VStack(spacing: 0) {
            DetailRow("Liste") {
                Menu {
                    Button("Inbox") { projectID = nil }
                    ForEach(model.projects) { project in
                        Button(model.projectName(project.id)) { projectID = project.id }
                    }
                } label: {
                    // Dans le panneau, un sous-projet va sans son projet : le chemin entier ne tient pas.
                    Text(isNarrow ? projectID.flatMap { model.project($0) }?.name ?? "Inbox" : model.projectName(projectID))
                        .font(.done(.body))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .disabled(listLocked)
                .help(listLocked ? "Une étape reste dans la liste de sa tâche" : "Ranger la tâche (\(model.projectName(projectID)))")
            }
            if !listLocked {
                Hairline().padding(.horizontal, DoneSpace.s16)
                if isNarrow {
                    VStack(alignment: .leading, spacing: DoneSpace.s8) {
                        Text("Étiquettes")
                            .doneText(.body)
                            .foregroundStyle(DoneColor.textPrimary)
                        TagEditor(tags: $tags, tokensWidth: 140)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, DoneSpace.s16)
                    .padding(.vertical, DoneSpace.s12)
                } else {
                    DetailRow("Étiquettes") {
                        TagEditor(tags: $tags)
                    }
                }
            }
            Hairline().padding(.horizontal, DoneSpace.s16)
            DetailRow("Priorité") {
                DoneSegmented(selection: $priority, options: (1...4).map { (value: $0, title: "P\($0)") })
            }
            Hairline().padding(.horizontal, DoneSpace.s16)
            DetailRow("Type") {
                if isNarrow {
                    Menu {
                        ForEach(TaskKind.allCases) { option in
                            Button(option.label) { kind = option }
                        }
                    } label: {
                        Text(kind.label)
                            .font(.done(.body))
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                } else {
                    DoneSegmented(selection: $kind, options: TaskKind.allCases.map { (value: $0, title: $0.label) })
                }
            }
            Hairline().padding(.horizontal, DoneSpace.s16)
            DetailRow("Échéance") {
                DueControl(due: $due, isNarrow: isNarrow)
            }
            if let recurrence, !listLocked {
                Hairline().padding(.horizontal, DoneSpace.s16)
                DetailRow("Répétition") {
                    RecurrenceMenu(recurrence: recurrence, due: $due)
                }
            }
            extra
        }
        .doneCard()
    }
}

extension TaskDetailsCard where Extra == EmptyView {
    init(projectID: Binding<String?>, tags: Binding<[String]>, priority: Binding<Int>, kind: Binding<TaskKind>, due: Binding<Date?>, recurrence: Binding<Recurrence?>? = nil) {
        self.init(projectID: projectID, tags: tags, priority: priority, kind: kind, due: due, recurrence: recurrence) { EmptyView() }
    }
}

/// Menu de la répétition : jamais, chaque jour, jours ouvrés, certains jours de la semaine, toutes les
/// deux semaines, chaque mois. Une tâche qui devient récurrente sans échéance prend la première date.
struct RecurrenceMenu: View {
    @Binding var recurrence: Recurrence?
    @Binding var due: Date?
    var help = "Cochée, la tâche revient à l'échéance suivante"

    var body: some View {
        Menu {
            Button("Jamais") { recurrence = nil }
            Divider()
            Button("Chaque jour") { set(.daily) }
            Button("Jours ouvrés") { set(.weekdays) }
            Menu("Chaque semaine") {
                ForEach(Recurrence.weekOrder, id: \.self) { day in
                    Toggle(Recurrence.dayName(day).capitalized, isOn: dayBinding(day))
                }
            }
            Button("Toutes les deux semaines") { set(.biweekly) }
            Button("Chaque mois") { set(.monthly(0)) }
        } label: {
            Text(recurrence?.label ?? "Jamais")
                .font(.done(.body))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help(help)
    }

    private var weeklyDays: Set<Int> {
        if case .weekly(let days) = recurrence { return days }
        return []
    }

    private func dayBinding(_ day: Int) -> Binding<Bool> {
        Binding(
            get: { weeklyDays.contains(day) },
            set: { on in
                var days = weeklyDays
                if on { days.insert(day) } else { days.remove(day) }
                if days.isEmpty {
                    recurrence = nil
                } else {
                    set(.weekly(days))
                }
            }
        )
    }

    /// La répétition, rendue précise par l'échéance ; sans échéance, la première date à partir d'aujourd'hui.
    private func set(_ value: Recurrence) {
        let day = due ?? value.first(onOrAfter: .now)
        due = Calendar.current.startOfDay(for: day)
        recurrence = value.anchored(to: day)
    }
}

/// Étiquettes d'une tâche : jetons retirables, un champ pour en créer une, et le menu des étiquettes
/// existantes. Une étiquette tapée est ajoutée avec Entrée, ou en quittant le champ.
struct TagEditor: View {
    @Environment(AppModel.self) private var model
    @Binding var tags: [String]
    /// Place des jetons ; au-delà, ils défilent.
    var tokensWidth: CGFloat = 240
    @State private var newTag = ""
    @FocusState private var focused: Bool

    var body: some View {
        let available = model.tags.filter { known in
            !tags.contains { $0.caseInsensitiveCompare(known) == .orderedSame }
        }
        HStack(spacing: DoneSpace.s6) {
            if !tags.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: DoneSpace.s4) {
                        ForEach(tags, id: \.self) { tag in
                            token(tag)
                        }
                    }
                }
                .scrollIndicators(.never)
                .frame(maxWidth: tokensWidth)
                .fixedSize(horizontal: true, vertical: false)
            }
            TextField("Ajouter", text: $newTag)
                .textFieldStyle(.plain)
                .font(.done(.body))
                .frame(width: 84)
                .focused($focused)
                .onSubmit(commit)
                .onChange(of: focused) {
                    if !focused { commit() }
                }
            if !available.isEmpty {
                Menu {
                    ForEach(available, id: \.self) { tag in
                        Button(tag) { tags.append(tag) }
                    }
                } label: {
                    Image(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Étiquettes existantes")
            }
        }
    }

    private func token(_ tag: String) -> some View {
        HStack(spacing: DoneSpace.s4) {
            Text(tag)
                .lineLimit(1)
            Button {
                tags.removeAll { $0 == tag }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 8, weight: .bold))
                    .frame(width: 12, height: 12)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Retirer « \(tag) »")
        }
        .font(.sans(12, .medium))
        .foregroundStyle(DoneColor.textPrimary)
        .padding(.leading, 10)
        .padding(.trailing, 6)
        .frame(height: 24)
        .background(DoneColor.actionSecondary, in: Capsule(style: .continuous))
        .fixedSize()
    }

    private func commit() {
        let name = newTag.trimmingCharacters(in: .whitespacesAndNewlines)
        newTag = ""
        guard !name.isEmpty else { return }
        tags = TaskStore.normalizedTags(tags + [name], known: model.tags)
    }
}

/// Ligne de détail : libellé à gauche, contrôle à droite, 44 de haut.
struct DetailRow<Trailing: View>: View {
    let title: String
    /// Ce que le réglage change, sous son nom.
    let note: String?
    let trailing: Trailing

    init(_ title: String, note: String? = nil, @ViewBuilder trailing: () -> Trailing) {
        self.title = title
        self.note = note
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: DoneSpace.s12) {
            VStack(alignment: .leading, spacing: DoneSpace.s2) {
                Text(title)
                    .doneText(.body)
                    .foregroundStyle(DoneColor.textPrimary)
                if let note {
                    Text(note)
                        .doneText(.caption)
                        .foregroundStyle(DoneColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
        .padding(.horizontal, DoneSpace.s16)
        .padding(.vertical, note == nil ? 0 : 10)
        .frame(minHeight: 44)
    }
}

/// Notes de la tâche, sur plusieurs lignes.
struct NotesEditor: View {
    @Binding var text: String
    var height: CGFloat = 84

    var body: some View {
        ZStack(alignment: .topLeading) {
            if text.isEmpty {
                Text("Notes, liens, contexte")
                    .doneText(.body)
                    .foregroundStyle(DoneColor.textSecondary)
                    .padding(.top, DoneSpace.s8)
                    .padding(.leading, 13)
                    .allowsHitTesting(false)
            }
            TextEditor(text: $text)
                .font(.done(.body))
                .foregroundStyle(DoneColor.textPrimary)
                .scrollContentBackground(.hidden)
                .padding(8)
        }
        .frame(height: height)
        .background(DoneColor.bgCanvas, in: RoundedRectangle(cornerRadius: DoneRadius.sm, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: DoneRadius.sm, style: .continuous).strokeBorder(DoneColor.borderControl, lineWidth: 1))
    }
}

/// Échéance : aucune, aujourd'hui, demain ou un jour choisi ; en menu quand la place manque (`isNarrow`).
struct DueControl: View {
    @Binding var due: Date?
    var isNarrow = false

    var body: some View {
        let today = Calendar.current.startOfDay(for: .now)
        HStack(spacing: DoneSpace.s6) {
            if let value = due {
                DatePicker(
                    "Échéance",
                    selection: Binding(get: { value }, set: { due = Calendar.current.startOfDay(for: $0) }),
                    displayedComponents: .date
                )
                .labelsHidden()
                if isNarrow {
                    Button {
                        due = nil
                    } label: {
                        Image(systemName: "xmark")
                    }
                    .buttonStyle(DoneIconButtonStyle(compact: true, bare: true))
                    .help("Retirer l'échéance")
                } else {
                    Button("Retirer") { due = nil }
                        .buttonStyle(DoneButtonStyle(kind: .plain, compact: true))
                }
            } else if isNarrow {
                Menu {
                    Button("Aujourd'hui") { due = today }
                    Button("Demain") { due = Calendar.current.date(byAdding: .day, value: 1, to: today) }
                    Button("Dans une semaine") { due = Calendar.current.date(byAdding: .day, value: 7, to: today) }
                    Button("Choisir…") { due = today }
                } label: {
                    Text("Aucune")
                        .font(.done(.body))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            } else {
                Button("Aujourd'hui") { due = today }
                    .buttonStyle(DoneButtonStyle(compact: true))
                Button("Demain") { due = Calendar.current.date(byAdding: .day, value: 1, to: today) }
                    .buttonStyle(DoneButtonStyle(compact: true))
                Button("Choisir…") { due = today }
                    .buttonStyle(DoneButtonStyle(kind: .plain, compact: true))
            }
        }
    }
}

// MARK: Capture

/// Saisie d'une nouvelle tâche, avec tous ses détails d'emblée : titre, notes, liste, priorité,
/// type, échéance et étapes. Entrée dans le titre ajoute tout de suite ; ⌘ Entrée ajoute depuis
/// n'importe quel champ. Sert à la feuille ⌘N et à la fenêtre flottante du raccourci global.
struct CaptureForm: View {
    @Environment(AppModel.self) private var model
    @Binding var draft: TaskDraft
    /// Change pour redonner le focus au titre (fenêtre flottante réutilisée d'une ouverture à l'autre).
    var focusRequest = 0
    let onCancel: () -> Void
    let onAdded: (TodoTask) -> Void

    @State private var newStep = ""
    @FocusState private var focus: Field?

    private enum Field {
        case title, step
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Eyebrow(text: "Nouvelle tâche")
            TextField("Ce que tu as à faire", text: $draft.title)
                .textFieldStyle(.plain)
                .font(.done(.displayM))
                .foregroundStyle(DoneColor.textPrimary)
                .focused($focus, equals: .title)
                .onSubmit(add)
                .padding(.top, DoneSpace.s8)
            // « demain p1 #Shop » à la fin du titre : ce qui est compris remplit la fiche à l'ajout.
            QuickEntryHint(entry: entry)
                .padding(.top, DoneSpace.s6)
                .animation(DoneMotion.hover, value: entry.pieces)
            NotesEditor(text: $draft.notes, height: 64)
                .padding(.top, DoneSpace.s12)
            TaskDetailsCard(projectID: $draft.projectID, tags: $draft.tags, priority: $draft.priority, kind: $draft.kind, due: $draft.due, recurrence: $draft.recurrence)
                .padding(.top, DoneSpace.s16)
            stepsSection
                .padding(.top, DoneSpace.s20)
            HStack(spacing: DoneSpace.s8) {
                Spacer()
                Button("Annuler", action: onCancel)
                    .buttonStyle(DoneButtonStyle())
                    .keyboardShortcut(.cancelAction)
                Button("Ajouter", action: add)
                    .buttonStyle(DoneButtonStyle(kind: .primary))
                    .keyboardShortcut(.return, modifiers: .command)
                    .disabled(!draft.hasTitle)
                    .help("⌘ Entrée")
            }
            .padding(.top, DoneSpace.s24)
        }
        .onAppear { focus = .title }
        .onChange(of: focusRequest) { focus = .title }
    }

    private var stepsSection: some View {
        VStack(alignment: .leading, spacing: DoneSpace.s8) {
            Eyebrow(text: draft.steps.isEmpty ? "Étapes" : plural(draft.steps.count, "étape"))
                .padding(.leading, DoneSpace.s2)
            VStack(spacing: 0) {
                ForEach(Array(draft.steps.enumerated()), id: \.offset) { index, step in
                    HStack(spacing: DoneSpace.s12) {
                        Text("\(index + 1)")
                            .font(.done(.numericS))
                            .foregroundStyle(DoneColor.textSecondary)
                            .frame(width: 20)
                        Text(step)
                            .doneText(.body)
                            .foregroundStyle(DoneColor.textPrimary)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        Button {
                            draft.steps.remove(at: index)
                        } label: {
                            Image(systemName: "xmark")
                                .font(.system(size: 10, weight: .semibold))
                                .frame(width: 20, height: 20)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(DoneColor.textSecondary)
                        .help("Retirer l'étape")
                    }
                    .padding(.horizontal, DoneSpace.s12)
                    .frame(height: 36)
                    Hairline().padding(.horizontal, DoneSpace.s12)
                }
                HStack(spacing: DoneSpace.s12) {
                    Image(systemName: "plus")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(DoneColor.stateActiveText)
                        .frame(width: 20)
                    TextField("Ajouter une étape", text: $newStep)
                        .textFieldStyle(.plain)
                        .font(.done(.body))
                        .focused($focus, equals: .step)
                        .onSubmit(addStep)
                }
                .padding(.horizontal, DoneSpace.s12)
                .frame(height: 36)
            }
            .doneCard()
        }
    }

    private func addStep() {
        let step = newStep.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !step.isEmpty else { return }
        draft.steps.append(step)
        newStep = ""
        focus = .step
    }

    private var entry: QuickEntry {
        QuickEntry.parse(draft.title)
    }

    private func add() {
        var complete = draft.applying(entry)
        // Une étape tapée sans Entrée n'est pas perdue.
        let pending = newStep.trimmingCharacters(in: .whitespacesAndNewlines)
        if !pending.isEmpty { complete.steps.append(pending) }
        guard let task = model.addTask(complete) else {
            focus = .title
            return
        }
        newStep = ""
        onAdded(task)
    }
}

/// ⌘N ou « + », depuis n'importe quel écran, même en session. Peut partir d'un titre déjà tapé
/// dans une liste (« Détails… »).
struct CaptureSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var draft: TaskDraft
    private let onAdded: (TodoTask) -> Void

    init(draft: TaskDraft = TaskDraft(), onAdded: @escaping (TodoTask) -> Void = { _ in }) {
        _draft = State(initialValue: draft)
        self.onAdded = onAdded
    }

    var body: some View {
        CaptureForm(draft: $draft, onCancel: { dismiss() }, onAdded: { task in
            onAdded(task)
            dismiss()
        })
        .padding(DoneSpace.s24)
        .frame(width: 560)
        .background(DoneColor.bgCanvas)
    }
}
