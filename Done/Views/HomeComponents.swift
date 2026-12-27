import SwiftUI

// Barre de saisie de l'écran Ma journée.

// MARK: Barre de saisie

/// Barre de saisie en bas de Ma journée : pilule de 54 ; à gauche un + et le texte, avec un vrai exemple
/// en aide ; à droite le genre en pilules de 38 (Tâche, Note, Réunion) et le bouton d'envoi rond en
/// actionPrimary. Entrée ajoute, ⌘ Entrée
/// ouvre la saisie complète. Après l'ajout, une puce de confirmation reste 2 s au-dessus.
struct CaptureBar: View {
    enum Kind: String, CaseIterable, Identifiable {
        case task, note, meeting

        var id: String { rawValue }

        var title: String {
            switch self {
            case .task: "Tâche"
            case .note: "Note"
            case .meeting: "Réunion"
            }
        }

        var placeholder: String {
            switch self {
            case .task: "Noter une tâche, une note ou une réunion… « Appeler le transporteur demain P2 »"
            case .note: "Une idée, une décision, un nom à retenir"
            case .meeting: "Point fournisseur"
            }
        }

        var symbol: String {
            switch self {
            case .task: "checkmark.square"
            case .note: "doc.text"
            case .meeting: "calendar"
            }
        }
    }

    @Binding var text: String
    @Binding var kind: Kind
    /// Ajoute ; renvoie la confirmation (« Ajoutée dans Inbox »), ou nil si rien n'est ajouté ici.
    let onSubmit: () -> String?
    /// ⌘ Entrée : la saisie complète.
    let onExpand: () -> Void

    @State private var confirmation: String?
    @State private var confirmationCount = 0
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isEmpty = text.trimmingCharacters(in: .whitespaces).isEmpty
        VStack(alignment: .leading, spacing: DoneSpace.s8) {
            if let confirmation {
                StateChip(kind: .done, title: confirmation)
                    .padding(.leading, DoneSpace.s16)
                    .transition(.opacity)
            }
            HStack(spacing: DoneSpace.s8) {
                Image(systemName: "plus")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(DoneColor.textSecondary)
                    .padding(.leading, DoneSpace.s12)
                TextField(kind.placeholder, text: $text)
                    .textFieldStyle(.plain)
                    .font(.done(.body))
                    .foregroundStyle(DoneColor.textPrimary)
                    .focused($focused)
                    .onSubmit(submit)
                    .padding(.trailing, DoneSpace.s8)
                HStack(spacing: DoneSpace.s6) {
                    ForEach(Kind.allCases) { option in
                        Button {
                            kind = option
                        } label: {
                            Label(option.title, systemImage: option.symbol)
                        }
                        .buttonStyle(KindPillStyle(isOn: kind == option))
                    }
                }
                Button(action: submit) {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 15, weight: .semibold))
                }
                .buttonStyle(SendButtonStyle())
                .disabled(isEmpty)
                .help("Ajouter (Entrée), ou saisie complète (⌘ Entrée)")
                // ⌘ Entrée, où que soit le focus dans la fenêtre.
                Button("Saisie complète", action: onExpand)
                    .keyboardShortcut(.return, modifiers: .command)
                    .opacity(0)
                    .frame(width: 0, height: 0)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, DoneSpace.s8)
            .frame(height: 54)
            .background(DoneColor.surfaceDefault, in: Capsule(style: .continuous))
            .overlay(Capsule(style: .continuous).strokeBorder(DoneColor.borderSubtle, lineWidth: 1))
        }
    }

    private func submit() {
        guard !text.trimmingCharacters(in: .whitespaces).isEmpty, let message = onSubmit() else { return }
        confirmationCount += 1
        let current = confirmationCount
        withAnimation(DoneMotion.motion(DoneMotion.appear, reduced: reduceMotion)) { confirmation = message }
        Task {
            try? await Task.sleep(for: .seconds(2))
            guard current == confirmationCount else { return }
            withAnimation(DoneMotion.fade) { confirmation = nil }
        }
    }

    /// Pilule de genre, 38 de haut : surfaceSelected pour le genre choisi, bgSunken pour les autres.
    private struct KindPillStyle: ButtonStyle {
        let isOn: Bool

        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .font(.sans(13, .semibold))
                .foregroundStyle(isOn ? DoneColor.textPrimary : DoneColor.textSecondary)
                .padding(.horizontal, 14)
                .frame(height: 38)
                .background(isOn ? DoneColor.surfaceSelected : DoneColor.bgSunken, in: Capsule(style: .continuous))
                .contentShape(Capsule(style: .continuous))
                .donePress(configuration.isPressed)
                .animation(DoneMotion.hover, value: isOn)
        }
    }

    /// Bouton d'envoi : rond de 34, gris tant que le champ est vide, actionPrimary dès qu'il y a un texte.
    private struct SendButtonStyle: ButtonStyle {
        @Environment(\.isEnabled) private var isEnabled

        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .foregroundStyle(isEnabled ? DoneColor.actionOnPrimary : DoneColor.textDisabled)
                .frame(width: 34, height: 34)
                .background(
                    isEnabled ? (configuration.isPressed ? DoneColor.actionPrimaryPressed : DoneColor.actionPrimary) : DoneColor.actionSecondary,
                    in: Circle()
                )
                .contentShape(Circle())
                .donePress(configuration.isPressed)
        }
    }
}

/// La barre de saisie branchée sur Done : une tâche passe par `QuickEntry` et va dans l'Inbox (ou le
/// projet compris), une note est créée, une réunion ouvre sa feuille avec le titre déjà saisi.
/// ⌘ Entrée ouvre la saisie complète d'une tâche, ou la note créée.
struct HomeCaptureBar: View {
    @Environment(AppModel.self) private var model
    @State private var text = ""
    @State private var kind: CaptureBar.Kind = .task
    @State private var fullCapture = false
    @State private var meetingRequest: MeetingRequest?
    @State private var openedNote: NoteRef?

    var body: some View {
        CaptureBar(text: $text, kind: $kind, onSubmit: submit, onExpand: expand)
            .sheet(isPresented: $fullCapture) {
                CaptureSheet(draft: TaskDraft(title: text)) { text = "" }
                    .environment(model)
            }
            .sheet(item: $meetingRequest) { request in
                MeetingSheet(meeting: request.meeting, start: request.start, end: request.end, title: request.title)
                    .environment(model)
            }
            .sheet(item: $openedNote) { ref in
                NoteSheet(noteID: ref.id)
                    .environment(model)
            }
    }

    private func submit() -> String? {
        let title = text.trimmingCharacters(in: .whitespaces)
        switch kind {
        case .task:
            let draft = TaskDraft(title: title).applying(QuickEntry.parse(title))
            guard let task = model.addTask(draft) else { return nil }
            text = ""
            return "Ajoutée dans \(task.projectID == nil ? "Inbox" : model.projectName(task.projectID))"
        case .note:
            NoteBook.shared.create(Note(kind: .note, title: title))
            text = ""
            return "Note ajoutée"
        case .meeting:
            openMeeting(title)
            return nil
        }
    }

    private func expand() {
        let title = text.trimmingCharacters(in: .whitespaces)
        switch kind {
        case .task:
            fullCapture = true
        case .note:
            guard !title.isEmpty else { return }
            openedNote = NoteRef(id: NoteBook.shared.create(Note(kind: .note, title: title)).id)
            text = ""
        case .meeting:
            openMeeting(title)
        }
    }

    private func openMeeting(_ title: String) {
        let start = MeetingSheet.nextQuarter(after: .now)
        meetingRequest = MeetingRequest(start: start, end: start.addingTimeInterval(3600), title: title)
        text = ""
    }
}

// MARK: Aperçus

/// La barre de saisie seule, avec son propre état, pour l'aperçu.
private struct CaptureBarPreview: View {
    @State private var text = ""
    @State private var kind = CaptureBar.Kind.task

    var body: some View {
        CaptureBar(text: $text, kind: $kind, onSubmit: { "Ajoutée dans Inbox" }, onExpand: {})
    }
}

#Preview("Barre de saisie") {
    CaptureBarPreview()
        .padding(36)
        .frame(width: 760)
        .background(DoneColor.bgCanvas)
}
