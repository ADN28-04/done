import SwiftUI

// Barre d'outils de la fenêtre. Le titre et la précision de chaque écran passent par `.navigationTitle` et
// `.navigationSubtitle`, ses contrôles par `.toolbar` : macOS dessine le verre, groupe les boutons voisins
// et dissout le contenu qui défile dessous. Ici, les pièces communes : la semaine et la recherche ⌘K.

// MARK: Semaine

/// Semaine précédente, retour à la semaine en cours, semaine suivante : Calendrier et Stats.
struct WeekNavigation: ToolbarContent {
    /// 0 pour la semaine en cours, -1 pour la précédente.
    @Binding var offset: Int
    /// « Aujourd'hui » au calendrier, « Cette semaine » dans les Stats.
    let resetTitle: String
    var canGoForward = true

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button {
                offset -= 1
            } label: {
                Label("Semaine précédente", systemImage: "chevron.left")
            }
            .help("Semaine précédente")
            Button(resetTitle) { offset = 0 }
                .disabled(offset == 0)
                .help("Revenir à la semaine en cours")
            Button {
                offset += 1
            } label: {
                Label("Semaine suivante", systemImage: "chevron.right")
            }
            .disabled(!canGoForward)
            .help("Semaine suivante")
        }
    }
}

// MARK: Recherche

extension View {
    /// La recherche globale dans la barre d'outils. `requests` augmente d'un à chaque ⌘K ; changer de
    /// `screen` ferme les résultats.
    func globalSearch(requests: Int, on screen: RootView.Screen) -> some View {
        modifier(GlobalSearchModifier(requests: requests, screen: screen))
    }
}

/// Recherche globale, sur tous les écrans : le champ est celui de macOS, dans la barre d'outils ; les
/// résultats s'ouvrent dessous, groupés (Tâches, Notes, Réunions), cinq au plus par groupe. ↑ ↓
/// choisissent, Entrée ouvre, Échap ferme. La recherche elle-même est `GlobalSearch` (Core).
private struct GlobalSearchModifier: ViewModifier {
    @Environment(AppModel.self) private var model
    let requests: Int
    let screen: RootView.Screen

    @State private var query = ""
    /// Le texte dont on montre les résultats : `query`, vidé un peu après elle.
    @State private var shownQuery = ""
    @State private var isPresented = false
    @State private var highlighted = 0
    @State private var target: SearchTarget?

    private enum SearchTarget: Identifiable {
        case task(String)
        case note(String)
        case meeting(Meeting)

        var id: String {
            switch self {
            case .task(let id): "task-" + id
            case .note(let id): "note-" + id
            case .meeting(let meeting): "meeting-" + meeting.id
            }
        }
    }

    private var results: GlobalSearch.Results {
        GlobalSearch.run(
            shownQuery,
            tasks: model.store.tasks,
            projectName: { model.projectName($0) },
            notes: NoteBook.shared.notes,
            meetings: model.store.meetings
        )
    }

    private var isSearching: Bool {
        !shownQuery.trimmingCharacters(in: .whitespaces).isEmpty
    }

    func body(content: Content) -> some View {
        content
            .overlay {
                ZStack(alignment: .topTrailing) {
                    if isSearching {
                        // Un clic à côté des résultats les ferme.
                        Color.clear
                            .contentShape(Rectangle())
                            .onTapGesture { close() }
                        resultsPanel(results)
                            .frame(width: 380)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, DoneSpace.s4)
                            .padding(.trailing, DoneSpace.s12)
                            .transition(.opacity)
                    }
                }
                .animation(DoneMotion.appear, value: isSearching)
            }
            .searchable(text: $query, isPresented: $isPresented, placement: .toolbar, prompt: "Rechercher (⌘K)")
            .onSubmit(of: .search) { openHighlighted() }
            .task(id: query) {
                // Le champ peut se vider dès qu'il perd le curseur : le clic sur un résultat aboutit avant.
                if query.isEmpty { try? await Task.sleep(for: .milliseconds(200)) }
                guard !Task.isCancelled else { return }
                shownQuery = query
                highlighted = 0
            }
            .onChange(of: requests) {
                // Déjà ouverte mais sans curseur : la refermer d'abord pour le lui rendre.
                isPresented = false
                Task { isPresented = true }
            }
            .onChange(of: screen) { close() }
            .onChange(of: isSearching) { _, searching in
                if searching {
                    SystemBridge.followArrows { move(by: $0) }
                } else {
                    SystemBridge.stopFollowingArrows()
                }
            }
            .onDisappear { SystemBridge.stopFollowingArrows() }
            .sheet(item: $target) { target in
                switch target {
                case .task(let id):
                    TaskEditorSheet(taskID: id)
                        .environment(model)
                case .note(let id):
                    NoteSheet(noteID: id)
                        .environment(model)
                case .meeting(let meeting):
                    MeetingSheet(meeting: meeting)
                        .environment(model)
                }
            }
    }

    private func resultsPanel(_ results: GlobalSearch.Results) -> some View {
        let targets = Self.targets(results)
        return VStack(alignment: .leading, spacing: DoneSpace.s4) {
            if results.isEmpty {
                Text("Aucun résultat")
                    .doneText(.body)
                    .foregroundStyle(DoneColor.textPrimary)
                    .padding(DoneSpace.s12)
            } else {
                if !results.tasks.isEmpty {
                    group("Tâches")
                    ForEach(results.tasks) { task in
                        row(symbol: "checkmark.circle", title: task.title, detail: model.projectName(task.projectID), index: index(of: "task-" + task.id, in: targets)) {
                            open(.task(task.id))
                        }
                    }
                }
                if !results.notes.isEmpty {
                    group("Notes")
                    ForEach(results.notes) { note in
                        row(symbol: note.kind.symbol, title: note.title, detail: note.kind.label, index: index(of: "note-" + note.id, in: targets)) {
                            open(.note(note.id))
                        }
                    }
                }
                if !results.meetings.isEmpty {
                    group("Réunions")
                    ForEach(results.meetings) { meeting in
                        row(symbol: "person.2", title: meeting.title, detail: Format.slot(meeting), index: index(of: "meeting-" + meeting.id, in: targets)) {
                            open(.meeting(meeting))
                        }
                    }
                }
            }
        }
        .padding(DoneSpace.s8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .doneRaised(radius: DoneRadius.popover)
    }

    private func group(_ title: String) -> some View {
        Eyebrow(text: title, color: DoneColor.textPrimary)
            .padding(.horizontal, DoneSpace.s8)
            .padding(.top, DoneSpace.s6)
    }

    /// Une ligne de résultat. Tout est en textPrimary : textSecondary ne se lit pas assez sur le verre.
    private func row(symbol: String, title: String, detail: String, index: Int, action: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: DoneRadius.md, style: .continuous)
        return Button(action: action) {
            HStack(spacing: DoneSpace.s8) {
                Image(systemName: symbol)
                    .font(.system(size: 12, weight: .medium))
                    .frame(width: 16)
                Text(title)
                    .doneText(.bodyStrong)
                    .lineLimit(1)
                Spacer(minLength: DoneSpace.s8)
                Text(detail)
                    .doneText(.caption)
                    .lineLimit(1)
            }
            .foregroundStyle(DoneColor.textPrimary)
            .padding(.horizontal, DoneSpace.s8)
            .frame(height: 34)
            .background(index == highlighted ? DoneColor.surfaceSelected : Color.clear, in: shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .onHover { inside in
            if inside { highlighted = index }
        }
    }

    private func index(of id: String, in targets: [SearchTarget]) -> Int {
        targets.firstIndex { $0.id == id } ?? -1
    }

    private static func targets(_ results: GlobalSearch.Results) -> [SearchTarget] {
        results.tasks.map { .task($0.id) } + results.notes.map { .note($0.id) } + results.meetings.map { .meeting($0) }
    }

    private func move(by offset: Int) {
        let last = max(Self.targets(results).count - 1, 0)
        highlighted = min(max(highlighted + offset, 0), last)
    }

    private func openHighlighted() {
        let targets = Self.targets(results)
        guard targets.indices.contains(highlighted) else { return }
        open(targets[highlighted])
    }

    private func open(_ chosen: SearchTarget) {
        target = chosen
        close()
    }

    private func close() {
        query = ""
        shownQuery = ""
        isPresented = false
    }
}
