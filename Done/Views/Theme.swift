import AppKit
import SwiftUI

// MARK: Couleurs

/// Design system Done v8 « macOS natif » : couleurs nommées par rôle, en clair et en sombre.
/// Référence : docs/design/macos/design-system (README.md et tokens.json).
/// Des gris neutres, un bleu pour agir et pour ce qui est choisi, la braise pour le temps de focus et les
/// réussites, le rouge pour un retard. Le code ne cite jamais une couleur par sa valeur : seulement ces rôles.
enum DoneColor {
    // Fonds et surfaces. La fenêtre est un aplat bgCanvas ; les groupes sont en surfaceDefault, sans contour ni ombre.
    static let bgCanvas = dynamic(0xFFFFFF, 0x1C1C1E)
    static let bgSunken = dynamic(0xEBEBEE, 0x38383C)
    static let surfaceDefault = dynamic(0xF5F5F7, 0x2A2A2D)
    static let surfaceHover = dynamic(0xECECEF, 0x343438)
    static let surfaceSelected = dynamic(0xE4E4E7, 0x434348)
    /// Segment choisi du sélecteur, avec shadowControl.
    static let surfaceThumb = dynamic(0xFFFFFF, 0x5F5F64)
    /// Reflet du bord du verre, avant macOS 26 seulement : ensuite, le système le dessine.
    static let glassRim = dynamic(0xFFFFFF, 0xFFFFFF, darkAlpha: 0.34)

    // Bordures : filets et contours discrets ; borderControl pour la case et un champ (3:1).
    static let borderSubtle = dynamic(0xE4E4E7, 0x3B3B3F)
    static let borderDefault = dynamic(0xD4D4D8, 0x4A4A4F)
    static let borderControl = dynamic(0x86868B, 0x85858B)

    // Textes. textSecondary se lit sur bgCanvas et surfaceDefault (4,5:1), pas sur une surface plus foncée.
    static let textPrimary = dynamic(0x1D1D1F, 0xF5F5F7)
    static let textSecondary = dynamic(0x6E6E73, 0xA8A8AE)
    static let textDisabled = dynamic(0xB4B4B9, 0x5F5F64)

    // Agir : le seul bleu plein, le même dans les deux thèmes, aussi l'AccentColor de macOS.
    static let actionPrimary = dynamic(0x1573DD, 0x1573DD)
    static let actionPrimaryHover = dynamic(0x1267C7, 0x1267C7)
    static let actionPrimaryPressed = dynamic(0x0F58AB, 0x0F58AB)
    static let actionOnPrimary = dynamic(0xFFFFFF, 0xFFFFFF)
    static let actionSecondary = dynamic(0xE8E8EC, 0x3C3C40)
    static let actionDisabled = dynamic(0xECECEF, 0x343438)
    static let focusRing = dynamic(0x1573DD, 0x5AA2F0)

    // Bleu en forme (courbe, barre, point) et en texte (lien, écran courant, prochaine heure). En sombre,
    // plus clairs que le bouton : pas de texte blanc sur stateActive.
    static let stateActive = dynamic(0x1573DD, 0x5AA2F0)
    static let stateActiveText = dynamic(0x0F5BB5, 0x91C2F7)
    static let stateActiveTint = dynamic(0xDFEBFA, 0x22344D)

    // Braise : le temps de focus, l'heure courante, l'éclat des réussites. En forme seulement, jamais sur un
    // bouton ni en texte ; pour du texte (« En focus »), accentText.
    static let accent = dynamic(0xFF5924, 0xFF6A3D)
    static let onAccent = dynamic(0x2B0F04, 0x2B0F04)
    static let accentText = dynamic(0xB33A0C, 0xFF9B77)

    // Alerte : une échéance dépassée ou une erreur, toujours avec le triangle ou les mots « En retard ».
    static let stateRisk = dynamic(0xC9242F, 0xFF7B80)
    static let stateRiskText = dynamic(0xC9242F, 0xFF7B80)

    // Calendrier : réunion, travail réservé, passé, créneau libre.
    static let meetingBg = dynamic(0xDCDCE1, 0x48484D)
    static let blockPlanned = dynamic(0xD9E7FA, 0x1C3A5E)
    static let blockPlannedText = dynamic(0x0C4A94, 0xB9D8FB)
    static let stateDone = dynamic(0xE9E9ED, 0x333337)
    static let stateOnDone = dynamic(0x66666B, 0xA8A8AE)
    static let stateBlocked = dynamic(0xE8E8EC, 0x3C3C40)
    static let stateOnBlocked = dynamic(0x1D1D1F, 0xF5F5F7)
    static let stateWaiting = dynamic(0x86868B, 0x85858B)

    // Minuteur : la braise en concentration, le bleu pendant la pause, le gris à l'arrêt.
    static let pomodoroFocus = dynamic(0xFF5924, 0xFF6A3D)
    static let pomodoroBreak = dynamic(0x1573DD, 0x5AA2F0)
    static let pomodoroPaused = dynamic(0x86868B, 0x85858B)
    static let pomodoroTrack = dynamic(0xE8E8ED, 0x3C3C40)

    // Rampe des créneaux dans Stats : de aucun à quatre pomodoros.
    static let chart0 = dynamic(0xE6E6EA, 0x38383C)
    static let chart1 = dynamic(0xD3E4FA, 0x1D3654)
    static let chart2 = dynamic(0x9CC4F4, 0x275690)
    static let chart3 = dynamic(0x5499E8, 0x4488D8)
    static let chart4 = dynamic(0x0F5BB5, 0x8FC3FB)

    // Ombres, noires. shadowGlass et sa part proche : le verre avant macOS 26 (ensuite, le système la
    // fournit). shadowControl : segment choisi, élément qu'on glisse. Le contenu n'en porte pas.
    static let shadowGlass = dynamic(0x000000, 0x000000, lightAlpha: 0.10, darkAlpha: 0.40)
    static let shadowGlassNear = dynamic(0x000000, 0x000000, lightAlpha: 0.06, darkAlpha: 0.20)
    static let shadowControl = dynamic(0x000000, 0x000000, lightAlpha: 0.12, darkAlpha: 0.30)

    static func dynamic(_ light: UInt32, _ dark: UInt32, lightAlpha: CGFloat = 1, darkAlpha: CGFloat = 1) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            let hex = isDark ? dark : light
            return NSColor(
                srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: isDark ? darkAlpha : lightAlpha
            )
        })
    }
}

// MARK: Mesures

/// Espacements : grille de 4, avec 2 et 6 pour les détails.
enum DoneSpace {
    static let s2: CGFloat = 2
    static let s4: CGFloat = 4
    static let s6: CGFloat = 6
    static let s8: CGFloat = 8
    static let s12: CGFloat = 12
    static let s16: CGFloat = 16
    static let s20: CGFloat = 20
    static let s24: CGFloat = 24
    static let s32: CGFloat = 32
    static let s40: CGFloat = 40
    static let s48: CGFloat = 48
    static let s64: CGFloat = 64
}

/// Rayons emboîtés : la fenêtre, la barre latérale dedans, puis les groupes, les lignes et les blocs.
/// Tout ce qui se clique et porte un texte est une pilule.
enum DoneRadius {
    /// Case de la carte des créneaux, tuile numérotée.
    static let xs: CGFloat = 6
    /// Bloc du calendrier, élément de la barre latérale, champ.
    static let sm: CGFloat = 9
    /// Ligne de tâche et ligne choisie.
    static let md: CGFloat = 10
    /// Groupe : toutes les cartes de contenu, les encadrés, les tuiles de note.
    static let lg: CGFloat = 16
    /// Barre latérale : le rayon de la fenêtre (26) moins sa marge (8). Pour mémoire : macOS la dessine.
    static let sidebar: CGFloat = 18
    /// Fiche d'un bloc, résultats de la recherche.
    static let popover: CGFloat = 22
    /// Carte de fin de pomodoro.
    static let sheet: CGFloat = 30
    /// Capsule : boutons, puces, sélecteur, recherche, saisie. Un rayon plus grand que la demi-hauteur
    /// donne une capsule.
    static let pill: CGFloat = 999
    /// Puces sur fond : en capsule.
    static let chip: CGFloat = pill
}

// MARK: Mouvement

/// Mouvement : durées et courbes de tokens.json, avec leurs équivalents SwiftUI. Le mouvement dit d'où
/// vient une chose, ou que c'est fait : ce qui arrive ralentit en se posant, ce qui se déplace ou se
/// dessine accélère puis freine, ce qui se pose rebondit une fois. L'éclat est réservé aux réussites.
/// Rien ne bouge sans action de la personne, sauf le minuteur et l'heure courante. Avec « Réduire les
/// animations », il ne reste que des fondus : chaque vue lit `accessibilityReduceMotion` et passe par
/// `DoneMotion.motion(_:reduced:)`, ou ne bouge pas.
enum DoneMotion {
    // Durées, en secondes.
    /// Appui : le bouton se tasse.
    static let instant: Double = 0.09
    /// Survol, couleur d'état, ligne choisie, fiche qui se ferme.
    static let fast: Double = 0.16
    /// Case cochée, titre barré, sélecteur, chiffre qui change.
    static let base: Double = 0.26
    /// Verre qui arrive, barre latérale, changement de contenu, tâche calée.
    static let slow: Double = 0.42
    /// Segment choisi : le temps de s'étirer et de revenir, pendant qu'il glisse.
    static let stretch: Double = 0.3
    /// Courbe qui se découvre de gauche à droite.
    static let drawing: Double = 0.7
    /// Anneau qui se ferme et éclat des réussites.
    static let celebrate: Double = 0.9

    // Animations.
    /// ease-out, dur-instant : l'appui.
    static let press = Animation.easeOut(duration: instant)
    /// ease-out, dur-fast : survol, coche, couleur d'état.
    static let hover = Animation.easeOut(duration: fast)
    /// ease-out, dur-base : une puce, un encadré ou un chiffre qui arrive.
    static let appear = Animation.easeOut(duration: base)
    /// ease-out, dur-slow : le contenu qui change, la barre latérale, l'anneau qui passe en gris.
    static let arrive = Animation.smooth(duration: slow)
    /// ease-in-out, dur-base : ce qui se déplace (segment choisi, section qui se replie, titre barré).
    static let move = Animation.easeInOut(duration: base)
    /// ease-in-out, dur-slow : une ligne qui change de liste.
    static let travel = Animation.easeInOut(duration: slow)
    /// ease-spring, dur-base : la case cochée.
    static let pop = Animation.spring(response: 0.3, dampingFraction: 0.55)
    /// ease-spring, dur-slow : ce qui se pose (verre qui s'ouvre, tâche calée, puces reconnues, compteur de l'Inbox).
    static let settle = Animation.spring(response: 0.42, dampingFraction: 0.6)
    /// ease-in-out, dur-draw : une courbe qui se dessine.
    static let draw = Animation.easeInOut(duration: drawing)
    /// ease-out, dur-celebrate : l'anneau qui démarre ou se ferme.
    static let close = Animation.smooth(duration: celebrate)
    /// ease-out, dur-celebrate : l'éclat des réussites.
    static let burst = Animation.easeOut(duration: celebrate)
    /// Ce qui reste d'un mouvement avec « Réduire les animations » : un fondu court.
    static let fade = Animation.easeOut(duration: fast)
    /// ease-out, dur-base : le fondu léger quand on change d'écran (un fondu, gardé avec « Réduire les animations »).
    static let screen = Animation.easeOut(duration: base)

    /// L'anneau du minuteur glisse d'une seconde à l'autre.
    static let tick = Animation.linear(duration: 1)

    /// L'animation demandée, ou un simple fondu si la personne a choisi de réduire les animations.
    static func motion(_ animation: Animation, reduced: Bool) -> Animation {
        reduced ? fade : animation
    }
}

/// Appui : la cible se tasse en dur-instant, à 0,95 pour tous les boutons. Rien avec « Réduire les animations ».
private struct PressEffect: ViewModifier {
    let isPressed: Bool
    let scale: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .scaleEffect(isPressed && !reduceMotion ? scale : 1)
            .animation(DoneMotion.press, value: isPressed)
    }
}

/// Arrivée à l'apparition : fondu, et pour un contenu qui change une montée de 8 (d-rise). Une seule fois.
/// Avec « Réduire les animations », le fondu seul.
private struct ArriveEffect: ViewModifier {
    let rise: CGFloat
    let scale: CGFloat
    let animation: Animation
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let moving = !shown && !reduceMotion && rise > 0
        content
            .opacity(shown ? 1 : 0)
            .offset(y: moving ? rise : 0)
            .scaleEffect(moving ? scale : 1)
            .onAppear {
                withAnimation(DoneMotion.motion(animation, reduced: reduceMotion)) { shown = true }
            }
    }
}

extension View {
    /// La vue se tasse tant qu'elle est appuyée.
    func donePress(_ isPressed: Bool, scale: CGFloat = 0.95) -> some View {
        modifier(PressEffect(isPressed: isPressed, scale: scale))
    }

    /// La vue arrive en fondu à son apparition ; avec `rise`, elle monte aussi de cette hauteur, en partant
    /// un peu plus petite (`scale`).
    func doneArrive(rise: CGFloat = 0, scale: CGFloat = 0.98, animation: Animation = DoneMotion.arrive) -> some View {
        modifier(ArriveEffect(rise: rise, scale: scale, animation: animation))
    }
}

/// Bouton sans habillage qui se tasse à l'appui : la case à cocher.
struct DonePressStyle: ButtonStyle {
    var scale: CGFloat = 0.95

    func makeBody(configuration: Configuration) -> some View {
        configuration.label.donePress(configuration.isPressed, scale: scale)
    }
}

/// Coche du design system, sur un carré de 12 : « M2.2 6.4 l2.4 2.4 5.2-5.6 ». Se trace avec `.trim`.
struct CheckMarkShape: Shape {
    func path(in rect: CGRect) -> Path {
        let x = rect.width / 12
        let y = rect.height / 12
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + 2.2 * x, y: rect.minY + 6.4 * y))
        path.addLine(to: CGPoint(x: rect.minX + 4.6 * x, y: rect.minY + 8.8 * y))
        path.addLine(to: CGPoint(x: rect.minX + 9.8 * x, y: rect.minY + 3.2 * y))
        return path
    }
}

/// Éclat des réussites : huit pétales braise, un sur deux plus clair, qui partent du centre puis s'effacent,
/// une fois chaque fois que `count` augmente. À poser en fond ou en surimpression, centré : il ne
/// prend pas de place. Rien avec « Réduire les animations ».
struct SunBurst: View {
    /// Augmente d'un à chaque réussite.
    let count: Int
    /// Distance parcourue par les pétales : 24 depuis une case, 84 depuis l'anneau de fin.
    var distance: CGFloat = 24
    /// Taille des pétales : 1 pour une case ou un anneau, moins pour une icône.
    var scale: CGFloat = 1
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        SunBurstFrame(progress: Double(count), distance: distance, scale: scale)
            .animation(reduceMotion ? nil : DoneMotion.burst, value: count)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Une image de l'éclat. `progress` avance d'un entier par éclat ; sa partie décimale est l'avancée,
/// et un nombre entier, l'éclat au repos, invisible.
private struct SunBurstFrame: View, Animatable {
    var progress: Double
    let distance: CGFloat
    let scale: CGFloat

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let t = progress - progress.rounded(.down)
        // Les pétales sortent d'un quart de leur trajet, puis s'effacent sur la fin (d-petal).
        let petalOpacity: Double = t == 0 ? 0 : (t < 0.6 ? 1 : (1 - t) / 0.4)
        // De 0,25 à 1 : la taille d'un pétale et la part du trajet parcourue.
        let spread = CGFloat(0.25 + 0.75 * t)
        ZStack {
            ForEach(0..<8, id: \.self) { index in
                Capsule()
                    .fill(DoneColor.accent.opacity(index.isMultiple(of: 2) ? 1 : 0.62))
                    .frame(width: 5 * scale, height: 10 * scale)
                    .scaleEffect(spread)
                    .offset(y: -distance * spread)
                    .rotationEffect(.degrees(Double(index) * 45))
                    .opacity(petalOpacity)
            }
        }
        .frame(width: 0, height: 0)
    }
}

// MARK: Typographie

/// Échelle typographique : une seule famille, la police du système (SF Pro). SF Pro Text et SF Pro Display
/// se choisissent seules selon la taille, avec leur interlettrage. La hiérarchie vient de la graisse et de
/// la taille. Pas d'italique, pas de serif, pas de capitales espacées ; les nombres ont une chasse fixe.
enum DoneTextStyle {
    /// 30/36 Bold, grand titre d'un écran et prochaine action. Une seule chose forte par écran.
    case displayXL
    /// 28/34 Bold, titre d'une note ouverte.
    case displayL
    /// 17/22 Bold, titre d'une fiche, d'une feuille ou du panneau de détail.
    case displayM
    /// 15/20 Semibold, titre d'un groupe.
    case title
    /// 13/18, texte courant, la taille standard de macOS.
    case body
    /// 13/18 Medium, titre d'une tâche ou d'une note dans une liste.
    case bodyStrong
    /// 15/20, phrase sous un grand titre, en textSecondary.
    case callout
    /// 15/23, corps d'une note ouverte.
    case noteBody
    /// 12/16, métadonnées sous un titre de ligne.
    case caption
    /// 12/16 Semibold, en-tête de colonne et intertitre de liste, en textSecondary.
    case label
    /// 11/14, heures d'une grille, graduations d'une courbe. Rien de plus petit.
    case micro
    /// 38/44 Light, minuteur.
    case numericXL
    /// 22/28 Semibold, chiffres clés de Ma journée et de Stats.
    case numericL
    /// 13/18 Medium, heure ou date en bout de ligne.
    case numericM
    /// 12/16, horaires d'un bloc, compteurs.
    case numericS

    var size: CGFloat {
        switch self {
        case .displayXL: 30
        case .displayL: 28
        case .displayM: 17
        case .title, .callout, .noteBody: 15
        case .body, .bodyStrong, .numericM: 13
        case .caption, .label, .numericS: 12
        case .micro: 11
        case .numericXL: 38
        case .numericL: 22
        }
    }

    var lineHeight: CGFloat {
        switch self {
        case .displayXL: 36
        case .displayL: 34
        case .displayM: 22
        case .title, .callout: 20
        case .noteBody: 23
        case .body, .bodyStrong, .numericM: 18
        case .caption, .label, .numericS: 16
        case .micro: 14
        case .numericXL: 44
        case .numericL: 28
        }
    }

    var weight: Font.Weight {
        switch self {
        case .displayXL, .displayL, .displayM: .bold
        case .title, .label, .numericL: .semibold
        case .bodyStrong, .numericM: .medium
        case .body, .callout, .noteBody, .caption, .micro, .numericS: .regular
        case .numericXL: .light
        }
    }

    var isNumeric: Bool {
        switch self {
        case .numericXL, .numericL, .numericM, .numericS: true
        default: false
        }
    }

    /// `monospacedDigit` sur les styles numériques : les colonnes et le minuteur ne bougent pas en largeur.
    var font: Font {
        let font = Font.system(size: size, weight: weight)
        return isNumeric ? font.monospacedDigit() : font
    }
}

extension Font {
    static func done(_ style: DoneTextStyle) -> Font { style.font }

    /// La police du système hors échelle : boutons, puces, blocs. Ajouter `.monospacedDigit()` pour un nombre.
    static func sans(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight)
    }
}

extension View {
    /// Style de texte du design system : police et interlignage. SF Pro occupe environ 1,2 fois sa taille.
    func doneText(_ style: DoneTextStyle) -> some View {
        font(style.font)
            .lineSpacing(max(0, style.lineHeight - style.size * 1.2))
    }
}

/// Chiffres du minuteur : numeric.xl par défaut.
struct TimerText: View {
    let text: String
    var style: DoneTextStyle = .numericXL
    var color: Color = DoneColor.textPrimary

    var body: some View {
        Text(text)
            .doneText(style)
            .foregroundStyle(color)
            .lineLimit(1)
    }
}

/// Étiquette de section (style label), en casse normale : « Candidates », « Ensuite ».
struct Eyebrow: View {
    let text: String
    var color: Color = DoneColor.textSecondary

    var body: some View {
        Text(text)
            .doneText(.label)
            .foregroundStyle(color)
    }
}

// MARK: Surfaces

extension View {
    /// Groupe : l'aplat gris qui porte le contenu, rayon lg. Sans contour, sans ombre, jamais en verre. Un
    /// groupe se pose sur bgCanvas, pas dans un autre groupe.
    func doneCard(radius: CGFloat = DoneRadius.lg) -> some View {
        background(DoneColor.surfaceDefault, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }

    /// Verre, pour la navigation et ce qui flotte sur le contenu : recherche, saisie, fiche, fin de
    /// pomodoro. Depuis macOS 26, le système dessine la teinte, le reflet et l'ombre ; avant, un matériau
    /// avec un reflet et l'ombre du verre. Jamais sur une carte de contenu, jamais du verre sur du verre.
    @ViewBuilder
    func doneGlass<S: InsettableShape>(in shape: S) -> some View {
        if #available(macOS 26.0, *) {
            glassEffect(.regular, in: shape)
        } else {
            background(.regularMaterial, in: shape)
                .overlay(shape.strokeBorder(DoneColor.glassRim, lineWidth: 0.5).allowsHitTesting(false))
                .shadow(color: DoneColor.shadowGlass, radius: 11, y: 6)
                .shadow(color: DoneColor.shadowGlassNear, radius: 1.5, y: 1)
        }
    }

    /// Carte de verre qui flotte sur l'écran : fin de pomodoro (rayon sheet), résultats de la recherche (popover).
    func doneRaised(radius: CGFloat = DoneRadius.sheet) -> some View {
        doneGlass(in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }

    /// Champ de saisie : hauteur 32, rayon sm, marge 10, fond bgCanvas, contour borderControl ; au focus,
    /// un contour focusRing de 3 qui déborde un peu.
    func doneField(focused: Bool, height: CGFloat? = 32) -> some View {
        let shape = RoundedRectangle(cornerRadius: DoneRadius.sm, style: .continuous)
        return textFieldStyle(.plain)
            .font(.done(.body))
            .foregroundStyle(DoneColor.textPrimary)
            .padding(.horizontal, 10)
            .frame(height: height)
            .background(DoneColor.bgCanvas, in: shape)
            .overlay {
                if focused {
                    shape.inset(by: -2).strokeBorder(DoneColor.focusRing, lineWidth: 3)
                } else {
                    shape.strokeBorder(DoneColor.borderControl, lineWidth: 1)
                }
            }
    }
}

/// Trait de séparation (border.hairline).
struct Hairline: View {
    var body: some View {
        Rectangle()
            .fill(DoneColor.borderSubtle)
            .frame(height: 1)
    }
}

// MARK: Boutons

/// Boutons, en pilule et sans contour : hauteur 36 (compact 28), marge 16 (compact 12). Texte 14 Semibold
/// en principal, 14 Medium sinon, 12 Medium en compact. Un seul principal par écran.
struct DoneButtonStyle: ButtonStyle {
    enum Kind {
        /// actionPrimary : le seul bleu plein, l'action qui fait avancer l'écran.
        case primary
        /// actionSecondary, en gris : tout le reste.
        case secondary
        /// Texte seul, discret : annuler, ou une action de second rang.
        case plain
    }

    var kind: Kind = .secondary
    var fullWidth = false
    /// 28 de haut, dans une ligne ou à côté d'un titre.
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        DoneButtonBody(configuration: configuration, kind: kind, fullWidth: fullWidth, compact: compact)
    }
}

private struct DoneButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let kind: DoneButtonStyle.Kind
    let fullWidth: Bool
    let compact: Bool

    @Environment(\.isEnabled) private var isEnabled
    @State private var hovered = false

    var body: some View {
        let shape = Capsule(style: .continuous)
        configuration.label
            .font(.sans(compact ? 12 : 14, kind == .primary ? .semibold : .medium))
            .lineLimit(1)
            .foregroundStyle(foreground)
            .padding(.horizontal, kind == .plain ? 10 : (compact ? 12 : 16))
            .frame(height: compact ? 28 : 36)
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .background(background, in: shape)
            .contentShape(shape)
            .donePress(configuration.isPressed)
            .animation(DoneMotion.hover, value: hovered)
            .onHover { hovered = $0 }
    }

    private var background: Color {
        let isActive = configuration.isPressed || hovered
        switch kind {
        case .primary:
            guard isEnabled else { return DoneColor.actionDisabled }
            if configuration.isPressed { return DoneColor.actionPrimaryPressed }
            return hovered ? DoneColor.actionPrimaryHover : DoneColor.actionPrimary
        case .secondary:
            guard isEnabled else { return DoneColor.actionDisabled }
            return isActive ? DoneColor.surfaceSelected : DoneColor.actionSecondary
        case .plain:
            return isEnabled && isActive ? DoneColor.surfaceHover : .clear
        }
    }

    private var foreground: Color {
        guard isEnabled else { return DoneColor.textDisabled }
        switch kind {
        case .primary: return DoneColor.actionOnPrimary
        case .secondary: return DoneColor.textPrimary
        case .plain: return hovered ? DoneColor.textPrimary : DoneColor.textSecondary
        }
    }
}

/// Bouton rond qui ne porte qu'une icône, sur actionSecondary : 36, icône de 15 ; dans une ligne
/// (`compact`), 28 et 12 ; nu (`bare`), sans fond au repos, dans la barre latérale. Toujours avec une aide
/// au survol qui dit ce qu'il fait. Dans la barre d'outils, un simple `Button` : macOS dessine le verre.
struct DoneIconButtonStyle: ButtonStyle {
    var compact = false
    var bare = false

    func makeBody(configuration: Configuration) -> some View {
        DoneIconButtonBody(configuration: configuration, compact: compact, bare: bare)
    }
}

private struct DoneIconButtonBody: View {
    let configuration: ButtonStyleConfiguration
    let compact: Bool
    let bare: Bool
    @Environment(\.isEnabled) private var isEnabled
    @State private var hovered = false

    var body: some View {
        let side: CGFloat = compact ? 28 : 36
        configuration.label
            .font(.system(size: compact ? 12 : 15, weight: .medium))
            .foregroundStyle(isEnabled ? DoneColor.textPrimary : DoneColor.textDisabled)
            .frame(width: side, height: side)
            .background(background, in: Circle())
            .contentShape(Circle())
            .donePress(configuration.isPressed)
            .animation(DoneMotion.hover, value: hovered)
            .onHover { hovered = $0 }
    }

    private var background: Color {
        let active = hovered || configuration.isPressed
        if bare { return isEnabled && active ? DoneColor.surfaceHover : .clear }
        guard isEnabled else { return DoneColor.actionDisabled }
        return active ? DoneColor.surfaceSelected : DoneColor.actionSecondary
    }
}

/// Bouton d'envoi d'une saisie : rond, 34 dans une barre de 48, 28 dans le champ de 40 de la barre de menus.
/// Gris tant que le champ est vide, actionPrimary dès qu'il y a un texte.
struct DoneSendButtonStyle: ButtonStyle {
    var side: CGFloat = 34
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: side * 0.44, weight: .semibold))
            .foregroundStyle(isEnabled ? DoneColor.actionOnPrimary : DoneColor.textPrimary)
            .frame(width: side, height: side)
            .background(
                isEnabled ? (configuration.isPressed ? DoneColor.actionPrimaryPressed : DoneColor.actionPrimary) : DoneColor.actionSecondary,
                in: Circle()
            )
            .contentShape(Circle())
            .donePress(configuration.isPressed)
            .animation(DoneMotion.hover, value: isEnabled)
    }
}

/// Stepper des réglages : « − » et « + » dans une même pilule de 28, 36 de large chacun, avec un trait
/// borderDefault entre les deux. La valeur est à gauche, posée par l'appelant.
struct DoneStepper: View {
    @Binding var value: Int
    let range: ClosedRange<Int>
    var step = 1

    var body: some View {
        HStack(spacing: 0) {
            half("minus", label: "Diminuer", isOff: value <= range.lowerBound) {
                value = max(range.lowerBound, value - step)
            }
            Rectangle()
                .fill(DoneColor.borderDefault)
                .frame(width: 1, height: 16)
            half("plus", label: "Augmenter", isOff: value >= range.upperBound) {
                value = min(range.upperBound, value + step)
            }
        }
        .background(DoneColor.actionSecondary, in: Capsule(style: .continuous))
        .fixedSize()
    }

    private func half(_ symbol: String, label: String, isOff: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(isOff ? DoneColor.textDisabled : DoneColor.textPrimary)
                .frame(width: 36, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(DonePressStyle())
        .disabled(isOff)
        .accessibilityLabel(label)
    }
}

/// Choix exclusif : piste bgSunken en pilule, marge 2, segments de 26 à largeurs égales. Le segment choisi
/// (surfaceThumb, shadowControl) glisse vers la nouvelle option et s'étire un peu en route. Avec « Réduire
/// les animations », il change de place sans glisser.
struct DoneSegmented<Value: Hashable>: View {
    @Binding var selection: Value
    let options: [(value: Value, title: String)]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let chosen = options.firstIndex { $0.value == selection }
        EqualWidthLayout {
            ForEach(options.indices, id: \.self) { index in
                segment(options[index].title, isOn: index == chosen) { selection = options[index].value }
            }
        }
        .background(alignment: .topLeading) {
            if let chosen {
                thumb(at: chosen)
            }
        }
        .padding(2)
        .background(DoneColor.bgSunken, in: Capsule(style: .continuous))
        .fixedSize()
    }

    private func segment(_ title: String, isOn: Bool, choose: @escaping () -> Void) -> some View {
        Button(action: choose) {
            // Le libellé en Semibold réserve sa place : la largeur ne bouge pas quand le choix change.
            Text(title)
                .font(.sans(13, .semibold))
                .hidden()
                .overlay {
                    Text(title)
                        .font(.sans(13, isOn ? .semibold : .regular))
                        .foregroundStyle(DoneColor.textPrimary)
                }
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, DoneSpace.s12)
                .frame(maxWidth: .infinity, minHeight: 26, maxHeight: 26)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    private func thumb(at index: Int) -> some View {
        GeometryReader { proxy in
            let width = proxy.size.width / CGFloat(max(options.count, 1))
            Capsule(style: .continuous)
                .fill(DoneColor.surfaceThumb)
                .shadow(color: DoneColor.shadowControl, radius: 3, y: 2)
                .keyframeAnimator(initialValue: MotionPulse(), trigger: reduceMotion ? 0 : index) { content, stretch in
                    content.scaleEffect(x: 1 + 0.12 * stretch.amount, y: 1 - 0.08 * stretch.amount)
                } keyframes: { _ in
                    KeyframeTrack(\.amount) {
                        CubicKeyframe(1, duration: DoneMotion.stretch * 0.4)
                        CubicKeyframe(0, duration: DoneMotion.stretch * 0.6)
                    }
                }
                .frame(width: width, height: proxy.size.height)
                .offset(x: width * CGFloat(index))
                .animation(reduceMotion ? nil : DoneMotion.move, value: index)
        }
        .accessibilityHidden(true)
    }
}

/// Un mouvement qui part et revient : 0 au repos, 1 au plus fort. Le segment choisi qui s'étire en
/// glissant, le compteur de l'Inbox qui saute.
private struct MotionPulse {
    var amount: CGFloat = 0
}

/// Des vues côte à côte, toutes de la largeur de la plus large (48 au moins).
private struct EqualWidthLayout: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(.unspecified) }
        let width = max(sizes.map(\.width).max() ?? 0, 48)
        return CGSize(width: width * CGFloat(subviews.count), height: sizes.map(\.height).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let width = bounds.width / CGFloat(max(subviews.count, 1))
        for (index, subview) in subviews.enumerated() {
            subview.place(
                at: CGPoint(x: bounds.minX + width * CGFloat(index), y: bounds.minY),
                proposal: ProposedViewSize(width: width, height: bounds.height)
            )
        }
    }
}

// MARK: Lignes

/// État d'une ligne de liste : son fond, et les couleurs de ce qu'elle contient. Posé par `doneRow`, lu
/// par les titres, les puces et les cases dans l'environnement (`\.rowState`).
enum RowState {
    case rest
    /// surfaceHover ; les métadonnées passent en textPrimary, textSecondary ne s'y lisant pas assez.
    case hovered
    /// Ligne choisie au clavier : plein actionPrimary, tout le texte en actionOnPrimary.
    case selected

    init(hovered: Bool, selected: Bool = false) {
        self = selected ? .selected : (hovered ? .hovered : .rest)
    }

    var fill: Color {
        switch self {
        case .rest: .clear
        case .hovered: DoneColor.surfaceHover
        case .selected: DoneColor.actionPrimary
        }
    }

    /// Titre de la ligne.
    var primary: Color { color(DoneColor.textPrimary) }

    /// Métadonnées de la ligne.
    var secondary: Color {
        switch self {
        case .rest: DoneColor.textSecondary
        case .hovered: DoneColor.textPrimary
        case .selected: DoneColor.actionOnPrimary
        }
    }

    /// Une couleur qui porte un sens (retard), sauf sur la ligne choisie, où tout est en actionOnPrimary.
    func color(_ color: Color) -> Color {
        self == .selected ? DoneColor.actionOnPrimary : color
    }
}

private struct RowStateKey: EnvironmentKey {
    static let defaultValue = RowState.rest
}

extension EnvironmentValues {
    var rowState: RowState {
        get { self[RowStateKey.self] }
        set { self[RowStateKey.self] = newValue }
    }
}

extension View {
    /// Fond d'une ligne de liste, rayon md, et son état pour ce qu'elle contient. Le fond change en dur-fast.
    func doneRow(_ state: RowState) -> some View {
        environment(\.rowState, state)
            .background {
                RoundedRectangle(cornerRadius: DoneRadius.md, style: .continuous)
                    .fill(state.fill)
                    .animation(DoneMotion.hover, value: state)
            }
    }
}

// MARK: Tâches

/// Case à cocher ronde de 20, contour 1,5 en borderControl, sans fond ; cochée, plein actionPrimary et
/// coche actionOnPrimary. Au moment où l'on coche, la case se tasse et rebondit pendant que la coche se
/// trace ; dans une ligne de tâche (`bursts`), huit pétales partent aussi. Rouvrir ne rejoue rien. Avec
/// « Réduire les animations », la case change en fondu. On clique dans une zone de 36.
struct TaskCheckbox: View {
    let isDone: Bool
    /// Ligne de tâche : l'éclat accompagne la coche.
    var bursts = false
    /// 20 dans une ligne de tâche ; plus petite dans le texte d'une note, où la zone de clic se resserre.
    var size: CGFloat = 20
    /// Le titre de la tâche, pour VoiceOver : « Cocher Relire trois fiches produit ».
    var title: String?
    let action: () -> Void

    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.rowState) private var rowState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Augmente à chaque coche faite ici : rejoue le rebond, le tracé et l'éclat.
    @State private var celebrations = 0

    var body: some View {
        let verb = isDone ? "Rouvrir" : "Cocher"
        Button {
            // Seule une coche faite ici se fête : une case qui arrive déjà cochée ne bouge pas.
            if !isDone, !reduceMotion { celebrations += 1 }
            action()
        } label: {
            CheckboxFace(progress: Double(celebrations), isDone: isDone, isEnabled: isEnabled, isSelected: rowState == .selected, size: size)
                .animation(.linear(duration: DoneMotion.base), value: celebrations)
                .animation(DoneMotion.motion(DoneMotion.hover, reduced: reduceMotion), value: isDone)
                .frame(width: size, height: size)
                .contentShape(Rectangle().inset(by: size < 20 ? -2 : -8))
        }
        .buttonStyle(DonePressStyle())
        .background {
            if bursts {
                SunBurst(count: celebrations)
            }
        }
        .help(verb)
        .accessibilityLabel(title.map { "\(verb) \($0)" } ?? verb)
    }
}

/// Une image de la case. `progress` avance d'un entier par coche fêtée ; sa partie décimale est
/// l'avancée du rebond (de 0,7 à 1, en dépassant un peu) et du tracé de la coche, en même temps.
private struct CheckboxFace: View, Animatable {
    var progress: Double
    let isDone: Bool
    let isEnabled: Bool
    /// Sur la ligne choisie, en bleu : contour blanc, et la coche en bleu sur blanc.
    let isSelected: Bool
    let size: CGFloat

    var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let t = progress - progress.rounded(.down)
        let celebrating = isDone && t > 0
        Circle()
            .fill(fill)
            .overlay {
                if !isDone {
                    Circle().strokeBorder(outline, lineWidth: 1.5)
                }
            }
            .overlay {
                if isDone {
                    CheckMarkShape()
                        .trim(from: 0, to: celebrating ? Self.drawn(t) : 1)
                        .stroke(
                            isSelected ? DoneColor.actionPrimary : DoneColor.actionOnPrimary,
                            style: StrokeStyle(lineWidth: size * 0.09, lineCap: .round, lineJoin: .round)
                        )
                        .frame(width: size * 0.55, height: size * 0.55)
                }
            }
            .scaleEffect(celebrating ? Self.scale(t) : 1)
    }

    private var fill: Color {
        if isDone { return isSelected ? DoneColor.actionOnPrimary : DoneColor.actionPrimary }
        return isEnabled ? .clear : DoneColor.actionDisabled
    }

    private var outline: Color {
        guard isEnabled else { return DoneColor.borderSubtle }
        return isSelected ? DoneColor.actionOnPrimary : DoneColor.borderControl
    }

    /// Rebond d-pop : de 0,7 à 1 sur la courbe ease-spring (0.34, 1.56, 0.64, 1).
    private static func scale(_ t: Double) -> CGFloat {
        let back = t - 1
        let eased = 1 + 2.70158 * back * back * back + 1.70158 * back * back
        return CGFloat(0.7 + 0.3 * eased)
    }

    /// Part de la coche tracée, sur la même durée, en ease-in-out.
    private static func drawn(_ t: Double) -> CGFloat {
        CGFloat(t * t * (3 - 2 * t))
    }
}

/// État d'une tâche : une icône et un mot, 12 Semibold, sans fond ni contour. L'icône double toujours la
/// couleur. Sur la ligne choisie, tout passe en actionOnPrimary.
struct StateChip: View {
    enum Kind {
        /// Dans le plan du jour : soleil.
        case inPlan
        /// Ne peut pas avancer : interdit, en textPrimary.
        case blocked
        /// Faite : coche.
        case done
    }

    let kind: Kind
    let title: String
    @Environment(\.rowState) private var rowState

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
            Text(title)
        }
        .font(.sans(12, .semibold))
        .foregroundStyle(kind == .blocked ? rowState.primary : rowState.secondary)
        .frame(height: 22)
        .fixedSize()
    }

    private var symbol: String {
        switch kind {
        case .inPlan: "sun.max"
        case .blocked: "nosign"
        case .done: "checkmark"
        }
    }
}

/// Date, durée ou type : du texte de 12, chiffres à chasse fixe, avec une icône quand le contexte ne suffit
/// pas. Une échéance dépassée passe en stateRiskText, avec le triangle ; l'heure de la prochaine tâche
/// (`isActive`), en stateActiveText.
struct InfoChip: View {
    var symbol: String?
    let text: String
    var isAlert = false
    var isActive = false
    @Environment(\.rowState) private var rowState

    var body: some View {
        HStack(spacing: 5) {
            if let symbol = isAlert ? "exclamationmark.triangle" : symbol {
                Image(systemName: symbol)
                    .font(.system(size: 11, weight: .regular))
            }
            Text(text)
        }
        .font(.done(.numericS))
        .foregroundStyle(color)
        .frame(height: 22)
        .fixedSize()
    }

    private var color: Color {
        if isAlert { return rowState.color(DoneColor.stateRiskText) }
        return isActive ? rowState.color(DoneColor.stateActiveText) : rowState.secondary
    }
}

/// Étiquette : icône et nom, en texte, comme les dates et les durées.
struct TagChip: View {
    let name: String
    @Environment(\.rowState) private var rowState

    var body: some View {
        HStack(spacing: DoneSpace.s4) {
            Image(systemName: "tag")
                .font(.system(size: 10, weight: .regular))
            Text(name)
                .lineLimit(1)
        }
        .doneText(.caption)
        .foregroundStyle(rowState.secondary)
        .fixedSize()
    }
}

/// Le type d'une note sur sa carte, en pilule à contour : texte et contour de la même couleur, fond
/// transparent ; 22 de haut, marge 10, 12 Semibold. Part à l'étape 7, avec les cartes de note.
struct TagPill: View {
    let title: String
    /// Couleur du texte et du contour. Pas de couleur par type de note.
    var color: Color = DoneColor.textSecondary

    var body: some View {
        Text(title)
            .font(.sans(12, .semibold))
            .foregroundStyle(color)
            .lineLimit(1)
            .padding(.horizontal, 10)
            .frame(height: 22)
            .overlay(Capsule(style: .continuous).strokeBorder(color, lineWidth: 1))
            .fixedSize()
    }
}

/// Priorité, « P1 » à « P3 », en texte simple : l'ordre de la liste dit déjà ce qui presse. Rien pour P4,
/// la priorité de départ.
struct PriorityChip: View {
    let priority: Int
    @Environment(\.rowState) private var rowState

    var body: some View {
        if priority <= 3 {
            Text("P\(priority)")
                .font(.done(.numericS))
                .foregroundStyle(rowState.secondary)
                .fixedSize()
                .help("Priorité \(priority)")
        }
    }
}

/// Ce que Done a compris pendant la saisie : la seule puce sur teinte, en pilule de 24.
struct FoundChip: View {
    let symbol: String
    let text: String

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.system(size: 11, weight: .semibold))
            Text(text)
                .lineLimit(1)
        }
        .font(.sans(12, .semibold).monospacedDigit())
        .foregroundStyle(DoneColor.stateActiveText)
        .padding(.horizontal, 10)
        .frame(height: 24)
        .background(DoneColor.stateActiveTint, in: Capsule(style: .continuous))
        .fixedSize()
    }
}

// MARK: Raccourcis

/// Touche de raccourci : texte seul, 12, de la couleur du texte qui
/// l'entoure. Montre un raccourci sans prendre la parole.
struct KeyCap: View {
    let key: String

    var body: some View {
        Text(key)
            .font(.done(.numericS))
            .fixedSize()
    }
}

/// Un raccourci et ce qu'il fait : les touches, puis le verbe en caption, le tout en texte secondaire.
struct ShortcutHint: View {
    let keys: [String]
    let label: String

    var body: some View {
        HStack(spacing: DoneSpace.s2) {
            ForEach(Array(keys.enumerated()), id: \.offset) { _, key in
                KeyCap(key: key)
            }
            Text(label)
                .doneText(.caption)
                .padding(.leading, DoneSpace.s4)
        }
        .foregroundStyle(DoneColor.textSecondary)
        .accessibilityElement(children: .combine)
    }
}

/// Les raccourcis d'une liste de tâches, au bas de la liste.
struct ListShortcutHints: View {
    /// ⌘↑ ⌘↓ pour déplacer : dans une liste rangée à la main, pas sur Aujourd'hui.
    var canMove = true

    var body: some View {
        HStack(spacing: DoneSpace.s16) {
            ShortcutHint(keys: ["↑", "↓"], label: "Choisir")
            ShortcutHint(keys: ["Espace"], label: "Cocher")
            ShortcutHint(keys: ["↩"], label: "Ouvrir")
            if canMove {
                ShortcutHint(keys: ["⌘", "↑", "↓"], label: "Déplacer")
            }
        }
        .help("Raccourcis de la liste, quand elle a le focus : Tab depuis le champ d'ajout, Échap pour y revenir")
    }
}

// MARK: Navigation

/// Élément de la barre latérale : 32 de haut, rayon sm, marge 10, icône de 18, compteur à droite. Choisi :
/// surfaceSelected, icône et nom en stateActiveText, Semibold. Un projet qui a des sous-projets porte un
/// chevron pour les replier. La liste du système ne suffit pas : elle remplirait la ligne choisie de bleu,
/// réservé au bouton principal.
struct NavItem: View {
    let title: String
    /// SF Symbol.
    let symbol: String
    var counter: String?
    /// Augmente d'un quand une tâche entre dans la liste : le compteur de l'Inbox saute.
    var popCount = 0
    /// Augmente d'un quand le plan du jour est bouclé : l'icône de Ma journée fait un éclat.
    var burstCount = 0
    let isSelected: Bool
    var isDropTarget = false
    /// `nil` sans sous-éléments ; sinon, vrai quand ils sont dépliés.
    var isExpanded: Bool?
    var onToggle: () -> Void = {}
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovered = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: DoneRadius.sm, style: .continuous)
        Button(action: action) {
            HStack(spacing: 9) {
                Image(systemName: symbol)
                    .font(.system(size: 14, weight: isSelected ? .semibold : .regular))
                    .frame(width: 18, height: 18)
                    .background {
                        SunBurst(count: burstCount, distance: 16, scale: 0.55)
                    }
                Text(title)
                    .font(isSelected ? .sans(13, .semibold) : .done(.body))
                    .lineLimit(1)
                Spacer(minLength: DoneSpace.s4)
                if let counter {
                    counterView(counter)
                }
                if let isExpanded {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(DoneColor.textSecondary)
                        .frame(width: 14, height: 24)
                        .contentShape(Rectangle())
                        // Le chevron replie sans ouvrir la liste.
                        .highPriorityGesture(TapGesture().onEnded { onToggle() })
                        .help(isExpanded ? "Replier les sous-projets" : "Déplier les sous-projets")
                }
            }
            .foregroundStyle(isSelected ? DoneColor.stateActiveText : DoneColor.textPrimary)
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(isSelected ? DoneColor.surfaceSelected : (hovered ? DoneColor.surfaceHover : Color.clear), in: shape)
            .overlay(shape.strokeBorder(DoneColor.focusRing, lineWidth: isDropTarget ? 2 : 0))
            .contentShape(shape)
            .animation(DoneMotion.hover, value: hovered)
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func counterView(_ text: String) -> some View {
        Text(text)
            .font(.done(.numericS))
            .foregroundStyle(DoneColor.textSecondary)
            .keyframeAnimator(initialValue: MotionPulse(), trigger: reduceMotion ? 0 : popCount) { content, jump in
                content.scaleEffect(1 + 0.4 * jump.amount)
            } keyframes: { _ in
                KeyframeTrack(\.amount) {
                    CubicKeyframe(1, duration: DoneMotion.fast)
                    CubicKeyframe(0, duration: DoneMotion.base)
                }
            }
    }
}

// MARK: Réunions

/// Bloc de la grille : un aplat au rayon sm, marge 5 × 8, le titre en 12 Semibold et le créneau en 11.
/// Quand la hauteur manque (`singleLine`), les deux tiennent sur une ligne. Dans la journée à plat
/// (`isFlat`), marge 2 × 6 et texte centré en hauteur.
struct DayBlock: View {
    enum Tone {
        /// Réunion : meetingBg.
        case meeting
        /// Travail réservé : blockPlanned.
        case planned
        /// Le prochain travail réservé, un seul à la fois : plein actionPrimary.
        case next
        /// Passé, ou tâche faite : stateDone.
        case past
    }

    let tone: Tone
    let title: String
    /// « 14:00 à 15:30 ».
    let detail: String
    /// Une occurrence de réunion récurrente porte la flèche de la répétition devant son titre.
    var repeats = false
    /// Du focus déjà fait : une pastille braise devant le titre.
    var isFocus = false
    var isStruck = false
    var fillsHeight = false
    var singleLine = false
    var isFlat = false

    var body: some View {
        let layout = singleLine
            ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: DoneSpace.s6))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
        layout {
            (mark + Text(title).strikethrough(isStruck))
                .font(.sans(12, .semibold))
                .lineLimit(fillsHeight && !singleLine && !isFlat ? 2 : 1)
                .layoutPriority(1)
            Text(detail)
                .font(.done(.micro).monospacedDigit())
                .lineLimit(1)
        }
        .foregroundStyle(foreground)
        .padding(.horizontal, isFlat ? DoneSpace.s6 : DoneSpace.s8)
        .padding(.vertical, singleLine ? 1 : (isFlat ? DoneSpace.s2 : 5))
        .frame(maxWidth: .infinity, maxHeight: fillsHeight ? .infinity : nil, alignment: isFlat ? .leading : .topLeading)
        .background(background, in: RoundedRectangle(cornerRadius: DoneRadius.sm, style: .continuous))
    }

    /// Le signe devant le titre, dans la même ligne de texte pour passer à la ligne avec lui.
    private var mark: Text {
        if isFocus {
            return Text(Image(systemName: "circle.fill"))
                .font(.system(size: 7))
                .baselineOffset(2)
                .foregroundStyle(DoneColor.pomodoroFocus) + Text(" ")
        }
        return repeats ? Text(Image(systemName: "arrow.clockwise")) + Text(" ") : Text("")
    }

    private var background: Color {
        switch tone {
        case .meeting: DoneColor.meetingBg
        case .planned: DoneColor.blockPlanned
        case .next: DoneColor.actionPrimary
        case .past: DoneColor.stateDone
        }
    }

    private var foreground: Color {
        switch tone {
        case .meeting: DoneColor.textPrimary
        case .planned: DoneColor.blockPlannedText
        case .next: DoneColor.actionOnPrimary
        case .past: DoneColor.stateOnDone
        }
    }
}

/// Une réunion : meetingBg à venir et en cours (« En cours, fin 15:30 »), stateDone une fois passée.
struct MeetingBlock: View {
    let meeting: Meeting
    let now: Date
    /// Créneau affiché sous le titre, par exemple « 14:00 à 15:00 ».
    let detail: String
    /// Remplit toute la hauteur proposée : un créneau de la grille du calendrier.
    var fillsHeight = false
    /// Trop court pour deux lignes : titre et créneau côte à côte.
    var singleLine = false

    var body: some View {
        DayBlock(
            tone: meeting.end <= now ? .past : .meeting,
            title: meeting.title,
            detail: meeting.contains(now) ? "En cours, fin \(Format.time(meeting.end))" : detail,
            repeats: meeting.seriesID != nil,
            fillsHeight: fillsHeight,
            singleLine: singleLine
        )
    }
}

// MARK: Anneaux

/// Anneau : une part du tour, depuis midi, dans le sens horaire, trait 6 à bouts ronds. Le minuteur de Ma
/// journée est `TimerRing` ; seul, il sert à la fin de pomodoro.
struct ProgressRing: View {
    let fraction: Double
    var color: Color = DoneColor.pomodoroFocus
    var lineWidth: CGFloat = 6
    /// Le trait glisse d'une seconde à l'autre, ou se ferme d'un coup à la fin du plan.
    var motion = DoneMotion.tick

    var body: some View {
        ZStack {
            Circle()
                .stroke(DoneColor.pomodoroTrack, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0, min(1, fraction)))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(motion, value: fraction)
                // La couleur change en dur-slow : la mise en pause, le début d'une pause.
                .animation(DoneMotion.arrive, value: color)
        }
        .padding(lineWidth / 2)
    }
}

/// Minuteur : un anneau qui se remplit depuis midi avec le temps écoulé, les chiffres et l'état au centre.
/// 172 sur Ma journée, 96 dans le panneau de la barre de menus. Prêt, la piste seule ; terminé (pomodoro ou
/// plan du jour), l'anneau fermé, une coche à la place des chiffres.
struct TimerRing: View {
    enum Tone {
        case ready, focus, paused, onBreak, finished
    }

    enum Size {
        case page, panel

        var side: CGFloat { self == .page ? 172 : 96 }
        var lineWidth: CGFloat { self == .page ? 6 : 5 }
        var digits: DoneTextStyle { self == .page ? .numericXL : .numericL }
        var caption: DoneTextStyle { self == .page ? .caption : .micro }
    }

    let tone: Tone
    /// Part écoulée.
    var fraction = 0.0
    /// « 18:42 ».
    var time = ""
    /// « Prêt », « Focus », « En pause ».
    var caption = ""
    /// Augmente quand le plan du jour se boucle : un grand éclat part de l'anneau.
    var bursts = 0
    var size = Size.page
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            ProgressRing(
                fraction: shownFraction,
                color: color,
                lineWidth: size.lineWidth,
                motion: tone == .finished ? DoneMotion.motion(DoneMotion.close, reduced: reduceMotion) : DoneMotion.tick
            )
            .padding(3)
            if tone == .finished {
                CheckMarkShape()
                    .stroke(DoneColor.textPrimary, style: StrokeStyle(lineWidth: size.side * 0.03, lineCap: .round, lineJoin: .round))
                    .frame(width: size.side * 0.27, height: size.side * 0.27)
            } else {
                VStack(spacing: 0) {
                    TimerText(text: time, style: size.digits)
                    Text(caption)
                        .doneText(size.caption)
                        .foregroundStyle(DoneColor.textSecondary)
                }
            }
        }
        .frame(width: size.side, height: size.side)
        .background {
            SunBurst(count: bursts, distance: 108, scale: 1.4)
        }
        .contentShape(Circle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(tone == .finished ? "Terminé" : "Minuteur : \(time), \(caption.lowercased())")
    }

    private var shownFraction: Double {
        switch tone {
        case .ready: 0
        case .finished: 1
        case .focus, .paused, .onBreak: fraction
        }
    }

    private var color: Color {
        switch tone {
        case .ready, .focus, .finished: DoneColor.pomodoroFocus
        case .paused: DoneColor.pomodoroPaused
        case .onBreak: DoneColor.pomodoroBreak
        }
    }
}

/// Barre d'avancement horizontale, 5 de haut : piste pomodoroTrack, plein stateActive.
struct ProgressBar: View {
    let fraction: Double
    var color: Color = DoneColor.stateActive

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(DoneColor.pomodoroTrack)
                Capsule()
                    .fill(color)
                    .frame(width: proxy.size.width * max(0, min(1, fraction)))
            }
        }
        .frame(height: 5)
    }
}

/// Message court dans le contenu : un groupe surfaceDefault de 46 de haut au moins, rayon lg, une icône et
/// une phrase. Seule l'erreur prend une couleur. Arrive en fondu (dur-base).
struct NoticeBox: View {
    enum Tone {
        case info, success, error
    }

    let text: String
    var tone: Tone = .info

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .regular))
                .foregroundStyle(tone == .error ? DoneColor.stateRiskText : DoneColor.textSecondary)
            Text(text)
                .doneText(.body)
                .foregroundStyle(tone == .error ? DoneColor.stateRiskText : DoneColor.textPrimary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, DoneSpace.s16)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
        .doneCard()
        .doneArrive(animation: DoneMotion.appear)
    }

    private var symbol: String {
        switch tone {
        case .info: "info.circle"
        case .success: "checkmark"
        case .error: "exclamationmark.triangle"
        }
    }
}
