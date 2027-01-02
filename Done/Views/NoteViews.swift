import SwiftUI

/// Désigne une note à ouvrir dans une feuille.
struct NoteRef: Identifiable, Hashable {
    let id: String
}

// MARK: Écran Notes

/// Toutes les notes : à gauche, la liste par date de modification, avec sa recherche ; à droite, la note
/// choisie. Filtrer par type et créer se font dans la barre d'outils. ↑ ↓ passent d'une note à l'autre.
struct NotesView: View {
    @State private var selection: String?
    @State private var query = ""
    @State private var filter: NoteKind?
    @State private var hovered: String?
    @FocusState private var searchFocused: Bool
    @FocusState private var listFocused: Bool

    private static let listWidth: CGFloat = 312

    private var book: NoteBook { NoteBook.shared }

    var body: some View {
        let shown = filtered
        HStack(spacing: 0) {
            list(NoteGroups.byDate(shown))
                .frame(width: Self.listWidth)
            Rectangle()
                .fill(DoneColor.borderSubtle)
                .frame(width: 1)
            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onAppear { listFocused = true }
        .navigationTitle("Notes")
        .navigationSubtitle(subtitle(count: shown.count))
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                filterMenu
                newMenu
            }
        }
    }

    private var filtered: [Note] {
        let text = query.trimmingCharacters(in: .whitespaces)
        return book.notes.filter { note in
            // Les brouillons de Claude encombreraient la liste : seulement avec leur filtre.
            (filter.map { note.kind == $0 } ?? (note.kind != .draft))
                && (text.isEmpty || note.title.localizedCaseInsensitiveContains(text) || note.body.localizedCaseInsensitiveContains(text))
        }
    }

    private func subtitle(count: Int) -> String {
        guard !book.notes.isEmpty else { return "" }
        let notes = count == 0 ? "Aucune note" : plural(count, "note")
        guard let filter else { return notes }
        return "\(filter.plural), \(notes.lowercased())"
    }

    // MARK: Barre d'outils

    private var filterMenu: some View {
        Menu {
            Picker("Type", selection: $filter) {
                Text("Tous les types").tag(NoteKind?.none)
                ForEach(NoteKind.allCases) { kind in
                    Text(kind.plural).tag(NoteKind?.some(kind))
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            Label("Filtrer par type", systemImage: filter == nil ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
        }
        .menuIndicator(.hidden)
        .help(filter.map { "Filtre : \($0.plural.lowercased())" } ?? "Filtrer par type")
    }

    /// Un clic crée une note simple ; la flèche propose les autres types.
    private var newMenu: some View {
        Menu {
            ForEach(NoteKind.creatable) { kind in
                Button {
                    create(kind)
                } label: {
                    Label(kind.label, systemImage: kind.symbol)
                }
            }
        } label: {
            Label("Nouvelle note", systemImage: "square.and.pencil")
        } primaryAction: {
            create(.note)
        }
        .help("Nouvelle note, ou un autre type avec la flèche")
    }

    private func create(_ kind: NoteKind) {
        selection = book.create(Note(kind: kind, title: "Nouvelle \(kind.label.lowercased())", date: kind == .meeting ? .now : nil)).id
        // La nouvelle note se voit dans la liste.
        query = ""
        if filter != kind { filter = nil }
    }

    // MARK: Liste

    private func list(_ groups: [NoteGroup]) -> some View {
        let order = groups.flatMap { $0.notes.map(\.id) }
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: DoneSpace.s8) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(DoneColor.textSecondary)
                TextField("Chercher dans les notes", text: $query)
                    .textFieldStyle(.plain)
                    .focused($searchFocused)
                    .onExitCommand { query = "" }
            }
            .doneField(focused: searchFocused)
            .padding(.horizontal, DoneSpace.s12)
            .padding(.vertical, DoneSpace.s12)
            if let message = book.errorMessage {
                NoticeBox(text: message, tone: .error)
                    .padding(.horizontal, DoneSpace.s12)
                    .padding(.bottom, DoneSpace.s8)
            }
            if order.isEmpty {
                Text(book.notes.isEmpty ? "Pas encore de note." : "Aucune note ne correspond.")
                    .doneText(.body)
                    .foregroundStyle(DoneColor.textSecondary)
                    .padding(.horizontal, DoneSpace.s24)
                    .padding(.top, DoneSpace.s8)
                Spacer(minLength: 0)
            } else {
                ScrollViewReader { proxy in
                    ScrollView {
                        rows(groups)
                    }
                    .scrollIndicators(.never)
                    .focusable()
                    .focusEffectDisabled()
                    .focused($listFocused)
                    .onKeyPress(keys: [.upArrow, .downArrow]) { press in
                        selection = ListSelection.step(selection, by: press.key == .upArrow ? -1 : 1, in: order)
                        if let selection { proxy.scrollTo(selection) }
                        return .handled
                    }
                }
            }
        }
    }

    private func rows(_ groups: [NoteGroup]) -> some View {
        LazyVStack(alignment: .leading, spacing: DoneSpace.s2) {
            ForEach(groups) { group in
                Eyebrow(text: group.title)
                    .padding(.horizontal, DoneSpace.s12)
                    .padding(.top, group.id == groups.first?.id ? DoneSpace.s4 : DoneSpace.s16)
                    .padding(.bottom, DoneSpace.s2)
                    .accessibilityAddTraits(.isHeader)
                ForEach(group.notes) { note in
                    NoteListRow(note: note, state: RowState(hovered: hovered == note.id, selected: selection == note.id))
                        .onTapGesture {
                            selection = note.id
                            listFocused = true
                        }
                        .onHover { inside in
                            if inside { hovered = note.id } else if hovered == note.id { hovered = nil }
                        }
                        .id(note.id)
                }
            }
        }
        .padding(.horizontal, DoneSpace.s12)
        .padding(.bottom, DoneSpace.s16)
    }

    // MARK: Note ouverte

    @ViewBuilder
    private var detail: some View {
        if let selection, book.note(selection) != nil {
            NoteDetailView(noteID: selection) { self.selection = $0 }
                // Changer de note : le contenu monte de 8 en fondu.
                .doneArrive(rise: DoneSpace.s8, scale: 1)
                .id(selection)
        } else {
            VStack(spacing: DoneSpace.s16) {
                Text(book.notes.isEmpty ? "Une réunion, une décision, une idée : note-la ici." : "Choisis une note, ou commences-en une.")
                    .doneText(.body)
                    .foregroundStyle(DoneColor.textSecondary)
                Button("Nouvelle note") { create(.note) }
                    .buttonStyle(DoneButtonStyle())
            }
        }
    }
}

/// Une note dans la liste de l'écran Notes : le titre, l'heure et le début du texte, puis le type et le
/// projet en toutes lettres. Choisie, plein actionPrimary.
private struct NoteListRow: View {
    @Environment(AppModel.self) private var model
    let note: Note
    let state: RowState

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(note.title)
                .doneText(.bodyStrong)
                .foregroundStyle(state.primary)
            Text("\(stamp)  \(MarkdownView.excerpt(note.body))")
                .doneText(.caption)
                .monospacedDigit()
            Text(kindLine(of: note, in: model))
                .doneText(.caption)
        }
        .foregroundStyle(state.secondary)
        .lineLimit(1)
        .padding(.horizontal, DoneSpace.s12)
        .padding(.vertical, DoneSpace.s8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .doneRow(state)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(state == .selected ? [.isButton, .isSelected] : .isButton)
    }

    /// L'heure pour aujourd'hui et hier, que l'intertitre situe déjà ; sinon le jour.
    private var stamp: String {
        let calendar = Calendar.current
        let isRecent = calendar.isDateInToday(note.updatedAt) || calendar.isDateInYesterday(note.updatedAt)
        return isRecent ? Format.time(note.updatedAt) : Format.shortDate(note.updatedAt)
    }
}

/// « Réunion, Boutique » : le type, puis le projet de rattachement.
@MainActor
private func kindLine(of note: Note, in model: AppModel) -> String {
    guard note.projectID != nil, note.kind != .project else { return note.kind.label }
    return "\(note.kind.label), \(model.projectName(note.projectID))"
}

/// Bouton « + » d'un projet, qui propose les types de note.
struct NewNoteMenu: View {
    let title: String
    let create: (NoteKind) -> Void

    var body: some View {
        Menu {
            ForEach(NoteKind.creatable) { kind in
                Button {
                    create(kind)
                } label: {
                    Label(kind.label, systemImage: kind.symbol)
                }
            }
        } label: {
            Label(title, systemImage: "plus")
                .font(.done(.body))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Nouvelle note")
    }
}

/// Une note dans un groupe d'un autre écran, ou parmi les liens d'une note : icône du type, titre, et une
/// ligne de détails.
struct NoteRow: View {
    @Environment(AppModel.self) private var model
    let note: Note
    let action: () -> Void
    @State private var hovered = false

    var body: some View {
        let state = RowState(hovered: hovered)
        Button(action: action) {
            HStack(alignment: .top, spacing: DoneSpace.s8) {
                Image(systemName: note.kind.symbol)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(state.secondary)
                    .frame(width: 16)
                    .padding(.top, 2)
                VStack(alignment: .leading, spacing: DoneSpace.s2) {
                    Text(note.title)
                        .doneText(.bodyStrong)
                        .foregroundStyle(state.primary)
                        .lineLimit(1)
                    Text("\(kindLine(of: note, in: model)), \(Format.moment(note.updatedAt))")
                        .doneText(.caption)
                        .foregroundStyle(state.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, DoneSpace.s8)
            .padding(.vertical, DoneSpace.s6)
            .doneRow(state)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
    }
}

// MARK: Une note

/// Une note ouverte : son titre et son texte d'abord, en aperçu ou en édition, puis ses tâches (« À
/// faire »), ses détails (type, projet, étiquettes, date), ses liens et les notes qui la citent (« Liée
/// depuis »). La saisie au bas de la page y ajoute une tâche. Chaque modification est enregistrée après une
/// courte pause.
struct NoteDetailView: View {
    @Environment(AppModel.self) private var model
    let noteID: String
    /// Ouvre une autre note (lien, rétrolien).
    let open: (String) -> Void

    @State private var draft: Note?
    @State private var editing = false
    @State private var pendingSave: Task<Void, Never>?
    @State private var pickingTask = false
    @State private var confirmDelete = false
    @State private var openedTask: TaskRef?
    /// « Copiée » pendant deux secondes après « Copier pour Odoo ».
    @State private var copiedForOdoo = false
    @FocusState private var bodyFocused: Bool

    /// Une tâche ouverte en feuille.
    private struct TaskRef: Identifiable {
        let id: String
    }

    private var book: NoteBook { NoteBook.shared }

    var body: some View {
        Group {
            if let note = Binding($draft) {
                ScrollView {
                    content(note)
                        .padding(.horizontal, 28)
                        .padding(.top, DoneSpace.s12)
                        .padding(.bottom, DoneSpace.s16)
                        .frame(maxWidth: 760, alignment: .leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollIndicators(.never)
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    ListCaptureBar(
                        draft: { TaskDraft(title: $0, projectID: draft?.projectID) },
                        placeholder: "Ajouter une tâche à cette note",
                        onAdded: { attach($0) }
                    )
                    .frame(maxWidth: 440)
                    .padding(.horizontal, 28)
                    .padding(.bottom, 18)
                    .frame(maxWidth: .infinity)
                }
            } else {
                Text("Cette note n'existe plus.")
                    .doneText(.body)
                    .foregroundStyle(DoneColor.textSecondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .onAppear(perform: load)
        .onDisappear(perform: saveNow)
        .onChange(of: draft) { scheduleSave() }
        .onChange(of: book.notes) { refreshFromDisk() }
        .sheet(isPresented: $pickingTask) {
            TaskPickerView(title: "Rattacher une tâche") { attach($0) }
                .environment(model)
        }
        .sheet(item: $openedTask) { ref in
            TaskEditorSheet(taskID: ref.id)
                .environment(model)
        }
    }

    @ViewBuilder
    private func content(_ note: Binding<Note>) -> some View {
        let current = note.wrappedValue
        VStack(alignment: .leading, spacing: 0) {
            header(note)
            TextField("Titre", text: note.title, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.done(.displayL))
                .foregroundStyle(DoneColor.textPrimary)
                .onSubmit(saveNow)
                .padding(.top, DoneSpace.s8)
            bodySection(note)
                .padding(.top, DoneSpace.s12)
            VStack(alignment: .leading, spacing: DoneSpace.s16) {
                if !current.taskIDs.isEmpty { tasksCard(note) }
                details(note)
                links(current)
            }
            .padding(.top, DoneSpace.s24)
        }
        .confirmationDialog("Supprimer « \(current.title) » ?", isPresented: $confirmDelete) {
            Button("Supprimer la note", role: .destructive) {
                pendingSave?.cancel()
                book.delete(current.id)
                draft = nil
            }
        } message: {
            Text("Le fichier part à la corbeille.")
        }
    }

    /// Le type et la date en toutes lettres, puis ce qu'on peut faire de la note.
    private func header(_ note: Binding<Note>) -> some View {
        let current = note.wrappedValue
        return HStack(spacing: DoneSpace.s8) {
            Text("\(current.kind.label), modifiée \(Format.moment(current.updatedAt))")
                .doneText(.caption)
                .foregroundStyle(DoneColor.textSecondary)
                .lineLimit(1)
            Spacer(minLength: 0)
            if current.kind == .progress {
                // Le texte à coller dans la carte Odoo du projet, sans la mise en forme Markdown.
                Button {
                    SystemBridge.copyToClipboard(ProgressNote.plainText(title: current.title, body: current.body))
                    copiedForOdoo = true
                    Task {
                        try? await Task.sleep(for: .seconds(2))
                        copiedForOdoo = false
                    }
                } label: {
                    Label(copiedForOdoo ? "Copiée" : "Copier pour Odoo", systemImage: copiedForOdoo ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(DoneButtonStyle(compact: true))
                .help("Copie le texte, prêt à coller dans la carte du projet sur Odoo")
            }
            Button(editing ? "Terminer" : "Modifier") {
                editing.toggle()
                if editing { bodyFocused = true } else { saveNow() }
            }
            .buttonStyle(DoneButtonStyle(compact: true))
            .keyboardShortcut("e", modifiers: .command)
            .help(editing ? "Terminer (⌘E)" : "Modifier le texte (⌘E)")
            Button {
                confirmDelete = true
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(DoneIconButtonStyle(compact: true, bare: true))
            .help("Supprimer la note")
            .accessibilityLabel("Supprimer la note")
        }
    }

    // MARK: Tâches

    /// Les tâches de la note : on les coche ici, un clic ouvre leur fiche.
    private func tasksCard(_ note: Binding<Note>) -> some View {
        let ids = note.wrappedValue.taskIDs
        let open = ids.filter { model.store[$0]?.isOpen == true }.count
        return GroupCard(title: "À faire", detail: open == 0 ? "Tout est fait" : plural(open, "tâche"), hasRows: true) {
            VStack(spacing: 0) {
                ForEach(ids, id: \.self) { id in
                    NoteTaskRow(task: model.store[id], open: { openedTask = TaskRef(id: id) }) {
                        note.wrappedValue.taskIDs.removeAll { $0 == id }
                    }
                }
            }
        }
    }

    private func attach(_ task: TodoTask) {
        guard draft?.taskIDs.contains(task.id) == false else { return }
        draft?.taskIDs.append(task.id)
    }

    // MARK: Détails

    private func details(_ note: Binding<Note>) -> some View {
        let current = note.wrappedValue
        let fixedProject = current.kind == .project
        let components: DatePickerComponents = current.kind == .meeting ? [.date, .hourAndMinute] : .date
        return VStack(spacing: 0) {
            if NoteKind.creatable.contains(current.kind) {
                DetailRow("Type") {
                    Menu {
                        ForEach(NoteKind.creatable) { kind in
                            Button(kind.label) { note.wrappedValue.kind = kind }
                        }
                    } label: {
                        Text(current.kind.label)
                            .font(.done(.body))
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                }
                Hairline().padding(.horizontal, DoneSpace.s16)
            }
            DetailRow("Projet") {
                Menu {
                    Button("Aucun") { note.wrappedValue.projectID = nil }
                    ForEach(model.projects) { project in
                        Button(model.projectName(project.id)) { note.wrappedValue.projectID = project.id }
                    }
                } label: {
                    Text(current.projectID == nil ? "Aucun" : model.projectName(current.projectID))
                        .font(.done(.body))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .disabled(fixedProject)
                .help(fixedProject ? "Une page de projet reste attachée à son projet" : "Rattacher la note à un projet")
            }
            Hairline().padding(.horizontal, DoneSpace.s16)
            DetailRow("Étiquettes") {
                TagEditor(tags: note.tags)
            }
            if current.kind == .meeting || current.kind == .journal {
                Hairline().padding(.horizontal, DoneSpace.s16)
                DetailRow(current.kind == .meeting ? "Date" : "Jour") {
                    DatePicker(
                        "Date",
                        selection: Binding(get: { current.date ?? .now }, set: { note.wrappedValue.date = $0 }),
                        displayedComponents: components
                    )
                    .labelsHidden()
                }
            }
            Hairline().padding(.horizontal, DoneSpace.s16)
            DetailRow("Tâche existante") {
                Button("Rattacher…") { pickingTask = true }
                    .buttonStyle(DoneButtonStyle(kind: .plain, compact: true))
            }
        }
        .doneCard()
    }

    // MARK: Contenu

    private func bodySection(_ note: Binding<Note>) -> some View {
        VStack(alignment: .leading, spacing: DoneSpace.s8) {
            if editing {
                TextEditor(text: note.body)
                    .doneText(.noteBody)
                    .foregroundStyle(DoneColor.textPrimary)
                    .scrollContentBackground(.hidden)
                    .focused($bodyFocused)
                    .padding(DoneSpace.s8)
                    .frame(minHeight: 320)
                    .background(DoneColor.bgCanvas, in: RoundedRectangle(cornerRadius: DoneRadius.sm, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: DoneRadius.sm, style: .continuous)
                            .strokeBorder(bodyFocused ? DoneColor.focusRing : DoneColor.borderControl, lineWidth: bodyFocused ? 3 : 1)
                    )
                HStack(alignment: .firstTextBaseline, spacing: DoneSpace.s16) {
                    Text("Markdown : # titre, - liste, - [ ] case, **gras**, *italique*, [[Titre]] pour lier une note.")
                        .doneText(.caption)
                        .foregroundStyle(DoneColor.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Menu {
                        ForEach(book.notes.filter { $0.id != note.wrappedValue.id && $0.kind != .draft }.prefix(40)) { other in
                            Button(other.title) { note.wrappedValue.body += (note.wrappedValue.body.isEmpty ? "" : " ") + "[[\(other.title)]]" }
                        }
                    } label: {
                        Label("Lier une note", systemImage: "link")
                            .font(.done(.body))
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .help("Ajoute [[Titre]] à la fin du texte")
                }
            } else if note.wrappedValue.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Button {
                    editing = true
                    bodyFocused = true
                } label: {
                    Text("Note vide. Clique pour écrire.")
                        .doneText(.noteBody)
                        .foregroundStyle(DoneColor.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 80, alignment: .topLeading)
                        .padding(DoneSpace.s12)
                        .overlay(
                            RoundedRectangle(cornerRadius: DoneRadius.md, style: .continuous)
                                .strokeBorder(DoneColor.stateWaiting, style: StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else {
                MarkdownView(text: note.wrappedValue.body) { line in
                    note.wrappedValue.body = MarkdownBlocks.toggleTask(in: note.wrappedValue.body, line: line)
                } onOpenLink: { title in
                    openLink(title)
                }
                .contentShape(Rectangle())
                .onTapGesture(count: 2) {
                    editing = true
                    bodyFocused = true
                }
                .help("Double-clic pour modifier")
            }
        }
    }

    // MARK: Liens

    @ViewBuilder
    private func links(_ note: Note) -> some View {
        let outgoing = NoteLinks.titles(in: note.body)
        let backlinks = book.backlinks(to: note)
        if !outgoing.isEmpty {
            GroupCard(title: "Liens", hasRows: true) {
                VStack(alignment: .leading, spacing: DoneSpace.s2) {
                    ForEach(outgoing, id: \.self) { title in
                        if let target = book.resolve(title) {
                            NoteRow(note: target) { open(target.id) }
                        } else {
                            Button {
                                openLink(title)
                            } label: {
                                Label("Créer « \(title) »", systemImage: "plus")
                            }
                            .buttonStyle(DoneButtonStyle(kind: .plain, compact: true))
                        }
                    }
                }
            }
        }
        if !backlinks.isEmpty {
            GroupCard(title: "Liée depuis", detail: plural(backlinks.count, "note"), hasRows: true) {
                VStack(spacing: DoneSpace.s2) {
                    ForEach(backlinks) { other in
                        NoteRow(note: other) { open(other.id) }
                    }
                }
            }
        }
    }

    /// Ouvre la note du titre, ou la crée si elle n'existe pas encore.
    private func openLink(_ title: String) {
        saveNow()
        if let target = book.resolve(title) {
            open(target.id)
        } else {
            let created = book.create(Note(title: title, projectID: draft?.projectID))
            open(created.id)
        }
    }

    // MARK: Enregistrement

    private func load() {
        draft = book.note(noteID)
    }

    /// Le fichier a changé (autre éditeur, Claude) : on prend sa version, sauf pendant l'édition du texte.
    private func refreshFromDisk() {
        guard !editing, let stored = book.note(noteID) else { return }
        if let draft, Self.sameContent(stored, draft) { return }
        pendingSave?.cancel()
        draft = stored
    }

    private func scheduleSave() {
        guard let draft, let stored = book.note(draft.id), !Self.sameContent(draft, stored) else { return }
        pendingSave?.cancel()
        pendingSave = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            saveNow()
        }
    }

    private func saveNow() {
        pendingSave?.cancel()
        guard let draft, let stored = book.note(draft.id), !Self.sameContent(draft, stored) else { return }
        book.save(draft)
    }

    /// Même contenu, la date de mise à jour mise à part.
    private static func sameContent(_ a: Note, _ b: Note) -> Bool {
        var copy = a
        copy.updatedAt = b.updatedAt
        return copy == b
    }
}

/// Une tâche rattachée à une note : on la coche, un clic ouvre sa fiche, la croix la détache. Faite, elle
/// reste, barrée ; un clic sur sa case la rouvre.
private struct NoteTaskRow: View {
    @Environment(AppModel.self) private var model
    /// `nil` si la tâche a été supprimée.
    let task: TodoTask?
    let open: () -> Void
    let detach: () -> Void
    @State private var hovered = false

    var body: some View {
        let state = RowState(hovered: hovered)
        HStack(spacing: DoneSpace.s12) {
            if let task {
                let isDone = !task.isOpen || model.finishing.contains(task.id)
                TaskCheckbox(isDone: isDone, bursts: true, title: task.title) {
                    if task.isOpen { model.toggleSoon(task) } else { model.reopen(task) }
                }
                TaskRowContent(task: task, isFinishing: isDone)
            } else {
                Text("Tâche supprimée")
                    .doneText(.body)
                    .foregroundStyle(state.secondary)
                Spacer(minLength: 0)
            }
            Button(action: detach) {
                Image(systemName: "xmark")
            }
            .buttonStyle(DoneIconButtonStyle(compact: true, bare: true))
            .opacity(hovered || task == nil ? 1 : 0)
            .help("Détacher de la note, sans supprimer la tâche")
            .accessibilityLabel("Détacher de la note")
        }
        .padding(.leading, 10)
        .padding(.trailing, DoneSpace.s4)
        .padding(.vertical, DoneSpace.s4)
        .frame(minHeight: 46)
        .doneRow(state)
        .contentShape(Rectangle())
        .onTapGesture { if task != nil { open() } }
        .onHover { hovered = $0 }
    }
}

/// Une note dans une feuille, depuis un projet, une réunion, Aujourd'hui ou une tâche. Les liens ouvrent
/// la note suivante dans la même feuille, avec un retour.
struct NoteSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var path: [String]

    init(noteID: String) {
        _path = State(initialValue: [noteID])
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                if path.count > 1 {
                    Button {
                        path.removeLast()
                    } label: {
                        Label("Retour", systemImage: "chevron.left")
                    }
                    .buttonStyle(DoneButtonStyle(kind: .plain, compact: true))
                }
                Spacer()
                Button("Fermer") { dismiss() }
                    .buttonStyle(DoneButtonStyle(compact: true))
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.horizontal, DoneSpace.s16)
            .padding(.top, DoneSpace.s12)
            if let current = path.last {
                NoteDetailView(noteID: current) { path.append($0) }
                    .id(current)
            }
        }
        .frame(width: 760, height: 680)
        .background(DoneColor.bgCanvas)
    }
}

// MARK: Dans les autres écrans

/// En haut de la vue d'un projet : « Où on en est », que Claude tient à jour, le début de sa page de
/// documentation et les notes rattachées.
struct ProjectNotesCard: View {
    @Environment(AppModel.self) private var model
    let project: Project
    /// Panneau de détail ouvert ou petite fenêtre : les boutons de l'en-tête n'ont plus que leur icône.
    var isNarrow = false
    @State private var opened: NoteRef?

    private var book: NoteBook { NoteBook.shared }

    var body: some View {
        let page = book.projectPage(for: project.id)
        let notes = book.notes(forProject: project.id)
        let count = notes.count + (page == nil ? 0 : 1)
        GroupCard(title: "Documentation", detail: count == 0 ? nil : plural(count, "note"), hasRows: true) {
            HStack(spacing: DoneSpace.s8) {
                // Pour le Kanban Odoo : ce qui a bougé depuis la note précédente, à relire puis copier.
                headerButton("Note d'avancement", symbol: NoteKind.progress.symbol, help: "Note d'avancement : ce qui est fait, en cours, bloqué et la suite, depuis la précédente") {
                    if let note = model.makeProgressNote(for: project.id) {
                        opened = NoteRef(id: note.id)
                    }
                }
                headerButton(page == nil ? "Créer la page du projet" : "Ouvrir la page", symbol: NoteKind.project.symbol, help: page == nil ? "Créer la page du projet" : "Ouvrir la page du projet") {
                    opened = NoteRef(id: book.ensureProjectPage(for: project, name: model.projectName(project.id)).id)
                }
                NewNoteMenu(title: "Note") { kind in
                    let created = book.create(Note(kind: kind, title: "Nouvelle \(kind.label.lowercased())", projectID: project.id, date: kind == .meeting ? .now : nil))
                    opened = NoteRef(id: created.id)
                }
            }
        } content: {
            if let page {
                let status = ProjectStatus.text(in: page.body)
                let preview = ProjectStatus.preview(of: page.body)
                if status != nil || !preview.isEmpty {
                    VStack(alignment: .leading, spacing: DoneSpace.s12) {
                        if let status {
                            statusBlock(status, at: page.statusAt)
                        }
                        if !preview.isEmpty {
                            MarkdownView(text: preview, style: .body)
                                .frame(maxHeight: 120, alignment: .top)
                                .clipped()
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, DoneSpace.s8)
                    .contentShape(Rectangle())
                    .onTapGesture { opened = NoteRef(id: page.id) }
                    .help("Ouvrir la page du projet")
                }
            }
            if !notes.isEmpty {
                VStack(spacing: DoneSpace.s2) {
                    ForEach(notes.prefix(4)) { note in
                        NoteRow(note: note) { opened = NoteRef(id: note.id) }
                    }
                }
                if notes.count > 4 {
                    Text("Et \(notes.count - 4) autre\(notes.count - 4 > 1 ? "s" : "") dans Notes.")
                        .doneText(.caption)
                        .foregroundStyle(DoneColor.textSecondary)
                        .padding(.leading, DoneSpace.s8)
                }
            }
        }
        .sheet(item: $opened) { ref in
            NoteSheet(noteID: ref.id)
                .environment(model)
        }
    }

    @ViewBuilder
    private func headerButton(_ title: String, symbol: String, help: String, action: @escaping () -> Void) -> some View {
        if isNarrow {
            Button(action: action) { Image(systemName: symbol) }
                .buttonStyle(DoneIconButtonStyle(compact: true, bare: true))
                .help(help)
                .accessibilityLabel(title)
        } else {
            Button(action: action) { Label(title, systemImage: symbol) }
                .buttonStyle(DoneButtonStyle(kind: .plain, compact: true))
                .help(help)
        }
    }

    /// « Où on en est », entier, et quand Claude l'a mis à jour.
    private func statusBlock(_ status: String, at date: Date?) -> some View {
        VStack(alignment: .leading, spacing: DoneSpace.s4) {
            HStack(alignment: .firstTextBaseline, spacing: DoneSpace.s8) {
                Eyebrow(text: ProjectStatus.title)
                if let date {
                    Text("mis à jour \(Format.moment(date))")
                        .doneText(.caption)
                        .foregroundStyle(DoneColor.textSecondary)
                }
            }
            MarkdownView(text: status, style: .body)
        }
    }
}

/// Dans la fiche d'une tâche : les notes qui y sont rattachées. Le brouillon de Claude a son signe, à côté du
/// titre.
struct TaskNotesList: View {
    @Environment(AppModel.self) private var model
    let taskID: String
    @State private var opened: NoteRef?

    var body: some View {
        let notes = NoteBook.shared.notes(forTask: taskID).filter { $0.kind != .draft }
        if !notes.isEmpty {
            VStack(alignment: .leading, spacing: DoneSpace.s8) {
                Eyebrow(text: notes.count == 1 ? "Note rattachée" : "\(notes.count) notes rattachées")
                    .padding(.leading, DoneSpace.s2)
                VStack(spacing: DoneSpace.s2) {
                    ForEach(notes) { note in
                        NoteRow(note: note) { opened = NoteRef(id: note.id) }
                    }
                }
                .padding(DoneSpace.s6)
                .doneCard()
            }
            .sheet(item: $opened) { ref in
                NoteSheet(noteID: ref.id)
                    .environment(model)
            }
        }
    }
}
