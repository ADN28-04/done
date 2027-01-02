import XCTest
@testable import DoneCore

final class ProjectStatusTests: XCTestCase {
    func testCreatedAtTheTopOfThePage() {
        let body = ProjectStatus.writing("Maquette validée.\n\nReste les textes.", in: NoteTemplates.projectPage)
        XCTAssertEqual(body, "## Où on en est\n\nMaquette validée.\n\nReste les textes.\n\n## Objectif\n\n## Contexte\n\n## Liens utiles\n")
        XCTAssertEqual(ProjectStatus.text(in: body), "Maquette validée.\n\nReste les textes.")
        XCTAssertEqual(ProjectStatus.writing("Début.", in: ""), "## Où on en est\n\nDébut.\n")
    }

    func testReplacesOnlyItsSection() {
        let page = "# Refonte\n\nIntro.\n\n## Où on en est\nAncien texte.\n### Détail\nSuite.\n\n## Objectif\n\nVendre plus.\n"
        XCTAssertEqual(ProjectStatus.text(in: page), "Ancien texte.\n### Détail\nSuite.")
        let body = ProjectStatus.writing("Nouveau.", in: page)
        XCTAssertEqual(body, "# Refonte\n\nIntro.\n\n## Où on en est\n\nNouveau.\n\n## Objectif\n\nVendre plus.\n")
        XCTAssertEqual(ProjectStatus.writing("Nouveau.", in: body), body, "réécrire le même texte ne change rien")
    }

    func testFoundWhateverTheSpelling() {
        XCTAssertEqual(ProjectStatus.text(in: "### OU ON EN EST\n\nEn test."), "En test.")
        XCTAssertNil(ProjectStatus.text(in: "## Objectif\n\nOù on en est"))
        XCTAssertNil(ProjectStatus.text(in: "## Où on en est\n\n## Objectif\n"))
        XCTAssertNil(ProjectStatus.text(in: "```\n## Où on en est\ncode\n```"), "dans un bloc de code, ce n'est pas un titre")
    }

    func testHeadingsInTheTextDoNotCloseTheSection() {
        let body = ProjectStatus.writing("## Où on en est\n\n# Fait\n- Maquette\n\n## Suite\n- Textes", in: "## Objectif\n\nVendre plus.")
        XCTAssertEqual(ProjectStatus.text(in: body), "### Fait\n- Maquette\n\n### Suite\n- Textes")
        XCTAssertTrue(body.hasSuffix("## Objectif\n\nVendre plus.\n"))
    }

    func testPreviewSkipsTheSectionAndEmptyHeadings() {
        let page = ProjectStatus.writing("En test.", in: NoteTemplates.projectPage)
        XCTAssertEqual(ProjectStatus.preview(of: page), "", "le modèle encore vide ne s'affiche pas")
        XCTAssertEqual(
            ProjectStatus.preview(of: "## Objectif\n\nVendre plus.\n\n## Contexte\n\n## Liens utiles\n### Outils\n- Odoo"),
            "## Objectif\n\nVendre plus.\n\n## Liens utiles\n### Outils\n- Odoo"
        )
        XCTAssertEqual(ProjectStatus.preview(of: (1...20).map { "Ligne \($0)" }.joined(separator: "\n")).components(separatedBy: "\n").count, 8)
    }

    func testDateSurvivesTheFileAndMarksWhoWroteLast() {
        var page = Note(kind: .project, title: "Refonte", body: "## Où on en est\n\nEn test.", projectID: "p", statusAt: day(14, 18), createdAt: day(10), updatedAt: day(14, 18))
        let read = NoteFormat.parse(NoteFormat.serialize(page), fallbackID: "x", fallbackTitle: "x", modified: day(20))
        XCTAssertEqual(read.statusAt, day(14, 18))
        XCTAssertTrue(ProjectStatus.isLastChange(of: read))
        page.updatedAt = day(15, 9)
        XCTAssertFalse(ProjectStatus.isLastChange(of: page))
    }
}
