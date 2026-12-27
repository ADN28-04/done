import SwiftUI

// Barre de saisie, au bas de Ma journée et des listes.

// MARK: Barre de saisie

/// Barre de saisie en verre, flottante au bas de Ma journée et des listes : pilule de 48, 560 de large au
/// plus. À gauche, ce qu'on note : un + pour une tâche ; sur Ma journée, un clic dessus passe à une note ou
/// une réunion. Pendant la saisie, ce que Done reconnaît à la fin du titre s'affiche en puces, et le bouton
/// d'envoi passe en actionPrimary. Entrée ajoute, Échap vide, ⌘ Entrée ouvre la saisie complète. Après
/// l'ajout, la barre dit où c'est rangé, 1,8 s.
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
            case .task: "Appeler le transporteur demain P2"
            case .note: "Une idée, une décision, un nom à retenir"
            case .meeting: "Point fournisseur"
            }
        }

        var symbol: String {
            switch self {
            case .task: "plus"
            case .note: "doc.text"
            case .meeting: "calendar"
            }
        }
    }

    @Binding var text: String
    @Binding var kind: Kind
    /// Ajoute ; renvoie la confirmation (« Ajoutée à l'Inbox »), ou nil si rien n'est ajouté ici.
    let onSubmit: () -> String?
    /// ⌘ Entrée : la saisie complète.
    let onExpand: () -> Void
    /// La barre prend ou perd le curseur.
    var onFocus: (Bool) -> Void = { _ in }
    /// Le texte d'aide, à la place de l'exemple du genre : « Nouvelle tâche dans Catalogue ».
    var placeholder: String?
    /// Dans une liste, on ne note que des tâches.
    var takesTasksOnly = false
    /// Change pour donner le curseur à la barre.
    var focusRequests = 0
    /// ↑ depuis la barre : la liste au-dessus prend la main.
    var onLeave: (() -> Void)?

    @State private var confirmation: String?
    @State private var confirmationCount = 0
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isEmpty = text.trimmingCharacters(in: .whitespaces).isEmpty
        HStack(spacing: DoneSpace.s8) {
            if takesTasksOnly {
                Image(systemName: "plus")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(DoneColor.textPrimary)
                    .frame(width: 28, height: 28)
                    .contentShape(Circle())
                    .onTapGesture { focused = true }
                    .accessibilityHidden(true)
            } else {
                kindMenu
            }
            ZStack(alignment: .leading) {
                TextField(confirmation == nil ? placeholder ?? kind.placeholder : "", text: $text)
                    .textFieldStyle(.plain)
                    .font(.sans(14))
                    .foregroundStyle(DoneColor.textPrimary)
                    .focused($focused)
                    .onSubmit(submit)
                    .onExitCommand { text = "" }
                    .onKeyPress(.upArrow) {
                        guard let onLeave else { return .ignored }
                        onLeave()
                        return .handled
                    }
                    .accessibilityLabel("Nouvelle \(kind.title.lowercased())")
                if let confirmation, isEmpty {
                    Label(confirmation, systemImage: "checkmark")
                        .font(.sans(14, .medium))
                        .foregroundStyle(DoneColor.textPrimary)
                        .allowsHitTesting(false)
                        .transition(.opacity)
                }
            }
            if kind == .task {
                QuickEntryHint(entry: QuickEntry.parse(text), isInline: true)
            }
            Button(action: submit) {
                Image(systemName: "arrow.up")
            }
            .buttonStyle(DoneSendButtonStyle())
            .disabled(isEmpty)
            .help("Ajouter (Entrée), ou saisie complète (⌘ Entrée)")
            // ⌘ Entrée, tant que le curseur est dans la barre : ailleurs, il coche la tâche en cours.
            Button("Saisie complète", action: onExpand)
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(!focused)
                .opacity(0)
                .frame(width: 0, height: 0)
                .accessibilityHidden(true)
        }
        .padding(.leading, DoneSpace.s8)
        .padding(.trailing, 7)
        .frame(height: 48)
        .frame(maxWidth: 560)
        .doneGlass(in: Capsule(style: .continuous))
        .onChange(of: focused) { _, isFocused in onFocus(isFocused) }
        .onChange(of: focusRequests) { focused = true }
    }

    /// Ce qu'on note, en une icône ; un clic propose les trois genres.
    private var kindMenu: some View {
        Menu {
            ForEach(Kind.allCases) { option in
                Button {
                    kind = option
                    focused = true
                } label: {
                    Label(option.title, systemImage: option.symbol)
                }
            }
        } label: {
            Image(systemName: kind.symbol)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(DoneColor.textPrimary)
                .frame(width: 28, height: 28)
                .contentShape(Circle())
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(.plain)
        .fixedSize()
        .help("Noter une tâche, une note ou une réunion")
        .accessibilityLabel("Genre : \(kind.title)")
    }

    private func submit() {
        guard !text.trimmingCharacters(in: .whitespaces).isEmpty, let message = onSubmit() else { return }
        confirmationCount += 1
        let current = confirmationCount
        withAnimation(DoneMotion.motion(DoneMotion.appear, reduced: reduceMotion)) { confirmation = message }
        Task {
            try? await Task.sleep(for: .milliseconds(1800))
            guard current == confirmationCount else { return }
            withAnimation(DoneMotion.fade) { confirmation = nil }
        }
    }
}

/// La barre de saisie branchée sur Done : une tâche passe par `QuickEntry` et va dans l'Inbox (ou le
/// projet compris), une note est créée, une réunion ouvre sa feuille avec le titre déjà saisi.
/// ⌘ Entrée ouvre la saisie complète d'une tâche, ou la note créée. Après une note ou une réunion, la barre
/// revient aux tâches.
struct HomeCaptureBar: View {
    @Environment(AppModel.self) private var model
    /// Vrai quand le curseur entre dans la barre.
    let onFocus: (Bool) -> Void
    @State private var text = ""
    @State private var kind: CaptureBar.Kind = .task
    @State private var fullCapture = false
    @State private var meetingRequest: MeetingRequest?
    @State private var openedNote: NoteRef?

    var body: some View {
        CaptureBar(text: $text, kind: $kind, onSubmit: submit, onExpand: expand, onFocus: onFocus)
            .sheet(isPresented: $fullCapture) {
                CaptureSheet(draft: TaskDraft(title: text)) { _ in text = "" }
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
            return model.addedMessage(for: task)
        case .note:
            NoteBook.shared.create(Note(kind: .note, title: title))
            text = ""
            kind = .task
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
            kind = .task
        case .meeting:
            openMeeting(title)
        }
    }

    private func openMeeting(_ title: String) {
        let start = MeetingSheet.nextQuarter(after: .now)
        meetingRequest = MeetingRequest(start: start, end: start.addingTimeInterval(3600), title: title)
        text = ""
        kind = .task
    }
}

/// La barre de saisie d'une liste : la tâche ajoutée y arrive, avec ce que la fin de son titre dit d'autre
/// (échéance, priorité, étiquettes). ⌘ Entrée ouvre la saisie complète.
struct ListCaptureBar: View {
    @Environment(AppModel.self) private var model
    /// La tâche ajoutée ici : son titre, et la liste où elle se range.
    let draft: (String) -> TaskDraft
    let placeholder: String
    var focusRequests = 0
    var onLeave: (() -> Void)?
    /// La tâche qui vient d'être créée : une note ouverte se la rattache.
    var onAdded: (TodoTask) -> Void = { _ in }
    @State private var text = ""
    @State private var fullCapture = false

    var body: some View {
        CaptureBar(
            text: $text,
            kind: .constant(.task),
            onSubmit: submit,
            onExpand: { fullCapture = true },
            placeholder: placeholder,
            takesTasksOnly: true,
            focusRequests: focusRequests,
            onLeave: onLeave
        )
        .sheet(isPresented: $fullCapture) {
            CaptureSheet(draft: draft(text)) { task in
                text = ""
                onAdded(task)
            }
                .environment(model)
        }
    }

    private func submit() -> String? {
        guard let task = model.addTask(draft(text).applying(QuickEntry.parse(text))) else { return nil }
        text = ""
        onAdded(task)
        return model.addedMessage(for: task)
    }
}

// MARK: Aperçus

/// La barre de saisie seule, avec son propre état, pour l'aperçu.
private struct CaptureBarPreview: View {
    @State private var text = ""
    @State private var kind = CaptureBar.Kind.task

    var body: some View {
        CaptureBar(text: $text, kind: $kind, onSubmit: { "Ajoutée à l'Inbox" }, onExpand: {})
    }
}

#Preview("Barre de saisie") {
    CaptureBarPreview()
        .padding(36)
        .frame(width: 760)
        .background(DoneColor.bgCanvas)
}
