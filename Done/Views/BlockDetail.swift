import SwiftUI

// Ce qui s'ouvre depuis une grille horaire, au calendrier comme sur Ma journée : la fiche d'un bloc, celle
// d'un créneau libre, et les feuilles où elles mènent.

// MARK: Feuilles

/// Une feuille demandée depuis une grille horaire. La vue qui porte la grille la présente (`gridSheets`).
enum GridRequest: Identifiable {
    /// La fiche d'une tâche.
    case task(TodoTask)
    case note(NoteRef)
    /// Une réunion à créer ou à modifier.
    case meeting(MeetingRequest)
    /// Le jour et l'horaire d'un bloc de travail.
    case workBlock(WorkBlock)
    /// La tâche à caler à cette heure.
    case pickTask(Date)

    var id: String {
        switch self {
        case .task(let task): "task-" + task.id
        case .note(let ref): "note-" + ref.id
        case .meeting(let request): "meeting-" + request.id.uuidString
        case .workBlock(let block): "block-" + block.id
        case .pickTask(let start): "slot-\(start.timeIntervalSince1970)"
        }
    }

    /// Une réunion d'une heure à partir de `start`.
    static func newMeeting(at start: Date) -> GridRequest {
        .meeting(MeetingRequest(start: start, end: start.addingTimeInterval(3600)))
    }
}

extension View {
    /// Présente les feuilles demandées depuis une grille horaire.
    func gridSheets(_ request: Binding<GridRequest?>) -> some View {
        modifier(GridSheets(request: request))
    }
}

private struct GridSheets: ViewModifier {
    @Environment(AppModel.self) private var model
    @Binding var request: GridRequest?

    func body(content: Content) -> some View {
        content.sheet(item: $request) { request in
            sheet(for: request)
                .environment(model)
        }
    }

    @ViewBuilder
    private func sheet(for request: GridRequest) -> some View {
        switch request {
        case .task(let task):
            TaskEditorSheet(taskID: task.id)
        case .note(let ref):
            NoteSheet(noteID: ref.id)
        case .meeting(let meeting):
            MeetingSheet(meeting: meeting.meeting, start: meeting.start, end: meeting.end, title: meeting.title)
        case .workBlock(let block):
            WorkBlockSheet(blockID: block.id)
        case .pickTask(let start):
            TaskPickerView(title: "Caler une tâche") { task in
                model.addWorkBlock(taskID: task.id, start: start)
            }
        }
    }
}

// MARK: Fiche d'un bloc

/// Fiche d'une réunion ou d'un bloc de travail, ouverte depuis lui : ce que c'est, quand, et deux actions.
/// 252 de large, marge 16. macOS dessine le verre, la place et la fermeture (un clic à côté, ou Échap) ; tout
/// le texte est en textPrimary, textSecondary ne se lisant pas assez sur le verre.
struct BlockCard: View {
    @Environment(AppModel.self) private var model
    let item: TimelineItem
    let open: (GridRequest) -> Void

    var body: some View {
        switch item.kind {
        case .meeting(let meeting):
            let hasNote = NoteBook.shared.meetingNote(for: meeting) != nil
            card(kind: kind(of: meeting), title: meeting.title) {
                Button(hasNote ? "Ouvrir la note" : "Prendre des notes") {
                    open(.note(NoteRef(id: NoteBook.shared.ensureMeetingNote(for: meeting).id)))
                }
                .buttonStyle(DoneButtonStyle(kind: .primary, fullWidth: true, compact: true))
                .keyboardShortcut(.defaultAction)
                Button("Modifier…") { open(.meeting(MeetingRequest(meeting: meeting))) }
                    .buttonStyle(DoneButtonStyle(compact: true))
                    .fixedSize()
                    .help("Titre, horaire, répétition, suppression")
            }
        case .work(let block, let task):
            card(kind: "Travail, \(model.listName(for: task))", title: task.title) {
                Button("Voir la tâche") { open(.task(task)) }
                    .buttonStyle(DoneButtonStyle(kind: .primary, fullWidth: true, compact: true))
                    .keyboardShortcut(.defaultAction)
                Button("Modifier…") { open(.workBlock(block)) }
                    .buttonStyle(DoneButtonStyle(compact: true))
                    .fixedSize()
                    .help("Horaire du bloc, lancer le focus, retirer le bloc")
            }
        case .focus:
            EmptyView()
        }
    }

    /// « Réunion », « Réunion, chaque lundi ».
    private func kind(of meeting: Meeting) -> String {
        guard let rule = model.meetingSeries(of: meeting)?.recurrence else { return "Réunion" }
        return "Réunion, \(rule.label.lowercased())"
    }

    private func card<Actions: View>(kind: String, title: String, @ViewBuilder actions: () -> Actions) -> some View {
        GridCard(kind: kind, title: title, detail: "\(Format.longDayTitle(item.start)), \(Format.range(item.start, item.end))") {
            HStack(spacing: DoneSpace.s8) { actions() }
        }
    }
}

/// Mise en page commune aux fiches d'une grille : genre, titre, horaire, puis les actions.
private struct GridCard<Actions: View>: View {
    let kind: String
    let title: String
    let detail: String
    @ViewBuilder let actions: Actions

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(kind)
                .doneText(.caption)
                .lineLimit(1)
            Text(title)
                .doneText(.displayM)
                .lineLimit(4)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, DoneSpace.s2)
            Text(detail)
                .doneText(.body)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, DoneSpace.s4)
            actions
                .padding(.top, 14)
        }
        .foregroundStyle(DoneColor.textPrimary)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DoneSpace.s16)
        .frame(width: 252)
    }
}

// MARK: Créneau libre

/// Créneau libre visé par un clic : son heure dans un pointillé stateWaiting, le temps de choisir dans sa
/// fiche ce qu'on y met. La vue reste en place, invisible, quand aucun créneau n'est visé : la fiche garde
/// ainsi son point d'attache en s'ouvrant et en se refermant.
struct FreeSlot: View {
    let start: Date
    @Binding var isOpen: Bool
    /// Le côté où s'ouvre la fiche : à droite dans une colonne, dessous dans la journée à plat.
    let cardEdge: Edge
    let open: (GridRequest) -> Void

    var body: some View {
        Text(Format.time(start))
            .font(.sans(12, .semibold).monospacedDigit())
            .foregroundStyle(DoneColor.textSecondary)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, DoneSpace.s6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .overlay {
                RoundedRectangle(cornerRadius: DoneRadius.sm, style: .continuous)
                    .strokeBorder(DoneColor.stateWaiting, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
            }
            .opacity(isOpen ? 1 : 0)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .popover(isPresented: $isOpen, arrowEdge: cardEdge) {
                GridCard(kind: "Créneau libre", title: Format.longDayTitle(start), detail: "À partir de \(Format.time(start))") {
                    VStack(spacing: DoneSpace.s8) {
                        Button("Caler une tâche…") { open(.pickTask(start)) }
                            .buttonStyle(DoneButtonStyle(kind: .primary, fullWidth: true, compact: true))
                            .keyboardShortcut(.defaultAction)
                            .help("Lui réserver ce créneau, pour un pomodoro")
                        Button("Nouvelle réunion…") { open(.newMeeting(at: start)) }
                            .buttonStyle(DoneButtonStyle(fullWidth: true, compact: true))
                    }
                }
            }
    }
}

// MARK: Mouvement

extension AnyTransition {
    /// Un bloc qu'on vient de poser sur une grille se pose en rebond, autour de son centre. `frame` est sa
    /// place dans la grille : le bloc y est porté par un `offset`, que la transition doit suivre.
    static func gridBlock(_ frame: CGRect, reduced: Bool) -> AnyTransition {
        guard !reduced, frame.width > 0, frame.height > 0 else { return .opacity }
        let center = UnitPoint(x: frame.midX / frame.width, y: frame.midY / frame.height)
        return .scale(scale: 0.9, anchor: center).combined(with: .opacity)
    }
}
