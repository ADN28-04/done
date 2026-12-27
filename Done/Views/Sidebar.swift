import SwiftUI

/// Barre latérale : les écrans, puis les projets (avec leurs sous-projets) et les étiquettes, en sections
/// repliables. Le système dessine son verre, sa marge et son rayon ; elle se replie avec ⌃⌘S ou le bouton
/// de la fenêtre. Glisser une tâche sur une liste l'y range ; un clic droit renomme, range ou supprime.
struct Sidebar: View {
    @Environment(AppModel.self) private var model
    @Environment(FocusEngine.self) private var engine
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let screen: RootView.Screen
    /// Augmente d'un quand le plan du jour vient d'être bouclé : éclat sur Ma journée.
    var planCelebrations = 0
    let open: (RootView.Screen) -> Void

    @State private var dropTarget: String?
    @State private var hoveredSection: String?
    /// Augmente d'un quand une tâche entre dans l'Inbox : son compteur saute.
    @State private var inboxArrivals = 0
    @State private var naming: Naming?
    @State private var nameDraft = ""
    @State private var deletingProject: Project?
    @State private var removingTag: String?

    @AppStorage(SettingsKey.sidebarProjectsCollapsed) private var projectsCollapsed = false
    @AppStorage(SettingsKey.sidebarTagsCollapsed) private var tagsCollapsed = false
    /// Projets dont les sous-projets sont repliés, séparés par des virgules.
    @AppStorage(SettingsKey.sidebarFoldedProjects) private var foldedProjects = ""

    private enum Naming: Identifiable {
        case new
        case newSub(Project)
        case rename(Project)
        case renameTag(String)

        var id: String {
            switch self {
            case .new: "new"
            case .newSub(let parent): "sub:" + parent.id
            case .rename(let project): project.id
            case .renameTag(let tag): "tag:" + tag
            }
        }

        var title: String {
            switch self {
            case .new: "Nouveau projet"
            case .newSub(let parent): "Nouveau sous-projet dans « \(parent.name) »"
            case .rename: "Renommer le projet"
            case .renameTag: "Renommer l'étiquette"
            }
        }

        var action: String {
            switch self {
            case .new, .newSub: "Créer"
            case .rename, .renameTag: "Renommer"
            }
        }

        var placeholder: String {
            switch self {
            case .new, .rename: "Nom du projet"
            case .newSub: "Nom du sous-projet"
            case .renameTag: "Nom de l'étiquette"
            }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 1) {
                homeItem
                listItem(.inbox, name: "Inbox", symbol: "tray", popCount: inboxArrivals)
                screenItem(.calendar, name: "Calendrier", symbol: "calendar", shortcut: "⌘2")
                screenItem(.notes, name: "Notes", symbol: "doc.text", shortcut: "⌘3")
                screenItem(.stats, name: "Stats", symbol: "chart.bar", shortcut: "⌘5")
                sectionHeader("Projets", collapsed: $projectsCollapsed) {
                    Button {
                        nameDraft = ""
                        naming = .new
                    } label: {
                        Image(systemName: "plus")
                    }
                    .buttonStyle(DoneIconButtonStyle(compact: true, bare: true))
                    .help("Nouveau projet")
                    .accessibilityLabel("Nouveau projet")
                }
                if !projectsCollapsed {
                    projectItems
                }
                if !model.tags.isEmpty {
                    sectionHeader("Étiquettes", collapsed: $tagsCollapsed) { EmptyView() }
                    if !tagsCollapsed {
                        ForEach(model.tags, id: \.self) { tag in
                            listItem(.tag(tag), name: tag, symbol: "tag")
                                .contextMenu { tagMenu(tag) }
                        }
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.bottom, DoneSpace.s12)
        }
        .scrollIndicators(.never)
        .onChange(of: model.openCount(in: .inbox)) { old, new in
            if new > old { inboxArrivals += 1 }
        }
        .alert(naming?.title ?? "", isPresented: Binding(get: { naming != nil }, set: { if !$0 { naming = nil } })) {
            TextField(naming?.placeholder ?? "Nom", text: $nameDraft)
            Button("Annuler", role: .cancel) { naming = nil }
            Button(naming?.action ?? "OK") { commitNaming() }
        }
        .confirmationDialog(
            "Supprimer le projet « \(deletingProject?.name ?? "") » ?",
            isPresented: Binding(get: { deletingProject != nil }, set: { if !$0 { deletingProject = nil } }),
            presenting: deletingProject
        ) { project in
            Button("Supprimer le projet", role: .destructive) {
                if list == .project(project.id) { open(.lists(.inbox)) }
                model.deleteProject(project.id)
                deletingProject = nil
            }
        } message: { project in
            let count = model.index.all.filter { $0.parentID == nil && $0.projectID == project.id }.count
            let tasks = count == 0 ? "Il ne contient aucune tâche ouverte." : "Ses \(count) tâche\(count > 1 ? "s" : "") passe\(count > 1 ? "nt" : "") dans l'Inbox."
            Text(model.subprojects(of: project.id).isEmpty ? tasks : tasks + " Ses sous-projets deviennent des projets.")
        }
        .confirmationDialog(
            "Retirer l'étiquette « \(removingTag ?? "") » ?",
            isPresented: Binding(get: { removingTag != nil }, set: { if !$0 { removingTag = nil } }),
            presenting: removingTag
        ) { tag in
            Button("Retirer l'étiquette", role: .destructive) {
                if list == .tag(tag) { open(.lists(.inbox)) }
                model.removeTag(tag)
                removingTag = nil
            }
        } message: { tag in
            let count = model.openCount(in: .tag(tag))
            Text("Elle disparaît de \(count == 1 ? "sa tâche" : "ses \(count) tâches") ; les tâches restent dans leur projet, ou dans l'Inbox.")
        }
    }

    /// La liste affichée, s'il y en a une.
    private var list: TaskList? {
        if case .lists(let list) = screen { return list }
        return nil
    }

    // MARK: Écrans

    /// Ma journée, avec à droite, vu d'un autre écran, le minuteur d'une session en cours, qui y ramène.
    private var homeItem: some View {
        // Chaque seconde pendant une session, pour le minuteur ; sinon chaque minute.
        let showsTimer = engine.phase != .idle && screen != .home
        return TimelineView(.periodic(from: .now, by: showsTimer ? 1 : 60)) { _ in
            NavItem(
                title: "Ma journée",
                symbol: "sun.max",
                counter: showsTimer ? engine.menuBarText : nil,
                burstCount: planCelebrations,
                isSelected: screen == .home
            ) {
                open(.home)
            }
            .help(showsTimer ? "Revenir à la session (⌘1)" : "Ma journée (⌘1)")
        }
    }

    private func screenItem(_ target: RootView.Screen, name: String, symbol: String, shortcut: String) -> some View {
        NavItem(title: name, symbol: symbol, isSelected: screen == target) { open(target) }
            .help("\(name) (\(shortcut))")
    }

    // MARK: Projets et étiquettes

    /// « Toutes les tâches », puis chaque projet suivi de ses sous-projets en retrait.
    @ViewBuilder
    private var projectItems: some View {
        listItem(.all, name: "Toutes les tâches", symbol: "list.bullet")
            .help("Toutes les tâches (⌘4)")
        ForEach(model.topLevelProjects) { project in
            let subprojects = model.subprojects(of: project.id)
            let folded = isFolded(project.id)
            listItem(
                .project(project.id),
                name: project.name,
                symbol: "folder",
                isExpanded: subprojects.isEmpty ? nil : !folded
            ) {
                toggleFold(project.id)
            }
            .contextMenu { projectMenu(project) }
            if !folded {
                ForEach(subprojects) { subproject in
                    listItem(.project(subproject.id), name: subproject.name, symbol: "folder")
                        .padding(.leading, DoneSpace.s16)
                        .contextMenu { projectMenu(subproject) }
                }
            }
        }
    }

    /// Titre de section repliable : « Projets », « Étiquettes ». Le chevron apparaît au survol, et reste
    /// quand la section est repliée. Done se souvient de l'état.
    private func sectionHeader(_ title: String, collapsed: Binding<Bool>, @ViewBuilder accessory: () -> some View) -> some View {
        HStack(spacing: DoneSpace.s4) {
            Button {
                withAnimation(DoneMotion.motion(DoneMotion.move, reduced: reduceMotion)) { collapsed.wrappedValue.toggle() }
            } label: {
                HStack(spacing: DoneSpace.s6) {
                    Text(title)
                        .font(.sans(11, .semibold))
                    Image(systemName: collapsed.wrappedValue ? "chevron.right" : "chevron.down")
                        .font(.system(size: 8, weight: .semibold))
                        .opacity(collapsed.wrappedValue || hoveredSection == title ? 1 : 0)
                    Spacer(minLength: 0)
                }
                .foregroundStyle(DoneColor.textSecondary)
                .frame(height: 28)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(collapsed.wrappedValue ? "Afficher \(title.lowercased())" : "Masquer \(title.lowercased())")
            accessory()
        }
        .padding(.leading, 10)
        .padding(.top, DoneSpace.s8)
        .onHover { inside in
            if inside {
                hoveredSection = title
            } else if hoveredSection == title {
                hoveredSection = nil
            }
        }
    }

    private func isFolded(_ id: String) -> Bool {
        foldedProjects.split(separator: ",").contains { $0 == id }
    }

    private func toggleFold(_ id: String) {
        var ids = foldedProjects.split(separator: ",").map(String.init)
        if ids.contains(id) { ids.removeAll { $0 == id } } else { ids.append(id) }
        withAnimation(DoneMotion.motion(DoneMotion.move, reduced: reduceMotion)) { foldedProjects = ids.joined(separator: ",") }
    }

    /// Une liste, avec son nombre de tâches ouvertes. Glisser une tâche dessus l'y range : projet, étiquette
    /// en plus, ou retour à l'Inbox. « Toutes les tâches » ne range rien.
    @ViewBuilder
    private func listItem(_ item: TaskList, name: String, symbol: String, popCount: Int = 0, isExpanded: Bool? = nil, onToggle: @escaping () -> Void = {}) -> some View {
        let key = Self.dropKey(item)
        let count = model.openCount(in: item)
        let row = NavItem(
            title: name,
            symbol: symbol,
            counter: count > 0 ? "\(count)" : nil,
            popCount: popCount,
            isSelected: list == item,
            isDropTarget: dropTarget == key,
            isExpanded: isExpanded,
            onToggle: onToggle
        ) {
            open(.lists(item))
        }
        if item == .all {
            row
        } else {
            row.dropDestination(for: String.self) { ids, _ in
                ids.forEach { model.file($0, into: item) }
                return true
            } isTargeted: { targeted in
                if targeted {
                    dropTarget = key
                } else if dropTarget == key {
                    dropTarget = nil
                }
            }
        }
    }

    /// Désigne une liste survolée pendant un glisser-déposer.
    private static func dropKey(_ item: TaskList) -> String {
        switch item {
        case .all: "all"
        case .inbox: "inbox"
        case .project(let id): "project:" + id
        case .tag(let tag): "tag:" + tag
        }
    }

    @ViewBuilder
    private func projectMenu(_ project: Project) -> some View {
        let siblings = project.parentID.map { model.subprojects(of: $0) } ?? model.topLevelProjects
        let hasSubprojects = !model.subprojects(of: project.id).isEmpty
        Button("Renommer…") {
            nameDraft = project.name
            naming = .rename(project)
        }
        if project.parentID == nil {
            Button("Nouveau sous-projet…") {
                nameDraft = ""
                naming = .newSub(project)
            }
        }
        Button("Monter") { model.shiftProject(project.id, by: -1) }
            .disabled(project.id == siblings.first?.id)
        Button("Descendre") { model.shiftProject(project.id, by: 1) }
            .disabled(project.id == siblings.last?.id)
        // Un projet qui a des sous-projets reste au premier niveau.
        if !hasSubprojects {
            Menu("Ranger dans") {
                ForEach(model.topLevelProjects.filter { $0.id != project.id && $0.id != project.parentID }) { parent in
                    Button(parent.name) { model.moveProject(project.id, under: parent.id) }
                }
            }
        }
        if project.parentID != nil {
            Button("Sortir du projet") { model.moveProject(project.id, under: nil) }
        }
        Divider()
        Button("Supprimer le projet…", role: .destructive) { deletingProject = project }
    }

    @ViewBuilder
    private func tagMenu(_ tag: String) -> some View {
        Button("Renommer…") {
            nameDraft = tag
            naming = .renameTag(tag)
        }
        Divider()
        Button("Retirer l'étiquette…", role: .destructive) { removingTag = tag }
    }

    private func commitNaming() {
        switch naming {
        case .new:
            if let project = model.addProject(named: nameDraft) { open(.lists(.project(project.id))) }
        case .newSub(let parent):
            if let project = model.addProject(named: nameDraft, parentID: parent.id) {
                if isFolded(parent.id) { toggleFold(parent.id) }
                open(.lists(.project(project.id)))
            }
        case .rename(let project):
            model.renameProject(project.id, to: nameDraft)
        case .renameTag(let old):
            model.renameTag(old, to: nameDraft)
            // Reste sur la vue de l'étiquette, sous son nouveau nom (ou celui de l'étiquette où elle s'est fondue).
            if list == .tag(old) {
                let name = nameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                if let renamed = model.tags.first(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) {
                    open(.lists(.tag(renamed)))
                }
            }
        case nil:
            break
        }
        naming = nil
    }
}
