import SwiftUI

/// Une liste de tâches : toutes les tâches, l'Inbox, un projet ou une étiquette, choisie dans la barre
/// latérale. Un projet montre ses propres tâches, puis celles de chaque sous-projet, groupées sous leur
/// nom ; « Toutes les tâches » les groupe par projet (`TaskStore.groups`).
struct TaskListView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let list: TaskList
    /// Ouvre une autre liste (le titre d'un projet).
    var open: (TaskList) -> Void = { _ in }

    @State private var newTitle = ""
    @FocusState private var addFocused: Bool
    /// La liste a le focus : ↑ ↓, Espace, ↩ et ⌘↑ ⌘↓ agissent sur la ligne choisie.
    @FocusState private var listFocused: Bool
    @State private var selectedID: String?
    @State private var hovered: String?
    @State private var dropTarget: String?
    @State private var showCompleted = false
    @State private var editing: TodoTask?
    @State private var breakdownTask: TodoTask?
    @State private var deleting: TodoTask?
    @State private var showDetails = false

    /// Une ligne, avec son niveau d'indentation.
    private struct Row: Identifiable {
        let task: TodoTask
        let depth: Int
        var id: String { task.id }
    }

    /// Un groupe de tâches et de leurs étapes ; `project` à `nil` pour celles de la liste elle-même.
    private struct ListSection: Identifiable {
        let project: Project?
        let rows: [Row]
        var id: String { project?.id ?? "self" }
    }

    /// La liste demandée, ou l'Inbox si son projet a été supprimé.
    private var current: TaskList {
        if case .project(let id) = list, model.project(id) == nil { return .inbox }
        return list
    }

    /// Une tâche ajoutée ici arrive dans cette liste.
    private func draft(titled title: String) -> TaskDraft {
        switch current {
        case .all, .inbox: TaskDraft(title: title)
        case .project(let id): TaskDraft(title: title, projectID: id)
        case .tag(let name): TaskDraft(title: title, tags: [name])
        }
    }

    private var currentTag: String? {
        if case .tag(let name) = current { return name }
        return nil
    }

    var body: some View {
        let tasks = model.topLevelTasks(in: current)
        let sections = model.store.groups(of: tasks, in: current).map { ListSection(project: $0.project, rows: flattened($0.tasks)) }
        let completed = model.completedTasks(in: current, limit: 30)
        let order = sections.flatMap { $0.rows.map(\.task) }
        VStack(alignment: .leading, spacing: 0) {
            if case .project(let id) = current, let project = model.project(id) {
                ProjectNotesCard(project: project)
                    .padding(.bottom, DoneSpace.s20)
            }
            addField
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: DoneSpace.s20) {
                        if tasks.isEmpty && sections.allSatisfy({ $0.project == nil }) {
                            emptyState
                        } else {
                            ForEach(sections) { group in
                                VStack(alignment: .leading, spacing: DoneSpace.s8) {
                                    let count = group.rows.filter { $0.depth == 0 }.count
                                    if let project = group.project {
                                        projectHeader(project, count: count)
                                    } else if current == .all && sections.count > 1 {
                                        groupTitle("Sans projet", symbol: "tray", count: count)
                                    }
                                    if group.rows.isEmpty {
                                        Text("Aucune tâche ouverte.")
                                            .doneText(.body)
                                            .foregroundStyle(DoneColor.textSecondary)
                                            .padding(.leading, DoneSpace.s6)
                                    } else {
                                        VStack(spacing: DoneSpace.s2) {
                                            ForEach(group.rows) { row in
                                                taskRow(row.task, depth: row.depth)
                                            }
                                        }
                                        .padding(DoneSpace.s6)
                                        .doneCard(radius: DoneRadius.lg)
                                    }
                                }
                            }
                        }
                        if !completed.isEmpty {
                            completedSection(completed)
                        }
                    }
                    .padding(.top, DoneSpace.s16)
                    .padding(.bottom, DoneSpace.s4)
                    // Une tâche cochée glisse hors de la liste au lieu de disparaître d'un coup.
                    .animation(
                        DoneMotion.motion(DoneMotion.travel, reduced: reduceMotion),
                        value: sections.flatMap { $0.rows.map(\.id) } + completed.map(\.id)
                    )
                }
                .scrollIndicators(.never)
                .focusable()
                .focusEffectDisabled()
                .focused($listFocused)
                .onKeyPress(keys: [.upArrow, .downArrow]) { press in
                    let offset = press.key == .upArrow ? -1 : 1
                    if press.modifiers.contains(.command) {
                        guard let selectedID else { return .ignored }
                        model.shift(selectedID, by: offset)
                    } else {
                        selectedID = ListSelection.step(selectedID, by: offset, in: order.map(\.id))
                    }
                    if let selectedID { proxy.scrollTo(selectedID) }
                    return .handled
                }
                .onKeyPress(.space) {
                    guard let task = order.first(where: { $0.id == selectedID }) else { return .ignored }
                    toggle(task)
                    return .handled
                }
                .onKeyPress(.return) {
                    guard let task = order.first(where: { $0.id == selectedID }) else { return .ignored }
                    editing = task
                    return .handled
                }
                .onKeyPress(.escape) {
                    addFocused = true
                    return .handled
                }
                .onChange(of: order.map(\.id)) { old, new in
                    selectedID = ListSelection.keep(selectedID, old: old, new: new)
                }
                // Aucune ligne n'est choisie d'office : la première flèche choisit la première (ou la dernière).
            }
            if !order.isEmpty {
                ListShortcutHints()
                    .padding(.top, DoneSpace.s12)
            }
        }
        .frame(maxWidth: 820, maxHeight: .infinity, alignment: .topLeading)
        // À l'ouverture, la liste a le focus : les raccourcis marchent tout de suite.
        .onAppear { listFocused = true }
        .padding(.horizontal, DoneSpace.s40)
        .padding(.top, DoneSpace.s12)
        .padding(.bottom, DoneSpace.s16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .navigationTitle(model.listName(current))
        .navigationSubtitle(subtitle(count: tasks.count))
        .sheet(item: $editing) { task in
            TaskEditorSheet(taskID: task.id)
                .environment(model)
        }
        .sheet(item: $breakdownTask) { task in
            BreakdownSheet(task: task)
                .environment(model)
        }
        .confirmationDialog(
            "Supprimer « \(deleting?.title ?? "") » ?",
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
            presenting: deleting
        ) { task in
            Button("Supprimer", role: .destructive) {
                model.delete(task)
                deleting = nil
            }
        } message: { task in
            Text(model.index.children(of: task.id).isEmpty ? "C'est définitif." : "Ses étapes aussi. C'est définitif.")
        }
    }

    // MARK: Saisie

    private var addField: some View {
        VStack(alignment: .leading, spacing: DoneSpace.s6) {
            addLine
            QuickEntryHint(entry: QuickEntry.parse(newTitle))
                .padding(.leading, DoneSpace.s8)
                .animation(DoneMotion.hover, value: QuickEntry.parse(newTitle).pieces)
        }
    }

    private var addLine: some View {
        HStack(spacing: DoneSpace.s8) {
            Image(systemName: "plus")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(DoneColor.stateActiveText)
            TextField("Ajouter une tâche dans « \(model.listName(current == .all ? .inbox : current)) »", text: $newTitle)
                .textFieldStyle(.plain)
                .focused($addFocused)
                .onSubmit(addTask)
                // ↓ depuis le champ : la liste prend la main.
                .onKeyPress(.downArrow) {
                    listFocused = true
                    return .handled
                }
            Button("Détails…") { showDetails = true }
                .buttonStyle(DoneButtonStyle(kind: .plain, compact: true))
                .help("Saisir la tâche avec sa priorité, son type, son échéance, ses notes et ses étapes")
        }
        .doneField(focused: addFocused, height: 36)
        .sheet(isPresented: $showDetails) {
            CaptureSheet(draft: draft(titled: newTitle)) { newTitle = "" }
                .environment(model)
        }
    }

    private var emptyState: some View {
        VStack(spacing: DoneSpace.s6) {
            Text(emptyTitle)
                .doneText(.title)
                .foregroundStyle(DoneColor.textPrimary)
            Text(emptyMessage)
                .doneText(.body)
                .foregroundStyle(DoneColor.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 340)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, DoneSpace.s48)
        .overlay(
            RoundedRectangle(cornerRadius: DoneRadius.lg, style: .continuous)
                .strokeBorder(DoneColor.stateWaiting, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
        )
    }

    // MARK: Lignes

    /// Ligne de tâche : hauteur 46, rayon md, priorité, type et échéance en colonnes. Au survol, fond
    /// surfaceHover et poignée de déplacement ; choisie au clavier, plein actionPrimary.
    private func taskRow(_ task: TodoTask, depth: Int) -> some View {
        let isHovered = hovered == task.id
        let finishing = model.finishing.contains(task.id)
        let state = RowState(hovered: isHovered, selected: listFocused && selectedID == task.id)
        return HStack(spacing: DoneSpace.s12) {
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(state.color(DoneColor.textDisabled))
                .frame(width: 10)
                .opacity(isHovered ? 1 : 0)
            TaskCheckbox(isDone: finishing, bursts: true, title: task.title) { toggle(task) }
            TaskRowContent(
                task: task,
                layout: .columns,
                isFinishing: finishing,
                showsList: currentTag != nil && task.projectID != nil,
                showsPlan: true,
                hiding: currentTag
            )
        }
        .padding(.leading, DoneSpace.s4 + CGFloat(depth) * 28)
        .padding(.trailing, 10)
        .padding(.vertical, DoneSpace.s4)
        .frame(minHeight: 46)
        .doneRow(state)
        .overlay(
            RoundedRectangle(cornerRadius: DoneRadius.md, style: .continuous)
                .strokeBorder(DoneColor.focusRing, lineWidth: dropTarget == task.id ? 2 : 0)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            selectedID = task.id
            listFocused = true
            editing = task
        }
        .onHover { inside in setHovered(task.id, inside) }
        .draggable(task.id)
        .dropDestination(for: String.self) { ids, _ in
            ids.forEach { model.move($0, before: task.id) }
            return true
        } isTargeted: { targeted in
            setDropTarget(task.id, targeted)
        }
        .contextMenu { menu(for: task) }
        .help("Cliquer pour ouvrir la tâche")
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

    @ViewBuilder
    private func menu(for task: TodoTask) -> some View {
        Button("Ouvrir…") { editing = task }
        // Une express se fait en passant : ni plan, ni découpage.
        if task.kind != .express {
            Button("Ajouter au plan du jour") { model.addToPlan(task.id) }
                .disabled(model.planIDs.contains(task.id) || model.planIDs.count >= Rules.maxPlanSize)
            Button("Découper en étapes…") { breakdownTask = task }
        }
        Divider()
        Menu("Échéance") {
            Button("Aujourd'hui") { setDue(task, inDays: 0) }
            Button("Demain") { setDue(task, inDays: 1) }
            Button("Dans une semaine") { setDue(task, inDays: 7) }
            Button("Sans échéance") { setDue(task, inDays: nil) }
        }
        Menu("Priorité") {
            ForEach(1...4, id: \.self) { priority in
                Button("P\(priority)") { edit(task.id) { $0.priority = priority } }
            }
        }
        Menu("Type") {
            ForEach(TaskKind.allCases) { kind in
                Button(kind.label) { edit(task.id) { $0.kind = kind } }
            }
        }
        if task.parentID == nil {
            Menu("Déplacer vers") {
                Button("Inbox") { edit(task.id) { $0.projectID = nil } }
                    .disabled(task.projectID == nil)
                ForEach(model.projects) { project in
                    Button(model.projectName(project.id)) { edit(task.id) { $0.projectID = project.id } }
                        .disabled(task.projectID == project.id)
                }
            }
            if !model.tags.isEmpty || !task.tags.isEmpty {
                Menu("Étiquettes") {
                    ForEach(Array(Set(model.tags + task.tags)).sorted { $0.localizedStandardCompare($1) == .orderedAscending }, id: \.self) { tag in
                        Toggle(tag, isOn: Binding(
                            get: { task.tags.contains(tag) },
                            set: { on in
                                edit(task.id) { item in
                                    if on { item.tags.append(tag) } else { item.tags.removeAll { $0 == tag } }
                                }
                            }
                        ))
                    }
                }
            }
        }
        Button(task.isBlocked ? "Débloquer" : "Marquer comme bloquée") {
            edit(task.id) { $0.isBlocked.toggle() }
        }
        Divider()
        Button("Supprimer…", role: .destructive) { deleting = task }
    }

    private func completedSection(_ tasks: [TodoTask]) -> some View {
        VStack(alignment: .leading, spacing: DoneSpace.s8) {
            Button {
                withAnimation(DoneMotion.motion(DoneMotion.move, reduced: reduceMotion)) { showCompleted.toggle() }
            } label: {
                HStack(spacing: DoneSpace.s6) {
                    Image(systemName: showCompleted ? "chevron.down" : "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(DoneColor.textSecondary)
                    Eyebrow(text: "Terminées récemment · \(tasks.count)")
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .padding(.leading, DoneSpace.s4)
            if showCompleted {
                VStack(spacing: DoneSpace.s2) {
                    ForEach(tasks) { task in
                        HStack(spacing: DoneSpace.s12) {
                            TaskCheckbox(isDone: true, title: task.title) { model.reopen(task) }
                            Text(task.title)
                                .doneText(.bodyStrong)
                                .strikethrough(true, color: DoneColor.stateOnDone)
                                .foregroundStyle(DoneColor.stateOnDone)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                            if let done = task.completedAt {
                                Text(Format.moment(done))
                                    .doneText(.caption)
                                    .foregroundStyle(DoneColor.textSecondary)
                            }
                        }
                        .padding(.horizontal, 10)
                        .frame(minHeight: 46)
                    }
                }
                .padding(DoneSpace.s6)
                .background(DoneColor.stateDone, in: RoundedRectangle(cornerRadius: DoneRadius.lg, style: .continuous))
            }
        }
    }

    // MARK: Aides

    /// Titre du groupe d'un projet : un clic l'ouvre. Dans « Toutes les tâches », un sous-projet porte le
    /// chemin complet (« Projet › Sous-projet »).
    private func projectHeader(_ project: Project, count: Int) -> some View {
        Button {
            open(.project(project.id))
        } label: {
            groupTitle(current == .all ? model.projectName(project.id) : project.name, symbol: "folder", count: count)
        }
        .buttonStyle(.plain)
        .help("Ouvrir « \(project.name) »")
    }

    private func groupTitle(_ title: String, symbol: String, count: Int) -> some View {
        HStack(spacing: DoneSpace.s8) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(DoneColor.textSecondary)
            Text(title)
                .doneText(.title)
                .foregroundStyle(DoneColor.textPrimary)
            Text("\(count)")
                .font(.done(.numericS))
                .foregroundStyle(DoneColor.textSecondary)
            Spacer()
        }
        .padding(.leading, DoneSpace.s6)
        .contentShape(Rectangle())
    }

    private func flattened(_ tasks: [TodoTask], depth: Int = 0) -> [Row] {
        tasks.flatMap { task -> [Row] in
            let children = depth < 6 ? flattened(model.index.children(of: task.id), depth: depth + 1) : []
            return [Row(task: task, depth: depth)] + children
        }
    }

    private func subtitle(count: Int) -> String {
        switch count {
        case 0: "Rien d'ouvert"
        case 1: "1 tâche ouverte"
        default: "\(count) tâches ouvertes"
        }
    }

    private var emptyTitle: String {
        switch current {
        case .all: "Aucune tâche ouverte"
        case .inbox: "Inbox vide"
        case .project: "Rien à faire ici"
        case .tag: "Aucune tâche ouverte"
        }
    }

    private var emptyMessage: String {
        switch current {
        case .all: "Une tâche ajoutée ici arrive dans l'Inbox."
        case .inbox: "Note ici tout ce qui te passe par la tête, puis range-le dans un projet ou sous une étiquette."
        case .project: "Ajoute la première tâche de ce projet dans le champ ci-dessus."
        case .tag: "Une tâche ajoutée ici porte cette étiquette."
        }
    }

    private func addTask() {
        // « demain p1 #Shop » à la fin du titre remplit l'échéance, la priorité et les étiquettes.
        guard model.addTask(draft(titled: newTitle).applying(QuickEntry.parse(newTitle))) != nil else { return }
        newTitle = ""
        addFocused = true
    }

    /// Modifie la version à jour de la tâche, pas une copie peut-être périmée.
    private func edit(_ id: String, _ change: (inout TodoTask) -> Void) {
        guard var task = model.store[id] else { return }
        change(&task)
        model.update(task)
    }

    private func setDue(_ task: TodoTask, inDays days: Int?) {
        let day = days.flatMap { Calendar.current.date(byAdding: .day, value: $0, to: Calendar.current.startOfDay(for: .now)) }
        edit(task.id) { $0.due = day }
    }

    private func setHovered(_ key: String, _ inside: Bool) {
        if inside {
            hovered = key
        } else if hovered == key {
            hovered = nil
        }
    }

    private func setDropTarget(_ key: String, _ targeted: Bool) {
        if targeted {
            dropTarget = key
        } else if dropTarget == key {
            dropTarget = nil
        }
    }
}
