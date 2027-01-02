import Foundation
@testable import DoneCore

/// Une date locale de décembre 2026, à l'heure voulue. Le 14 est un lundi.
/// Les dates passent par le calendrier courant : les tests donnent le même résultat quel que soit
/// le fuseau horaire de la machine.
func day(_ day: Int, _ hour: Int = 9, _ minute: Int = 0, month: Int = 12, year: Int = 2026) -> Date {
    Calendar.current.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
}

/// Le début du jour local.
func startOf(_ date: Date) -> Date {
    Calendar.current.startOfDay(for: date)
}

/// Une session enregistrée, pour les stats.
func session(at start: Date, minutes: Double, planned: Double = 25, project: String = "Refonte", task: String = "", root: String? = nil, outcome: SessionOutcome = .done) -> SessionFact {
    SessionFact(
        startedAt: start,
        focusedSeconds: minutes * 60,
        projectName: project,
        outcome: outcome,
        interruptions: [],
        plannedSeconds: planned * 60,
        taskID: task,
        rootTaskID: root ?? task,
        title: task.isEmpty ? "" : "Tâche \(task)"
    )
}
