import SwiftData
import SwiftUI

/// L'app. Le point d'entrée est `Launcher`, qui lance aussi le connecteur Claude.
struct DoneApp: App {
    private let container: ModelContainer
    @State private var model: AppModel
    @State private var engine: FocusEngine

    init() {
        FontLoader.registerBundledFonts()
        let container: ModelContainer
        do {
            container = try ModelContainer(for: DayPlan.self, FocusSession.self, Interruption.self, BacklogSnapshot.self)
        } catch {
            fatalError("Impossible d'ouvrir la base locale : \(error)")
        }
        self.container = container
        let model = AppModel(context: container.mainContext)
        _model = State(initialValue: model)
        let engine = FocusEngine(model: model, context: container.mainContext)
        _engine = State(initialValue: engine)
        Notifier.shared.setUp()
        Notifier.shared.updateReviewReminder(enabled: Rules.current.reviewReminder, hour: Rules.current.reviewHour)
        model.updateMeetingReminders()
        model.updateWorkBlockReminders()
        // Rappel quand rien n'est lancé depuis 20 min : « Lancer le pomodoro » démarre la prochaine action.
        IdleWatcher.shared.start(model: model, engine: engine)
        Notifier.shared.onIdleStart = { [weak model] in model?.requestStartNext() }
        // Rappel d'un bloc de travail : « Lancer le pomodoro » ou « Déplacer… ».
        Notifier.shared.onWorkBlock = { [weak model] blockID, answer in
            switch answer {
            case .start: model?.requestWorkBlock(blockID, .start)
            case .postpone: model?.postponeWorkBlock(blockID)
            case .move: model?.requestWorkBlock(blockID, .move)
            }
        }
        DoNotDisturb.shared.onError = { [weak model] message in model?.errorMessage = message }
        SystemBridge.onTerminate { DoNotDisturb.shared.turnOffBeforeExit() }
        // Un clic hors d'un champ de texte y termine la saisie (curseur et contour de focus).
        SystemBridge.endEditingOnOutsideClicks()
        // Une tâche cochée juste avant de quitter reste cochée.
        SystemBridge.onTerminate { [weak model] in model?.flushFinishing() }
        // Saisie flottante, par le raccourci global choisi dans les réglages.
        QuickCapturePanel.shared.configure(model: model)
        // Boîte d'arrivée Rappels, si elle est activée dans les réglages.
        RemindersBridge.shared.start(model: model)
        // Notes : fichiers Markdown du dossier Notes, relus dès qu'il change.
        NoteBook.shared.start()
        // Connecteur Claude : tâches et plan du jour relus dès qu'il les change.
        model.startWatching()
    }

    var body: some Scene {
        Window("Done", id: "main") {
            RootView()
                .environment(model)
                .environment(engine)
                .font(.done(.body))
                .foregroundStyle(DoneColor.textPrimary)
                .tint(DoneColor.actionPrimary)
                .frame(minWidth: 1100, minHeight: 680)
        }
        .modelContainer(container)
        // Le titre de l'écran, ses contrôles et la recherche, sur une seule ligne.
        .windowToolbarStyle(.unified)
        // Afficher ou masquer la barre latérale : ⌃⌘S.
        .commands { SidebarCommands() }

        // Réglages : dans leur fenêtre, depuis le menu Done ou ⌘,.
        Settings {
            SettingsView()
                .environment(model)
                .font(.done(.body))
                .foregroundStyle(DoneColor.textPrimary)
                .tint(DoneColor.actionPrimary)
        }

        // Le minuteur reste visible dans la barre de menus, même fenêtre fermée, et la capture rapide y est à un clic.
        MenuBarExtra {
            MenuBarView()
                .environment(model)
                .environment(engine)
                .font(.done(.body))
                .foregroundStyle(DoneColor.textPrimary)
                .tint(DoneColor.actionPrimary)
                // Pomodoros et focus du jour, sur la ligne « Aujourd'hui ».
                .modelContainer(container)
        } label: {
            MenuBarLabel(engine: engine, model: model)
        }
        .menuBarExtraStyle(.window)
    }
}
