import Foundation

/// « Où on en est » : quelques lignes en tête de la page d'un projet, que Claude tient à jour et que la
/// personne peut corriger. C'est une section ordinaire du Markdown (`## Où on en est`), et `Note.statusAt`
/// garde la date de sa dernière mise à jour par Claude. Le reste de la page n'est jamais touché.
enum ProjectStatus {
    static let title = "Où on en est"
    /// Quelques lignes : au-delà, on ne lit plus.
    static let maxLength = 1200

    /// Le texte de la section, `nil` si elle manque ou si elle est vide.
    static func text(in body: String) -> String? {
        let lines = body.components(separatedBy: "\n")
        guard let section = section(in: lines) else { return nil }
        let text = lines[section].dropFirst().joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    /// La page avec ce texte à la place de l'ancien ; sans section, elle se crée en tête.
    static func writing(_ text: String, in body: String) -> String {
        let text = clean(text)
        let lines = body.components(separatedBy: "\n")
        guard let section = section(in: lines) else {
            let rest = body.trimmingCharacters(in: .newlines)
            return "## \(title)\n\n\(text)\n" + (rest.isEmpty ? "" : "\n\(rest)\n")
        }
        let written = Array(lines[..<section.lowerBound]) + [lines[section.lowerBound], "", text, ""] + Array(lines[section.upperBound...])
        return written.joined(separator: "\n").trimmingCharacters(in: .newlines) + "\n"
    }

    /// Le début de la page, sans cette section ni les titres encore vides du modèle.
    static func preview(of body: String, lines count: Int = 8) -> String {
        var lines = body.components(separatedBy: "\n")
        if let section = section(in: lines) { lines.removeSubrange(section) }
        let levels = headingLevels(lines)
        var kept: [String] = []
        /// Ce qui suit, en remontant la page : le niveau d'un titre, 0 pour du texte, `nil` à la fin.
        var next: Int?
        for index in lines.indices.reversed() {
            if let level = levels[index] {
                // Un titre suivi d'un titre de même rang, ou de rien, n'a pas de contenu.
                guard let following = next, following == 0 || following > level else { continue }
                next = level
            } else if !lines[index].trimmingCharacters(in: .whitespaces).isEmpty {
                next = 0
            } else if kept.last?.isEmpty ?? true {
                // Un titre retiré ne laisse pas deux lignes vides.
                continue
            }
            kept.append(lines[index].trimmingCharacters(in: .whitespaces).isEmpty ? "" : lines[index])
        }
        return kept.reversed().joined(separator: "\n").trimmingCharacters(in: .newlines)
            .components(separatedBy: "\n").prefix(count).joined(separator: "\n")
    }

    /// Vrai si la dernière modification de la page est celle de cette section, par Claude.
    static func isLastChange(of note: Note) -> Bool {
        guard note.kind == .project, let written = note.statusAt else { return false }
        // Les dates d'une note s'enregistrent à la seconde.
        return note.updatedAt.timeIntervalSince(written) < 1
    }

    // MARK: Découpage

    /// Les lignes de la section, titre compris, jusqu'au titre suivant de même rang ou au-dessus.
    private static func section(in lines: [String]) -> Range<Int>? {
        let levels = headingLevels(lines)
        let wanted = RemindersInbox.matchKey(title)
        guard let start = lines.indices.first(where: { index in
            guard let level = levels[index] else { return false }
            let heading = lines[index].trimmingCharacters(in: .whitespaces).dropFirst(level)
            return RemindersInbox.matchKey(String(heading).trimmingCharacters(in: .whitespaces)) == wanted
        }), let level = levels[start] else { return nil }
        let end = lines.indices.first { $0 > start && (levels[$0].map { $0 <= level } ?? false) }
        return start..<(end ?? lines.endIndex)
    }

    /// Le rang de titre de chaque ligne, hors blocs de code.
    private static func headingLevels(_ lines: [String]) -> [Int?] {
        var inCode = false
        return lines.map { line in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("```") {
                inCode.toggle()
                return nil
            }
            return inCode ? nil : MarkdownBlocks.headingLevel(trimmed)
        }
    }

    /// Sans le titre de la section s'il est répété ; un titre de rang 1 ou 2 descend au rang 3, sinon il
    /// fermerait la section.
    private static func clean(_ text: String) -> String {
        var lines = text.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: "\n")
        if let level = headingLevels(lines).first ?? nil {
            let heading = lines[0].trimmingCharacters(in: .whitespaces).dropFirst(level)
            if RemindersInbox.matchKey(String(heading).trimmingCharacters(in: .whitespaces)) == RemindersInbox.matchKey(title) { lines.removeFirst() }
        }
        let levels = headingLevels(lines)
        for index in lines.indices {
            guard let level = levels[index], level < 3 else { continue }
            lines[index] = "###" + lines[index].trimmingCharacters(in: .whitespaces).dropFirst(level)
        }
        return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
