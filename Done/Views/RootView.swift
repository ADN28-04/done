import SwiftUI

/// La fenêtre : la barre latérale et l'écran choisi, sous la barre d'outils du système.
struct RootView: View {
    enum Screen: Hashable {
        /// Ma journée : l'écran d'arrivée, et la session de focus.
        case home
        case calendar
        case notes
        /// Une liste : toutes les tâches, l'Inbox, un projet ou une étiquette.
        case lists(TaskList)
        case stats
    }

    @Environment(AppModel.self) private var model
    @Environment(FocusEngine.self) private var engine
    @State private var screen: Screen = .home
    /// Barre latérale montrée ou repliée.
    @State private var columns: NavigationSplitViewVisibility
    /// Le choix de la personne (⌃⌘S), gardé d'une ouverture à l'autre.
    @AppStorage(SettingsKey.sidebarHidden) private var sidebarHidden = false
    @State private var showCapture = false
    /// Augmente d'un à chaque ⌘K : la recherche de la barre d'outils prend le curseur.
    @State private var searchRequests = 0
    /// Augmente quand le plan du jour vient d'être bouclé : éclat sur Ma journée dans la barre latérale.
    @State private var planCelebrations = 0
    /// Bloc de travail à déplacer, ouvert depuis son rappel.
    @State private var blockToMove: WorkBlock?

    init() {
        let hidden = UserDefaults.standard.bool(forKey: SettingsKey.sidebarHidden)
        _columns = State(initialValue: hidden ? .detailOnly : .all)
    }

    var body: some View {
        NavigationSplitView(columnVisibility: $columns) {
            Sidebar(screen: screen, planCelebrations: planCelebrations, open: open)
                .navigationSplitViewColumnWidth(min: 200, ideal: 228, max: 320)
        } detail: {
            content
                .globalSearch(requests: searchRequests, on: screen)
                .toolbar {
                    ToolbarItem {
                        Button {
                            showCapture = true
                        } label: {
                            Label("Nouvelle tâche", systemImage: "plus")
                        }
                        .help("Nouvelle tâche (⌘N)")
                    }
                }
        }
        .background {
            ShortcutKeys(
                open: open,
                onCapture: { showCapture = true },
                onSearch: { searchRequests += 1 }
            )
        }
        .onChange(of: columns) { _, visibility in
            sidebarHidden = visibility == .detailOnly
        }
        .onChange(of: model.isPlanFinished) { _, finished in
            if finished { planCelebrations += 1 }
        }
        // Rappel d'un bloc de travail, ou sa fiche : lancer le pomodoro, ou ouvrir le bloc pour le déplacer.
        .onChange(of: model.workBlockRequest) { _, request in
            guard let request else { return }
            model.workBlockRequest = nil
            handle(request)
        }
        // Barre de menus : « Choisir le plan » ouvre Ma journée, qui ouvre le Plan du jour.
        .onChange(of: model.planRequested) { _, requested in
            if requested { open(.home) }
        }
        // Rappel quand rien n'est lancé : « Lancer le pomodoro » part sur la prochaine action du plan.
        .onChange(of: model.startNextRequest) { _, request in
            guard request != nil else { return }
            model.startNextRequest = nil
            startNextAction()
        }
        .sheet(item: $blockToMove) { block in
            WorkBlockSheet(blockID: block.id)
                .environment(model)
        }
        .sheet(isPresented: $showCapture) {
            CaptureSheet()
                .environment(model)
        }
    }

    /// « Lancer le pomodoro » : la session part sur la prochaine action de la tâche du bloc, pour un
    /// pomodoro selon son type (ou la pause due avant de changer de tâche principale). « Déplacer… » :
    /// le calendrier s'ouvre avec la fiche du bloc.
    private func handle(_ request: AppModel.WorkBlockRequest) {
        guard let block = model.workBlock(request.blockID) else { return }
        switch request.action {
        case .move:
            open(.calendar)
            blockToMove = block
        case .start:
            open(.home)
            guard engine.phase == .idle, let task = model.store[block.taskID], task.isOpen else { return }
            let now = Date.now
            let root = model.index.root(of: task)
            if engine.needsBreak(before: root, now: now), let pause = engine.breakDue?.remainingMinutes(now: now) {
                engine.takeBreak(minutes: pause, mandatory: true)
                return
            }
            let action = Planner.nextAction(for: task, in: model.index, rules: model.rules, now: now) ?? task
            engine.start(action: action, root: root, minutes: Planner.minutes(for: action, root: root, rules: model.rules))
        }
    }

    /// La prochaine action du plan, ou la pause due avant de changer de tâche principale. Sans plan ni
    /// action faisable, Ma journée s'ouvre seulement : sa carte dit quoi faire.
    private func startNextAction() {
        open(.home)
        let now = Date.now
        let proposal = WorkBlockPlan.propose(store: model.store, index: model.index, plan: model.planIDs, meetings: model.meetingsToday, rules: model.rules, now: now)
        engine.start(proposal.suggestion, now: now)
    }

    private func open(_ target: Screen) {
        screen = target
    }

    private var content: some View {
        VStack(spacing: 0) {
            if let message = model.errorMessage {
                ErrorBanner(message: message) { model.errorMessage = nil }
                    .padding(.horizontal, DoneSpace.s32)
                    .padding(.top, DoneSpace.s12)
            }
            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(DoneColor.bgCanvas)
    }

    /// L'écran choisi. Changer d'écran se fait en fondu léger (`DoneMotion.screen`), gardé avec
    /// « Réduire les animations » : c'est un fondu.
    private var detail: some View {
        Group { screenContent }
            .transition(.opacity)
            .animation(DoneMotion.screen, value: screen)
    }

    @ViewBuilder
    private var screenContent: some View {
        switch screen {
        case .home:
            HomeView(open: open)
        case .calendar:
            CalendarView()
        case .notes:
            NotesView()
        case .lists(let list):
            TaskListView(list: list) { open(.lists($0)) }
                .id(list)
        case .stats:
            StatsView()
        }
    }
}

/// Raccourcis clavier, toujours actifs, même quand la barre latérale est repliée. ⌘, est celui des
/// réglages du système, et ⌃⌘S vient avec la barre latérale.
private struct ShortcutKeys: View {
    let open: (RootView.Screen) -> Void
    let onCapture: () -> Void
    let onSearch: () -> Void

    var body: some View {
        ZStack {
            Button("Ma journée") { open(.home) }
                .keyboardShortcut("1")
            Button("Calendrier") { open(.calendar) }
                .keyboardShortcut("2")
            Button("Notes") { open(.notes) }
                .keyboardShortcut("3")
            Button("Toutes les tâches") { open(.lists(.all)) }
                .keyboardShortcut("4")
            Button("Stats") { open(.stats) }
                .keyboardShortcut("5")
            Button("Nouvelle tâche", action: onCapture)
                .keyboardShortcut("n")
            Button("Rechercher", action: onSearch)
                .keyboardShortcut("k")
        }
        .buttonStyle(.plain)
        .opacity(0)
        .frame(width: 1, height: 1)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

struct ErrorBanner: View {
    let message: String
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: DoneSpace.s8) {
            NoticeBox(text: message, tone: .error)
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(DoneColor.textSecondary)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Masquer")
        }
        .frame(maxWidth: 640)
    }
}
