import Foundation

/// Titre de Ma journée dans la barre d'outils : une salutation (`DayGreeting`), et dessous une phrase de
/// faits sur ce qui reste à faire. Nombres en lettres jusqu'à dix, pas de point d'exclamation, pas de
/// « Bravo ».
enum DaySummary {
    /// Ce que dit la phrase : les faits de la journée.
    struct Facts: Equatable {
        /// Jour d'absence : son libellé (« Congé »).
        var absence: String?
        /// Tâches du plan encore ouvertes.
        var openTasks = 0
        /// Express encore ouvertes.
        var express = 0
        /// Un plan a été fait pour aujourd'hui.
        var hasPlan = false
        /// Le plan est bouclé : au moins une tâche cochée, aucune ouverte.
        var planFinished = false
        /// Réunions qui ne sont pas encore finies.
        var meetingsLeft = 0
        /// Aucune réunion après midi, et on est le matin ou à midi.
        var afternoonFree = false
    }

    /// Le prénom de la salutation : celui des réglages, sinon le premier mot du nom complet du compte
    /// macOS, sinon rien.
    static func firstName(setting: String, fullName: String) -> String? {
        let chosen = setting.trimmingCharacters(in: .whitespacesAndNewlines)
        if !chosen.isEmpty { return chosen }
        return fullName.split(whereSeparator: \.isWhitespace).first.map(String.init)
    }

    /// La salutation en titre : sans la virgule ni le point de sa fin (« Bonjour Camille »). Une question
    /// garde son point d'interrogation.
    static func title(_ salutation: String) -> String {
        trimmingEnd(salutation, of: [",", "."])
    }

    /// La phrase de faits sous le titre : avec une majuscule, sans point final (« Trois tâches et deux
    /// réunions aujourd'hui »).
    static func subtitle(_ sentence: String) -> String {
        let text = trimmingEnd(sentence, of: ["."])
        return text.prefix(1).uppercased() + text.dropFirst()
    }

    private static func trimmingEnd(_ text: String, of characters: Set<Character>) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        guard let last = trimmed.last, characters.contains(last) else { return trimmed }
        return String(trimmed.dropLast())
    }

    /// La phrase de faits, en minuscule, avec son point final. `subtitle` la met en forme pour la barre
    /// d'outils.
    static func sentence(_ facts: Facts, at date: Date = .now, calendar: Calendar = .current) -> String {
        if facts.absence != nil {
            return "jour de congé. Rien de prévu."
        }
        let meetings = facts.meetingsLeft
        if facts.planFinished {
            let variants = meetings == 0
                ? ["le plan est terminé.", "le plan est terminé, la suite de la journée est libre."]
                : ["le plan est terminé, il reste \(count(meetings, "réunion", "réunions")).", "le plan est terminé, plus que \(count(meetings, "réunion", "réunions")) au programme."]
            let day = calendar.ordinality(of: .day, in: .era, for: date) ?? 0
            return variants[day % variants.count]
        }
        let tasks = facts.openTasks
        if tasks == 0 && meetings == 0 {
            return facts.hasPlan ? "rien d'ouvert dans le plan pour l'instant." : "rien de prévu pour l'instant."
        }
        if tasks == 0 {
            return facts.hasPlan
                ? "\(count(meetings, "réunion", "réunions")) aujourd'hui."
                : "\(count(meetings, "réunion", "réunions")) aujourd'hui, et pas encore de plan."
        }
        if tasks == 1 && meetings == 0 {
            return facts.afternoonFree ? "plus qu'une tâche, et l'après-midi est libre." : "plus qu'une tâche aujourd'hui."
        }
        let express = facts.express > 0 ? [count(facts.express, "express", "express")] : []
        if meetings == 0 {
            let things = listing([count(tasks, "tâche", "tâches")] + express)
            return facts.afternoonFree
                ? "\(things) aujourd'hui, et l'après-midi est libre."
                : "\(things) aujourd'hui, sans réunion."
        }
        return "\(listing([count(tasks, "tâche", "tâches")] + express + [count(meetings, "réunion", "réunions")])) aujourd'hui."
    }

    /// « a », « a et b », « a, b et c ».
    static func listing(_ items: [String]) -> String {
        guard let last = items.last else { return "" }
        guard items.count > 1 else { return last }
        return items.dropLast().joined(separator: ", ") + " et " + last
    }

    /// « une tâche », « trois réunions », « 12 tâches » : en lettres jusqu'à dix, au féminin.
    static func count(_ number: Int, _ singular: String, _ plural: String) -> String {
        "\(spelled(number)) \(number > 1 ? plural : singular)"
    }

    /// Nombre en lettres jusqu'à dix (au féminin : « une »), en chiffres au-delà.
    static func spelled(_ number: Int) -> String {
        let words = ["zéro", "une", "deux", "trois", "quatre", "cinq", "six", "sept", "huit", "neuf", "dix"]
        return words.indices.contains(number) ? words[number] : "\(number)"
    }
}
