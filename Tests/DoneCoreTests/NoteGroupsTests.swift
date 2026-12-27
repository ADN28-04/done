import XCTest
@testable import DoneCore

/// La liste de l'écran Notes, groupée par date de modification.
final class NoteGroupsTests: XCTestCase {
    private func note(_ title: String, _ updated: Date) -> Note {
        Note(id: title, title: title, createdAt: updated, updatedAt: updated)
    }

    func testNotesAreGroupedByPeriod() {
        let groups = NoteGroups.byDate([
            note("Décembre passé", day(20, month: 12, year: 2025)),
            note("Ce matin", day(16, 8)),
            note("Début décembre", day(3)),
            note("Hier", day(15, 18)),
            note("Une semaine", day(9)),
            note("Tout à l'heure", day(16, 10)),
            note("Avant-hier", day(14)),
            note("Novembre", day(20, month: 11)),
        ], now: day(16, 11))
        XCTAssertEqual(groups.map(\.title), ["Aujourd'hui", "Hier", "7 derniers jours", "Décembre", "Novembre", "Décembre 2025"])
        XCTAssertEqual(groups[0].notes.map(\.title), ["Tout à l'heure", "Ce matin"], "les plus récentes d'abord")
        XCTAssertEqual(groups[2].notes.map(\.title), ["Avant-hier", "Une semaine"])
    }

    func testANoteFromAClockAheadIsToday() {
        XCTAssertEqual(NoteGroups.byDate([note("Demain", day(17))], now: day(16)).map(\.title), ["Aujourd'hui"])
        XCTAssertTrue(NoteGroups.byDate([], now: day(16)).isEmpty)
    }
}
