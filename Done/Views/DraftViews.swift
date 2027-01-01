import SwiftUI

/// Ce que Claude a préparé pour une tâche, à la suite de sa deuxième ligne : « Brouillon prêt », ou
/// « Question de Claude » quand il lui manque une information. Un clic dessus l'ouvre (`DraftSheet`) ; le
/// reste de la ligne ouvre la fiche. Il s'en va dès que la tâche est cochée.
struct DraftSign: View {
    let state: ClaudeDraft.State
    /// Dans la tête de Ma journée : 15, comme la ligne qu'il suit, au lieu de 12.
    var isLarge = false
    let open: () -> Void
    @Environment(\.rowState) private var rowState
    @State private var hovered = false

    var body: some View {
        Button(action: open) {
            HStack(spacing: isLarge ? 5 : DoneSpace.s4) {
                Image(systemName: state == .ready ? "doc.text" : "questionmark.circle")
                    .font(.system(size: isLarge ? 14 : 11, weight: .medium))
                Text(state.label)
                    .underline(hovered)
            }
            .font(.sans(isLarge ? 15 : 12, .medium))
            .foregroundStyle(rowState.color(state == .ready ? DoneColor.stateActiveText : DoneColor.textPrimary))
            .contentShape(Rectangle())
        }
        .buttonStyle(DonePressStyle())
        .fixedSize()
        .onHover { hovered = $0 }
        .help(state == .ready ? "Relire ce que Claude a préparé" : "Répondre à Claude")
    }
}

/// Le brouillon de Claude, ou sa question, pour une tâche (560 de large).
///
/// Le brouillon se corrige sur place, tel qu'il sera collé. « Copier » d'abord ; le bouton devient ensuite
/// « Cocher la tâche », pour ne cocher qu'une fois le message envoyé. Rien ne part d'ici.
struct DraftSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let taskID: String
    /// « Cocher la tâche » : chaque écran la coche à sa façon.
    let check: (TodoTask) -> Void

    @State private var note: Note?
    @State private var draft = ClaudeDraft(text: "")
    /// Le texte à l'écran, sans mise en forme.
    @State private var text = ""
    @State private var answer = ""
    /// Moment de la copie : un double clic sur « Copier » ne coche pas la tâche.
    @State private var copiedAt: Date?
    @State private var openedNote: NoteRef?
    @FocusState private var answerFocused: Bool

    private var book: NoteBook { NoteBook.shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let note, let task = model.store[taskID] {
                let written = Format.moment(note.date ?? note.updatedAt)
                Eyebrow(text: draft.state == .ready ? "Brouillon de Claude, \(written)" : "Question de Claude, \(written)")
                Text(task.title)
                    .doneText(.displayM)
                    .foregroundStyle(DoneColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, DoneSpace.s8)
                switch draft.state {
                case .ready: readyContent(task)
                case .question: questionContent
                }
            } else {
                Text("Ce brouillon n'existe plus.")
                    .doneText(.body)
                    .foregroundStyle(DoneColor.textSecondary)
                HStack {
                    Spacer()
                    Button("Fermer") { dismiss() }
                        .buttonStyle(DoneButtonStyle())
                        .keyboardShortcut(.cancelAction)
                }
                .padding(.top, DoneSpace.s20)
            }
        }
        .padding(DoneSpace.s24)
        .frame(width: 560)
        .background(DoneColor.bgCanvas)
        .onAppear {
            if note == nil { load() }
        }
        .onDisappear(perform: save)
        .onChange(of: book.notes) { follow() }
        .sheet(item: $openedNote) { ref in
            NoteSheet(noteID: ref.id)
                .environment(model)
        }
    }

    // MARK: Brouillon

    @ViewBuilder
    private func readyContent(_ task: TodoTask) -> some View {
        DraftEditor(text: $text)
            .padding(.top, DoneSpace.s12)
            // Une frappe relance l'attente ; la dernière s'enregistre.
            .task(id: text) {
                try? await Task.sleep(for: .milliseconds(600))
                guard !Task.isCancelled else { return }
                save()
            }
            // Corrigé après la copie : il faut le copier à nouveau.
            .onChange(of: text) { copiedAt = nil }
        if !draft.checks.isEmpty {
            VStack(alignment: .leading, spacing: DoneSpace.s6) {
                Eyebrow(text: "À vérifier")
                MarkdownView(text: linked(draft.checks.map { "- \($0)" }.joined(separator: "\n")), style: .body, onOpenLink: { openLink($0) })
            }
            .padding(.horizontal, DoneSpace.s2)
            .padding(.top, DoneSpace.s16)
        }
        if !draft.source.isEmpty {
            MarkdownView(text: linked("D'après \(draft.source)"), style: .caption, color: DoneColor.textSecondary, onOpenLink: { openLink($0) })
                .padding(.horizontal, DoneSpace.s2)
                .padding(.top, DoneSpace.s12)
        }
        footer(reject: "Jeter", help: "Mettre le brouillon à la corbeille. Claude n'en refera pas de lui-même.") {
            Button(copiedAt == nil ? "Copier" : "Cocher la tâche") {
                if let copiedAt {
                    guard Date.now.timeIntervalSince(copiedAt) > 0.6 else { return }
                    check(task)
                    dismiss()
                } else {
                    save()
                    SystemBridge.copyToClipboard(text.trimmingCharacters(in: .whitespacesAndNewlines))
                    copiedAt = .now
                }
            }
            .buttonStyle(DoneButtonStyle(kind: .primary))
            .keyboardShortcut(.return, modifiers: .command)
            .help("⌘ Entrée")
            .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    // MARK: Question

    @ViewBuilder
    private var questionContent: some View {
        MarkdownView(text: linked(draft.text), onOpenLink: { openLink($0) })
            .padding(.top, DoneSpace.s12)
        TextField("Ta réponse", text: $answer)
            .focused($answerFocused)
            .doneField(focused: answerFocused)
            .onAppear { answerFocused = true }
            .padding(.top, DoneSpace.s16)
        Text("Ta réponse s'ajoute aux notes de la tâche. Claude s'en sert à son prochain passage.")
            .doneText(.caption)
            .foregroundStyle(DoneColor.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, DoneSpace.s2)
            .padding(.top, DoneSpace.s8)
        footer(reject: "Ignorer", help: "Retirer la question. Claude ne la reposera pas de lui-même.") {
            Button("Ajouter à la tâche") {
                model.answerDraft(draft.plainText, with: answer, for: taskID)
                dismiss()
            }
            .buttonStyle(DoneButtonStyle(kind: .primary))
            .keyboardShortcut(.defaultAction)
            .disabled(answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    // MARK: Pied

    private func footer<Main: View>(reject: String, help: String, @ViewBuilder main: () -> Main) -> some View {
        HStack(spacing: DoneSpace.s8) {
            Button(reject) {
                model.discardDraft(for: taskID)
                dismiss()
            }
            .buttonStyle(DoneButtonStyle(kind: .plain))
            .help(help)
            Spacer(minLength: 0)
            if copiedAt != nil {
                Text("Copié, prêt à coller")
                    .doneText(.caption)
                    .foregroundStyle(DoneColor.textSecondary)
                    .lineLimit(1)
                    .padding(.trailing, DoneSpace.s4)
            }
            Button("Fermer") { dismiss() }
                .buttonStyle(DoneButtonStyle())
                .keyboardShortcut(.cancelAction)
            main()
        }
        .padding(.top, DoneSpace.s24)
    }

    // MARK: Liens

    /// Le lien d'une note qui n'existe plus redevient du texte.
    private func linked(_ text: String) -> String {
        NoteLinks.titles(in: text)
            .filter { book.resolve($0) == nil }
            .reduce(text) { $0.replacingOccurrences(of: "[[\($1)]]", with: $1) }
    }

    private func openLink(_ title: String) {
        if let target = book.resolve(title) { openedNote = NoteRef(id: target.id) }
    }

    // MARK: Enregistrement

    private func load() {
        guard let found = ClaudeDraft.note(for: taskID, in: book.notes) else { return }
        note = found
        draft = ClaudeDraft(body: found.body)
        text = draft.plainText
    }

    private var isCorrected: Bool {
        text.trimmingCharacters(in: .whitespacesAndNewlines) != draft.plainText
    }

    /// Claude l'a réécrit pendant que la feuille est ouverte : on prend sa version, sauf si l'on est en train
    /// de corriger le texte.
    private func follow() {
        guard !isCorrected, let found = ClaudeDraft.note(for: taskID, in: book.notes), ClaudeDraft(body: found.body) != draft else { return }
        load()
    }

    /// Le texte corrigé prend la place du brouillon ; « À vérifier » et « D'après » restent. Une note jetée
    /// entre-temps n'est pas recréée.
    private func save() {
        guard draft.state == .ready, isCorrected, let note, var stored = book.note(note.id) else { return }
        draft.text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard stored.body != draft.body else { return }
        stored.body = draft.body
        book.save(stored)
    }
}

/// Le texte du brouillon, modifiable sur place, sur l'aplat d'un groupe. Il grandit avec ce qu'on écrit,
/// jusqu'à 320, puis défile.
private struct DraftEditor: View {
    @Binding var text: String
    @FocusState private var focused: Bool

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DoneRadius.lg, style: .continuous)
        // Un TextEditor n'a pas de hauteur à lui : le même texte, invisible, la lui donne.
        Text(text + "\n ")
            .doneText(.noteBody)
            .frame(maxWidth: .infinity, minHeight: 92, maxHeight: 320, alignment: .topLeading)
            .padding(.horizontal, DoneSpace.s16)
            .padding(.vertical, DoneSpace.s12)
            .hidden()
            .overlay {
                TextEditor(text: $text)
                    .doneText(.noteBody)
                    .foregroundStyle(DoneColor.textPrimary)
                    .scrollContentBackground(.hidden)
                    .focused($focused)
                    // TextEditor ajoute déjà 5 de chaque côté.
                    .padding(.horizontal, 11)
                    .padding(.vertical, DoneSpace.s12)
                    .accessibilityLabel("Texte du brouillon")
            }
            .fixedSize(horizontal: false, vertical: true)
            .background(DoneColor.surfaceDefault, in: shape)
            .overlay {
                shape.strokeBorder(DoneColor.focusRing, lineWidth: focused ? 3 : 0)
            }
    }
}
