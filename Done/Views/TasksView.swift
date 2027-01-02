import SwiftUI

/// Une liste de tâches : toutes les tâches, l'Inbox, un projet ou une étiquette, choisie dans la barre
/// latérale. Un projet montre ses propres tâches, puis un groupe par sous-projet ; « Toutes les tâches » a
/// un groupe par projet (`TaskStore.groups`). La barre de saisie flotte en bas, comme sur Ma journée.
///
/// Un clic ou ↩ ouvre la tâche dans le panneau de détail, à droite (`TaskPanel`) ; panneau ouvert, ↑ et ↓ y
/// font défiler les tâches.
struct TaskListView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let list: TaskList
    /// Ouvre une autre liste (le groupe d'un projet).
    var open: (TaskList) -> Void = { _ in }

    /// La liste a le focus : ↑ ↓, Espace, ↩ et ⌘↑ ⌘↓ agissent sur la ligne choisie.
    @FocusState private var listFocused: Bool
    @State private var selectedID: String?
    /// La tâche du panneau de détail. Gardée pendant qu'il se referme.
    @State private var openedID: String?
    @State private var showsPanel = false
    @State private var hovered: String?
    @State private var dropTarget: String?
    @State private var showCompleted = false
    /// Tâches terminées dont on écrit la phrase « À retenir » : leur champ reste là, même vide.
    @State private var noting: Set<String> = []
    @FocusState private var takeawayFocus: String?
    @State private var breakdownTask: TodoTask?
    /// La tâche dont on relit le brouillon de Claude.
    @State private var drafting: TodoTask?
    @State private var deleting: TodoTask?
    /// Augmente pour donner le curseur à la barre de saisie (Échap).
    @State private var captureRequests = 0
    /// Moins de 760 de large : priorité, type et durée passent à la suite de la liste, sous le titre.
    @State private var isNarrow = false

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
        let order = sections.flatMap { $0.rows.map(\.id) }
        page(sections: sections, order: order)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            // À l'ouverture, la liste a le focus : les raccourcis marchent tout de suite.
            .onAppear { listFocused = true }
            .onChange(of: order) { old, new in
                // Aucune ligne n'est choisie d'office : la première flèche choisit la première (ou la dernière).
                selectedID = ListSelection.keep(selectedID, old: old, new: new)
            }
            // La tâche ouverte est cochée ou supprimée : le panneau se referme. Rangée ailleurs, elle y
            // reste, pour finir de la régler.
            .onChange(of: openedID.map { model.store[$0]?.isOpen == true }) { _, isOpen in
                if isOpen == false { showsPanel = false }
            }
            .navigationTitle(model.listName(current))
            .navigationSubtitle(subtitle(count: tasks.count))
            .toolbar {
                ToolbarItem {
                    Button {
                        togglePanel(order: order)
                    } label: {
                        Label("Détails", systemImage: "sidebar.right")
                    }
                    .keyboardShortcut("i", modifiers: [.command, .option])
                    .disabled(order.isEmpty)
                    .help("Détails de la tâche choisie (⌥⌘I)")
                }
            }
            .inspector(isPresented: $showsPanel) {
                panel
                    .inspectorColumnWidth(min: 330, ideal: 340, max: 420)
            }
            .sheet(item: $breakdownTask) { task in
                BreakdownSheet(task: task)
                    .environment(model)
            }
            .sheet(item: $drafting) { task in
                DraftSheet(taskID: task.id) { model.completeSoon($0) }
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

    // MARK: Page

    private func page(sections: [ListSection], order: [String]) -> some View {
        let completed = model.completedTasks(in: current, limit: 30)
        return ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: DoneSpace.s16) {
                    if case .project(let id) = current, let project = model.project(id) {
                        ProjectNotesCard(project: project, isNarrow: isNarrow)
                    }
                    groups(sections, order: order, proxy: proxy)
                    if !completed.isEmpty {
                        completedCard(completed)
                    }
                    if !order.isEmpty {
                        ListShortcutHints()
                            .padding(.horizontal, DoneSpace.s16)
                    }
                }
                .padding(.leading, 40)
                .padding(.trailing, 28)
                .padding(.top, DoneSpace.s12)
                .padding(.bottom, DoneSpace.s16)
                .frame(maxWidth: .infinity, alignment: .topLeading)
                // Une tâche cochée glisse hors de la liste au lieu de disparaître d'un coup.
                .animation(DoneMotion.motion(DoneMotion.travel, reduced: reduceMotion), value: order + completed.map(\.id))
            }
            .scrollIndicators(.never)
            .onGeometryChange(for: Bool.self) { $0.size.width < 760 } action: { isNarrow = $0 }
            // La saisie flotte au bas de la page, qui défile dessous.
            .safeAreaInset(edge: .bottom, spacing: 0) {
                ListCaptureBar(
                    draft: draft(titled:),
                    placeholder: capturePlaceholder,
                    focusRequests: captureRequests,
                    onLeave: {
                        listFocused = true
                        selectedID = selectedID ?? order.last
                    }
                )
                .padding(.horizontal, 28)
                .padding(.bottom, 18)
                .frame(maxWidth: .infinity)
            }
        }
    }

    /// Les groupes, et leur clavier : ici et pas plus haut, pour qu'une espace tapée dans un champ y reste.
    private func groups(_ sections: [ListSection], order: [String], proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: DoneSpace.s16) {
            if order.isEmpty && sections.allSatisfy({ $0.project == nil }) {
                emptyState
            } else {
                ForEach(sections) { section in
                    sectionCard(section, isAlone: sections.count == 1)
                }
            }
        }
        .focusable()
        .focusEffectDisabled()
        .focused($listFocused)
        .onKeyPress(keys: [.upArrow, .downArrow]) { press in
            let offset = press.key == .upArrow ? -1 : 1
            if press.modifiers.contains(.command) {
                guard let selectedID else { return .ignored }
                model.shift(selectedID, by: offset)
            } else {
                selectedID = ListSelection.step(selectedID, by: offset, in: order)
                if showsPanel { openedID = selectedID }
            }
            if let selectedID { proxy.scrollTo(selectedID) }
            return .handled
        }
        .onKeyPress(.space) {
            guard let task = selectedID.flatMap({ model.store[$0] }) else { return .ignored }
            model.toggleSoon(task)
            return .handled
        }
        .onKeyPress(.return) {
            guard let selectedID else { return .ignored }
            showPanel(selectedID)
            return .handled
        }
        .onKeyPress(.escape) {
            if showsPanel {
                showsPanel = false
            } else {
                captureRequests += 1
            }
            return .handled
        }
    }

    /// Un groupe de lignes. Seul, il n'a pas d'en-tête : la barre d'outils dit déjà où l'on est.
    @ViewBuilder
    private func sectionCard(_ section: ListSection, isAlone: Bool) -> some View {
        let count = section.rows.filter { $0.depth == 0 }.count
        if let project = section.project {
            GroupCard(
                // Dans « Toutes les tâches », un sous-projet porte le chemin complet (« Projet › Sous-projet »).
                title: current == .all ? model.projectName(project.id) : project.name,
                detail: count == 0 ? "aucune tâche ouverte" : plural(count, "tâche"),
                hasRows: true
            ) {
                Button {
                    open(.project(project.id))
                } label: {
                    Image(systemName: "chevron.right")
                }
                .buttonStyle(DoneIconButtonStyle(compact: true, bare: true))
                .help("Ouvrir « \(project.name) »")
                .accessibilityLabel("Ouvrir \(project.name)")
            } content: {
                rows(section.rows)
            }
        } else if current == .all && !isAlone {
            GroupCard(title: "Sans projet", detail: plural(count, "tâche"), hasRows: true) {
                rows(section.rows)
            }
        } else {
            rows(section.rows)
                .padding(DoneSpace.s8)
                .doneCard()
        }
    }

    private func rows(_ rows: [Row]) -> some View {
        VStack(spacing: 0) {
            ForEach(rows) { row in
                taskRow(row.task, depth: row.depth)
            }
        }
        .frame(maxWidth: .infinity)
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
        .doneCard()
    }

    // MARK: Panneau de détail

    @ViewBuilder
    private var panel: some View {
        if let task = openedID.flatMap({ model.store[$0] }) {
            TaskPanel(task: task, onBreakdown: { breakdownTask = task }, onDraft: { drafting = task }, onDelete: { deleting = task })
                .id(task.id)
        } else {
            DoneColor.bgCanvas
        }
    }

    private func showPanel(_ id: String) {
        openedID = id
        showsPanel = true
    }

    /// Sans ligne choisie, la première de la liste.
    private func togglePanel(order: [String]) {
        if showsPanel {
            showsPanel = false
        } else if let id = selectedID ?? order.first {
            selectedID = id
            showPanel(id)
        }
    }

    // MARK: Lignes

    /// Ligne de tâche : hauteur 46, rayon md, priorité, type et échéance en colonnes. Au survol, fond
    /// surfaceHover ; choisie, plein actionPrimary, aussi longtemps que le panneau la montre.
    private func taskRow(_ task: TodoTask, depth: Int) -> some View {
        let finishing = model.finishing.contains(task.id)
        let state = RowState(hovered: hovered == task.id, selected: selectedID == task.id && (listFocused || (showsPanel && openedID == task.id)))
        return HStack(spacing: DoneSpace.s12) {
            TaskCheckbox(isDone: finishing, bursts: true, title: task.title) { model.toggleSoon(task) }
            TaskRowContent(
                task: task,
                layout: isNarrow ? .compact : .columns,
                isFinishing: finishing,
                showsList: currentTag != nil && task.projectID != nil,
                showsPlan: true,
                hiding: currentTag,
                onDraft: { drafting = task }
            )
        }
        .padding(.leading, 10 + CGFloat(depth) * 28)
        .padding(.trailing, 10)
        .padding(.vertical, DoneSpace.s4)
        .frame(minHeight: 46)
        .doneRow(state)
        .overlay(
            RoundedRectangle(cornerRadius: DoneRadius.md, style: .continuous)
                .strokeBorder(DoneColor.focusRing, lineWidth: dropTarget == task.id ? 3 : 0)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            selectedID = task.id
            listFocused = true
            showPanel(task.id)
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
        .help("Cliquer pour les détails, glisser pour déplacer")
        // Les pétales passent par-dessus les lignes voisines.
        .zIndex(finishing ? 1 : 0)
        .transition(taskRowTransition(reduced: reduceMotion))
    }

    @ViewBuilder
    private func menu(for task: TodoTask) -> some View {
        Button("Détails") {
            selectedID = task.id
            showPanel(task.id)
        }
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

    /// Les tâches cochées, repliées : un clic sur leur case les rouvre.
    private func completedCard(_ tasks: [TodoTask]) -> some View {
        GroupCard(title: "Terminées récemment", detail: "\(tasks.count)", hasRows: true) {
            Button {
                withAnimation(DoneMotion.motion(DoneMotion.move, reduced: reduceMotion)) { showCompleted.toggle() }
            } label: {
                Image(systemName: "chevron.right")
                    .rotationEffect(.degrees(showCompleted ? 90 : 0))
            }
            .buttonStyle(DoneIconButtonStyle(compact: true, bare: true))
            .help(showCompleted ? "Replier" : "Montrer")
            .accessibilityLabel(showCompleted ? "Replier les tâches terminées" : "Montrer les tâches terminées")
        } content: {
            if showCompleted {
                VStack(spacing: 0) {
                    ForEach(tasks) { task in
                        completedRow(task)
                    }
                }
                .onChange(of: takeawayFocus) { old, new in
                    if let old { noting.remove(old) }
                    if let new { noting.insert(new) }
                }
            }
        }
    }

    private func completedRow(_ task: TodoTask) -> some View {
        HStack(spacing: DoneSpace.s12) {
            TaskCheckbox(isDone: true, title: task.title) { model.reopen(task) }
            VStack(alignment: .leading, spacing: DoneSpace.s2) {
                TaskTitle(title: task.title, isFinishing: true)
                if !task.takeaway.isEmpty || noting.contains(task.id) {
                    TakeawayField(taskID: task.id, focus: $takeawayFocus)
                        .onAppear {
                            if noting.contains(task.id) { takeawayFocus = task.id }
                        }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, DoneSpace.s4)
            if task.takeaway.isEmpty, !noting.contains(task.id) {
                Button {
                    noting.insert(task.id)
                } label: {
                    Image(systemName: "square.and.pencil")
                }
                .buttonStyle(DoneIconButtonStyle(compact: true, bare: true))
                .help("Noter ce qu'il faut retenir")
                .accessibilityLabel("Noter ce qu'il faut retenir de \(task.title)")
                .opacity(hovered == task.id ? 1 : 0)
            }
            if let done = task.completedAt {
                Text(Format.moment(done))
                    .doneText(.caption)
                    .foregroundStyle(DoneColor.textSecondary)
            }
        }
        .padding(.horizontal, 10)
        .frame(minHeight: 46)
        .contentShape(Rectangle())
        .onHover { inside in hovered = inside ? task.id : (hovered == task.id ? nil : hovered) }
    }

    // MARK: Aides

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
        case .project: "Ajoute la première tâche de ce projet dans la barre de saisie, en bas."
        case .tag: "Une tâche ajoutée ici porte cette étiquette."
        }
    }

    /// « Nouvelle tâche dans Catalogue » ; depuis « Toutes les tâches », elle arrive dans l'Inbox.
    private var capturePlaceholder: String {
        switch current {
        case .all, .inbox: "Nouvelle tâche dans l'Inbox"
        case .project, .tag: "Nouvelle tâche dans \(model.listName(current))"
        }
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
