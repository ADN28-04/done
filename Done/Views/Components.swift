import SwiftUI

/// Contenu d'une ligne de tâche, sur deux lignes de texte : le titre, puis sa liste et ce qui la distingue.
/// À droite, « Bloquée » s'il y a lieu, puis l'échéance, que « Fait » remplace une fois la tâche cochée.
/// Une tâche normale en P4, sans échéance, ne montre que sa liste.
struct TaskRowContent: View {
    enum Layout {
        /// Cartes étroites et feuilles : priorité, type et durée à la suite de la liste.
        case compact
        /// Listes : priorité (24), type et durée (112) et échéance en colonnes, pour descendre à l'œil.
        case columns
        /// Le plan de Ma journée : l'ordre et le titre suffisent, sans échéance ni durée.
        case minimal
    }

    @Environment(AppModel.self) private var model
    @Environment(\.rowState) private var rowState
    let task: TodoTask
    var layout = Layout.compact
    var isFinishing = false
    /// Un mot en tête de la deuxième ligne : « Reportée ».
    var flag: String?
    /// Inutile dans la vue d'un projet ou de l'Inbox : toutes ses lignes ont la même liste.
    var showsList = true
    /// Dans Listes, « Dans le plan » pour une tâche du plan du jour.
    var showsPlan = false
    /// L'étiquette de la vue en cours : inutile de la répéter sur chaque ligne.
    var hiding: String?

    var body: some View {
        HStack(spacing: DoneSpace.s12) {
            VStack(alignment: .leading, spacing: 0) {
                TaskTitle(title: task.title, isFinishing: isFinishing, isMuted: task.isBlocked)
                if !details.isEmpty || !tags.isEmpty {
                    HStack(spacing: DoneSpace.s8) {
                        if !details.isEmpty {
                            Text(details)
                                .doneText(.caption)
                                .foregroundStyle(rowState.secondary)
                                .lineLimit(1)
                                .help(details)
                        }
                        ForEach(tags, id: \.self) { tag in
                            TagChip(name: tag)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if !isFinishing {
                if task.isBlocked {
                    StateChip(kind: .blocked, title: "Bloquée")
                }
                if showsPlan, model.planIDs.contains(task.id) {
                    StateChip(kind: .inPlan, title: "Dans le plan")
                }
            }
            if layout == .columns {
                // ZStack : une colonne vide garde sa largeur.
                ZStack(alignment: .leading) { PriorityChip(priority: task.priority) }
                    .frame(width: 24, alignment: .leading)
                ZStack(alignment: .leading) {
                    if let kind { InfoChip(text: kind) }
                }
                .frame(width: 112, alignment: .leading)
            }
            TaskWhen(due: layout == .minimal ? nil : task.due, isFinishing: isFinishing)
                .frame(minWidth: layout == .columns ? 88 : nil, alignment: .trailing)
        }
    }

    /// « Boutique › Catalogue, P2, Deepwork, 50 min, 2 étapes ».
    private var details: String {
        var parts: [String] = []
        if let flag { parts.append(flag) }
        if showsList { parts.append(model.listName(for: task)) }
        if layout == .compact {
            if task.priority <= 3 { parts.append("P\(task.priority)") }
            if let kind { parts.append(kind) }
        }
        let steps = model.index.children(of: task.id).count
        if steps > 0 { parts.append("\(steps) étape\(steps > 1 ? "s" : "")") }
        if layout != .minimal, let recurrence = task.recurrence { parts.append(recurrence.label.lowercased()) }
        if layout == .columns, !task.notes.isEmpty { parts.append("notes") }
        let line = parts.filter { !$0.isEmpty }.joined(separator: ", ")
        return line.prefix(1).uppercased() + line.dropFirst()
    }

    /// Les étiquettes ne s'affichent que dans Listes.
    private var tags: [String] {
        layout == .columns ? task.tags.filter { $0 != hiding } : []
    }

    /// Type et durée de session. Une tâche normale n'affiche rien : c'est le cas de départ.
    private var kind: String? {
        switch task.kind {
        case .quick: "\(task.kind.label), \(Format.minutes(Double(model.rules.quickMinutes)))"
        case .deepwork: "\(task.kind.label), \(Format.minutes(Double(model.rules.deepworkMinutes)))"
        case .express: task.kind.label
        case .normal: nil
        }
    }
}

/// Titre d'une ligne de tâche (bodyStrong, deux lignes au plus). Quand la tâche vient d'être cochée, le
/// trait se dessine de gauche à droite pendant que la coche se trace (dur-base, ease-in-out), et le titre
/// passe en texte secondaire. Avec « Réduire les animations », le trait arrive en fondu.
struct TaskTitle: View {
    let title: String
    var isFinishing = false
    /// Tâche bloquée : titre en texte secondaire.
    var isMuted = false
    /// `bodyStrong` pour une tâche, `body` pour une express, plus légère.
    var style: DoneTextStyle = .bodyStrong
    @Environment(\.rowState) private var rowState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let color = isFinishing || isMuted ? rowState.secondary : rowState.primary
        text
            .foregroundStyle(color)
            .overlay {
                // Le trait seul : le même texte, transparent et barré, découvert de gauche à droite.
                text
                    .strikethrough(true, color: color)
                    .foregroundStyle(Color.clear)
                    .mask(alignment: .leading) {
                        GeometryReader { proxy in
                            Rectangle()
                                .frame(width: isFinishing || reduceMotion ? proxy.size.width : 0)
                        }
                    }
                    .opacity(isFinishing ? 1 : 0)
            }
            .animation(DoneMotion.motion(DoneMotion.move, reduced: reduceMotion), value: isFinishing)
    }

    private var text: some View {
        Text(title)
            .doneText(style)
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Bout droit d'une ligne de tâche : son échéance, que « Fait » remplace en rebondissant quand la tâche
/// vient d'être cochée (DoneMotion.pop). Avec « Réduire les animations », un fondu.
struct TaskWhen: View {
    var due: Date?
    let isFinishing: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .trailing) {
            if isFinishing {
                StateChip(kind: .done, title: "Fait")
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.6).combined(with: .opacity))
            } else if let due {
                InfoChip(text: Format.chipDate(due), isAlert: Format.isOverdue(due))
                    .transition(.opacity)
            }
        }
        .animation(DoneMotion.motion(DoneMotion.pop, reduced: reduceMotion), value: isFinishing)
    }
}

/// Une ligne cochée quitte sa liste en glissant vers « Fait aujourd'hui », plus bas ; avec
/// « Réduire les animations », en fondu.
func taskRowTransition(reduced: Bool) -> AnyTransition {
    .asymmetric(insertion: .opacity, removal: reduced ? .opacity : .opacity.combined(with: .offset(y: 12)))
}

/// Ce que Done a compris à la fin du titre saisi (`QuickEntry`), montré avant l'ajout : échéance,
/// priorité, étiquettes. Chaque puce arrive en rebondissant. Rien quand il n'y a rien à lire.
struct QuickEntryHint: View {
    let entry: QuickEntry
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if !entry.pieces.isEmpty {
            HStack(spacing: DoneSpace.s6) {
                Text("Compris")
                    .doneText(.caption)
                    .foregroundStyle(DoneColor.textSecondary)
                    .padding(.trailing, DoneSpace.s2)
                ForEach(Array(entry.pieces.enumerated()), id: \.offset) { _, piece in
                    chip(piece)
                        .transition(reduceMotion ? .opacity : .scale(scale: 0.9).combined(with: .opacity))
                }
            }
            .animation(DoneMotion.motion(DoneMotion.settle, reduced: reduceMotion), value: entry.pieces)
            .transition(.opacity)
            .help("Lu à la fin du titre, retiré du titre à l'ajout")
        }
    }

    private func chip(_ piece: QuickEntry.Piece) -> FoundChip {
        switch piece {
        case .due(let date): FoundChip(symbol: "calendar", text: Format.chipDate(date))
        case .priority(let value): FoundChip(symbol: "flag", text: "P\(value)")
        case .tag(let name): FoundChip(symbol: "tag", text: name)
        case .recurrence(let recurrence): FoundChip(symbol: "arrow.clockwise", text: recurrence.label)
        case .express: FoundChip(symbol: "bolt", text: "Express")
        }
    }
}

/// Recherche dans toutes les tâches ouvertes.
struct TaskPickerView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let title: String
    let onPick: (TodoTask) -> Void
    @State private var query = ""
    @State private var hovered: String?
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: DoneSpace.s16) {
            Text(title)
                .doneText(.displayM)
                .foregroundStyle(DoneColor.textPrimary)
            TextField("Rechercher une tâche ou un projet", text: $query)
                .focused($searchFocused)
                .doneField(focused: searchFocused)
            ScrollView {
                LazyVStack(spacing: DoneSpace.s2) {
                    ForEach(model.pickableTasks(matching: query)) { task in
                        Button {
                            dismiss()
                            onPick(task)
                        } label: {
                            TaskRowContent(task: task)
                                .padding(.horizontal, 10)
                                .padding(.vertical, DoneSpace.s6)
                                .frame(minHeight: 46)
                                .doneRow(RowState(hovered: hovered == task.id))
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .onHover { inside in hovered = inside ? task.id : (hovered == task.id ? nil : hovered) }
                    }
                }
                .padding(6)
            }
            .doneCard(radius: DoneRadius.md)
            HStack {
                Spacer()
                Button("Annuler") { dismiss() }
                    .buttonStyle(DoneButtonStyle())
                    .keyboardShortcut(.cancelAction)
            }
        }
        .padding(DoneSpace.s24)
        .frame(width: 600, height: 540)
        .background(DoneColor.bgCanvas)
        .onAppear { searchFocused = true }
    }
}

// MARK: Note de reprise

/// Champ « Où tu en es ? », enregistré au fil de la frappe dans la note de reprise de la tâche.
struct ResumeNoteField: View {
    @Environment(AppModel.self) private var model
    let taskID: String
    var placeholder = "Où tu en es ? Une ligne pour reprendre plus vite"
    var focused: FocusState<Bool>.Binding

    @State private var text = ""
    @State private var loaded = false

    var body: some View {
        TextField(placeholder, text: $text)
            .multilineTextAlignment(.leading)
            .focused(focused)
            .onSubmit { focused.wrappedValue = false }
            .doneField(focused: focused.wrappedValue)
            .onAppear {
                guard !loaded else { return }
                text = model.resumeNote(for: taskID)?.text ?? ""
                loaded = true
            }
            .onChange(of: text) {
                if loaded { model.setResumeNote(text, for: taskID) }
            }
    }
}

/// Rappel de la note de reprise, quand la tâche revient sur l'écran Focus.
struct ResumeNoteCard: View {
    let note: ResumeNote

    var body: some View {
        VStack(alignment: .leading, spacing: DoneSpace.s4) {
            Eyebrow(text: "Où tu en étais · \(Format.moment(note.writtenAt))")
            Text(note.text)
                .doneText(.body)
                .foregroundStyle(DoneColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, DoneSpace.s16)
        .padding(.vertical, DoneSpace.s12)
        .frame(maxWidth: 520, alignment: .leading)
        .doneCard(radius: DoneRadius.md)
    }
}
