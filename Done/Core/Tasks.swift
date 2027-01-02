import Foundation

/// Type de travail : il fixe la durée proposée pour une session. Une express (moins de 5 min : un
/// mail, un message) n'a pas de session : elle se coche sur Ma journée, hors du plan.
enum TaskKind: String, Codable, CaseIterable, Identifiable {
    case normal
    case quick
    case deepwork
    case express

    var id: String { rawValue }

    var label: String {
        switch self {
        case .normal: "Normale"
        case .quick: "Rapide"
        case .deepwork: "Deepwork"
        case .express: "Express"
        }
    }
}

/// Une tâche de Done. Une sous-tâche pointe vers sa parente ; sans projet ni étiquette, la tâche est
/// dans l'Inbox.
struct TodoTask: Codable, Identifiable, Hashable {
    let id: String
    var title: String
    var notes: String
    var projectID: String?
    var parentID: String?
    /// Ordre parmi les tâches de même niveau.
    var position: Int
    /// 1 = P1 (urgent) … 4 = P4 (normal).
    var priority: Int
    var kind: TaskKind
    /// Jour d'échéance, au début du jour. Enregistré sous forme de clé de jour (« 2026-10-31 »).
    var due: Date?
    /// Bloquée : Done ne la propose plus tant qu'elle n'est pas débloquée.
    var isBlocked: Bool
    /// Étiquettes (« Run Shop », « Reporting »…), sur les tâches de premier niveau seulement :
    /// une étape suit celles de sa tâche.
    var tags: [String]
    /// Répétition, sur les tâches de premier niveau seulement. Une tâche récurrente a une échéance.
    var recurrence: Recurrence?
    /// Tâche récurrente cochée : la suivante, créée à ce moment. Rouvrir la tâche la retire si elle n'a pas bougé.
    var nextOccurrenceID: String?
    /// « Préparée par Claude » : Claude lit ses notes et peut écrire un brouillon (`ClaudeDraft`). Coupé, il
    /// n'en voit que le titre et de quoi planifier (`TaskStore.isReserved`).
    var claudePrepares: Bool
    /// Brouillon jeté ou question ignorée à ce moment : Claude n'en refait pas de lui-même.
    var draftDeclinedAt: Date?
    /// « À retenir » : ce qui a été fait, en une phrase (`Takeaway`). Vide le plus souvent.
    var takeaway: String
    let createdAt: Date
    var completedAt: Date?

    init(
        id: String = UUID().uuidString,
        title: String,
        notes: String = "",
        projectID: String? = nil,
        parentID: String? = nil,
        position: Int = 0,
        priority: Int = 4,
        kind: TaskKind = .normal,
        due: Date? = nil,
        isBlocked: Bool = false,
        tags: [String] = [],
        recurrence: Recurrence? = nil,
        nextOccurrenceID: String? = nil,
        claudePrepares: Bool = true,
        draftDeclinedAt: Date? = nil,
        takeaway: String = "",
        createdAt: Date = .now,
        completedAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.notes = notes
        self.projectID = projectID
        self.parentID = parentID
        self.position = position
        self.priority = priority
        self.kind = kind
        self.due = due
        self.isBlocked = isBlocked
        self.tags = tags
        self.recurrence = recurrence
        self.nextOccurrenceID = nextOccurrenceID
        self.claudePrepares = claudePrepares
        self.draftDeclinedAt = draftDeclinedAt
        self.takeaway = takeaway
        self.createdAt = createdAt
        self.completedAt = completedAt
    }

    var isOpen: Bool { completedAt == nil }

    enum CodingKeys: String, CodingKey {
        case id, title, notes, projectID, parentID, position, priority, kind, due, isBlocked, tags, recurrence, nextOccurrenceID, claudePrepares, draftDeclinedAt, takeaway, createdAt, completedAt
    }

    // Lecture tolérante : un champ ajouté plus tard prend sa valeur par défaut dans un ancien fichier.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        notes = try c.decodeIfPresent(String.self, forKey: .notes) ?? ""
        projectID = try c.decodeIfPresent(String.self, forKey: .projectID)
        parentID = try c.decodeIfPresent(String.self, forKey: .parentID)
        position = try c.decodeIfPresent(Int.self, forKey: .position) ?? 0
        priority = min(max(try c.decodeIfPresent(Int.self, forKey: .priority) ?? 4, 1), 4)
        kind = try c.decodeIfPresent(String.self, forKey: .kind).flatMap(TaskKind.init(rawValue:)) ?? .normal
        due = try c.decodeIfPresent(String.self, forKey: .due).flatMap(Format.date(fromDayKey:))
        isBlocked = try c.decodeIfPresent(Bool.self, forKey: .isBlocked) ?? false
        tags = try c.decodeIfPresent([String].self, forKey: .tags) ?? []
        recurrence = try c.decodeIfPresent(String.self, forKey: .recurrence).flatMap(Recurrence.init(raw:))
        nextOccurrenceID = try c.decodeIfPresent(String.self, forKey: .nextOccurrenceID)
        claudePrepares = try c.decodeIfPresent(Bool.self, forKey: .claudePrepares) ?? true
        draftDeclinedAt = try c.decodeIfPresent(Date.self, forKey: .draftDeclinedAt)
        takeaway = try c.decodeIfPresent(String.self, forKey: .takeaway) ?? ""
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? .now
        completedAt = try c.decodeIfPresent(Date.self, forKey: .completedAt)
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(title, forKey: .title)
        try c.encode(notes, forKey: .notes)
        try c.encodeIfPresent(projectID, forKey: .projectID)
        try c.encodeIfPresent(parentID, forKey: .parentID)
        try c.encode(position, forKey: .position)
        try c.encode(priority, forKey: .priority)
        try c.encode(kind.rawValue, forKey: .kind)
        try c.encodeIfPresent(due.map(Format.dayKey), forKey: .due)
        try c.encode(isBlocked, forKey: .isBlocked)
        if !tags.isEmpty { try c.encode(tags, forKey: .tags) }
        try c.encodeIfPresent(recurrence?.raw, forKey: .recurrence)
        try c.encodeIfPresent(nextOccurrenceID, forKey: .nextOccurrenceID)
        if !claudePrepares { try c.encode(false, forKey: .claudePrepares) }
        try c.encodeIfPresent(draftDeclinedAt, forKey: .draftDeclinedAt)
        if !takeaway.isEmpty { try c.encode(takeaway, forKey: .takeaway) }
        try c.encode(createdAt, forKey: .createdAt)
        try c.encodeIfPresent(completedAt, forKey: .completedAt)
    }
}

/// Un projet, ou un sous-projet quand `parentID` est renseigné. Un seul niveau : un sous-projet
/// n'a pas de sous-projet.
struct Project: Codable, Identifiable, Hashable {
    let id: String
    var name: String
    /// Ordre parmi les projets de même niveau.
    var position: Int
    var parentID: String?
}

/// Jour d'absence (congé, férié) : Done ne propose rien ce jour-là.
struct Absence: Codable, Hashable, Identifiable {
    /// Clé de jour (« 2026-11-05 »).
    let day: String
    var title: String

    var id: String { day }
}

/// Réunion saisie à la main : Done en tient compte pour proposer une session qui tient avant.
struct Meeting: Codable, Identifiable, Hashable {
    let id: String
    var title: String
    var start: Date
    var end: Date
    /// Occurrence d'une réunion récurrente : la série d'où elle vient (`MeetingSeries`). Absent du
    /// fichier pour une réunion simple.
    var seriesID: String? = nil

    func contains(_ date: Date) -> Bool { start <= date && date < end }
}

/// Ce qu'affiche une liste : toutes les tâches, l'Inbox (ni projet ni étiquette), un projet, ou une
/// étiquette. Une tâche peut apparaître à la fois dans son projet et sous ses étiquettes.
enum TaskList: Hashable {
    case all
    case inbox
    case project(String)
    case tag(String)
}

/// Un groupe de tâches dans une liste : celles de la liste elle-même (`project` à `nil`), ou celles d'un
/// projet, qui donne son titre au groupe.
struct TaskGroup: Identifiable, Equatable {
    let project: Project?
    let tasks: [TodoTask]

    var id: String { project?.id ?? "self" }
}

/// Tâche en cours de saisie, avec tous ses détails : la capture la crée d'un coup,
/// au lieu de la noter puis de la compléter.
struct TaskDraft: Equatable {
    var title = ""
    var notes = ""
    /// `nil` pour l'Inbox.
    var projectID: String?
    var priority = 4
    var kind: TaskKind = .normal
    var due: Date?
    var tags: [String] = []
    var steps: [String] = []
    var recurrence: Recurrence?

    var hasTitle: Bool { !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

/// Projets, tâches (ouvertes et terminées) et réunions, enregistrés en JSON par `TaskStorage`.
/// Les opérations sont pures, pour être testées hors de l'app.
struct TaskStore: Codable, Equatable {
    static let currentVersion = 1

    var version = TaskStore.currentVersion
    var projects: [Project] = []
    var tasks: [TodoTask] = []
    var meetings: [Meeting] = []
    /// Réunions récurrentes : le modèle de chaque série, dont Done crée les occurrences (`meetings`).
    var meetingSeries: [MeetingSeries] = []
    /// Blocs de travail : du temps réservé au calendrier pour une tâche (`WorkBlock`).
    var workBlocks: [WorkBlock] = []
    var absences: [Absence] = []

    init() {}

    enum CodingKeys: String, CodingKey {
        case version, projects, tasks, meetings, meetingSeries, workBlocks, absences
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? TaskStore.currentVersion
        projects = try c.decodeIfPresent([Project].self, forKey: .projects) ?? []
        tasks = try c.decodeIfPresent([TodoTask].self, forKey: .tasks) ?? []
        meetings = try c.decodeIfPresent([Meeting].self, forKey: .meetings) ?? []
        meetingSeries = try c.decodeIfPresent([MeetingSeries].self, forKey: .meetingSeries) ?? []
        workBlocks = try c.decodeIfPresent([WorkBlock].self, forKey: .workBlocks) ?? []
        absences = try c.decodeIfPresent([Absence].self, forKey: .absences) ?? []
    }

    subscript(id: String) -> TodoTask? {
        tasks.first { $0.id == id }
    }

    var openTasks: [TodoTask] { tasks.filter(\.isOpen) }

    /// Les projets dans l'ordre de la barre latérale : chaque projet, suivi de ses sous-projets.
    var sortedProjects: [Project] {
        topLevelProjects.flatMap { [$0] + subprojects(of: $0.id) }
    }

    var topLevelProjects: [Project] {
        projects.filter { $0.parentID == nil }.sorted { $0.position < $1.position }
    }

    func subprojects(of id: String) -> [Project] {
        projects.filter { $0.parentID == id }.sorted { $0.position < $1.position }
    }

    func project(_ id: String?) -> Project? {
        guard let id else { return nil }
        return projects.first { $0.id == id }
    }

    /// « Projet › Sous-projet » pour un sous-projet, le nom pour un projet, `nil` sans projet.
    func projectPath(_ id: String?) -> String? {
        guard let project = project(id) else { return nil }
        guard let parent = self.project(project.parentID) else { return project.name }
        return "\(parent.name) › \(project.name)"
    }

    /// Un projet et ses sous-projets : ce que montre sa vue.
    func projectFamily(_ id: String) -> Set<String> {
        Set([id] + subprojects(of: id).map(\.id))
    }

    /// Étiquettes des tâches ouvertes, par ordre alphabétique. Une étiquette sans tâche ouverte disparaît.
    var tags: [String] {
        var seen = Set<String>()
        return openTasks.flatMap(\.tags)
            .filter { seen.insert($0).inserted }
            .sorted { $0.localizedStandardCompare($1) == .orderedAscending }
    }

    /// La tâche appartient-elle à cette liste ? Un projet couvre aussi ses sous-projets.
    func contains(_ task: TodoTask, in list: TaskList) -> Bool {
        switch list {
        case .all: true
        case .inbox: task.projectID == nil && task.tags.isEmpty
        case .project(let id): task.projectID.map { $0 == id || project($0)?.parentID == id } ?? false
        case .tag(let name): task.tags.contains(name)
        }
    }

    /// Les tâches d'une liste (`tasks`, déjà dans l'ordre), en groupes. Un projet montre ses tâches, puis
    /// chaque sous-projet, même vide. « Toutes les tâches » montre celles qui n'ont pas de projet, puis
    /// chaque projet et sous-projet qui en a, dans l'ordre de la barre latérale. Ailleurs, un seul groupe.
    func groups(of tasks: [TodoTask], in list: TaskList) -> [TaskGroup] {
        switch list {
        case .inbox, .tag:
            return [TaskGroup(project: nil, tasks: tasks)]
        case .project(let id):
            let own = tasks.filter { $0.projectID == id }
            let children = subprojects(of: id)
            let first = own.isEmpty && !children.isEmpty ? [] : [TaskGroup(project: nil, tasks: own)]
            return first + children.map { sub in
                TaskGroup(project: sub, tasks: tasks.filter { $0.projectID == sub.id })
            }
        case .all:
            let loose = tasks.filter { project($0.projectID) == nil }
            let first = loose.isEmpty ? [] : [TaskGroup(project: nil, tasks: loose)]
            return first + sortedProjects.compactMap { project in
                let own = tasks.filter { $0.projectID == project.id }
                return own.isEmpty ? nil : TaskGroup(project: project, tasks: own)
            }
        }
    }

    /// Étiquettes nettoyées : sans espaces autour, sans vide ni doublon (casse ignorée), dans l'ordre.
    /// Une étiquette déjà connue garde son orthographe d'origine.
    static func normalizedTags(_ tags: [String], known: [String] = []) -> [String] {
        var result: [String] = []
        for raw in tags {
            let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { continue }
            guard !result.contains(where: { $0.caseInsensitiveCompare(name) == .orderedSame }) else { continue }
            result.append(known.first { $0.caseInsensitiveCompare(name) == .orderedSame } ?? name)
        }
        return result
    }

    // MARK: Étiquettes

    /// Renomme l'étiquette sur toutes les tâches. Si le nouveau nom existe déjà, les deux se fondent.
    mutating func renameTag(_ old: String, to new: String) {
        let name = new.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name != old else { return }
        let known = tags.filter { $0 != old }
        for i in tasks.indices where tasks[i].tags.contains(old) {
            let renamed = tasks[i].tags.map { $0 == old ? name : $0 }
            tasks[i].tags = Self.normalizedTags(renamed, known: known)
        }
    }

    /// Retire l'étiquette de toutes les tâches. Les tâches restent.
    mutating func removeTag(_ name: String) {
        for i in tasks.indices where tasks[i].tags.contains(name) {
            tasks[i].tags.removeAll { $0 == name }
        }
    }

    /// Range une tâche de premier niveau dans une liste : l'Inbox la vide de son projet et de ses
    /// étiquettes, un projet la déplace, une étiquette s'ajoute aux siennes. « Toutes les tâches » ne
    /// range rien.
    mutating func file(_ id: String, into list: TaskList) {
        guard var task = self[id], task.parentID == nil else { return }
        switch list {
        case .all:
            return
        case .inbox:
            task.projectID = nil
            task.tags = []
        case .project(let projectID):
            task.projectID = projectID
        case .tag(let name):
            task.tags.append(name)
        }
        update(task)
    }

    // MARK: Projets

    /// Ajoute un projet en fin de liste, ou un sous-projet en fin de son projet. Un parent qui est
    /// lui-même un sous-projet est refusé : le projet est alors créé au premier niveau.
    @discardableResult
    mutating func addProject(named name: String, parentID: String? = nil, id: String = UUID().uuidString) -> Project? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let parent = canHoldSubprojects(parentID) ? parentID : nil
        let project = Project(id: id, name: trimmed, position: nextProjectPosition(parentID: parent), parentID: parent)
        projects.append(project)
        return project
    }

    /// Range un projet sous un autre, ou le remonte au premier niveau (`nil`). Refusé si le projet a
    /// lui-même des sous-projets, ou si le nouveau parent est un sous-projet.
    mutating func moveProject(_ id: String, under parentID: String?) {
        guard let i = projects.firstIndex(where: { $0.id == id }), projects[i].parentID != parentID else { return }
        if let parentID {
            guard parentID != id, canHoldSubprojects(parentID), subprojects(of: id).isEmpty else { return }
        }
        projects[i].parentID = parentID
        projects[i].position = nextProjectPosition(parentID: parentID)
    }

    /// Seul un projet de premier niveau peut contenir des sous-projets.
    private func canHoldSubprojects(_ id: String?) -> Bool {
        guard let id, let parent = project(id) else { return false }
        return parent.parentID == nil
    }

    private func nextProjectPosition(parentID: String?) -> Int {
        (projects.filter { $0.parentID == parentID }.map(\.position).max() ?? -1) + 1
    }

    mutating func renameProject(_ id: String, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let i = projects.firstIndex(where: { $0.id == id }) else { return }
        projects[i].name = trimmed
    }

    /// Monte ou descend un projet d'un cran parmi ceux de même niveau.
    mutating func shiftProject(_ id: String, by offset: Int) {
        guard let moved = project(id) else { return }
        var ordered: [Project]
        if let parent = moved.parentID {
            ordered = subprojects(of: parent)
        } else {
            ordered = topLevelProjects
        }
        guard let from = ordered.firstIndex(where: { $0.id == id }), ordered.indices.contains(from + offset) else { return }
        ordered.swapAt(from, from + offset)
        for (position, project) in ordered.enumerated() {
            if let i = projects.firstIndex(where: { $0.id == project.id }) { projects[i].position = position }
        }
    }

    /// Supprime le projet. Ses tâches ne sont pas perdues : elles passent en fin d'Inbox, et ses
    /// sous-projets deviennent des projets, en fin de liste.
    mutating func deleteProject(_ id: String) {
        guard projects.contains(where: { $0.id == id }) else { return }
        projects.removeAll { $0.id == id }
        for child in subprojects(of: id) {
            if let i = projects.firstIndex(where: { $0.id == child.id }) {
                projects[i].parentID = nil
                projects[i].position = nextProjectPosition(parentID: nil)
            }
        }
        var next = nextPosition(parentID: nil, projectID: nil)
        for i in tasks.indices where tasks[i].projectID == id {
            tasks[i].projectID = nil
            if tasks[i].parentID == nil {
                tasks[i].position = next
                next += 1
            }
        }
    }

    // MARK: Tâches

    /// Ajoute une tâche en fin de liste. Une sous-tâche prend le projet de sa parente.
    @discardableResult
    mutating func addTask(title: String, projectID: String?, parentID: String? = nil, now: Date = .now, id: String = UUID().uuidString) -> TodoTask? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        var project = projectID
        if let parentID {
            guard let parent = self[parentID] else { return nil }
            project = parent.projectID
        }
        if let id = project, !projects.contains(where: { $0.id == id }) { project = nil }
        let task = TodoTask(
            id: id,
            title: trimmed,
            projectID: project,
            parentID: parentID,
            position: nextPosition(parentID: parentID, projectID: project),
            createdAt: now
        )
        tasks.append(task)
        return task
    }

    /// Crée une tâche avec tous ses détails et ses étapes, dans l'ordre. Rien si le titre est vide ;
    /// les étapes vides sont ignorées.
    @discardableResult
    mutating func addTask(_ draft: TaskDraft, now: Date = .now, id: String = UUID().uuidString) -> TodoTask? {
        guard var task = addTask(title: draft.title, projectID: draft.projectID, now: now, id: id) else { return nil }
        task.notes = draft.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        task.priority = draft.priority
        task.kind = draft.kind
        task.due = draft.due
        task.tags = draft.tags
        task.recurrence = draft.recurrence
        update(task, now: now)
        for step in draft.steps {
            addTask(title: step, projectID: task.projectID, parentID: task.id, now: now)
        }
        return self[task.id]
    }

    /// Remplace la tâche du même identifiant. Un titre vide garde l'ancien titre.
    /// Changer de projet emmène les sous-tâches ; une sous-tâche reste dans le projet de sa parente.
    /// Une tâche récurrente sans échéance prend la première date de sa répétition, à partir d'aujourd'hui.
    /// Remettre « Préparée par Claude » oublie un brouillon jeté : Claude peut de nouveau en écrire un.
    mutating func update(_ task: TodoTask, now: Date = .now) {
        guard let i = tasks.firstIndex(where: { $0.id == task.id }) else { return }
        var updated = task
        let trimmed = updated.title.trimmingCharacters(in: .whitespacesAndNewlines)
        updated.title = trimmed.isEmpty ? tasks[i].title : trimmed
        updated.takeaway = Takeaway.clean(updated.takeaway)
        updated.priority = min(max(updated.priority, 1), 4)
        updated.due = updated.due.map { Calendar.current.startOfDay(for: $0) }
        updated.tags = updated.parentID == nil ? Self.normalizedTags(updated.tags, known: tags) : []
        updated.recurrence = updated.parentID == nil ? updated.recurrence : nil
        if let recurrence = updated.recurrence {
            let due = updated.due ?? recurrence.first(onOrAfter: now)
            updated.due = Calendar.current.startOfDay(for: due)
            updated.recurrence = recurrence.anchored(to: due)
        }
        if let parentID = updated.parentID, let parent = self[parentID] {
            updated.projectID = parent.projectID
        } else if let id = updated.projectID, !projects.contains(where: { $0.id == id }) {
            updated.projectID = nil
        }
        if updated.claudePrepares, !tasks[i].claudePrepares { updated.draftDeclinedAt = nil }
        let moved = tasks[i].projectID != updated.projectID
        if moved, updated.parentID == nil {
            updated.position = nextPosition(parentID: nil, projectID: updated.projectID)
        }
        tasks[i] = updated
        if moved {
            for id in descendants(of: task.id) {
                if let j = tasks.firstIndex(where: { $0.id == id }) { tasks[j].projectID = updated.projectID }
            }
        }
    }

    /// Coche la tâche et ses sous-tâches encore ouvertes. Une tâche récurrente laisse place à la suivante.
    /// `resume` : les notes de reprise, qui disparaissent avec la coche ; celles du jour passent dans
    /// « À retenir » (`Takeaway.from`).
    mutating func complete(_ id: String, at date: Date = .now, resume: ResumeNotes = ResumeNotes()) {
        for target in [id] + descendants(of: id) {
            if let i = tasks.firstIndex(where: { $0.id == target }), tasks[i].completedAt == nil {
                if let text = Takeaway.from(resume[target], of: tasks[i], at: date) {
                    tasks[i].takeaway = Takeaway.joining(tasks[i].takeaway, text)
                }
                tasks[i].completedAt = date
            }
        }
        scheduleNextOccurrence(of: id, now: date)
    }

    /// La suivante d'une tâche récurrente cochée : mêmes titre, notes, liste, priorité, type et
    /// étiquettes, même choix pour Claude, à la même place, ses étapes rouvertes ; échéance suivante,
    /// après l'actuelle et après aujourd'hui. Une seule fois par tâche.
    private mutating func scheduleNextOccurrence(of id: String, now: Date) {
        guard let i = tasks.firstIndex(where: { $0.id == id }), let recurrence = tasks[i].recurrence,
              tasks[i].parentID == nil, tasks[i].nextOccurrenceID == nil else { return }
        let original = tasks[i]
        let next = TodoTask(
            title: original.title,
            notes: original.notes,
            projectID: original.projectID,
            position: original.position,
            priority: original.priority,
            kind: original.kind,
            due: recurrence.next(after: original.due ?? now, today: now),
            tags: original.tags,
            recurrence: recurrence,
            claudePrepares: original.claudePrepares,
            createdAt: now
        )
        tasks.append(next)
        tasks[i].nextOccurrenceID = next.id
        copySteps(from: original.id, to: next.id, projectID: original.projectID, now: now)
    }

    /// Les étapes d'une tâche, recopiées ouvertes sous une autre, à tous les niveaux.
    private mutating func copySteps(from sourceID: String, to targetID: String, projectID: String?, now: Date) {
        for step in tasks.filter({ $0.parentID == sourceID }).sorted(by: { $0.position < $1.position }) {
            let copy = TodoTask(
                title: step.title,
                notes: step.notes,
                projectID: projectID,
                parentID: targetID,
                position: step.position,
                priority: step.priority,
                kind: step.kind,
                claudePrepares: step.claudePrepares,
                createdAt: now
            )
            tasks.append(copy)
            copySteps(from: step.id, to: copy.id, projectID: projectID, now: now)
        }
    }

    /// Rouvre une tâche cochée, et ses parentes si elles l'étaient aussi. Une tâche récurrente rouverte
    /// reprend sa place : la suivante, créée à la coche, disparaît si elle n'a pas bougé.
    mutating func reopen(_ id: String) {
        if let task = self[id], let nextID = task.nextOccurrenceID, let next = self[nextID],
           next.isOpen, next.title == task.title, next.notes == task.notes,
           !descendants(of: nextID).contains(where: { self[$0]?.isOpen == false }) {
            delete(nextID)
            if let i = tasks.firstIndex(where: { $0.id == id }) { tasks[i].nextOccurrenceID = nil }
        }
        var next: String? = id
        var guardCount = 0
        while let current = next, let i = tasks.firstIndex(where: { $0.id == current }), guardCount < 20 {
            tasks[i].completedAt = nil
            next = tasks[i].parentID
            guardCount += 1
        }
    }

    /// Supprime la tâche et ses sous-tâches, avec leurs blocs de travail.
    mutating func delete(_ id: String) {
        let dropped = Set([id] + descendants(of: id))
        tasks.removeAll { dropped.contains($0.id) }
        workBlocks.removeAll { dropped.contains($0.taskID) }
    }

    mutating func setBlocked(_ id: String, _ blocked: Bool) {
        guard let i = tasks.firstIndex(where: { $0.id == id }) else { return }
        tasks[i].isBlocked = blocked
    }

    /// Place `id` juste avant `target` parmi les tâches de même niveau, ou en fin de liste sans cible.
    /// Sans effet si les deux tâches ne sont pas au même niveau.
    mutating func move(_ id: String, before target: String?) {
        guard let task = self[id], target != id else { return }
        var ordered = siblings(parentID: task.parentID, projectID: task.projectID).filter { $0.id != id }
        if let target {
            guard let to = ordered.firstIndex(where: { $0.id == target }) else { return }
            ordered.insert(task, at: to)
        } else {
            ordered.append(task)
        }
        for (position, sibling) in ordered.enumerated() {
            if let i = tasks.firstIndex(where: { $0.id == sibling.id }) { tasks[i].position = position }
        }
    }

    /// Monte (-1) ou descend (+1) une tâche d'un cran parmi ses sœurs encore ouvertes : ⌘↑ et ⌘↓.
    mutating func shift(_ id: String, by offset: Int) {
        guard let task = self[id], offset != 0 else { return }
        let open = siblings(parentID: task.parentID, projectID: task.projectID).filter(\.isOpen)
        guard let index = open.firstIndex(where: { $0.id == id }), open.indices.contains(index + offset) else { return }
        if offset < 0 {
            move(id, before: open[index + offset].id)
        } else {
            let after = index + offset + 1
            move(id, before: after < open.count ? open[after].id : nil)
        }
    }

    /// Tâches de même niveau, ouvertes et terminées, dans l'ordre.
    func siblings(parentID: String?, projectID: String?) -> [TodoTask] {
        tasks
            .filter { task in
                guard task.parentID == parentID else { return false }
                return parentID != nil || task.projectID == projectID
            }
            .sorted { $0.position < $1.position }
    }

    /// Toutes les sous-tâches, à toutes les profondeurs, ouvertes ou non.
    func descendants(of id: String) -> [String] {
        var result: [String] = []
        var queue = [id]
        while let current = queue.popLast(), result.count < 10_000 {
            let children = tasks.filter { $0.parentID == current }.map(\.id)
            result += children
            queue += children
        }
        return result
    }

    private func nextPosition(parentID: String?, projectID: String?) -> Int {
        (siblings(parentID: parentID, projectID: projectID).map(\.position).max() ?? -1) + 1
    }

    // MARK: Réunions

    /// Ajoute une réunion. Sans titre, elle s'appelle « Réunion ».
    @discardableResult
    mutating func addMeeting(title: String, start: Date, end: Date, id: String = UUID().uuidString) -> Meeting? {
        guard end > start else { return nil }
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let meeting = Meeting(id: id, title: trimmed.isEmpty ? "Réunion" : trimmed, start: start, end: end)
        meetings.append(meeting)
        return meeting
    }

    mutating func deleteMeeting(_ id: String) {
        meetings.removeAll { $0.id == id }
    }

    /// Remplace la réunion du même identifiant. Refusée si la fin ne vient pas après le début.
    mutating func updateMeeting(_ meeting: Meeting) {
        guard meeting.end > meeting.start, let i = meetings.firstIndex(where: { $0.id == meeting.id }) else { return }
        let trimmed = meeting.title.trimmingCharacters(in: .whitespacesAndNewlines)
        // Une occurrence déplacée ou renommée reste dans sa série : elle seule change.
        meetings[i] = Meeting(
            id: meeting.id,
            title: trimmed.isEmpty ? meetings[i].title : trimmed,
            start: meeting.start,
            end: meeting.end,
            seriesID: meetings[i].seriesID
        )
    }

    // MARK: Absences

    func absence(on day: Date) -> Absence? {
        let key = Format.dayKey(day)
        return absences.first { $0.day == key }
    }

    /// Marque le jour comme absence, ou change son libellé. Un libellé vide devient « Absence ».
    mutating func setAbsence(on day: Date, title: String) {
        let key = Format.dayKey(day)
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        absences.removeAll { $0.day == key }
        absences.append(Absence(day: key, title: trimmed.isEmpty ? "Absence" : trimmed))
        absences.sort { $0.day < $1.day }
    }

    mutating func removeAbsence(on day: Date) {
        let key = Format.dayKey(day)
        absences.removeAll { $0.day == key }
    }

    /// Oublie les réunions et les blocs de travail finis avant `date`.
    mutating func pruneMeetings(endedBefore date: Date) {
        meetings.removeAll { $0.end < date }
        workBlocks.removeAll { $0.end < date }
    }

    /// Réunions d'un jour, par heure de début.
    func meetings(on day: Date, calendar: Calendar = .current) -> [Meeting] {
        meetings
            .filter { calendar.isDate($0.start, inSameDayAs: day) }
            .sorted { $0.start < $1.start }
    }

    /// Réunions qui finissent après `now`, par heure de début.
    func upcomingMeetings(after now: Date) -> [Meeting] {
        meetings.filter { $0.end > now }.sorted { $0.start < $1.start }
    }
}
