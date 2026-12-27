import AppKit
import SwiftUI

/// Saisie flottante, ouverte par le raccourci global par-dessus n'importe quelle app. Elle prend le
/// clavier sans activer Done : en la fermant, on retrouve l'app d'avant. Elle s'ouvre en une ligne :
/// Entrée ajoute et ferme ; ⌘ Entrée ou « Détails… » déplie la fiche complète. Un clic ailleurs la
/// masque en gardant la saisie ; Échap l'efface.
@MainActor
final class QuickCapturePanel {
    static let shared = QuickCapturePanel()

    private var panel: CapturePanel?
    private let state = QuickCaptureState()
    private var model: AppModel?
    /// Faux si macOS a refusé le raccourci choisi (déjà pris par une autre app).
    private(set) var shortcutIsActive = true

    private init() {}

    /// À appeler une fois au lancement : branche le modèle et le raccourci des réglages.
    func configure(model: AppModel) {
        self.model = model
        applyShortcut()
    }

    /// Branche le raccourci choisi dans les réglages. Renvoie faux s'il est déjà pris.
    @discardableResult
    func applyShortcut() -> Bool {
        shortcutIsActive = GlobalHotKey.register(CaptureShortcut.current) { [weak self] in self?.toggle() }
        return shortcutIsActive
    }

    /// Le raccourci ouvre la saisie, ou la masque si elle a déjà le clavier.
    func toggle() {
        if let panel, panel.isVisible, panel.isKeyWindow {
            close(clearing: false)
        } else {
            show()
        }
    }

    /// Ouvre la saisie en une ligne, ou la fiche complète quand elle est préremplie (« Détails… » de
    /// la barre de menus, avec le titre et la liste déjà tapés).
    func show(prefill: TaskDraft? = nil) {
        guard let model else { return }
        if let prefill {
            state.draft = prefill
            state.expanded = true
        } else if !(panel?.isVisible ?? false) {
            state.expanded = false
        }
        let panel = panel ?? makePanel(model: model)
        self.panel = panel
        if !panel.isVisible {
            if let content = panel.contentView { panel.setContentSize(content.fittingSize) }
            place(panel)
        }
        panel.makeKeyAndOrderFront(nil)
        state.focusRequest += 1
    }

    private func close(clearing: Bool) {
        if clearing { state.draft = TaskDraft() }
        panel?.orderOut(nil)
    }

    /// La fiche se déplie, ou une étape s'ajoute : la fenêtre prend sa nouvelle taille, en gardant son bord haut.
    private func fitToContent() {
        guard let panel, let content = panel.contentView else { return }
        let top = panel.frame.maxY
        panel.setContentSize(content.fittingSize)
        panel.setFrameOrigin(NSPoint(x: panel.frame.minX, y: top - panel.frame.height))
        panel.invalidateShadow()
    }

    private func makePanel(model: AppModel) -> CapturePanel {
        let panel = CapturePanel(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 100),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        // La fenêtre est transparente : la vue dessine le fond arrondi, et macOS en déduit l'ombre.
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.becomesKeyOnlyIfNeeded = false
        panel.onCancel = { [weak self] in self?.close(clearing: true) }
        panel.onResignKey = { [weak self, weak panel] in
            // Un menu ou le calendrier de l'échéance ne comptent pas : seulement un clic ailleurs.
            guard let panel, panel.childWindows?.isEmpty ?? true, NSApp.keyWindow?.parent !== panel else { return }
            self?.close(clearing: false)
        }
        let root = QuickCaptureView(state: state) { [weak self] in
            self?.close(clearing: true)
        } onResize: { [weak self] in
            // Après le rendu.
            DispatchQueue.main.async { self?.fitToContent() }
        }
            .environment(model)
            .font(.done(.body))
            .foregroundStyle(DoneColor.textPrimary)
            .tint(DoneColor.actionPrimary)
        panel.contentView = NSHostingView(rootView: root)
        return panel
    }

    /// Au centre de l'écran où se trouve la souris, un peu au-dessus du milieu.
    private func place(_ panel: NSPanel) {
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main else {
            panel.center()
            return
        }
        let visible = screen.visibleFrame
        let size = panel.frame.size
        panel.setFrameOrigin(NSPoint(x: visible.midX - size.width / 2, y: visible.minY + visible.height * 0.6 - size.height / 2))
    }
}

/// Saisie en cours, gardée entre deux ouvertures de la fenêtre.
@Observable
@MainActor
private final class QuickCaptureState {
    var draft = TaskDraft()
    var focusRequest = 0
    /// La fiche complète, au lieu de la ligne.
    var expanded = false
}

private struct QuickCaptureView: View {
    @Bindable var state: QuickCaptureState
    let onClose: () -> Void
    let onResize: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DoneRadius.popover, style: .continuous)
        Group {
            if state.expanded {
                CaptureForm(draft: $state.draft, focusRequest: state.focusRequest, onCancel: onClose, onAdded: { _ in onClose() })
                    .padding(DoneSpace.s24)
            } else {
                QuickCaptureLine(draft: $state.draft, focusRequest: state.focusRequest, onAdded: onClose) {
                    state.expanded = true
                    state.focusRequest += 1
                }
            }
        }
        .frame(width: 560)
        .fixedSize(horizontal: false, vertical: true)
        // Pas de verre : la fenêtre se pose sur n'importe quelle app, et ce qu'on tape doit rester lisible.
        .background(DoneColor.bgCanvas, in: shape)
        .overlay(shape.strokeBorder(DoneColor.borderDefault, lineWidth: 0.5).allowsHitTesting(false))
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { _ in onResize() }
    }
}

/// La saisie en une ligne. La fenêtre est le champ : pas de cadre dans le cadre. Même anatomie que la barre
/// de saisie de Ma journée (icône, texte, ce que Done reconnaît en puces, envoi) ; dessous, la liste, et
/// « Détails… » (⌘ Entrée) pour la fiche complète. « vite » à la fin du titre en fait une express.
private struct QuickCaptureLine: View {
    @Environment(AppModel.self) private var model
    @Binding var draft: TaskDraft
    var focusRequest = 0
    let onAdded: () -> Void
    let onExpand: () -> Void
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: DoneSpace.s4) {
            HStack(spacing: DoneSpace.s12) {
                Image(systemName: "plus")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(DoneColor.textPrimary)
                    .frame(width: 20)
                TextField("Ce que tu as à faire… « vite » à la fin pour une express", text: $draft.title)
                    .textFieldStyle(.plain)
                    .font(.sans(17))
                    .foregroundStyle(DoneColor.textPrimary)
                    .focused($focused)
                    .onSubmit(add)
                    .accessibilityLabel("Nouvelle tâche")
                QuickEntryHint(entry: QuickEntry.parse(draft.title), isInline: true)
                Button(action: add) {
                    Image(systemName: "arrow.up")
                }
                .buttonStyle(DoneSendButtonStyle())
                .disabled(!draft.hasTitle)
                .help("Ajouter et fermer (Entrée)")
            }
            .frame(height: 40)
            HStack(spacing: DoneSpace.s8) {
                ListMenu(projectID: $draft.projectID)
                Spacer(minLength: DoneSpace.s8)
                Button(action: onExpand) {
                    HStack(spacing: DoneSpace.s6) {
                        Text("Détails…")
                        KeyCap(key: "⌘↩")
                    }
                }
                .buttonStyle(DoneButtonStyle(kind: .plain, compact: true))
                .keyboardShortcut(.return, modifiers: .command)
                .help("Saisir la priorité, le type, l'échéance, les notes et les étapes")
            }
            // Sous le texte, pas sous l'icône.
            .padding(.leading, 32)
        }
        .padding(.leading, DoneSpace.s20)
        .padding(.trailing, DoneSpace.s12)
        .padding(.top, DoneSpace.s12)
        .padding(.bottom, DoneSpace.s8)
        .onAppear { focused = true }
        .onChange(of: focusRequest) { focused = true }
    }

    /// Entrée : la tâche part (dans l'Inbox, ou la liste choisie) et la fenêtre se ferme.
    private func add() {
        guard draft.hasTitle, model.addTask(draft.applying(QuickEntry.parse(draft.title))) != nil else { return }
        onAdded()
    }
}

/// Fenêtre sans activation de l'app, qui accepte quand même le clavier.
private final class CapturePanel: NSPanel {
    var onCancel: (() -> Void)?
    var onResignKey: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    /// Échap, quand aucun champ ne l'a pris.
    override func cancelOperation(_ sender: Any?) {
        onCancel?()
    }

    override func resignKey() {
        super.resignKey()
        // Après coup : le menu ou la fenêtre qui prend le clavier est alors connu.
        DispatchQueue.main.async { [weak self] in self?.onResignKey?() }
    }
}
