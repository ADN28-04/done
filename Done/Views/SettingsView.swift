import SwiftUI
import UniformTypeIdentifiers

/// Les réglages, dans la fenêtre du système (menu Done, ou ⌘,).
struct SettingsView: View {
    @Environment(AppModel.self) private var model

    @AppStorage(SettingsKey.quickMinutes) private var quickMinutes = Rules().quickMinutes
    @AppStorage(SettingsKey.defaultMinutes) private var defaultMinutes = Rules().defaultMinutes
    @AppStorage(SettingsKey.deepworkMinutes) private var deepworkMinutes = Rules().deepworkMinutes
    @AppStorage(SettingsKey.shortBreakMinutes) private var shortBreakMinutes = Rules().shortBreakMinutes
    @AppStorage(SettingsKey.longBreakMinutes) private var longBreakMinutes = Rules().longBreakMinutes
    @AppStorage(SettingsKey.planSize) private var planSize = Rules().planSize
    @AppStorage(SettingsKey.horizonDays) private var horizonDays = Rules().horizonDays
    @AppStorage(SettingsKey.dndEnabled) private var dndEnabled = Rules().dndEnabled
    @AppStorage(SettingsKey.dndOnShortcut) private var dndOnShortcut = Rules().dndOnShortcut
    @AppStorage(SettingsKey.dndOffShortcut) private var dndOffShortcut = Rules().dndOffShortcut
    @AppStorage(SettingsKey.reviewHour) private var reviewHour = Rules().reviewHour
    @AppStorage(SettingsKey.reviewReminder) private var reviewReminder = Rules().reviewReminder
    @AppStorage(SettingsKey.meetingReminder) private var meetingReminder = Rules().meetingReminder
    @AppStorage(SettingsKey.idleReminder) private var idleReminder = Rules().idleReminder
    @AppStorage(SettingsKey.meetingReminderMinutes) private var meetingReminderMinutes = Rules().meetingReminderMinutes
    @AppStorage(SettingsKey.endSound) private var endSound = Rules().endSound
    @AppStorage(SettingsKey.captureShortcut) private var captureShortcut = CaptureShortcut.standard.rawValue
    @AppStorage(SettingsKey.remindersEnabled) private var remindersEnabled = false
    @AppStorage(SettingsKey.remindersList) private var remindersList = RemindersBridge.defaultList
    @AppStorage(SettingsKey.firstName) private var firstName = ""

    @State private var dndStatus: CheckStatus = .unknown
    @State private var notificationStatus: Notifier.Permission?
    @State private var notificationTestError: String?
    @State private var shortcutTaken = false
    @State private var claudeStatus: ClaudeSetup.Status = .missing
    @State private var claudeError: String?
    @State private var claudeJustAdded = false
    @State private var claudeCommandCopied = false
    @State private var exportIncludesDone = false
    @State private var exportDocument: ExportDocument?
    /// Après un export : le nom du fichier, ou l'erreur.
    @State private var exportResult: Result<String, ExportFailure>?

    struct ExportFailure: Error {
        let message: String
    }

    /// Résultat de la vérification des raccourcis « Ne pas déranger ».
    private enum CheckStatus: Equatable {
        case unknown, checking, ready, problem(String)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DoneSpace.s24) {
                SettingsSection("Accueil", footer: firstNameFooter) {
                    textRow("Prénom", text: $firstName)
                }

                SettingsSection("Rythme") {
                    stepperRow("Session", value: $defaultMinutes, range: 10...90, step: 5, unit: "min")
                    RowDivider()
                    stepperRow("Session rapide", value: $quickMinutes, range: 5...60, step: 5, unit: "min")
                    RowDivider()
                    stepperRow("Session Deepwork", value: $deepworkMinutes, range: 15...120, step: 5, unit: "min")
                    RowDivider()
                    stepperRow("Pause", value: $shortBreakMinutes, range: 1...30, step: 1, unit: "min")
                    RowDivider()
                    stepperRow("Pause après Deepwork", value: $longBreakMinutes, range: 1...30, step: 1, unit: "min")
                    RowDivider()
                    stepperRow("Tâches par jour", value: $planSize, range: 1...Rules.maxPlanSize, step: 1, unit: nil)
                }

                SettingsSection("Plan du jour", footer: "Les tâches P1 et P2 sont candidates, comme toutes celles dont l'échéance tombe dans ce délai ou est dépassée. Une tâche datée plus loin n'est pas proposée avant : ni au plan, ni comme prochaine action.") {
                    stepperRow("Échéance proche", value: $horizonDays, range: 0...14, step: 1, unit: horizonDays > 1 ? "jours" : "jour")
                }

                SettingsSection("Bilan du soir") {
                    stepperRow("Proposé à partir de", value: $reviewHour, range: 12...22, step: 1, unit: "h")
                    RowDivider()
                    toggleRow("Rappel du lundi au vendredi", isOn: $reviewReminder)
                }
                .onChange(of: reviewHour) { updateReviewReminder() }
                .onChange(of: reviewReminder) { updateReviewReminder() }

                SettingsSection("Ne pas déranger", footer: "macOS ne laisse pas une app activer ce mode directement. Crée deux raccourcis dans l'app Raccourcis avec l'action « Définir la concentration » (Set Focus) : le premier active « Ne pas déranger » jusqu'à désactivation, le second le désactive. Donne-leur exactement les noms ci-dessus.") {
                    toggleRow("Pendant les sessions", isOn: $dndEnabled)
                    RowDivider()
                    textRow("Raccourci pour activer", text: $dndOnShortcut)
                    RowDivider()
                    textRow("Raccourci pour couper", text: $dndOffShortcut)
                    RowDivider()
                    SettingsRow {
                        dndStatusLabel
                    } trailing: {
                        HStack(spacing: DoneSpace.s6) {
                            Button("Raccourcis") { SystemBridge.openShortcutsApp() }
                                .buttonStyle(DoneButtonStyle(compact: true))
                            Button("Vérifier") { Task { await checkShortcuts() } }
                                .buttonStyle(DoneButtonStyle(compact: true))
                            Button("Tester") { Task { await testShortcuts() } }
                                .buttonStyle(DoneButtonStyle(compact: true))
                        }
                        .disabled(dndStatus == .checking)
                    }
                }

                SettingsSection("Notifications", footer: "Pendant « Ne pas déranger », macOS masque les notifications : pour les garder, ajoute Done aux apps autorisées dans Réglages Système › Concentration › Ne pas déranger. Le son de fin, lui, passe toujours.") {
                    SettingsRow {
                        notificationStatusLabel
                    } trailing: {
                        HStack(spacing: DoneSpace.s6) {
                            if notificationStatus == .notDetermined {
                                Button("Autoriser") {
                                    Task { notificationStatus = await Notifier.shared.requestPermission() }
                                }
                                .buttonStyle(DoneButtonStyle(kind: .primary, compact: true))
                            }
                            Button("Réglages") { SystemBridge.openNotificationSettings() }
                                .buttonStyle(DoneButtonStyle(compact: true))
                            Button("Tester") { Task { await testNotification() } }
                                .buttonStyle(DoneButtonStyle(compact: true))
                        }
                    }
                    RowDivider()
                    toggleRow("Son à la fin des sessions et des pauses", isOn: $endSound)
                    RowDivider()
                    toggleRow("Réunion proche", isOn: $meetingReminder)
                    RowDivider()
                    stepperRow("Prévenir avant la réunion", value: $meetingReminderMinutes, range: 1...30, step: 1, unit: "min")
                        .disabled(!meetingReminder)
                    RowDivider()
                    toggleRow("Rappel si rien n'est lancé depuis 20 min", isOn: $idleReminder)
                }
                .task { notificationStatus = await Notifier.shared.permission() }
                .onChange(of: meetingReminder) { model.updateMeetingReminders() }
                .onChange(of: meetingReminderMinutes) { model.updateMeetingReminders() }

                SettingsSection("Saisie rapide", footer: "Ouvre une fenêtre de saisie par-dessus n'importe quelle app, avec tous les détails de la tâche. Elle marche tant que Done tourne : l'app reste dans la barre de menus, même fenêtre fermée.") {
                    SettingsRow {
                        VStack(alignment: .leading, spacing: DoneSpace.s2) {
                            Text("Raccourci global")
                            if shortcutTaken {
                                Text("Déjà pris par une autre app : choisis-en un autre.")
                                    .doneText(.caption)
                                    .foregroundStyle(DoneColor.stateRiskText)
                            }
                        }
                    } trailing: {
                        Menu {
                            ForEach(CaptureShortcut.allCases) { option in
                                Button(option.label) { captureShortcut = option.rawValue }
                            }
                        } label: {
                            Text((CaptureShortcut(rawValue: captureShortcut) ?? .standard).label)
                                .font(.done(.body))
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                    }
                }
                .onAppear { shortcutTaken = !QuickCapturePanel.shared.shortcutIsActive }
                .onChange(of: captureShortcut) { shortcutTaken = !QuickCapturePanel.shared.applyShortcut() }

                SettingsSection("Rappels de l'iPhone", footer: "Note tes tâches dans la liste Rappels, depuis l'iPhone (Siri, widget, partage). Done la lit au lancement, dès qu'iCloud apporte un changement, et toutes les cinq minutes. Un rappel au titre d'une tâche ouverte la met à jour (échéance, priorité, notes), ou la coche s'il est coché ; sinon il devient une tâche de l'Inbox. Le rappel est ensuite supprimé de Rappels. Mac et iPhone doivent utiliser le même compte iCloud.") {
                    toggleRow("Lire la liste Rappels", isOn: $remindersEnabled)
                    RowDivider()
                    textRow("Liste", text: $remindersList)
                        .disabled(!remindersEnabled)
                    RowDivider()
                    SettingsRow {
                        remindersStatusLabel
                    } trailing: {
                        HStack(spacing: DoneSpace.s6) {
                            if RemindersBridge.shared.status == .denied {
                                Button("Réglages") { SystemBridge.openRemindersSettings() }
                                    .buttonStyle(DoneButtonStyle(compact: true))
                            }
                            Button("Lire maintenant") { Task { await RemindersBridge.shared.sync() } }
                                .buttonStyle(DoneButtonStyle(compact: true))
                                .disabled(!remindersEnabled)
                        }
                    }
                }
                .onChange(of: remindersEnabled) { Task { await RemindersBridge.shared.sync() } }

                SettingsSection("Claude", footer: "Claude, sur ce Mac, lit tes tâches, projets, notes, réunions, ton plan du jour et ton temps de focus. Il peut créer ou modifier tâches, projets, notes et réunions, fixer le plan du jour, préparer une tâche (un brouillon à relire ou une question, signalé sous son titre) et tenir à jour « Où on en est » sur la page d'un projet. Couper « Préparée par Claude » dans la fiche d'une tâche lui cache ses notes et sa phrase « À retenir ». Il ne supprime rien. Claude lance Done en arrière-plan quand il en a besoin, même app fermée ; si Done est ouverte, elle reprend aussitôt ses changements.") {
                    SettingsRow {
                        VStack(alignment: .leading, spacing: DoneSpace.s2) {
                            Text("Claude, l'app de bureau")
                            claudeStatusLabel
                                .doneText(.caption)
                        }
                    } trailing: {
                        switch claudeStatus {
                        case .missing, .outdated:
                            Button(claudeStatus == .missing ? "Ajouter" : "Mettre à jour") { addToClaude() }
                                .buttonStyle(DoneButtonStyle(compact: true))
                        case .unreadable:
                            Button("Afficher dans le Finder") { SystemBridge.revealInFinder(ClaudeConfigFile.url) }
                                .buttonStyle(DoneButtonStyle(compact: true))
                        case .installed:
                            EmptyView()
                        }
                    }
                    .padding(.vertical, DoneSpace.s4)
                    RowDivider()
                    SettingsRow {
                        VStack(alignment: .leading, spacing: DoneSpace.s2) {
                            Text("Claude Code")
                            Text(claudeCommandCopied ? "Commande copiée : colle-la dans le Terminal" : "Une commande à lancer une fois dans le Terminal")
                                .doneText(.caption)
                                .foregroundStyle(DoneColor.textSecondary)
                        }
                    } trailing: {
                        Button("Copier la commande") {
                            SystemBridge.copyToClipboard(ClaudeSetup.claudeCodeCommand(executable: ClaudeConfigFile.executable))
                            claudeCommandCopied = true
                        }
                        .buttonStyle(DoneButtonStyle(compact: true))
                    }
                    .padding(.vertical, DoneSpace.s4)
                }
                .onAppear { claudeStatus = ClaudeConfigFile.status() }

                SettingsSection("Données", footer: "Tes tâches, projets et réunions restent sur ce Mac, dans un seul fichier. Done en garde une copie par jour, sur 30 jours, dans le dossier Sauvegardes à côté. L'export Markdown se lit tel quel, rangé par projet puis par étiquette ; le CSV s'ouvre dans un tableur, Notion ou un autre gestionnaire de tâches.") {
                    SettingsRow {
                        VStack(alignment: .leading, spacing: DoneSpace.s2) {
                            Text("Fichier des tâches")
                            Text((model.storage.fileURL.path as NSString).abbreviatingWithTildeInPath)
                                .doneText(.caption)
                                .foregroundStyle(DoneColor.textSecondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                    } trailing: {
                        Button("Afficher dans le Finder") { SystemBridge.revealInFinder(model.storage.fileURL) }
                            .buttonStyle(DoneButtonStyle(compact: true))
                    }
                    .padding(.vertical, DoneSpace.s4)
                    RowDivider()
                    SettingsRow {
                        VStack(alignment: .leading, spacing: DoneSpace.s2) {
                            Text("Exporter les tâches")
                            exportStatusLabel
                                .doneText(.caption)
                        }
                    } trailing: {
                        HStack(spacing: DoneSpace.s8) {
                            Button("Markdown…") { export(.markdown) }
                                .buttonStyle(DoneButtonStyle(compact: true))
                            Button("CSV…") { export(.csv) }
                                .buttonStyle(DoneButtonStyle(compact: true))
                        }
                    }
                    .padding(.vertical, DoneSpace.s4)
                    RowDivider()
                    toggleRow("Inclure les tâches faites", isOn: $exportIncludesDone)
                }
                .fileExporter(
                    isPresented: Binding(get: { exportDocument != nil }, set: { if !$0 { exportDocument = nil } }),
                    document: exportDocument,
                    contentType: exportDocument?.contentType ?? .plainText,
                    defaultFilename: TaskExport.baseName()
                ) { result in
                    switch result {
                    case .success(let url):
                        exportResult = .success(url.lastPathComponent)
                    case .failure(let error):
                        guard (error as? CocoaError)?.code != .userCancelled else { return }
                        exportResult = .failure(ExportFailure(message: error.localizedDescription))
                    }
                }
            }
            .frame(width: 600)
            .padding(.vertical, DoneSpace.s24)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.never)
        // La fenêtre des réglages a une taille fixe ; le contenu défile.
        .frame(width: 680, height: 680)
        .background(DoneColor.bgCanvas)
    }

    // MARK: Lignes

    private func stepperRow(_ title: String, value: Binding<Int>, range: ClosedRange<Int>, step: Int, unit: String?) -> some View {
        SettingsRow {
            Text(title)
        } trailing: {
            HStack(spacing: DoneSpace.s12) {
                Text(unit.map { "\(value.wrappedValue) \($0)" } ?? "\(value.wrappedValue)")
                    .doneText(.numericM)
                DoneStepper(value: value, range: range, step: step)
            }
        }
    }

    /// Le prénom pris quand le champ est vide : celui du compte macOS.
    private var firstNameFooter: String {
        if let name = DaySummary.firstName(setting: "", fullName: NSFullUserName()) {
            return "Pour la salutation de Ma journée. Vide, Done prend celui de ton compte macOS : \(name)."
        }
        return "Pour la salutation de Ma journée. Vide, elle s'en passe : « Salut, », « Un café d'abord ? »."
    }

    private func textRow(_ title: String, text: Binding<String>) -> some View {
        SettingsRow {
            Text(title)
        } trailing: {
            TextField(title, text: text)
                .doneField(focused: false)
                .frame(maxWidth: 220)
        }
    }

    private func toggleRow(_ title: String, isOn: Binding<Bool>) -> some View {
        SettingsRow {
            Text(title)
        } trailing: {
            Toggle(title, isOn: isOn)
                .toggleStyle(.switch)
                .labelsHidden()
                .tint(DoneColor.stateActive)
        }
    }

    /// Sous « Exporter les tâches » : ce qui part, puis le fichier écrit ou l'erreur.
    @ViewBuilder
    private var exportStatusLabel: some View {
        switch exportResult {
        case .success(let name):
            Label("Exporté dans « \(name) »", systemImage: "checkmark.circle.fill")
                .foregroundStyle(DoneColor.stateActiveText)
                .lineLimit(1)
                .truncationMode(.middle)
        case .failure(let failure):
            Text("Export impossible : \(failure.message)")
                .foregroundStyle(DoneColor.stateRiskText)
                .lineLimit(2)
        case nil:
            Text(exportIncludesDone ? "Tâches ouvertes et tâches faites" : "Tâches ouvertes")
                .foregroundStyle(DoneColor.textSecondary)
        }
    }

    /// Prépare le fichier puis ouvre le panneau d'enregistrement.
    private func export(_ kind: TaskExport.Kind) {
        exportResult = nil
        exportDocument = ExportDocument(kind: kind, text: TaskExport.text(kind, store: model.store, includeDone: exportIncludesDone))
    }

    @ViewBuilder
    private var claudeStatusLabel: some View {
        if let claudeError {
            Text(claudeError)
                .foregroundStyle(DoneColor.stateRiskText)
                .lineLimit(2)
        } else {
            switch claudeStatus {
            case .missing:
                Text("Pas encore ajouté")
                    .foregroundStyle(DoneColor.textSecondary)
            case .installed:
                Label(claudeJustAdded ? "Ajouté : quitte et relance Claude" : "Ajouté", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(DoneColor.stateActiveText)
            case .outdated:
                Label("Inscrit avec un autre emplacement de Done", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(DoneColor.stateRiskText)
            case .unreadable:
                Label("Configuration de Claude illisible : Done n'y touche pas", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(DoneColor.stateRiskText)
            }
        }
    }

    private func addToClaude() {
        do {
            try ClaudeConfigFile.install()
            claudeError = nil
            claudeJustAdded = true
        } catch {
            claudeError = "Ajout impossible : \(error.localizedDescription)"
        }
        claudeStatus = ClaudeConfigFile.status()
    }

    @ViewBuilder
    private var dndStatusLabel: some View {
        switch dndStatus {
        case .unknown:
            Text("État des raccourcis")
                .foregroundStyle(DoneColor.textSecondary)
        case .checking:
            ProgressView().controlSize(.small)
        case .ready:
            Label("Raccourcis opérationnels", systemImage: "checkmark.circle.fill")
                .foregroundStyle(DoneColor.stateActiveText)
        case .problem(let message):
            Label(message, systemImage: "triangle")
                .foregroundStyle(DoneColor.stateRiskText)
                .lineLimit(2)
        }
    }

    @ViewBuilder
    private var remindersStatusLabel: some View {
        switch RemindersBridge.shared.status {
        case .off:
            Text("Désactivée")
                .foregroundStyle(DoneColor.textSecondary)
        case .denied:
            Label("Accès aux Rappels refusé : autorise Done dans Réglages Système", systemImage: "exclamationmark.triangle")
                .foregroundStyle(DoneColor.stateRiskText)
                .lineLimit(2)
        case .missingList(let name):
            Label("Liste « \(name) » introuvable dans Rappels", systemImage: "exclamationmark.triangle")
                .foregroundStyle(DoneColor.stateRiskText)
                .lineLimit(2)
        case .failed(let message):
            Label("Rappels : \(message)", systemImage: "exclamationmark.triangle")
                .foregroundStyle(DoneColor.stateRiskText)
                .lineLimit(2)
        case .ready:
            if let pass = RemindersBridge.shared.lastPass, let report = RemindersBridge.shared.lastReport {
                Label("Lue à \(Format.time(pass)) : \(report)", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(DoneColor.stateActiveText)
            } else {
                Text("Prête")
                    .foregroundStyle(DoneColor.textSecondary)
            }
        }
    }

    @ViewBuilder
    private var notificationStatusLabel: some View {
        if let notificationTestError {
            Label("macOS a refusé la notification : \(notificationTestError)", systemImage: "triangle")
                .foregroundStyle(DoneColor.stateRiskText)
                .lineLimit(2)
        } else {
            switch notificationStatus {
            case nil:
                ProgressView().controlSize(.small)
            case .allowed:
                Label("Notifications autorisées", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(DoneColor.stateActiveText)
            case .notDetermined:
                Text("Autorisation pas encore donnée")
                    .foregroundStyle(DoneColor.textSecondary)
            case .denied:
                Label("Refusées dans Réglages Système", systemImage: "triangle")
                    .foregroundStyle(DoneColor.stateRiskText)
            case .silent:
                Label("Autorisées, mais sans bannière", systemImage: "triangle")
                    .foregroundStyle(DoneColor.stateRiskText)
            case .failed(let message):
                Label("macOS bloque les notifications de Done : \(message)", systemImage: "triangle")
                    .foregroundStyle(DoneColor.stateRiskText)
                    .lineLimit(2)
            }
        }
    }

    // MARK: Actions

    private func testNotification() async {
        notificationTestError = await Notifier.shared.sendTest()
        notificationStatus = await Notifier.shared.permission()
    }

    private func updateReviewReminder() {
        Notifier.shared.updateReviewReminder(enabled: reviewReminder, hour: reviewHour)
    }

    private func checkShortcuts() async {
        dndStatus = .checking
        switch await DoNotDisturb.shared.missingShortcuts() {
        case .success(let missing) where missing.isEmpty:
            dndStatus = .ready
        case .success(let missing):
            dndStatus = .problem("Introuvable : \(missing.joined(separator: ", "))")
        case .failure(let error):
            dndStatus = .problem(error.message)
        }
    }

    private func testShortcuts() async {
        dndStatus = .checking
        if let message = await DoNotDisturb.shared.test() {
            dndStatus = .problem(message)
        } else {
            dndStatus = .ready
        }
    }
}

// MARK: Composants des réglages

/// Section : étiquette, carte, note facultative.
private struct SettingsSection<Content: View>: View {
    let title: String
    let footer: String?
    let content: Content

    init(_ title: String, footer: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.footer = footer
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DoneSpace.s8) {
            Eyebrow(text: title)
                .padding(.horizontal, DoneSpace.s6)
            if Content.self != EmptyView.self {
                VStack(spacing: 0) {
                    content
                }
                .doneCard(radius: DoneRadius.lg)
            }
            if let footer {
                Text(footer)
                    .doneText(.caption)
                    .foregroundStyle(DoneColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, DoneSpace.s6)
            }
        }
    }
}

/// Ligne de réglage : libellé à gauche, contrôle à droite.
private struct SettingsRow<Leading: View, Trailing: View>: View {
    let leading: Leading
    let trailing: Trailing

    init(@ViewBuilder leading: () -> Leading, @ViewBuilder trailing: () -> Trailing) {
        self.leading = leading()
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: DoneSpace.s12) {
            leading
                .frame(maxWidth: .infinity, alignment: .leading)
            trailing
        }
        .doneText(.body)
        .foregroundStyle(DoneColor.textPrimary)
        .padding(.horizontal, DoneSpace.s16)
        .frame(minHeight: 44)
    }
}

private struct RowDivider: View {
    var body: some View {
        Hairline().padding(.horizontal, DoneSpace.s16)
    }
}
