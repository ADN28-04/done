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
        /// Le plan de Ma journée : les mêmes colonnes, plus serrées, avec la durée de toutes les tâches.
        case plan
        /// Les express de Ma journée : le titre et sa liste, sans priorité, durée ni échéance.
        case express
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
    /// Au bout de la ligne, à la place de l'échéance : l'heure prévue dans la journée, ou « depuis 3 j ».
    var when: String?
    /// La prochaine tâche : son heure ressort.
    var isNext = false
    /// Ouvre ce que Claude a préparé pour la tâche. Sans cette action, la ligne ne montre pas le signe.
    var onDraft: (() -> Void)?

    var body: some View {
        let draft = onDraft == nil ? nil : model.draft(for: task.id)
        HStack(spacing: DoneSpace.s12) {
            VStack(alignment: .leading, spacing: 0) {
                TaskTitle(title: task.title, isFinishing: isFinishing, isMuted: task.isBlocked, style: layout == .express ? .body : .bodyStrong)
                if !details.isEmpty || !tags.isEmpty || draft != nil {
                    HStack(spacing: DoneSpace.s8) {
                        if !details.isEmpty {
                            Text(details)
                                .doneText(.caption)
                                .foregroundStyle(rowState.secondary)
                                .lineLimit(1)
                                .help(details)
                        }
                        if let draft, let onDraft {
                            DraftSign(state: draft.state, open: onDraft)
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
            if layout == .columns || layout == .plan {
                // ZStack : une colonne vide garde sa largeur.
                ZStack(alignment: .leading) { PriorityChip(priority: task.priority) }
                    .frame(width: 24, alignment: .leading)
                ZStack(alignment: .leading) {
                    if let kind { InfoChip(text: kind) }
                }
                .frame(width: 112, alignment: .leading)
            }
            TaskWhen(due: layout == .express ? nil : task.due, text: when, isNext: isNext, isFinishing: isFinishing)
                .frame(minWidth: whenWidth, alignment: .trailing)
        }
    }

    private var whenWidth: CGFloat? {
        switch layout {
        case .columns: 88
        case .plan: 48
        case .compact, .express: nil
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
        if layout == .compact || layout == .columns, let recurrence = task.recurrence { parts.append(recurrence.label.lowercased()) }
        if layout == .columns, !task.notes.isEmpty { parts.append("notes") }
        let line = parts.filter { !$0.isEmpty }.joined(separator: ", ")
        return line.prefix(1).uppercased() + line.dropFirst()
    }

    /// Les étiquettes ne s'affichent que dans Listes.
    private var tags: [String] {
        layout == .columns ? task.tags.filter { $0 != hiding } : []
    }

    /// Type et durée de session. Une tâche normale n'affiche rien, c'est le cas de départ, sauf dans le
    /// plan du jour, où la durée compte.
    private var kind: String? {
        switch task.kind {
        case .quick: "\(task.kind.label), \(Format.minutes(Double(model.rules.quickMinutes)))"
        case .deepwork: "\(task.kind.label), \(Format.minutes(Double(model.rules.deepworkMinutes)))"
        case .express: task.kind.label
        case .normal: layout == .plan ? "\(task.kind.label), \(Format.minutes(Double(model.rules.defaultMinutes)))" : nil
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

/// Bout droit d'une ligne de tâche : son échéance, ou le texte donné (l'heure prévue), que « Fait » remplace
/// en rebondissant quand la tâche vient d'être cochée (DoneMotion.pop). Avec « Réduire les animations », un
/// fondu.
struct TaskWhen: View {
    var due: Date?
    var text: String?
    var isNext = false
    let isFinishing: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack(alignment: .trailing) {
            if isFinishing {
                StateChip(kind: .done, title: "Fait")
                    .transition(reduceMotion ? .opacity : .scale(scale: 0.6).combined(with: .opacity))
            } else if let text {
                InfoChip(text: text, isActive: isNext)
                    .transition(.opacity)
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
    /// Dans une barre de saisie : les puces seules, trois au plus.
    var isInline = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if !entry.pieces.isEmpty {
            HStack(spacing: DoneSpace.s6) {
                if !isInline {
                    Text("Compris")
                        .doneText(.caption)
                        .foregroundStyle(DoneColor.textSecondary)
                        .padding(.trailing, DoneSpace.s2)
                }
                ForEach(Array(entry.pieces.prefix(isInline ? 3 : entry.pieces.count).enumerated()), id: \.offset) { _, piece in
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

/// Où ranger la tâche saisie : « Dans : Inbox », et le menu des projets. Barre de menus et saisie flottante.
struct ListMenu: View {
    @Environment(AppModel.self) private var model
    @Binding var projectID: String?

    var body: some View {
        Menu {
            Button("Inbox") { projectID = nil }
            ForEach(model.projects) { project in
                Button(model.projectName(project.id)) { projectID = project.id }
            }
        } label: {
            Text("Dans : \(model.projectName(projectID))")
                .font(.done(.body))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help("Ranger la tâche")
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

// MARK: À retenir

/// Champ « À retenir » d'une tâche cochée : ce qui a été fait, en une phrase. Facultatif, il s'enregistre
/// tout seul, une demi-seconde après la dernière frappe. Encadré dans une carte flottante ; sans cadre sous
/// un titre, où il passe à la ligne au lieu de se couper.
struct TakeawayField: View {
    @Environment(AppModel.self) private var model
    let taskID: String
    var isFramed = false
    /// Le champ où l'on écrit, par identifiant de tâche : plusieurs se suivent dans une liste.
    var focus: FocusState<String?>.Binding

    @State private var text = ""
    @State private var loaded = false

    var body: some View {
        field
            .focused(focus, equals: taskID)
            .onSubmit {
                save()
                focus.wrappedValue = nil
            }
            .accessibilityLabel("À retenir")
            .help(help)
            .onAppear {
                guard !loaded else { return }
                text = saved
                loaded = true
            }
            // Une frappe relance l'attente ; la dernière s'enregistre.
            .task(id: text) {
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled else { return }
                save()
            }
            .onDisappear(perform: save)
            // Écrite ailleurs (par Claude) : le champ suit, sauf si l'on est en train d'écrire.
            .onChange(of: saved) { old, new in
                if text == old { text = new }
            }
    }

    @ViewBuilder
    private var field: some View {
        if isFramed {
            TextField("À retenir, en une phrase", text: $text)
                .multilineTextAlignment(.leading)
                .doneField(focused: focus.wrappedValue == taskID)
        } else {
            TextField("À retenir", text: $text, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.done(.body))
                .foregroundStyle(DoneColor.textSecondary)
                .lineLimit(1...4)
        }
    }

    private var saved: String {
        model.store[taskID]?.takeaway ?? ""
    }

    private var help: String {
        if let task = model.store[taskID], model.store.isReserved(task) {
            return "Ce que tu as fait, en une phrase. Elle reste dans Done : Claude ne la lit pas."
        }
        return "Ce que tu as fait, en une phrase. Reprise dans les notes d'avancement, et lue par Claude."
    }

    private func save() {
        guard loaded, Takeaway.clean(text) != saved else { return }
        model.setTakeaway(text, for: taskID)
    }
}

// MARK: Groupes

/// Groupe avec son en-tête de 30 : le titre, une précision à la suite en texte secondaire, un contrôle à
/// droite, puis le contenu. Marge 12 × 16 ; avec des lignes (`hasRows`), 8 sur les côtés, pour que le
/// survol ait sa place. Prend la hauteur qu'on lui donne : deux groupes côte à côte s'alignent.
struct GroupCard<Control: View, Content: View>: View {
    let title: String
    var detail: String?
    var hasRows = false
    @ViewBuilder let control: Control
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: DoneSpace.s8) {
            HStack(spacing: DoneSpace.s16) {
                HStack(alignment: .firstTextBaseline, spacing: DoneSpace.s6) {
                    Text(title)
                        .doneText(.title)
                        .foregroundStyle(DoneColor.textPrimary)
                    if let detail {
                        Text(detail)
                            .doneText(.body)
                            .foregroundStyle(DoneColor.textSecondary)
                    }
                }
                .lineLimit(1)
                Spacer(minLength: 0)
                control
            }
            .frame(minHeight: 30)
            .padding(.horizontal, hasRows ? DoneSpace.s8 : 0)
            content
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, hasRows ? DoneSpace.s8 : DoneSpace.s16)
        .padding(.top, DoneSpace.s12)
        .padding(.bottom, hasRows ? DoneSpace.s8 : DoneSpace.s12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .doneCard()
    }
}

/// Une bande de quatre chiffres au plus, séparés par des filets : le nom au-dessus, la valeur en grand.
/// Un chiffre qui change monte de 8 en fondu. Dans Stats et le bilan du soir.
struct MetricStrip: View {
    struct Metric: Identifiable {
        let title: String
        let value: String
        var id: String { title }

        init(_ title: String, _ value: String) {
            self.title = title
            self.value = value
        }
    }

    let metrics: [Metric]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(metrics) { metric in
                VStack(alignment: .leading, spacing: DoneSpace.s2) {
                    Text(metric.title)
                        .doneText(.caption)
                        .foregroundStyle(DoneColor.textSecondary)
                    Text(metric.value)
                        .doneText(.numericL)
                        .foregroundStyle(DoneColor.textPrimary)
                        .doneArrive(rise: DoneSpace.s8, scale: 1, animation: DoneMotion.appear)
                        .id(metric.value)
                }
                .lineLimit(1)
                .padding(.horizontal, DoneSpace.s20)
                .padding(.vertical, DoneSpace.s2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .overlay(alignment: .leading) {
                    if metric.id != metrics.first?.id {
                        Rectangle()
                            .fill(DoneColor.borderSubtle)
                            .frame(width: 1)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.vertical, DoneSpace.s12)
        .doneCard()
    }
}

extension GroupCard where Control == EmptyView {
    init(title: String, detail: String? = nil, hasRows: Bool = false, @ViewBuilder content: () -> Content) {
        self.title = title
        self.detail = detail
        self.hasRows = hasRows
        self.control = EmptyView()
        self.content = content()
    }
}
