import Foundation
import Observation
import SwiftData

/// État partagé : tâches, projets, réunions, plan du jour et bilan du soir.
/// Les tâches vivent dans un fichier local (`TaskStorage`), réécrit à chaque changement.
@Observable
@MainActor
final class AppModel {
    private(set) var store = TaskStore()
    /// Tâches ouvertes, avec l'arborescence des sous-tâches.
    private(set) var index = TaskIndex()
    private(set) var plan: DayPlan?
    /// Jour du dernier bilan du soir (`Format.dayKey`).
    private(set) var lastReviewDay: String?
    /// Tâches reportées par le dernier bilan, pour le prochain plan du matin.
    private(set) var carryOver: CarryOver?
    /// Notes « où j'en suis » des tâches quittées en cours de route.
    private(set) var resumeNotes = ResumeNotes()
    var errorMessage: String?
    /// Tâches cochées dans une liste, pas encore enregistrées : leur ligne garde une seconde pour
    /// montrer la case, l'éclat et le trait, puis la tâche est cochée et part vers « Fait aujourd'hui ».
    private(set) var finishing: Set<String> = []

    private static let lastReviewKey = "review.lastDay"
    private static let carryOverKey = "review.carryOver"
    private static let resumeNotesKey = ResumeNotes.defaultsKey

    let context: ModelContext
    let storage: TaskStorage
    /// Plan du jour et sessions partagés avec le connecteur Claude.
    let planFiles: PlanFiles
    /// Faux si le fichier illisible n'a pas pu être mis de côté : on ne l'écrase jamais.
    @ObservationIgnored private var canSave = true
    /// Version du fichier des tâches à la dernière lecture ou écriture par Done. Si elle change, le
    /// connecteur Claude l'a réécrit : Done le relit avant d'y toucher.
    @ObservationIgnored private var fileStamp: TaskStorage.Stamp?
    @ObservationIgnored private var watcher: FolderWatcher?
    @ObservationIgnored private var finishingTimers: [String: Task<Void, Never>] = [:]

    init(context: ModelContext, storage: TaskStorage = .standard, planFiles: PlanFiles? = nil) {
        self.context = context
        self.storage = storage
        self.planFiles = planFiles ?? PlanFiles(folder: storage.folder)
        let defaults = UserDefaults.standard
        lastReviewDay = defaults.string(forKey: Self.lastReviewKey)
        carryOver = defaults.data(forKey: Self.carryOverKey).flatMap { try? JSONDecoder().decode(CarryOver.self, from: $0) }
        resumeNotes = defaults.data(forKey: Self.resumeNotesKey).flatMap { try? JSONDecoder().decode(ResumeNotes.self, from: $0) } ?? ResumeNotes()
        do {
            store = try storage.load() ?? TaskStore()
            fileStamp = storage.stamp()
        } catch {
            if let moved = storage.setAsideUnreadable() {
                errorMessage = "Le fichier des tâches était illisible. Il a été mis de côté ici : \(moved.path)"
            } else {
                canSave = false
                errorMessage = "Le fichier des tâches est illisible (\(error.localizedDescription)). Done n'y écrira rien tant qu'il n'est pas réparé ou déplacé : \(storage.fileURL.path)"
            }
        }
        index = TaskIndex(store.openTasks)
        // Les réunions de la veille et d'avant ne servent plus.
        // Gardées jusqu'à la fin de la semaine, pour le calendrier.
        commit { $0.pruneMeetings(endedBefore: Stats.week(containing: .now).start) }
        refreshMeetingSeries()
        updateResumeNotes { $0.keepOnly(Set(store.openTasks.map(\.id))) }
        loadPlan()
        applyPlanRequest()
        publishPlan()
    }

    var rules: Rules { Rules.current }

    /// Ouverture précédente de Done (avant ce lancement), pour la salutation de Ma journée.
    let previousOpen: Date? = AppModel.recordOpening()

    /// Lit la dernière ouverture enregistrée, puis enregistre celle-ci.
    nonisolated private static func recordOpening() -> Date? {
        let defaults = UserDefaults.standard
        let previous = defaults.object(forKey: SettingsKey.lastOpen) as? Date
        defaults.set(Date.now, forKey: SettingsKey.lastOpen)
        return previous
    }

    /// Mémoire des salutations affichées.
    var greetingMemory: DayGreeting.Memory {
        let defaults = UserDefaults.standard
        return DayGreeting.Memory(
            day: defaults.string(forKey: SettingsKey.greetingDay),
            last: defaults.string(forKey: SettingsKey.greetingLast),
            previous: defaults.string(forKey: SettingsKey.greetingPrevious)
        )
    }

    /// Retient la salutation affichée aujourd'hui.
    func rememberGreeting(_ text: String, on day: Date) {
        let memory = greetingMemory.recording(text, today: Format.dayKey(day))
        guard memory != greetingMemory else { return }
        let defaults = UserDefaults.standard
        defaults.set(memory.day, forKey: SettingsKey.greetingDay)
        defaults.set(memory.last, forKey: SettingsKey.greetingLast)
        defaults.set(memory.previous, forKey: SettingsKey.greetingPrevious)
    }

    // MARK: Lecture

    var todayPlan: DayPlan? {
        guard let plan, Calendar.current.isDateInToday(plan.day) else { return nil }
        return plan
    }

    var planIDs: [String] { todayPlan?.taskIDs ?? [] }

    /// Plan du jour bouclé : tout ce qui y était prévu est coché.
    var isPlanFinished: Bool {
        guard let plan = todayPlan else { return false }
        return DayAgenda.isPlanFinished(plan: plan.taskIDs, done: plan.doneIDs) { index[$0] != nil }
    }

    var projects: [Project] { store.sortedProjects }

    /// Étiquettes des tâches ouvertes, par ordre alphabétique.
    var tags: [String] { store.tags }

    var meetingsToday: [Meeting] { store.meetings(on: .now) }

    /// Réunions pas encore finies, à partir d'aujourd'hui.
    var upcomingMeetings: [Meeting] { store.upcomingMeetings(after: .now) }

    var candidates: [TodoTask] {
        Planner.candidates(in: index, rules: rules)
    }

    func project(_ id: String?) -> Project? {
        guard let id else { return nil }
        return store.projects.first { $0.id == id }
    }

    /// Nom du projet (« Projet › Sous-projet » pour un sous-projet), ou « Inbox » sans projet.
    func projectName(_ id: String?) -> String {
        store.projectPath(id) ?? "Inbox"
    }

    func subprojects(of id: String) -> [Project] { store.subprojects(of: id) }

    var topLevelProjects: [Project] { store.topLevelProjects }

    func listName(_ list: TaskList) -> String {
        switch list {
        case .all: "Toutes les tâches"
        case .inbox: "Inbox"
        case .project(let id): projectName(id)
        case .tag(let name): name
        }
    }

    /// Au-dessus de la prochaine action : « Prochaine action, à 11:30 » quand la tâche a un bloc de travail
    /// aujourd'hui, « bloc jusqu'à 13:00 » quand il est en cours, « hors plan » pour une tâche rapide avant
    /// une réunion.
    func nextActionLabel(_ suggestion: Suggestion, blockEnd: Date?, now: Date) -> String {
        if let blockEnd { return "Prochaine action, bloc jusqu'à \(Format.time(blockEnd))" }
        if suggestion.position == 0 { return "Prochaine action, hors plan" }
        if let root = suggestion.planTask, let start = store.plannedStart(of: root.id, on: now, now: now), start > now {
            return "Prochaine action, à \(Format.time(start))"
        }
        return "Prochaine action"
    }

    /// Ce qui vient après une pause : « « Écrire l'accroche », dans « Landing hiver » ».
    func nextUp(_ suggestion: Suggestion) -> String? {
        guard suggestion.status == .ready, let action = suggestion.action else { return nil }
        guard let root = suggestion.planTask, root.id != action.id else { return "« \(action.title) »" }
        return "« \(action.title) », dans « \(root.title) »"
    }

    /// Sous le titre de la prochaine action : « Deepwork, 50 min, dans Catalogue », ou, pour
    /// une étape, « Normale, 25 min, étape 2 sur 4 de « Landing hiver » ».
    func actionLine(_ action: TodoTask, root: TodoTask, minutes: Int) -> String {
        let kind = action.kind == .normal ? root.kind : action.kind
        let length = "\(kind.label), \(Format.minutes(Double(minutes)))"
        guard action.id != root.id else {
            let list = listName(for: root)
            return "\(length), dans \(list == listName(.inbox) ? "l'Inbox" : list)"
        }
        return "\(length), " + (stepPlace(action, root: root).map { "étape \($0) de" } ?? "dans") + " « \(root.title) »"
    }

    /// « 2 sur 4 », la place d'une étape directe de sa tâche.
    private func stepPlace(_ action: TodoTask, root: TodoTask) -> String? {
        guard action.parentID == root.id else { return nil }
        let steps = store.tasks
            .filter { $0.parentID == root.id }
            .sorted { $0.position < $1.position }
        return steps.firstIndex { $0.id == action.id }.map { "\($0 + 1) sur \(steps.count)" }
    }

    /// Où la tâche est rangée : son projet, sinon sa première étiquette, sinon l'Inbox.
    func listName(for task: TodoTask) -> String {
        if project(task.projectID) != nil { return projectName(task.projectID) }
        return task.tags.first ?? "Inbox"
    }

    /// Confirmation d'une saisie : « Ajoutée à l'Inbox », « Ajoutée dans Catalogue ».
    func addedMessage(for task: TodoTask) -> String {
        let list = listName(for: task)
        return "Ajoutée \(list == listName(.inbox) ? "à l'Inbox" : "dans \(list)")"
    }

    /// Tâches ouvertes de premier niveau d'une liste, dans l'ordre de la liste.
    func topLevelTasks(in list: TaskList) -> [TodoTask] {
        index.all
            .filter { $0.parentID == nil && store.contains($0, in: list) }
            .sorted { $0.position < $1.position }
    }

    func openCount(in list: TaskList) -> Int {
        index.all.filter { $0.parentID == nil && store.contains($0, in: list) }.count
    }

    /// Tâches cochées d'une liste, les plus récentes d'abord.
    func completedTasks(in list: TaskList, limit: Int = 50) -> [TodoTask] {
        let done = store.tasks
            .filter { !$0.isOpen && store.contains($0, in: list) }
            .sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
        return Array(done.prefix(limit))
    }

    /// Toutes les tâches ouvertes, filtrées par texte.
    func pickableTasks(matching query: String) -> [TodoTask] {
        let currentRules = rules
        let text = query.trimmingCharacters(in: .whitespaces)
        let matches = index.all.filter { task in
            // Choisir une tâche, c'est pour le plan ou une session : jamais une express.
            guard task.kind != .express else { return false }
            guard !text.isEmpty else { return true }
            return task.title.localizedCaseInsensitiveContains(text)
                || listName(for: task).localizedCaseInsensitiveContains(text)
                || task.tags.contains { $0.localizedCaseInsensitiveContains(text) }
        }
        // Les tâches datées plus tard restent trouvables, mais en fin de liste.
        let now = Date.now
        let sorted = matches.sorted { a, b in
            let laterA = Planner.isScheduledLater(a, rules: currentRules, now: now)
            let laterB = Planner.isScheduledLater(b, rules: currentRules, now: now)
            if laterA != laterB { return laterB }
            return Planner.priorityOrder(a, b)
        }
        return Array(sorted.prefix(200))
    }

    // MARK: Notes d'avancement

    /// Note d'avancement du projet, pour le Kanban Odoo : ce qui a bougé depuis la précédente (ou sur
    /// sept jours), écrite dans une note du projet qu'on relit avant de la copier.
    func makeProgressNote(for projectID: String, now: Date = .now) -> Note? {
        guard project(projectID) != nil else { return nil }
        let book = NoteBook.shared
        let since = ProgressNote.since(notes: book.notes, projectID: projectID, now: now)
        let descriptor = FetchDescriptor<FocusSession>(predicate: #Predicate { $0.startedAt >= since })
        let sessions = ((try? context.fetch(descriptor)) ?? []).map { session in
            ProgressNote.Session(projectID: session.projectID, startedAt: session.startedAt, focusedSeconds: session.focusedSeconds, rootTaskID: session.rootTaskID)
        }
        let report = ProgressNote.report(
            projectID: projectID,
            store: store,
            sessions: sessions,
            since: since,
            now: now,
            rules: rules,
            blockedReason: { self.resumeNote(for: $0)?.text }
        )
        return book.create(Note(
            kind: .progress,
            title: ProgressNote.title(projectName: projectName(projectID), now: now),
            body: ProgressNote.markdown(report, now: now),
            projectID: projectID
        ))
    }

    // MARK: Absences

    func absence(on day: Date) -> Absence? {
        store.absence(on: day)
    }

    func setAbsence(on day: Date, title: String) {
        commit { $0.setAbsence(on: day, title: title) }
    }

    func removeAbsence(on day: Date) {
        commit { $0.removeAbsence(on: day) }
    }

    // MARK: Tâches

    @discardableResult
    func addTask(_ title: String, projectID: String?, parentID: String? = nil) -> TodoTask? {
        var created: TodoTask?
        commit { created = $0.addTask(title: title, projectID: projectID, parentID: parentID) }
        return created
    }

    /// Crée une tâche avec tous ses détails et ses étapes, en une seule écriture du fichier.
    @discardableResult
    func addTask(_ draft: TaskDraft) -> TodoTask? {
        var created: TodoTask?
        commit { created = $0.addTask(draft) }
        return created
    }

    /// Ajoute les étapes d'un découpage, dans l'ordre.
    @discardableResult
    func addSubtasks(_ titles: [String], to parent: TodoTask) -> [TodoTask] {
        var created: [TodoTask] = []
        commit { store in
            for title in titles {
                if let task = store.addTask(title: title, projectID: parent.projectID, parentID: parent.id) {
                    created.append(task)
                }
            }
        }
        return created
    }

    func update(_ task: TodoTask) {
        commit { $0.update(task) }
    }

    /// Range une tâche par glisser-déposer sur une liste de la barre latérale.
    func file(_ id: String, into list: TaskList) {
        commit { $0.file(id, into: list) }
    }

    func renameTag(_ old: String, to new: String) {
        commit { $0.renameTag(old, to: new) }
    }

    func removeTag(_ name: String) {
        commit { $0.removeTag(name) }
    }

    /// Coche la tâche et ses sous-tâches, et la sort du plan du jour. La note de reprise du jour devient sa
    /// phrase « À retenir ».
    func complete(_ task: TodoTask) {
        let ids = [task.id] + store.descendants(of: task.id)
        commit { $0.complete(task.id, resume: resumeNotes) }
        updateResumeNotes { notes in ids.forEach { notes.remove($0) } }
        if let plan = todayPlan, plan.taskIDs.contains(where: { ids.contains($0) }) {
            plan.taskIDs.removeAll { ids.contains($0) }
            if !plan.doneIDs.contains(task.id) { plan.doneIDs.append(task.id) }
            save()
        }
    }

    // MARK: Coche différée

    /// Coche la tâche après `delay`, le temps que sa ligne le montre. Recliquer pendant ce temps
    /// l'annule (`cancelFinishing`) ; quitter Done l'enregistre aussitôt (`flushFinishing`).
    /// Les autres façons de cocher (minuteur, Rappels, Claude) restent immédiates.
    func completeSoon(_ task: TodoTask, delay: Duration = .seconds(1)) {
        guard task.isOpen, !finishing.contains(task.id) else { return }
        finishing.insert(task.id)
        finishingTimers[task.id] = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            self?.finishNow(task.id)
        }
    }

    func cancelFinishing(_ id: String) {
        finishingTimers.removeValue(forKey: id)?.cancel()
        finishing.remove(id)
    }

    /// Un clic sur la case d'une ligne : coche après une seconde, et un second clic pendant ce temps annule.
    func toggleSoon(_ task: TodoTask) {
        if finishing.contains(task.id) {
            cancelFinishing(task.id)
        } else {
            completeSoon(task)
        }
    }

    /// Enregistre tout de suite les coches en attente : à la fermeture de Done.
    func flushFinishing() {
        for id in finishing {
            finishNow(id)
        }
    }

    private func finishNow(_ id: String) {
        finishingTimers.removeValue(forKey: id)?.cancel()
        guard finishing.remove(id) != nil, let task = store[id], task.isOpen else { return }
        complete(task)
    }

    /// « À retenir » : ce qui a été fait, en une phrase. Un texte vide l'efface.
    func setTakeaway(_ text: String, for id: String) {
        commit { $0.setTakeaway(text, for: id) }
    }

    /// Rouvre une tâche cochée par erreur.
    func reopen(_ task: TodoTask) {
        commit { $0.reopen(task.id) }
    }

    /// Supprime la tâche et ses sous-tâches.
    func delete(_ task: TodoTask) {
        let ids = [task.id] + store.descendants(of: task.id)
        commit { $0.delete(task.id) }
        updateResumeNotes { notes in ids.forEach { notes.remove($0) } }
        if let plan = todayPlan, plan.taskIDs.contains(where: { ids.contains($0) }) {
            plan.taskIDs.removeAll { ids.contains($0) }
            save()
        }
    }

    /// Monte ou descend une tâche d'un cran parmi ses sœurs ouvertes (⌘↑, ⌘↓).
    func shift(_ id: String, by offset: Int) {
        commit { $0.shift(id, by: offset) }
    }

    /// Place `id` juste avant `target` parmi les tâches de même niveau, ou en fin de liste.
    func move(_ id: String, before target: String?) {
        commit { $0.move(id, before: target) }
    }

    /// Étape bloquée : laissée ouverte mais plus proposée, la raison gardée en note de reprise.
    func markBlocked(_ task: TodoTask, reason: String) {
        commit { $0.setBlocked(task.id, true) }
        setResumeNote(Planner.blockedNote(reason), for: task.id)
    }

    func unblock(_ task: TodoTask) {
        commit { $0.setBlocked(task.id, false) }
    }

    // MARK: Projets

    @discardableResult
    func addProject(named name: String, parentID: String? = nil) -> Project? {
        var created: Project?
        commit { created = $0.addProject(named: name, parentID: parentID) }
        return created
    }

    /// Range un projet sous un autre, ou le remonte au premier niveau (`nil`).
    func moveProject(_ id: String, under parentID: String?) {
        commit { $0.moveProject(id, under: parentID) }
    }

    func renameProject(_ id: String, to name: String) {
        commit { $0.renameProject(id, to: name) }
    }

    func shiftProject(_ id: String, by offset: Int) {
        commit { $0.shiftProject(id, by: offset) }
    }

    /// Supprime le projet ; ses tâches passent dans l'Inbox.
    func deleteProject(_ id: String) {
        commit { $0.deleteProject(id) }
    }

    // MARK: Réunions

    @discardableResult
    func addMeeting(title: String, start: Date, end: Date) -> Meeting? {
        var created: Meeting?
        commit { created = $0.addMeeting(title: title, start: start, end: end) }
        return created
    }

    func deleteMeeting(_ id: String) {
        commit { $0.deleteMeeting(id) }
    }

    func updateMeeting(_ meeting: Meeting) {
        commit { $0.updateMeeting(meeting) }
    }

    // MARK: Réunions récurrentes

    /// La série d'une occurrence, `nil` pour une réunion simple.
    func meetingSeries(of meeting: Meeting) -> MeetingSeries? {
        store.series(of: meeting)
    }

    @discardableResult
    func addMeetingSeries(title: String, start: Date, end: Date, recurrence: Recurrence, until: Date? = nil) -> Meeting? {
        var created: Meeting?
        commit { created = $0.addMeetingSeries(title: title, start: start, end: end, recurrence: recurrence, until: until, now: .now) }
        return created
    }

    /// Une réunion simple devient la première occurrence d'une série.
    func makeRecurring(_ meetingID: String, recurrence: Recurrence, until: Date? = nil) {
        commit { $0.makeRecurring(meetingID, recurrence: recurrence, until: until, now: .now) }
    }

    /// « Toutes les suivantes » : la série change à partir de cette occurrence.
    func updateMeetingSeries(from occurrence: Meeting, title: String, start: Date, end: Date, recurrence: Recurrence, until: Date? = nil) {
        commit { $0.updateMeetingSeries(from: occurrence, title: title, start: start, end: end, recurrence: recurrence, until: until, now: .now) }
    }

    /// « Ne plus répéter » : cette occurrence reste, en réunion simple, avec les changements faits.
    func endMeetingSeries(at occurrence: Meeting) {
        commit { store in
            store.updateMeeting(occurrence)
            store.endMeetingSeries(at: occurrence)
        }
    }

    /// Supprime cette occurrence et toutes les suivantes, et oublie la série.
    func deleteMeetingSeries(from occurrence: Meeting) {
        commit { store in
            store.endMeetingSeries(at: occurrence)
            store.deleteMeeting(occurrence.id)
        }
    }

    /// Crée les occurrences qui manquent jusqu'à la fin de la semaine prochaine, ou jusqu'à `through`
    /// (la fin de la semaine affichée au calendrier) : au lancement, quand le calendrier ou Ma journée
    /// s'affichent (la semaine a pu avancer), et quand on change de semaine au calendrier.
    func refreshMeetingSeries(through: Date? = nil) {
        guard !store.meetingSeries.isEmpty else { return }
        commit { $0.fillMeetingSeries(now: .now, through: through) }
    }

    /// Reprogramme les rappels des réunions des sept prochains jours, après chaque changement
    /// de réunion ou de réglage.
    func updateMeetingReminders() {
        let rules = rules
        guard rules.meetingReminder else {
            Notifier.shared.updateMeetingReminders([])
            return
        }
        let now = Date.now
        let limit = now.addingTimeInterval(7 * 86_400)
        let meetings = store.upcomingMeetings(after: now).filter { $0.start < limit }
        // macOS garde 64 notifications en attente par app : on reste loin de la limite.
        let reminders = MeetingReminder.plan(meetings, now: now, minutes: rules.meetingReminderMinutes)
        Notifier.shared.updateMeetingReminders(Array(reminders.prefix(40)))
    }

    // MARK: Blocs de travail

    func workBlock(_ id: String) -> WorkBlock? {
        store.workBlocks.first { $0.id == id }
    }

    /// Réserve un pomodoro pour une tâche, à partir de `start` (ou jusqu'à `end`).
    @discardableResult
    func addWorkBlock(taskID: String, start: Date, end: Date? = nil) -> WorkBlock? {
        var created: WorkBlock?
        let rules = rules
        commit { created = $0.addWorkBlock(taskID: taskID, start: start, end: end, rules: rules) }
        return created
    }

    func updateWorkBlock(_ block: WorkBlock) {
        commit { $0.updateWorkBlock(block) }
    }

    func deleteWorkBlock(_ id: String) {
        commit { $0.deleteWorkBlock(id) }
    }

    /// « Décaler de 30 min », depuis le rappel du bloc : son rappel suit.
    func postponeWorkBlock(_ id: String) {
        commit { $0.postponeWorkBlock(id, now: .now) }
    }

    /// Ce que demande un rappel de bloc, ou la fiche d'un bloc : `RootView` lance le pomodoro, ou ouvre
    /// le bloc pour le déplacer.
    struct WorkBlockRequest: Equatable {
        enum Action: Equatable { case start, move }
        let id = UUID()
        let blockID: String
        let action: Action
    }

    var workBlockRequest: WorkBlockRequest?

    /// « Lancer le pomodoro » depuis le rappel quand rien n'est lancé : `RootView` démarre la prochaine action.
    var startNextRequest: UUID?

    /// « Choisir le plan » depuis la barre de menus : `RootView` ouvre Ma journée, qui ouvre le Plan du
    /// jour et remet la demande à faux.
    var planRequested = false

    func requestPlan() {
        planRequested = true
    }

    func requestStartNext() {
        startNextRequest = UUID()
    }

    func requestWorkBlock(_ blockID: String, _ action: WorkBlockRequest.Action) {
        workBlockRequest = WorkBlockRequest(blockID: blockID, action: action)
    }

    /// Reprogramme les rappels des blocs de travail (5 min avant), après chaque changement de bloc ou
    /// de tâche qui en a un.
    func updateWorkBlockReminders() {
        let now = Date.now
        let limit = now.addingTimeInterval(7 * 86_400)
        let reminders = WorkBlockReminder.plan(store, now: now).filter { $0.fireDate < limit }
        Notifier.shared.updateWorkBlockReminders(Array(reminders.sorted { $0.fireDate < $1.fireDate }.prefix(20)))
    }

    /// Les rappels de blocs changent avec les blocs, et avec les tâches tant qu'il y a des blocs
    /// (une tâche cochée n'a plus de rappel, un titre changé change le texte).
    private static func blocksNeedReminders(_ next: TaskStore, _ current: TaskStore) -> Bool {
        next.workBlocks != current.workBlocks || (!next.workBlocks.isEmpty && next.tasks != current.tasks)
    }

    // MARK: Bilan du soir

    var isReviewDue: Bool {
        Review.isDue(now: .now, rules: rules, hasPlan: todayPlan != nil, lastReviewDay: lastReviewDay)
    }

    var reviewDoneToday: Bool { lastReviewDay == Format.dayKey(.now) }

    /// Tâches reportées par le dernier bilan, encore ouvertes, à proposer dans le plan d'aujourd'hui.
    var carriedOverIDs: [String] {
        (carryOver?.taskIDs(availableOn: Format.dayKey(.now)) ?? []).filter { index[$0] != nil }
    }

    func completeReview(_ carry: CarryOver) {
        carryOver = carry
        lastReviewDay = carry.fromDay
        let defaults = UserDefaults.standard
        defaults.set(try? JSONEncoder().encode(carry), forKey: Self.carryOverKey)
        defaults.set(carry.fromDay, forKey: Self.lastReviewKey)
    }

    // MARK: Note de reprise

    func resumeNote(for taskID: String) -> ResumeNote? {
        resumeNotes[taskID]
    }

    func setResumeNote(_ text: String, for taskID: String) {
        updateResumeNotes { $0.set(text, for: taskID) }
    }

    private func updateResumeNotes(_ change: (inout ResumeNotes) -> Void) {
        var notes = resumeNotes
        change(&notes)
        guard notes != resumeNotes else { return }
        resumeNotes = notes
        UserDefaults.standard.set(try? JSONEncoder().encode(notes), forKey: Self.resumeNotesKey)
    }

    // MARK: Brouillons de Claude

    /// Ce que Claude a préparé pour une tâche encore ouverte. Rien pendant qu'elle se coche.
    func draft(for taskID: String) -> ClaudeDraft? {
        guard let note = ClaudeDraft.note(for: taskID, in: NoteBook.shared.notes),
              !finishing.contains(taskID), store[taskID]?.isOpen == true
        else { return nil }
        return ClaudeDraft(body: note.body)
    }

    /// Un brouillon jeté, ou une question ignorée : Claude n'en refait pas de lui-même.
    func discardDraft(for taskID: String) {
        commit { $0.declineDraft(taskID) }
        trashDrafts(of: taskID)
    }

    /// La réponse à sa question rejoint les notes de la tâche, et la question s'en va.
    func answerDraft(_ question: String, with answer: String, for taskID: String) {
        commit { $0.answerDraftQuestion(question, with: answer, for: taskID) }
        trashDrafts(of: taskID)
    }

    /// Les fichiers partent à la corbeille du Mac.
    private func trashDrafts(of taskID: String) {
        let book = NoteBook.shared
        for note in book.notes(forTask: taskID) where note.kind == .draft {
            book.delete(note.id)
        }
    }

    // MARK: Plan du jour

    func savePlan(_ ids: [String]) {
        if let plan = todayPlan {
            plan.taskIDs = ids
            plan.validatedAt = .now
        } else {
            let plan = DayPlan(day: Calendar.current.startOfDay(for: .now), taskIDs: ids)
            context.insert(plan)
            self.plan = plan
        }
        // Le report de la veille a servi : il ne doit pas revenir demain.
        if carryOver?.taskIDs(availableOn: Format.dayKey(.now)).isEmpty == false {
            carryOver = nil
            UserDefaults.standard.removeObject(forKey: Self.carryOverKey)
        }
        save()
    }

    /// « Passer » : la tâche part en fin de plan.
    func skip(_ id: String) {
        guard let plan = todayPlan, plan.taskIDs.contains(id) else { return }
        var ids = plan.taskIDs.filter { $0 != id }
        ids.append(id)
        plan.taskIDs = ids
        save()
    }

    /// Met une tâche (urgente ou choisie à la main) en tête du plan.
    func putFirst(_ id: String) {
        // Une express se fait en passant, jamais par le plan.
        guard store[id]?.kind != .express else { return }
        guard let plan = todayPlan else {
            savePlan([id])
            return
        }
        plan.taskIDs = [id] + plan.taskIDs.filter { $0 != id }
        save()
    }

    /// Ajoute une tâche en fin de plan du jour.
    func addToPlan(_ id: String) {
        guard store[id]?.kind != .express else { return }
        guard let plan = todayPlan else {
            savePlan([id])
            return
        }
        guard !plan.taskIDs.contains(id), plan.taskIDs.count < Rules.maxPlanSize else { return }
        plan.taskIDs.append(id)
        save()
    }

    private func loadPlan() {
        let start = Calendar.current.startOfDay(for: .now)
        let descriptor = FetchDescriptor<DayPlan>(predicate: #Predicate { $0.day == start })
        plan = (try? context.fetch(descriptor))?.first
        // Une tâche supprimée ou d'une ancienne version de Done ne reste pas dans le plan.
        if let plan, plan.taskIDs.contains(where: { index[$0] == nil }) {
            plan.taskIDs.removeAll { index[$0] == nil }
            save()
        }
    }

    // MARK: Connecteur Claude

    /// Au lancement : reprend ce que le connecteur Claude écrit dans le dossier de Done pendant que
    /// l'app est ouverte.
    func startWatching() {
        guard watcher == nil else { return }
        watcher = FolderWatcher(folder: storage.folder) { [weak self] in self?.syncFromDisk() }
        watcher?.start()
    }

    /// Relit les tâches si le connecteur les a changées, et applique le plan du jour qu'il demande.
    func syncFromDisk() {
        reloadIfChanged()
        applyPlanRequest()
    }

    /// Le plan du jour demandé par le connecteur, appliqué puis effacé. Seules les tâches encore
    /// ouvertes sont retenues.
    func applyPlanRequest() {
        guard let request = planFiles.takeRequest() else { return }
        // Une express n'entre jamais dans le plan, même demandée par Claude.
        let open = Set(index.all.filter { $0.kind != .express }.map(\.id))
        guard let ids = SharedPlan.accepted(request, openIDs: open, today: Format.dayKey(.now)) else { return }
        guard ids != planIDs else { return }
        savePlan(ids)
    }

    /// Relit tasks.json s'il a changé hors de Done, pour partir de la version du connecteur.
    private func reloadIfChanged() {
        guard canSave, let stamp = storage.stamp(), stamp != fileStamp else { return }
        guard let loaded = try? storage.load() else { return }
        fileStamp = stamp
        guard loaded != store else { return }
        adopt(loaded)
    }

    /// Prend les tâches relues sur le disque, comme si les changements avaient été faits dans Done :
    /// rappels de réunion, notes de reprise et plan du jour suivent.
    private func adopt(_ loaded: TaskStore) {
        let meetingsChanged = loaded.meetings != store.meetings
        let blocksChanged = Self.blocksNeedReminders(loaded, store)
        store = loaded
        index = TaskIndex(store.openTasks)
        if meetingsChanged { updateMeetingReminders() }
        if blocksChanged { updateWorkBlockReminders() }
        let open = Set(store.openTasks.map(\.id))
        updateResumeNotes { $0.keepOnly(open) }
        // Une tâche du plan cochée par Claude en sort, et compte parmi les tâches faites du jour.
        if let plan = todayPlan, plan.taskIDs.contains(where: { !open.contains($0) }) {
            let closed = plan.taskIDs.filter { !open.contains($0) }
            plan.taskIDs.removeAll { !open.contains($0) }
            for id in closed where store[id] != nil && !plan.doneIDs.contains(id) {
                plan.doneIDs.append(id)
            }
            save()
        }
    }

    /// Publie le plan du jour (plan.json) pour le connecteur, qui n'ouvre pas la base locale.
    private func publishPlan() {
        guard let plan = todayPlan else { return }
        // En cas d'échec, Claude voit seulement un plan moins à jour : rien à signaler.
        try? planFiles.publish(PlanSnapshot(day: Format.dayKey(plan.day), taskIDs: plan.taskIDs, doneIDs: plan.doneIDs))
    }

    /// Publie les sessions de focus récentes (activity.json) pour le connecteur : au lancement, et chaque fois
    /// qu'une session se termine (`FocusEngine`).
    func publishActivity(now: Date = .now) {
        let oldest = Activity.oldest(now: now)
        let descriptor = FetchDescriptor<FocusSession>(
            predicate: #Predicate { $0.startedAt >= oldest },
            sortBy: [SortDescriptor(\.startedAt)]
        )
        guard let sessions = try? context.fetch(descriptor) else { return }
        let ended = sessions.filter { $0.outcome != .inProgress }.map { session in
            Activity.Session(
                taskID: session.taskID,
                rootTaskID: session.rootTaskID,
                projectID: session.projectID,
                startedAt: session.startedAt,
                focusedSeconds: session.focusedSeconds,
                interruptions: session.interruptions.map(\.reason)
            )
        }
        // En cas d'échec, Claude voit seulement un temps de focus moins à jour : rien à signaler.
        try? planFiles.publish(Activity.Log(sessions: ended))
    }

    // MARK: Enregistrement

    /// Applique un changement aux tâches, met l'index à jour et réécrit le fichier.
    private func commit(_ change: (inout TaskStore) -> Void) {
        // Sous verrou : le connecteur Claude n'écrit pas entre la relecture et l'écriture.
        storage.withLock {
            reloadIfChanged()
            var next = store
            change(&next)
            guard next != store else { return }
            let meetingsChanged = next.meetings != store.meetings
            let blocksChanged = Self.blocksNeedReminders(next, store)
            store = next
            index = TaskIndex(store.openTasks)
            persist()
            if meetingsChanged { updateMeetingReminders() }
            if blocksChanged { updateWorkBlockReminders() }
        }
    }

    private func persist() {
        guard canSave else { return }
        do {
            try storage.save(store)
            fileStamp = storage.stamp()
        } catch {
            errorMessage = "Les tâches n'ont pas pu être enregistrées : \(error.localizedDescription)"
        }
    }

    private func save() {
        do {
            try context.save()
        } catch {
            errorMessage = "Enregistrement local impossible : \(error.localizedDescription)"
        }
        publishPlan()
    }
}
