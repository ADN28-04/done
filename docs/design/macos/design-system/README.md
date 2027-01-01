Done est une app macOS de tâches et de pomodoros. Elle doit passer pour une app d'Apple : les polices du système, des gris neutres, du verre sur la navigation et les contrôles, et une journée qui tient sur un seul écran. Deux couleurs seulement : un bleu pour agir, la braise pour le temps de focus et les réussites. L'écran reste calme ; c'est le geste qui fait plaisir : cocher une tâche, finir un pomodoro, boucler le plan du jour.

## Principes

- Prendre d'abord le composant de macOS (barre latérale, barre d'outils, recherche, fiche, tableau, menus). Ne dessiner que ce que macOS n'a pas : le minuteur, la ligne de temps, la barre de saisie.
- Ma journée est l'écran d'accueil (`ControlCenter`). Les autres écrans, Calendrier, Notes, Listes et Stats, s'ouvrent depuis la `Sidebar`.
- Une seule chose forte par écran : le titre en `displayXL`. Le reste est en `body`, `caption` et `title`.
- Un seul bouton bleu (`actionPrimary`) par écran, et un par fiche ou carte de verre ouverte.
- Tout ce qui se clique et porte un texte est une pilule (`pill`). Les groupes sont des rectangles doux (`lg`).
- Le verre est pour la navigation et les contrôles. Le contenu est sur des aplats, sans contour ni ombre.
- La couleur informe : bleu pour agir ou pour ce qui est choisi, braise pour le temps de focus et l'heure courante, rouge pour un retard. Tout le reste est gris.
- Le code ne cite jamais une couleur par sa valeur : seulement les rôles, les styles de texte et les composants ci-dessous.

## Contenu

- Interface en français, textes courts et directs, sans point d'exclamation ni emoji. Verbes à l'infinitif sur les boutons : « Lancer le focus », « Découper… », « Ajouter au plan », « Caler ».
- La barre d'outils de Ma journée dit la journée en faits : « Bonjour Adnan », puis « Trois tâches et deux réunions aujourd'hui ». Nombres en lettres jusqu'à dix dans une phrase, en chiffres ailleurs. Pas de « Bravo ».
- Casse de phrase partout : « Plan du jour », « Échéances et retards », « Toutes les tâches ».
- Formats : « 1 h 30 », « 50 min », « 14:00 à 15:30 », minuteur « 18:42 », date « jeu. 7 janv. », dates proches « Auj. », « Demain », « Hier ».
- Les textes d'aide donnent un vrai exemple : « Appeler le transporteur demain P2 ».
- Deux mots propres à Done : « caler » une tâche, c'est lui réserver un créneau dans le calendrier ; « Liée depuis » liste, au bas d'une note, les notes qui la citent.

## Couleurs

Chaque rôle a une valeur en Clair et une en Sombre. Le thème suit macOS.

- Fonds : `bgCanvas` pour la fenêtre, `surfaceDefault` pour les groupes, `surfaceHover` au survol, `surfaceSelected` pour l'élément choisi de la barre latérale, `bgSunken` pour les pistes. Pas de dégradé ni de halo dans l'app.
- Texte : `textPrimary` ; `textSecondary` pour les métadonnées, sur `bgCanvas` et `surfaceDefault` ; `textDisabled` pour ce qui est inactif seulement. Sur le verre, le texte à lire reste en `textPrimary` ; seul un texte d'aide y prend `textSecondary`.
- Agir : `actionPrimary` et `actionOnPrimary`, le même bleu dans les deux thèmes, qui est aussi l'AccentColor de macOS. Il sert au bouton principal, à la case cochée, à la ligne choisie, au jour courant et au travail suivant. `actionSecondary` pour les autres boutons.
- Bleu en forme et en texte : `stateActive` pour une courbe ou une barre, `stateActiveText` pour un lien, l'écran courant ou la prochaine heure. En sombre, ces deux bleus sont plus clairs que le bouton : ne pas poser de blanc sur `stateActive`.
- Braise : `accent` en forme seulement (anneau, pomodoros, heure courante, pétales). Jamais sur un bouton, jamais en texte : pour « En focus », `accentText`. Sur `surfaceDefault` en clair, `accent` fait 2,9:1 : un mot ou un chiffre dit toujours la même chose à côté.
- Calendrier : `meetingBg` pour une réunion, `blockPlanned` pour du travail réservé, `actionPrimary` pour le travail suivant, `stateDone` pour le passé.
- Alerte : `stateRisk` et `stateRiskText`, pour une échéance dépassée ou une erreur, toujours avec le triangle ou les mots « En retard ».
- Stats : `stateActive` pour une courbe, `chart0` à `chart4` pour les créneaux. Pas de couleur par projet.
- Les textes passent 4,5:1 dans les deux thèmes : `textSecondary` sur `surfaceDefault` 4,66:1 en clair et 6,05:1 en sombre, `actionOnPrimary` sur `actionPrimary` 4,64:1, `stateActiveText` sur `surfaceSelected` 5,20:1 et 5,28:1, `stateOnDone` sur `stateDone` 4,72:1 et 5,32:1. `borderControl`, `focusRing` et `stateActive` passent 3:1.

## Verre

- Où : `Sidebar`, `Toolbar`, `SearchField`, `CaptureBar`, `Popover`, `PomodoroDone`, la bulle d'une courbe. Jamais une carte de contenu, jamais du verre sur du verre.
- Trois teintes : `sidebarFill` pour la barre latérale, `glassFill` pour les contrôles, `glassFillStrong` quand il y a du texte à lire. Reflet du bord en `glassRim`, ombre `shadowGlass`.
- Il a besoin de contenu qui passe dessous : l'écran défile derrière la barre d'outils et la barre de saisie, sans bandeau de fond.
- Dans l'app, `.glassEffect()` et les conteneurs du système (macOS 26 et suivants) font ce travail, teinte et ombre comprises. Les trois teintes servent aux maquettes, et de repère pour `.regularMaterial` sur un macOS plus ancien.
- Avec « Réduire la transparence », le système remplace le verre par un fond plein : vérifier que l'écran reste lisible.

## Typographie

- Une seule famille, `sans` : SF Pro, la police de macOS. SF Pro Text et SF Pro Display se choisissent seules selon la taille. Elle n'est pas livrée ici : Apple ne permet pas de la redistribuer. Hors d'un Mac, les aperçus prennent Inter ou la police du système.
- Le texte courant fait 13 (`body`), la taille de macOS. Rien sous 11 (`micro`), sauf les initiales du petit calendrier, à 10.
- La hiérarchie vient de la graisse et de la taille : `displayXL` (30 Bold) pour l'écran, `displayL` (28 Bold) pour une note, `displayM` (17 Bold) pour une fiche, `title` (15 Semibold) pour un groupe, `bodyStrong` (13 Medium) pour une tâche.
- Nombres toujours en chiffres à chasse fixe (`.monospacedDigit()`) : `numericXL` (38 Light) pour le minuteur, `numericL` (22 Semibold) pour les chiffres clés.
- Pas de capitales espacées, pas d'italique, pas de serif.

## Mesures

- Espacements sur une grille de 4 : 16 entre les groupes, 12 × 16 dans un groupe, 28 à droite de l'écran, 40 après la barre latérale.
- Rayons emboîtés : fenêtre `radius-window` (26), barre latérale `radius-sidebar` (18, soit 26 moins sa marge de 8), groupe `lg` (16), ligne `md` (10), bloc et champ `sm` (9), case de la carte des créneaux `xs` (6).
- Filets `border-hairline` en `borderSubtle`. Focus clavier : `border-focus` (3) en `focusRing`, sur tout ce qui se clique.
- Hauteurs : `control-height` (36), `control-compact` (28), `row-height` (46), `nav-height` (32), `toolbar-height` (60), `capture-height` (48).

## Mouvement

Le mouvement dit d'où vient une chose, ou que c'est fait. Rien ne bouge sans action de la personne, sauf l'anneau du minuteur et l'heure courante.

- Ce qui arrive ou se replie ralentit en se posant (`ease-out`). Ce qui va d'un endroit à un autre, ou se dessine, accélère puis freine (`ease-in-out`). Ce qui se pose rebondit une fois (`ease-spring`) : le verre, la case, une tâche calée.
- L'éclat de pétales braise est réservé aux réussites : tâche cochée, pomodoro fini, plan bouclé.
- Aucune animation ne retient la personne : on peut cliquer pendant qu'elle joue.
- Avec « Réduire les animations », garder les fondus et retirer déplacements, rebonds et éclats.

| Moment | Ce qui bouge | Durée et courbe | SwiftUI |
| --- | --- | --- | --- |
| Cocher une tâche | La case rebondit, la coche se trace, le titre se barre, huit pétales partent | 260 ms `ease-spring`, éclat 900 ms | `.spring(response: 0.3, dampingFraction: 0.55)`, `.trim` |
| Lancer le focus | La ligne du haut passe en braise, l'anneau démarre | 900 ms `ease-out` | `.smooth(duration: 0.9)` |
| Mettre en pause | L'anneau passe en gris, le temps s'arrête | 420 ms `ease-out` | `.smooth(duration: 0.42)` |
| Finir un pomodoro | L'anneau se ferme, puis la carte monte en rebond et l'éclat part | 900 ms, puis 420 ms `ease-spring` | `.spring(response: 0.42, dampingFraction: 0.6)` |
| Boucler le plan du jour | L'anneau se ferme, la coche se trace en grand, grand éclat | 900 ms `ease-out` | `.smooth(duration: 0.9)` |
| Capturer une tâche | Les puces reconnues arrivent, le compteur de l'Inbox saute | 420 ms `ease-spring` | `.spring(response: 0.42, dampingFraction: 0.6)` |
| Changer de segment | Le segment glisse et s'étire en route | 260 ms `ease-in-out` | `matchedGeometryEffect`, `.easeInOut(duration: 0.26)` |
| Caler une tâche | Le bloc se pose dans son créneau | 420 ms `ease-spring` | `.spring(response: 0.42, dampingFraction: 0.6)` |
| Ouvrir une fiche | Le verre s'ouvre depuis le bloc cliqué | 420 ms `ease-spring` | `.popover`, animé par macOS |
| Replier la barre latérale | Elle glisse, le contenu suit, la saisie se recentre | 420 ms `ease-out` | `NavigationSplitView`, animé par macOS |
| Changer de contenu | Note, jour ou tâche suivante montent de 8 en fondu ; un chiffre aussi | 420 ms, 260 ms pour un chiffre, `ease-out` | `.contentTransition(.numericText())` pour les chiffres |
| Dessiner une courbe | Le trait se découvre de gauche à droite | 700 ms `ease-in-out` | `.easeInOut(duration: 0.7)` |

L'appui tasse tous les boutons (`scale(.95)`, 90 ms). Une fiche se referme vers son bloc, `dur-fast` ; une carte de verre s'efface en fondu, `dur-fast`.

## Iconographie

- SF Symbols, au trait, en Regular, à 18 dans la barre latérale et les lignes, 17 dans la barre d'outils, 14 dans les puces. En `textPrimary` ou `textSecondary`, jamais en couleur sauf l'alerte et l'écran courant.
- Symboles en usage : `sun.max`, `tray`, `calendar`, `doc.text`, `chart.bar`, `list.bullet`, `folder`, `magnifyingglass`, `plus`, `arrow.up`, `play.fill`, `square.and.pencil`, `sidebar.left`, `chevron.left`, `chevron.right`, `clock`, `tag`, `circle`, `checkmark`, `nosign`, `exclamationmark.triangle`, `info.circle`.
- Les SF Symbols ne sont pas livrés ici : les aperçus les remplacent par des tracés simples en `currentColor`.

## Logo

- `done-app-icon.svg` : carré arrondi blanc, qui descend vers un gris très clair (#FFFFFF à #E9E9EE). Dessus, l'anneau du minuteur, presque fermé (300° depuis midi, trait de 56 sur 824) dans le bleu des boutons (#4A9DF6 à #1166CC), sur une piste d'encre à 8 %, et une coche en encre #1D1D1F au centre. Le minuteur qui se termine, et la tâche faite. Pour le Dock et le Finder.
- `done-glyph.svg` : le même anneau et la même coche, en une seule encre noire (piste à 30 %), pour la barre de menus en image « template ».
- L'icône reste lisible à 16 px sans changer de trait. Ne pas la recolorer : le bleu est celui d'`actionPrimary`, et la braise reste réservée au minuteur dans l'app.
- Les logos précédents sont gardés pour mémoire dans les groupes Logos mymind, Logos Jardin et Logos v5.

## Composants

Les composants sont en SwiftUI dans l'app. Leurs aperçus ici sont des rendus HTML et CSS (`components/bundle.css`, classes `d-…`), animés comme dans l'app.

- Écran : `ControlCenter`.
- Navigation : `Sidebar`, `NavItem`, `Toolbar`.
- Ma journée : `NextAction`, `MetricStrip`, `DayTimeline`.
- Agir : `Button`, `IconButton`, `Segmented`, `Stepper`.
- Saisir : `CaptureBar`, `SearchField`, `Field`, `TaskCheckbox`.
- Tâches et puces : `TaskRow`, `StateChip`, `InfoChip`, `TagChip`, `PriorityChip`.
- Surfaces : `Card`, `Popover`, `NoticeBox`, `NoteCard`.
- Calendrier et pomodoro : `MeetingBlock`, `ProgressRing`, `ProgressBar`, `PomodoroDone`.
- Stats et mouvement : `Chart`, `Motion`.

## En avance sur le code

- Ce design system décrit la direction macOS natif ; `Done/Views/Theme.swift` (commit `fc5fd9f`) est encore en v5. Les rôles gardés ont le même nom.
- Rôles ajoutés : `surfaceThumb`, `sidebarFill`, `glassFill`, `glassFillStrong`, `glassRim`, `actionSecondary`, `blockPlanned`, `blockPlannedText`, `chart0` à `chart4`, `accent`, `onAccent`, `accentText`.
- Rôles à retirer du code quand plus rien ne les cite : `meetingHatch`, `meetingNow`, `meetingOnNow`, `pomodoroBreakBg`, `stateOnActive`, `stateRiskTint`.
- À construire dans l'app : `NextAction`, `MetricStrip`, la ligne de temps horizontale, la barre de saisie, la recherche, « À caler » dans le Calendrier, « Liée depuis » et l'ajout d'une tâche dans Notes. Vérifier d'abord ce qui existe déjà.
- Une nouvelle synchronisation depuis GitHub remettrait les valeurs v5 : la faire seulement après le report dans `Theme.swift`.
