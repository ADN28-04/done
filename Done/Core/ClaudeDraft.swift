import Foundation

/// Ce que Claude prépare pour une tâche ouverte, par le connecteur : une réponse à relire, ou la question
/// qui lui manque pour l'écrire. Enregistré comme une note de type Brouillon (`NoteKind.draft`) rattachée
/// à la tâche, au plus une par tâche, avec un corps lisible dans n'importe quel éditeur Markdown.
/// La date de la note est le moment où Claude l'a écrite.
struct ClaudeDraft: Equatable {
    enum State: String {
        /// Le texte est prêt à relire.
        case ready
        /// Il manque une information : le texte est la question.
        case question

        /// Le signe sous le titre de la tâche.
        var label: String {
            switch self {
            case .ready: "Brouillon prêt"
            case .question: "Question de Claude"
            }
        }
    }

    var state: State
    /// Le brouillon, en Markdown, ou la question.
    var text: String
    /// Ce que Claude n'a pas pu confirmer.
    var checks: [String]
    /// D'où vient le contenu : « le message collé dans la tâche et [[Réunion du lundi]] ».
    var source: String

    init(state: State = .ready, text: String, checks: [String] = [], source: String = "") {
        self.state = state
        self.text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        self.checks = checks.map(Self.oneLine).filter { !$0.isEmpty }
        self.source = Self.cleanedSource(source)
    }

    // MARK: Format

    private enum Section: String, CaseIterable {
        case question = "Question de Claude"
        case checks = "À vérifier"
        case source = "D'après"

        var heading: String { "## \(rawValue)" }

        init?(heading line: String) {
            guard line.hasPrefix("## ") else { return nil }
            let key = ClaudeDraft.key(String(line.dropFirst(3)))
            guard let found = Self.allCases.first(where: { ClaudeDraft.key($0.rawValue) == key }) else { return nil }
            self = found
        }
    }

    /// Le corps de la note : le texte (ou la question, sous son titre), puis « À vérifier » et « D'après ».
    var body: String {
        var parts: [String] = []
        if state == .question { parts.append(Section.question.heading) }
        if !text.isEmpty { parts.append(text) }
        if !checks.isEmpty { parts.append(Section.checks.heading + "\n\n" + checks.map { "- \($0)" }.joined(separator: "\n")) }
        if !source.isEmpty { parts.append(Section.source.heading + "\n\n" + source) }
        return parts.joined(separator: "\n\n")
    }

    /// Le texte tel qu'il se relit, se corrige et se colle : sans mise en forme Markdown.
    var plainText: String {
        MarkdownBlocks.plainText(text).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Relit le corps d'une note. Tout ce qui n'est ni « À vérifier » ni « D'après » est du texte : une
    /// note retouchée à la main ne perd rien.
    init(body: String) {
        var state = State.ready
        var section: Section?
        var text: [String] = []
        var checks: [String] = []
        var source: [String] = []
        for line in body.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let isStart = !text.contains { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            switch Section(heading: trimmed) {
            case .question? where isStart:
                // La question ouvre le corps ; plus loin, c'est un titre comme un autre.
                state = .question
                section = nil
                continue
            case .checks?:
                section = .checks
                continue
            case .source?:
                section = .source
                continue
            default:
                if section != nil, trimmed.hasPrefix("#") { section = nil }
            }
            switch section {
            case .checks?: checks.append(Self.listItem(trimmed))
            case .source?: source.append(trimmed)
            default: text.append(line)
            }
        }
        self.init(state: state, text: text.joined(separator: "\n"), checks: checks, source: source.joined(separator: " "))
    }

    private static func key(_ text: String) -> String {
        RemindersInbox.matchKey(text.replacingOccurrences(of: "’", with: "'"))
    }

    private static func oneLine(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static func listItem(_ line: String) -> String {
        for marker in ["- [ ] ", "- [x] ", "- ", "* "] where line.hasPrefix(marker) {
            return String(line.dropFirst(marker.count))
        }
        return line
    }

    /// Sans le « D'après » que l'affichage ajoute, ni point final.
    private static func cleanedSource(_ text: String) -> String {
        var source = oneLine(text).replacingOccurrences(of: "’", with: "'")
        if let range = source.range(of: "d'après ", options: [.caseInsensitive, .anchored]) { source.removeSubrange(range) }
        while source.hasSuffix(".") { source.removeLast() }
        return source
    }

    // MARK: Notes

    static func title(for task: TodoTask) -> String {
        "Brouillon : \(task.title)"
    }

    /// Le brouillon d'une tâche : le plus récent, s'il y en avait plusieurs.
    static func note(for taskID: String, in notes: [Note]) -> Note? {
        notes.filter { $0.kind == .draft && $0.taskIDs.contains(taskID) }.max { $0.updatedAt < $1.updatedAt }
    }

    /// Retouché dans Done ou ailleurs depuis que Claude l'a écrit. Les fichiers gardent la seconde.
    static func isEdited(_ note: Note) -> Bool {
        guard let written = note.date else { return true }
        return note.updatedAt.timeIntervalSince(written) >= 1
    }
}

// MARK: Ce que Claude a le droit de voir et de préparer

extension TaskStore {
    /// « Préparée par Claude » coupé sur la tâche, ou sur une tâche dont elle est une étape : Claude en voit
    /// le titre et de quoi planifier (projet, priorité, échéance), jamais les notes, et n'y prépare rien.
    func isReserved(_ task: TodoTask) -> Bool {
        var current: TodoTask? = task
        var guardCount = 0
        while let step = current, guardCount < 20 {
            if !step.claudePrepares { return true }
            current = step.parentID.flatMap { self[$0] }
            guardCount += 1
        }
        return false
    }

    /// Une note rattachée à une tâche réservée l'est aussi, même si elle est liée à d'autres tâches.
    func isReserved(_ note: Note) -> Bool {
        note.taskIDs.contains { self[$0].map(isReserved) ?? false }
    }

    /// Répond à la question de Claude : question et réponse rejoignent les notes de la tâche, où il les
    /// trouvera à son prochain passage. Sans effet pour une réponse vide.
    @discardableResult
    mutating func answerDraftQuestion(_ question: String, with answer: String, for id: String) -> Bool {
        let answer = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !answer.isEmpty, let i = tasks.firstIndex(where: { $0.id == id }) else { return false }
        let question = question.trimmingCharacters(in: .whitespacesAndNewlines)
        let entry = question.isEmpty ? answer : "Question de Claude : \(question)\nRéponse : \(answer)"
        tasks[i].notes = tasks[i].notes.isEmpty ? entry : tasks[i].notes + "\n\n" + entry
        tasks[i].draftDeclinedAt = nil
        return true
    }

    /// Brouillon jeté ou question ignorée : Claude n'en refait pas pour cette tâche, sauf si on le lui demande.
    mutating func declineDraft(_ id: String, at date: Date = .now) {
        guard let i = tasks.firstIndex(where: { $0.id == id }) else { return }
        tasks[i].draftDeclinedAt = date
    }
}

extension TodoTask {
    /// Une fiche ouverte garde sa copie de la tâche jusqu'à « Enregistrer ». Elle reprend ici ce que la
    /// feuille du brouillon vient de changer (la réponse dans les notes, le refus), sans perdre ce qu'on y
    /// a écrit entre-temps.
    mutating func followDraft(from old: TodoTask, to new: TodoTask) {
        draftDeclinedAt = new.draftDeclinedAt
        guard new.notes != old.notes, new.notes != notes else { return }
        if notes == old.notes {
            notes = new.notes
        } else if new.notes.hasPrefix(old.notes) {
            let added = new.notes.dropFirst(old.notes.count).trimmingCharacters(in: .whitespacesAndNewlines)
            notes = notes.isEmpty ? added : notes + "\n\n" + added
        }
    }
}
