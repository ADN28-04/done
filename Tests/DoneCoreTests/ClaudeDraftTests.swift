import XCTest
@testable import DoneCore

/// Les brouillons de Claude : leur format, un seul par tâche, et ce que la personne lui réserve ou non.
final class ClaudeDraftTests: XCTestCase {
    // MARK: Format

    func testDraftSurvivesItsNote() {
        let draft = ClaudeDraft(
            text: "Bonjour,\n\n## Délais\n\nLa livraison part **jeudi**.",
            checks: ["Le stock annoncé", "La date\nde départ", "  "],
            source: "D’après le message collé dans la tâche et [[Point logistique]]."
        )
        XCTAssertEqual(draft.checks, ["Le stock annoncé", "La date de départ"], "une ligne par point, sans vide")
        XCTAssertEqual(draft.source, "le message collé dans la tâche et [[Point logistique]]", "« D'après » et le point viennent de l'affichage")
        XCTAssertEqual(ClaudeDraft(body: draft.body), draft)
        XCTAssertEqual(NoteLinks.titles(in: draft.body), ["Point logistique"], "la source reste un lien de note")
    }

    func testQuestionSurvivesItsNote() {
        let draft = ClaudeDraft(state: .question, text: "Quel stock annoncer ?", source: "le message collé")
        let read = ClaudeDraft(body: draft.body)
        XCTAssertEqual(read, draft)
        XCTAssertEqual(read.state, .question)
        XCTAssertEqual(read.text, "Quel stock annoncer ?")
    }

    func testQuestionHeadingInsideTextStaysText() {
        let body = "Le plan de la page.\n\n## Question de Claude\n\nUn titre comme un autre."
        let draft = ClaudeDraft(body: body)
        XCTAssertEqual(draft.state, .ready)
        XCTAssertEqual(draft.text, body)
    }

    func testHandEditedNoteLosesNothing() {
        let draft = ClaudeDraft(body: "Bonjour,\r\n\r\n## à vérifier\r\n\r\n- [ ] Le prix\r\n* Le délai\r\nLe nom\r\n\r\n## Suite\r\n\r\nEncore du texte.")
        XCTAssertEqual(draft.checks, ["Le prix", "Le délai", "Le nom"])
        XCTAssertTrue(draft.text.hasPrefix("Bonjour,"))
        XCTAssertTrue(draft.text.hasSuffix("## Suite\n\nEncore du texte."))
        XCTAssertEqual(ClaudeDraft(body: "").text, "")
    }

    func testPlainTextForPasting() {
        XCTAssertEqual(
            MarkdownBlocks.plainText("## Délais\n\nVoir **jeudi** et [[Point logistique]].\n- Un point"),
            "Délais\n\nVoir jeudi et Point logistique.\n- Un point"
        )
    }

    func testCorrectedTextKeepsTheRest() {
        var draft = ClaudeDraft(
            text: "## Réponse\n\n**Bonjour**,\n\n1. Voir [[Point logistique]]\n- Jeudi",
            checks: ["Le stock"],
            source: "[[Point logistique]]"
        )
        XCTAssertEqual(draft.plainText, "Réponse\n\nBonjour,\n\n1. Voir Point logistique\n- Jeudi", "ce qu'on lit est ce qu'on colle")
        // Corrigé sur place : le texte est enregistré tel qu'on le lit, et se relit sans changer.
        draft.text = draft.plainText + "\nVendredi"
        let read = ClaudeDraft(body: draft.body)
        XCTAssertEqual(read.plainText, draft.text)
        XCTAssertEqual(read.checks, ["Le stock"])
        XCTAssertEqual(read.source, "[[Point logistique]]")
    }

    // MARK: Note de la tâche

    func testLatestDraftOfTheTask() {
        let notes = [
            Note(id: "simple", title: "Contexte", taskIDs: ["a"], updatedAt: day(16)),
            Note(id: "ancien", kind: .draft, title: "Brouillon", taskIDs: ["a"], updatedAt: day(14)),
            Note(id: "récent", kind: .draft, title: "Brouillon 2", taskIDs: ["a"], updatedAt: day(15)),
            Note(id: "autre", kind: .draft, title: "Brouillon 3", taskIDs: ["b"], updatedAt: day(17)),
        ]
        XCTAssertEqual(ClaudeDraft.note(for: "a", in: notes)?.id, "récent")
        XCTAssertNil(ClaudeDraft.note(for: "c", in: notes))
    }

    func testEditedOnlyAfterAChange() {
        // Une écriture tombe rarement sur une seconde ronde ; le fichier, lui, garde la seconde.
        let written = day(14, 7, 42).addingTimeInterval(0.7)
        var note = Note(kind: .draft, title: "Brouillon", body: "Bonjour", taskIDs: ["a"], date: written, createdAt: written, updatedAt: written)
        func reread(_ note: Note) -> Note {
            NoteFormat.parse(NoteFormat.serialize(note), fallbackID: "x", fallbackTitle: "x", modified: day(20))
        }
        XCTAssertEqual(reread(note).kind, .draft)
        XCTAssertFalse(ClaudeDraft.isEdited(note))
        XCTAssertFalse(ClaudeDraft.isEdited(reread(note)))
        note.updatedAt = day(14, 9)
        XCTAssertTrue(ClaudeDraft.isEdited(reread(note)))
    }

    func testSearchSkipsDrafts() {
        let notes = [
            Note(id: "n", title: "Livraison", updatedAt: day(14)),
            Note(id: "b", kind: .draft, title: "Brouillon : Livraison", updatedAt: day(15)),
        ]
        let found = GlobalSearch.run("livraison", tasks: [], projectName: { _ in nil }, notes: notes, meetings: [])
        XCTAssertEqual(found.notes.map(\.id), ["n"])
    }

    // MARK: Droits

    func testReservedTaskCoversItsStepsAndNotes() throws {
        var store = TaskStore()
        store.addTask(title: "Entretien", projectID: nil, id: "a")
        store.addTask(title: "Relire", projectID: nil, parentID: "a", id: "a1")
        store.addTask(title: "Autre", projectID: nil, id: "b")
        var task = try XCTUnwrap(store["a"])
        XCTAssertFalse(store.isReserved(task), "préparée par Claude par défaut")
        task.claudePrepares = false
        store.update(task)

        XCTAssertTrue(store.isReserved(try XCTUnwrap(store["a"])))
        XCTAssertTrue(store.isReserved(try XCTUnwrap(store["a1"])), "une étape suit sa tâche")
        XCTAssertFalse(store.isReserved(try XCTUnwrap(store["b"])))
        XCTAssertTrue(store.isReserved(Note(title: "Compte rendu", taskIDs: ["b", "a"])))
        XCTAssertFalse(store.isReserved(Note(title: "Compte rendu", taskIDs: ["b", "absente"])))
    }

    func testAnswerJoinsTheNotes() {
        var store = TaskStore()
        store.addTask(title: "Répondre", projectID: nil, id: "a")
        XCTAssertFalse(store.answerDraftQuestion("Quel stock ?", with: "  \n", for: "a"), "une réponse vide ne compte pas")
        XCTAssertEqual(store["a"]?.notes, "")

        store.declineDraft("a", at: day(14))
        XCTAssertTrue(store.answerDraftQuestion("Quel stock ?", with: " Deux cents. ", for: "a"))
        XCTAssertEqual(store["a"]?.notes, "Question de Claude : Quel stock ?\nRéponse : Deux cents.")
        XCTAssertNil(store["a"]?.draftDeclinedAt, "Claude peut reprendre avec la réponse")

        store.answerDraftQuestion("Quelle date ?", with: "Jeudi", for: "a")
        XCTAssertEqual(store["a"]?.notes, "Question de Claude : Quel stock ?\nRéponse : Deux cents.\n\nQuestion de Claude : Quelle date ?\nRéponse : Jeudi")
    }

    func testOpenTaskSheetFollowsItsDraft() throws {
        var store = TaskStore()
        store.addTask(title: "Répondre", projectID: nil, id: "a")
        let before = try XCTUnwrap(store["a"])
        var untouched = before
        untouched.title = "Répondre au fournisseur"
        var written = before
        written.notes = "Rappeler avant midi"

        store.answerDraftQuestion("Quel stock ?", with: "Deux cents", for: "a")
        let answered = try XCTUnwrap(store["a"])
        untouched.followDraft(from: before, to: answered)
        written.followDraft(from: before, to: answered)
        XCTAssertEqual(untouched.notes, answered.notes)
        XCTAssertEqual(untouched.title, "Répondre au fournisseur", "le reste de la fiche ne bouge pas")
        XCTAssertEqual(written.notes, "Rappeler avant midi\n\nQuestion de Claude : Quel stock ?\nRéponse : Deux cents")

        store.declineDraft("a", at: day(14))
        written.followDraft(from: answered, to: try XCTUnwrap(store["a"]))
        store.update(written)
        XCTAssertEqual(store["a"]?.draftDeclinedAt, day(14), "enregistrer la fiche n'efface pas le refus")
        XCTAssertEqual(store["a"]?.notes, written.notes, "la réponse n'est pas ajoutée deux fois")

        // La fiche voit passer son propre enregistrement.
        let saved = try XCTUnwrap(store["a"])
        written.followDraft(from: before, to: saved)
        XCTAssertEqual(written.notes, saved.notes)
    }

    func testDeclinedUntilSwitchedBackOn() throws {
        var store = TaskStore()
        store.addTask(title: "Répondre", projectID: nil, id: "a")
        store.declineDraft("a", at: day(14))
        var task = try XCTUnwrap(store["a"])
        task.title = "Répondre au fournisseur"
        store.update(task)
        XCTAssertEqual(store["a"]?.draftDeclinedAt, day(14), "une autre modification ne change rien")

        task = try XCTUnwrap(store["a"])
        task.claudePrepares = false
        store.update(task)
        task.claudePrepares = true
        store.update(task)
        XCTAssertNil(store["a"]?.draftDeclinedAt)
    }

    func testChoiceIsStoredOnlyWhenOff() throws {
        var store = TaskStore()
        store.addTask(title: "Répondre", projectID: nil, id: "a")
        let plain = try JSONEncoder().encode(store)
        XCTAssertFalse(String(decoding: plain, as: UTF8.self).contains("claudePrepares"), "le fichier ne change pas pour les autres tâches")
        XCTAssertEqual(try JSONDecoder().decode(TaskStore.self, from: plain)["a"]?.claudePrepares, true)

        var task = try XCTUnwrap(store["a"])
        task.claudePrepares = false
        task.draftDeclinedAt = day(14)
        store.update(task)
        let read = try JSONDecoder().decode(TaskStore.self, from: JSONEncoder().encode(store))
        XCTAssertEqual(read["a"]?.claudePrepares, false)
        XCTAssertEqual(read["a"]?.draftDeclinedAt, day(14))
    }

    func testNextOccurrenceKeepsTheChoiceButNotTheRefusal() throws {
        var store = TaskStore()
        var draft = TaskDraft()
        draft.title = "Point hebdomadaire"
        draft.due = day(14)
        draft.recurrence = Recurrence(raw: "weekly:2")
        draft.steps = ["Chiffres"]
        store.addTask(draft, now: day(14), id: "a")
        var step = try XCTUnwrap(store.tasks.first { $0.parentID == "a" })
        step.claudePrepares = false
        store.update(step)
        store.declineDraft("a", at: day(14))
        store.complete("a", at: day(14))

        let next = try XCTUnwrap(store["a"]?.nextOccurrenceID.flatMap { store[$0] })
        XCTAssertTrue(next.claudePrepares)
        XCTAssertNil(next.draftDeclinedAt, "jeté une fois, pas pour toujours")
        XCTAssertEqual(store.tasks.first { $0.parentID == next.id }?.claudePrepares, false)
    }
}
