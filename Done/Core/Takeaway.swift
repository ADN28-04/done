import Foundation

/// « À retenir » : ce qui a été fait, en une phrase, sur une tâche cochée (`TodoTask.takeaway`).
/// Facultative. Elle s'écrit à la fin d'un pomodoro, dans le bilan du soir ou dans la fiche de la tâche, et
/// sert aux notes d'avancement et à Claude.
enum Takeaway {
    /// De quoi tenir deux notes de reprise à la suite.
    static let maxLength = ResumeNotes.maxLength * 2 + 40

    /// Sur une ligne, sans espaces autour.
    static func clean(_ text: String) -> String {
        let line = text.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        return String(line.prefix(maxLength)).trimmingCharacters(in: .whitespaces)
    }

    /// La note de reprise d'une tâche qu'on coche, quand elle dit ce qui vient d'être fait : écrite le jour
    /// même, et pas pour expliquer un blocage. Une note plus ancienne parle d'un autre moment.
    static func from(_ note: ResumeNote?, of task: TodoTask, at date: Date, calendar: Calendar = .current) -> String? {
        guard let note, !task.isBlocked, calendar.isDate(note.writtenAt, inSameDayAs: date) else { return nil }
        let text = clean(note.text)
        return text.isEmpty || Planner.isBlockedNote(text) ? nil : text
    }

    /// Une phrase déjà là (tâche rouverte, puis cochée à nouveau) n'est jamais perdue : la nouvelle la suit.
    static func joining(_ existing: String, _ added: String) -> String {
        if existing.isEmpty { return clean(added) }
        return existing.contains(added) ? existing : clean("\(existing) · \(added)")
    }
}

extension TaskStore {
    /// Écrit la phrase d'une tâche ; un texte vide l'efface.
    mutating func setTakeaway(_ text: String, for id: String) {
        guard let i = tasks.firstIndex(where: { $0.id == id }) else { return }
        tasks[i].takeaway = Takeaway.clean(text)
    }

    /// Tâches et étapes cochées entre `since` et `until`, les plus récentes d'abord. Cocher une tâche coche
    /// aussi ses étapes encore ouvertes : celles-là n'y sont pas, sauf si elles ont leur phrase.
    func finished(since: Date, until: Date) -> [TodoTask] {
        tasks
            .filter { task in
                guard let done = task.completedAt, done >= since, done <= until else { return false }
                guard task.takeaway.isEmpty, let parent = task.parentID.flatMap({ self[$0] }) else { return true }
                return parent.completedAt != done
            }
            .sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }
    }
}
