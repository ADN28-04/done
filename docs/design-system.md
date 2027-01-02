# Design system : Done v8 « macOS natif »

Référence : `docs/design/macos/design-system/`, avec `README.md`, `tokens.json` et, pour chaque composant, `components/<Nom>/README.md` et un aperçu HTML (`preview.html`, classes `d-…` de `components/bundle.css`). L'écran cible est rendu dans `docs/design/macos/ma-journee-clair.png` et `ma-journee-sombre.png`. Dans le code, tout passe par `Done/Views/Theme.swift`, plus `Sidebar.swift` et `Toolbar.swift` pour la fenêtre, `NextAction.swift`, `DayStrip.swift` et `HomeComponents.swift` pour Ma journée, `BlockDetail.swift` pour ce qui s'ouvre depuis une grille horaire, et `TaskPanel.swift` pour le panneau de détail des listes.

L'esprit : une app qui a l'air livrée avec le Mac. La police du système, des gris neutres, un seul bleu pour agir, la braise pour le temps de focus et les réussites. Le verre est réservé à la navigation et à ce qui flotte ; le contenu est posé sur des aplats sans contour ni ombre.

## Passage à la v8

Le passage depuis la v7 « Mymind » s'est fait en sept étapes, une par commit. Il est terminé : tous les écrans suivent la v8.

| Étape | Contenu | État |
|---|---|---|
| 1 | Couleurs, polices, mesures et mouvement | Fait |
| 2 | Boutons, cases, lignes, puces et blocs | Fait |
| 3 | Barre latérale, barre d'outils et recherche | Fait |
| 4 | Ma journée et la session, dans la page, avec l'anneau | Fait |
| 5 | Fin de pomodoro, barre de menus et saisie flottante | Fait |
| 6 | Calendrier, Listes et Plan du jour | Fait |
| 7 | Notes, Stats, bilan du soir et découpage | Fait |

Ce document décrit l'app telle qu'elle est. Pour une pièce nouvelle, partir de la fiche de la référence.

## Principes

- Une seule chose forte par écran, en `displayXL` : la prochaine action sur Ma journée. Le reste est en `body`, `caption` ou `label`.
- Un seul bouton bleu (`actionPrimary`) par écran : « Lancer le focus » sur Ma journée.
- Le contenu est posé sur des groupes en `surfaceDefault`, rayon `lg`, sans contour ni ombre (`doneCard`). Un groupe ne se pose pas dans un autre.
- Le verre (`doneGlass`) est pour la navigation et ce qui flotte sur le contenu : recherche, saisie, fiche, fin de pomodoro. Jamais une carte de contenu, jamais du verre sur du verre.
- Tout ce qui se clique et porte un texte est une pilule (`DoneRadius.pill`).
- La couleur a un sens : le bleu pour agir et pour ce qui est choisi, la braise pour le focus, l'heure courante et les réussites, le rouge pour un retard. Pas de couleur par type de note ni par projet.
- Pas de dégradé, de halo, de serif, d'italique ni de capitales espacées.
- Une vue qu'on regarde sans agir ne bouge pas.
- Le code ne cite jamais une couleur par sa valeur ni une couleur système : seulement les rôles de `DoneColor`, les styles de texte et les composants.

## Contenu

- Interface en français, textes courts et directs, sans point d'exclamation. Verbes à l'infinitif sur les boutons : « Lancer le focus », « Capturer », « Découper… ».
- L'en-tête de Ma journée dit la journée en une phrase de faits : « Bonjour Camille, trois tâches et deux réunions aujourd'hui. » Nombres en lettres jusqu'à dix. Pas de « Bravo », pas de « Super ».
- La salutation dépend de la situation (congé, retour, deuxième ouverture, plan bouclé), du jour (lundi matin, vendredi, week-end) et du moment (très tôt, matin, midi, après-midi, fin de journée, soir, nuit) : « Salut Camille, », « Un café d'abord ? », « Deuxième mi-temps. ». Le prénom n'est pas partout. Après un point ou une question, la phrase de faits prend une majuscule. La formule reste la même tout un moment de la journée, et jamais celle de la veille (`DayGreeting`).
- Casse de phrase partout : « Plan du jour », « Terminées récemment », « Liée depuis ».
- Formats : « 1 h 30 », « 45 min », « 14:00 », minuteur « 18:42 », date courte « mar. 3 nov. », dates relatives « Auj. », « Demain », « Hier » (`Format.chipDate`), rang « 1er », « 2e » (`Format.ordinal`).
- Les textes d'aide donnent un vrai exemple : « Appeler le transporteur demain P2 ».
- Pas d'emoji.

## Couleurs

Le code passe par des rôles (`DoneColor`), qui changent de valeur entre clair et sombre. Le bleu des boutons est le même dans les deux thèmes, et c'est aussi l'`AccentColor` de macOS : les contrôles du système suivent.

| Rôle | Clair | Sombre | Usage |
|---|---|---|---|
| `bgCanvas` | #FFFFFF | #1C1C1E | Fond de fenêtre, des feuilles, du panneau de la barre de menus |
| `bgSunken` | #EBEBEE | #38383C | Piste du sélecteur, blocs de code, jour d'absence |
| `surfaceDefault` | #F5F5F7 | #2A2A2D | Groupes et cartes de contenu |
| `surfaceHover` | #ECECEF | #343438 | Survol |
| `surfaceSelected` | #E4E4E7 | #434348 | Ligne choisie, navigation active |
| `surfaceThumb` | #FFFFFF | #5F5F64 | Segment choisi du sélecteur |
| `glassRim` | #FFFFFF | blanc à 34 % | Reflet du bord du verre avant macOS 26 |
| `borderSubtle` | #E4E4E7 | #3B3B3F | Filets, traits d'heure |
| `borderDefault` | #D4D4D8 | #4A4A4F | Contours discrets |
| `borderControl` | #86868B | #85858B | Case à cocher et champ (3:1) |
| `textPrimary` | #1D1D1F | #F5F5F7 | Texte principal |
| `textSecondary` | #6E6E73 | #A8A8AE | Métadonnées, dates et durées |
| `textDisabled` | #B4B4B9 | #5F5F64 | Désactivé |
| `actionPrimary` (survol, appui) | #1573DD (#1267C7, #0F58AB) | les mêmes | Bouton principal, tuile pleine du plan |
| `actionOnPrimary` | #FFFFFF | #FFFFFF | Texte et coche sur `actionPrimary` |
| `actionSecondary` | #E8E8EC | #3C3C40 | Bouton secondaire |
| `actionDisabled` | #ECECEF | #343438 | Bouton désactivé |
| `focusRing` | #1573DD | #5AA2F0 | Focus, cible de dépôt, champ actif |
| `stateActive` | #1573DD | #5AA2F0 | Bleu en forme : barre, courbe, point |
| `stateActiveText` / `stateActiveTint` | #0F5BB5 / #DFEBFA | #91C2F7 / #22344D | Lien, écran courant, encadré d'information |
| `accent` / `onAccent` | #FF5924 / #2B0F04 | #FF6A3D / #2B0F04 | Braise, en forme : heure courante, pétales, pastilles de série |
| `accentText` | #B33A0C | #FF9B77 | Braise en texte : « En focus » |
| `stateRisk`, `stateRiskText` | #C9242F | #FF7B80 | Échéance dépassée ou erreur, avec le triangle ou « En retard » |
| `meetingBg` | #DCDCE1 | #48484D | Réunion |
| `blockPlanned` / `blockPlannedText` | #D9E7FA / #0C4A94 | #1C3A5E / #B9D8FB | Travail réservé |
| `stateDone` / `stateOnDone` | #E9E9ED / #66666B | #333337 / #A8A8AE | Passé, terminé |
| `stateBlocked` / `stateOnBlocked` | #E8E8EC / #1D1D1F | #3C3C40 / #F5F5F7 | Puce « Bloquée » |
| `stateWaiting` | #86868B | #85858B | Pointillé : emplacement libre |
| `pomodoroFocus`, `pomodoroBreak`, `pomodoroPaused` | #FF5924, #1573DD, #86868B | #FF6A3D, #5AA2F0, #85858B | Anneau en concentration, en pause, à l'arrêt |
| `pomodoroTrack` | #E8E8ED | #3C3C40 | Piste des anneaux et des barres |
| `chart0` à `chart4` | #E6E6EA, #D3E4FA, #9CC4F4, #5499E8, #0F5BB5 | #38383C, #1D3654, #275690, #4488D8, #8FC3FB | Carte des créneaux de Stats, d'aucun à quatre pomodoros ou plus |

Les teintes `sidebarFill`, `glassFill` et `glassFillStrong` de la référence n'ont pas de rôle dans le code : le matériau du système les remplace.

Règles :

- `accent` ne porte jamais de texte et ne fait jamais un bouton. Pour du texte, `accentText`.
- Pas de texte blanc sur `stateActive` : il s'éclaircit en sombre. Un fond bleu qui porte du texte est `actionPrimary`.
- `textSecondary` se lit sur `bgCanvas` et `surfaceDefault`. Sur `surfaceHover` et `surfaceSelected`, il descend en clair à 4,3:1 et 4,0:1, sous le seuil de 4,5:1 : une ligne survolée ou choisie passe ses métadonnées en `textPrimary` (étape 2).
- L'alerte n'est jamais sur un bouton et porte toujours son triangle ou ses mots. Une icône ou un texte double toujours la couleur.

## Typographie

Une seule famille : SF Pro, la police du système. SF Pro Text et SF Pro Display se choisissent seules selon la taille, avec leur interlettrage ; le code n'en ajoute pas. La hiérarchie vient de la graisse et de la taille.

Dans le code, `.doneText(.style)` applique la police et l'interlignage. `Font.sans(taille, graisse)` sert hors échelle (boutons, puces, navigation), avec `.monospacedDigit()` pour un nombre isolé. Les styles `numeric…` ont une chasse fixe.

| Style | Taille / interligne | Graisse | Usage |
|---|---|---|---|
| `displayXL` | 30/36 | Bold | Prochaine action, grand titre d'un écran |
| `displayL` | 28/34 | Bold | Titre d'une note ouverte |
| `displayM` | 17/22 | Bold | Titre d'une feuille ou d'une fiche |
| `title` | 15/20 | Semibold | Titre d'un groupe |
| `body` / `bodyStrong` | 13/18 | Regular / Medium | Texte courant / titre de tâche ou de note |
| `callout` | 15/20 | Regular | Phrase sous un grand titre, en `textSecondary` |
| `noteBody` | 15/23 | Regular | Corps d'une note ouverte |
| `caption` | 12/16 | Regular | Métadonnées |
| `label` | 12/16 | Semibold | En-têtes de colonne et intertitres (`Eyebrow`) |
| `micro` | 11/14 | Regular | Heures d'une grille, graduations. Rien de plus petit |
| `numericXL` | 38/44 | Light | Minuteur dans l'anneau de Ma journée |
| `numericL` | 22/28 | Semibold | Chiffres clés, minuteur de la barre de menus |
| `numericM` / `numericS` | 13/18, 12/16 | Medium / Regular | Heure en bout de ligne / horaires, compteurs |

Attention à `callout` : 13 en v7, 15 en v8. Le petit texte d'appoint est en `body`.

Aucune police n'est embarquée : l'app n'emploie que celle du système.

## Mesures

- **Espacements** (`DoneSpace`) : grille de 4, avec 2 et 6 pour les détails.
- **Rayons** (`DoneRadius`), emboîtés de la fenêtre aux blocs :
  - `xs` 6 : tuile numérotée, case de la carte des créneaux ;
  - `sm` 9 : blocs du calendrier, champs, éléments de la barre latérale ;
  - `md` 10 : lignes de tâche et ligne choisie, cartes serrées d'une feuille ;
  - `lg` 16 : groupes, cartes de contenu, encadrés, bande de chiffres ;
  - `sidebar` 18, `popover` 22, `sheet` 30 : barre latérale, résultats de la recherche et saisie flottante, carte de fin de pomodoro ;
  - `pill` : boutons, puces, sélecteur, recherche, saisie.
- **Contours** : 1 en `borderSubtle` ou `borderDefault` ; 1,5 pour la case à cocher et le pointillé `stateWaiting` ; 3 en `focusRing` pour un champ, un bloc ouvert ou qu'on glisse, et ce qui reçoit une tâche glissée ; 6 pour les anneaux.
- **Hauteurs cibles** : contrôle 36, compact 28, segment 26, puce 22, case ronde 20, ligne 46, élément de navigation 32, barre latérale 228, barre d'outils 60, saisie 48, anneau 172, heure 60 (calendrier).
- **Ombres**, noires : `shadowGlass` et `shadowGlassNear` pour le verre avant macOS 26 (ensuite, le système la fournit), `shadowControl` pour le segment choisi et l'élément qu'on glisse. Le contenu n'en porte pas.

## Mouvement

Le mouvement dit d'où vient une chose, ou que c'est fait ; il ne décore pas.

- Ce qui arrive ralentit en se posant. Ce qui se déplace ou se dessine accélère puis freine. Ce qui se pose rebondit une fois. L'éclat est réservé aux réussites.
- Rien ne bouge sans action de la personne, sauf le minuteur et l'heure courante. Les halos en dérive et le tour du soleil de la v7 ont disparu.
- Avec « Réduire les animations » (macOS), il ne reste que des fondus. Chaque vue animée lit `accessibilityReduceMotion` ; `DoneMotion.motion(_:reduced:)` remplace un mouvement par `DoneMotion.fade`.

`DoneMotion` reprend les tokens de durée et de courbe, avec les équivalents SwiftUI de la référence :

| Token | `DoneMotion` | SwiftUI | Usage |
|---|---|---|---|
| ease-out, `dur-instant` (90 ms) | `press` | `.easeOut(duration: 0.09)` | Appui : tout bouton se tasse à 0,95 |
| ease-out, `dur-fast` (160 ms) | `hover`, `fade` | `.easeOut(duration: 0.16)` | Survol, coche, couleur d'état ; fondu de repli |
| ease-out, `dur-base` (260 ms) | `appear`, `screen` | `.easeOut(duration: 0.26)` | Encadré, résultats, trait du titre barré ; fondu d'un écran à l'autre |
| ease-in-out, `dur-base` | `move` | `.easeInOut(duration: 0.26)` | Segment choisi, section repliable |
| ease-spring, `dur-base` | `pop` | `.spring(response: 0.3, dampingFraction: 0.55)` | Case cochée, puce « Fait » |
| ease-out, `dur-slow` (420 ms) | `arrive` | `.smooth(duration: 0.42)` | Contenu qui change, barre latérale |
| ease-in-out, `dur-slow` | `travel` | `.easeInOut(duration: 0.42)` | Ligne qui quitte sa liste |
| ease-spring, `dur-slow` | `settle` | `.spring(response: 0.42, dampingFraction: 0.6)` | Puce de la saisie comprise ; carte de fin de pomodoro |
| ease-in-out, `dur-draw` (700 ms) | `draw` | `.easeInOut(duration: 0.7)` | Courbe qui se dessine |
| ease-out, `dur-celebrate` (900 ms) | `burst`, `close` | `.easeOut(duration: 0.9)`, `.smooth(duration: 0.9)` | Éclat des réussites ; anneau qui se ferme |

Pièces communes, dans `Theme.swift` : `donePress` (appui, et `DonePressStyle` pour la case), `doneArrive` (fondu à l'apparition, avec une montée de 8 pour un contenu qui change, de 40 pour la carte de fin), `CheckMarkShape` (coche à tracer avec `.trim`), `SunBurst` (huit pétales braise, un sur deux plus clair, qui partent une fois chaque fois que son compteur augmente).

Les moments animés :

- **Cocher une tâche** : la case se tasse, rebondit et sa coche se trace ; huit pétales partent ; le titre se barre de gauche à droite ; « Fait » remplace l'échéance en rebondissant ; une seconde plus tard, la ligne quitte sa liste en glissant vers le bas. Le trait du titre et la coche se dessinent dans le même temps. Rouvrir ne rejoue rien.
- **Fin de pomodoro** : la carte monte de 8 et apparaît ; l'anneau se referme ; la coche se trace et l'éclat part ; la pastille du pomodoro qui vient de finir rebondit.
- **Lancer le focus** : la ligne du haut passe en braise et l'anneau se remplit, une seconde après l'autre ; le texte ne bouge pas. En pause, l'anneau passe au gris en `dur-slow`.
- **Changer de tâche** : le texte de la tête monte de 8 et apparaît. Changer de jour fait pareil avec les blocs de la journée.
- **Plan du jour bouclé** : l'anneau se ferme, une coche remplace les chiffres et un grand éclat part.
- **Changer d'écran** : l'écran quitté s'efface pendant que le nouveau apparaît, en fondu léger (`screen`).
- **Sélecteur** : le segment choisi glisse vers la nouvelle option et s'étire un peu en route (`stretch`, 300 ms).
- **Saisie comprise** : chaque puce de ce que Done a lu arrive en rebondissant (`settle`).

## Iconographie

- SF Symbols, au trait, en graisse Regular ou Medium, de 10 à 19 pt. Symboles en usage : `plus`, `sun.max`, `calendar`, `doc.text`, `list.bullet`, `chart.bar`, `gearshape`, `magnifyingglass`, `clock`, `tag`, `checkmark`, `checkmark.square`, `nosign`, `exclamationmark.triangle`, `info.circle`, `folder`, `tray`, `arrow.up`, `arrow.clockwise`, `play.fill`, `ellipsis`, `chevron.down`, `chevron.right`, `chevron.left`.
- `sun.max` est le signe de la journée : Ma journée dans la navigation, « Dans le plan » dans les listes.
- La coche animée est un tracé (`CheckMarkShape`), pour pouvoir se dessiner ; la coche des puces reste le symbole `checkmark`.

## Composants

Les pièces communes à tous les écrans, puis chaque écran.

### Agir et saisir (`Theme.swift`)

- **Boutons** (`DoneButtonStyle`) : pilule de 36 sans contour, marge 16. Principal en `actionPrimary`, 14 Semibold (un seul par vue) ; secondaire en `actionSecondary`, 14 Medium ; discret en texte seul (marge 10). Variante `compact` : 28, marge 12, texte 12. Désactivé en `actionDisabled` et `textDisabled`.
- **Bouton à icône** (`DoneIconButtonStyle`) : rond de 36 sur `actionSecondary`, icône de 15 ; `compact`, 28 et 12, dans une ligne. Dans la barre d'outils, un simple `Button` : macOS dessine le verre.
- **Envoi** (`DoneSendButtonStyle`) : rond de 34 (28 dans la barre de menus), `actionSecondary` tant que le champ est vide, `actionPrimary` dès qu'il y a un texte. Le même dans les trois saisies.
- **Stepper** (`DoneStepper`) : « − » et « + » dans une même pilule de 28, 36 de large chacun, séparés par un trait ; la valeur à gauche en `numericM`.
- **Sélecteur** (`DoneSegmented`) : piste `bgSunken` en pilule, marge 2 ; segments de 26 à largeurs égales. Le segment choisi est sur `surfaceThumb` avec `shadowControl`, son texte en 13 Semibold ; les autres en 13 Regular, tous en `textPrimary`.
- **Champ** (`doneField`) : hauteur 32, rayon `sm`, marge 10, fond `bgCanvas`, contour 1 en `borderControl` ; contour `focusRing` de 3 au focus. Pour ajouter une tâche, `CaptureBar` plutôt qu'un champ.
- **Case à cocher** (`TaskCheckbox`) : ronde de 20, contour 1,5 en `borderControl`, sans fond ; cochée, plein `actionPrimary` et coche `actionOnPrimary`. Avec `bursts`, l'éclat accompagne la coche. Zone de clic de 36, et `title` pour VoiceOver (« Cocher Relire trois fiches produit »). `size` la ramène à 16 dans le texte d'une note.

### Puces et étiquettes

Une puce est du texte : une icône et un mot, sans fond ni contour. Sa couleur suit l'état de la ligne (`rowState`, voir « Listes et lignes »).

- **`StateChip`** : icône et mot en 12 Semibold.
  - `inPlan`, « Dans le plan » : soleil, texte secondaire ;
  - `blocked`, « Bloquée » : interdit, texte principal ;
  - `done`, « Fait » : coche, texte secondaire.
- **`InfoChip`** : échéance, durée ou ancienneté en `numericS` secondaire. Une échéance dépassée passe en `stateRiskText`, avec un triangle.
- **`PriorityChip`** : « P1 » à « P3 » en 12 secondaire, sans couleur. Rien pour P4, la priorité de départ : une colonne de « P4 » n'apprendrait rien.
- **`TagChip`** : icône `tag` et nom en `caption` secondaire, sous le titre, dans Listes seulement. Dans la vue d'une étiquette, celle-ci n'est pas répétée.
- **`FoundChip`** : la seule puce sur teinte, pilule de 24 en `stateActiveText` sur `stateActiveTint`. Réservée à ce que Done a compris pendant la saisie (`QuickEntryHint`).
- **Éditeur d'étiquettes** (`TagEditor`, dans la carte des détails) : jetons en pilule de 24 sur `actionSecondary`, avec une croix, un champ « Ajouter » et le menu des étiquettes existantes. Absent pour une étape.

### Regrouper

- **Groupe** (`doneCard`) : aplat `surfaceDefault`, rayon `lg`, sans contour ni ombre.
- **Verre** (`doneGlass(in:)`) : `glassEffect` depuis macOS 26 ; avant, un matériau `regularMaterial` avec le reflet `glassRim` et `shadowGlass`. `doneRaised` est la carte de verre qui flotte : fin de pomodoro (rayon `sheet`), résultats de la recherche (rayon `popover`).
- **Groupe avec en-tête** (`GroupCard`, `Components.swift`) : `doneCard`, marges 12 × 16 (12 × 8 quand il porte des lignes, pour que le survol ait sa place) ; en-tête de 30, avec le titre en `title`, une précision en `body` secondaire à la suite (« 1 sur 4 faites », « prochaine réunion à 14:00 ») et un contrôle à droite. Deux groupes côte à côte prennent la hauteur du plus haut.
- **Bande de chiffres** (`MetricStrip`, `Components.swift`) : un seul groupe de quatre chiffres au plus, séparés par des filets verticaux `borderSubtle` ; le nom en `caption` secondaire, la valeur en `numericL` ; marges de 12 en hauteur et 20 par colonne. Un chiffre qui change monte de 8 en fondu. Dans Stats et le bilan du soir.
- **Encadré** (`NoticeBox`) : un groupe de 46 de haut au moins, rayon `lg`, marges 16 × 10, icône de 15 en `textSecondary` et une phrase en `body` ; arrive en fondu. `info` : « i » ; `success` : coche ; `error` : triangle, icône et texte en `stateRiskText`. Jamais dans une carte : là, une phrase en `body` secondaire suffit.

### Listes et lignes

- **Signe de Claude** (`DraftSign`, `DraftViews.swift`) : à la suite de la deuxième ligne d'une tâche, une icône et deux mots en 12 Medium, sans fond. « Brouillon prêt » (`doc.text`) en `stateActiveText`, parce que c'est un lien ; « Question de Claude » (`questionmark.circle`) en `textPrimary`. Souligné au survol, en `actionOnPrimary` sur la ligne choisie, 15 dans la tête de Ma journée. Il disparaît dès que la tâche est cochée. Un seul par tâche, jamais de compteur ni de pastille.
- **Ligne de tâche** (`TaskRowContent`, sur un fond `doneRow`) : hauteur 46, rayon `md`, marge 10, écart 12.
  - `RowState` porte l'état de la ligne, et ce qu'elle contient le lit dans l'environnement. Au survol, `surfaceHover`, et les métadonnées passent en `textPrimary` (`textSecondary` n'y fait pas 4,5:1). Choisie (au clavier, ou montrée par le panneau de détail), plein `actionPrimary`, tout en `actionOnPrimary`, case et tuile comprises.
  - Titre (`TaskTitle`) en `bodyStrong` sur deux lignes au plus, puis une ligne de `caption` séparée par des virgules : « Boutique, 2 étapes ».
  - `columns`, dans Listes : priorité (24), type et durée (112), puis échéance alignée à droite, en colonnes fixes ; « Dans le plan » ou « Bloquée » avant elles. Sous 760 de large (panneau ouvert, petite fenêtre), la liste passe à `compact`.
  - `compact`, dans les feuilles (Plan du jour, bilan du soir, recherche d'une tâche) : priorité, type et durée à la suite de la liste ; seule l'échéance est à droite. Rien ne pousse le titre.
  - `plan`, dans le plan de Ma journée : les colonnes de `columns`, avec l'heure au bout (48). L'heure est celle du premier bloc de travail du jour (`TaskStore.plannedStart`), en `stateActiveText` pour la prochaine tâche ; sans bloc, l'échéance.
  - `express`, à côté du plan : le titre en `body`, sa liste, et « depuis 3 j » quand elle traîne.
  - Une tâche normale ne montre ni type ni durée : c'est le cas de départ. Sauf dans le plan du jour, où la durée compte : « Normale, 25 min ».
  - Étapes en retrait de 28 par niveau.
  - Cocher passe par `AppModel.completeSoon` : la tâche reste ouverte une seconde, le temps de l'animation, puis elle est cochée. Recliquer pendant cette seconde annule ; quitter Done enregistre aussitôt les coches en attente. `TaskWhen` remplace l'échéance par « Fait ».
- **Tuile numérotée** (`NumberTile`) : 24, rayon `xs`. Pleine `actionPrimary` pour une place dans le plan, en contour `borderDefault` pour un emplacement libre.
- **Raccourcis** (`KeyCap`, `ShortcutHint`, `ListShortcutHints`) : les touches en texte seul, 12, de la couleur du texte qui les entoure ; le verbe suit en `caption` secondaire. Au bas d'une liste : « ↑ ↓ Choisir », « Espace Cocher », « ↩ Ouvrir », « ⌘ ↑ ↓ Déplacer ».
- **Pas de filet** entre les lignes d'un groupe, ni de poignée : toute la ligne se glisse.

### Barre latérale, barre d'outils et recherche

La fenêtre est une `NavigationSplitView` (`RootView`) : macOS dessine le verre de la barre latérale, sa marge, son rayon et son bouton de repli, le verre des boutons de la barre d'outils, et le contenu qui se dissout dessous. Ne pas les refaire : `doneGlass` est pour ce qui flotte dans le contenu.

- **Barre latérale** (`Sidebar`, `Sidebar.swift`) : 228 de large (de 200 à 320), éléments espacés de 1. Ma journée, Inbox, Calendrier, Notes, Stats ; puis « Projets » (Toutes les tâches, chaque projet suivi de ses sous-projets en retrait de 16) et « Étiquettes ». Intertitres en 11 Semibold `textSecondary` : un clic replie la section, le chevron apparaît au survol. Le + de « Projets » en crée un. Un seul compteur appelle une action, celui de l'Inbox ; les autres informent. ⌃⌘S ou le bouton de la fenêtre la replie, et Done s'en souvient (`sidebar.hidden`).
- **Élément** (`NavItem`) : 32 de haut, rayon `sm`, marge 10, écart 9, icône dans 18, nom en `body`, compteur en 12 `textSecondary`. Survol en `surfaceHover` ; choisi en `surfaceSelected`, icône et nom en `stateActiveText` Semibold ; cible de dépôt avec un contour `focusRing` de 2. Le compteur de l'Inbox saute quand une tâche y entre ; l'icône de Ma journée fait un éclat quand le plan est bouclé ; son compteur est le minuteur pendant une session. La `List` du système ne convient pas : elle remplit la ligne choisie de bleu, réservé au bouton principal.
- **Barre d'outils** : le titre et la précision de l'écran (`.navigationTitle`, `.navigationSubtitle`), puis à droite ses contrôles, une nouvelle tâche (+, ⌘N) et la recherche. Pas de bouton principal. Aucun titre d'écran dans le contenu, qui commence à 12 sous la barre.

  | Écran | Titre | Précision | Contrôles |
  |---|---|---|---|
  | Ma journée | La salutation (`DayGreeting`), sans ponctuation finale : « Bonjour Camille » | La phrase de faits (`DaySummary`) : « Trois tâches et deux réunions aujourd'hui » | |
  | Calendrier | « Calendrier » | « Du 14 au 18 décembre, 4 réunions, 2 tâches à caler, 2 h 10 de focus » | Semaine précédente, « Aujourd'hui », suivante |
  | Notes | « Notes » | Le nombre de notes, précédé du type filtré : « Réunions, 12 notes » | Filtrer par type, nouvelle note (`square.and.pencil` ; la flèche propose les types) |
  | Stats | « Stats » | « Cette semaine, du 14 au 20 décembre » | Semaine précédente, « Cette semaine », suivante |
  | Une liste | Son nom | Le nombre de tâches ouvertes | « Détails » (`sidebar.right`, ⌥⌘I) : le panneau de détail |

- **Semaine** (`WeekNavigation`, `Toolbar.swift`) : un groupe de trois boutons, que macOS pose sur un même verre.
- **Recherche** (`globalSearch`, `Toolbar.swift`) : le champ du système (`.searchable`), sur tous les écrans ; ⌘K y place le curseur. Les résultats s'ouvrent dessous dans une carte de verre de 380 (`doneRaised`, rayon `popover`), groupés par Tâches, Notes, Réunions, cinq au plus par groupe. Tout y est en `textPrimary`, la ligne choisie en `surfaceSelected` au rayon `md`. ↑ ↓ choisissent, Entrée ouvre, Échap ou un clic à côté ferme. La recherche est `GlobalSearch` (Core).
- **Bouton à icône** (`DoneIconButtonStyle`) : dans la barre d'outils, un simple `Button`, macOS dessine le verre ; nu (`bare`) dans la barre latérale, sans fond au repos.

### Calendrier et pomodoro

- **Bloc de la grille** (`DayBlock`) : un aplat au rayon `sm`, marge 8 × 5, titre en 12 Semibold et créneau en 11, « 14:00 à 15:30 » (`Format.range`). Trop bas pour deux lignes (moins de 40), le titre et le créneau tiennent sur une. Ni hachures, ni filet, ni couleur par type :
  - `meeting` : réunion à venir ou en cours, `meetingBg` ;
  - `planned` : travail réservé, `blockPlannedText` sur `blockPlanned` ;
  - `next` : le bloc en cours ou le prochain, un seul tous jours confondus (`TaskStore.nextWorkBlock`), plein `actionPrimary` ;
  - `past` : passé ou fait, `stateOnDone` sur `stateDone`, barré si la tâche est faite. Le focus déjà fait y ajoute une pastille `pomodoroFocus` devant le titre et sa durée.
- **Réunion** (`MeetingBlock`) : un `DayBlock` ; pendant la réunion, « En cours, fin 15:30 » remplace le créneau.
- **Colonne d'un jour** (`DayTimeline`, `HourLabels`, `DayTimeline.swift`), au calendrier : de 8 h à 19 h. Réunions et blocs de travail se glissent (heure et jour) et s'étirent par leur bord bas (curseur de redimensionnement), au quart d'heure ; pendant le geste, l'élément suit avec un contour `focusRing` de 3, `shadowControl` et le créneau visé, et pâlit si le geste vise le passé. Une tâche déposée sur la grille y prend un bloc ; la grille survolée passe en `stateActiveTint`. Heure courante en braise, un point de 8 et un trait de 1,5, avec l'heure en `accentText` dans la gouttière (`HourLabels(now:)`).
- **Journée à plat** (`DayStrip`, `DayStrip.swift`), sur Ma journée : les heures en colonnes (`micro` secondaire, dans une ligne de 22) et trois rangées, Réunions (44), Travail (44) et Pomodoros (30), nommées dans une colonne de 84.
  - Mêmes gestes que la colonne, à l'horizontale : glisser, étirer le bord droit, déposer une tâche, cliquer un bloc ou le vide.
  - De 8 h à 18 h, élargie à ce qui dépasse et à l'heure courante (`DayAgenda.hours`). Elle ne défile pas : les heures se resserrent, et une sur deux s'écrit quand elles font moins de 40.
  - Blocs (`DayBlock`, `isFlat`) de 35 de haut, marge 2 × 6. Trop étroit pour son texte (moins de 92), un bloc l'écrit à sa droite si la place est libre, sinon il le coupe ; l'aide au survol le donne en entier.
  - Des éléments qui se chevauchent se rangent l'un sous l'autre, sur 24 de haut, et la rangée grandit.
  - Un pomodoro fait est un trait `pomodoroFocus` de 8. Heure courante : un point de 8 et un trait de 1,5 en `accent`, sur toute la hauteur.
- Les deux partagent `TimelineItem` (ce qu'il y a un jour), `EditableBlock` (la fiche et l'apparence d'un geste) et ce qui suit, dans `BlockDetail.swift` :
  - **Fiche d'un bloc** (`BlockCard`), dans un `.popover` du système, dont macOS fournit le verre, la place et la fermeture. 252 de large, marge 16, tout en `textPrimary` : « Réunion, chaque lundi » ou « Travail, Boutique » en `caption`, titre en `displayM`, jour et horaire en `body`, puis deux actions. L'action principale est « Ouvrir la note » ou « Prendre des notes » pour une réunion, « Voir la tâche » pour un bloc ; « Modifier… » ouvre la feuille complète. Le bloc ouvert porte un contour `focusRing` de 3. La fiche s'ouvre à côté de lui dans une colonne, dessous dans la journée à plat.
  - **Créneau libre** (`FreeSlot`) : un clic dans le vide dessine un pointillé `stateWaiting` d'une demi-heure avec son heure, et ouvre la même fiche avec « Caler une tâche… » et « Nouvelle réunion… ».
  - **Feuilles** (`GridRequest`, `gridSheets`) : la vue qui porte la grille présente ce que la fiche demande (tâche, note, réunion, bloc, choix d'une tâche).
  - Un bloc posé arrive en rebond autour de son centre (`gridBlock`, `settle`), et s'efface quand on le retire.
- **Bloc de travail** : un `DayBlock`. La fiche (`WorkBlockSheet`) reprend celle d'une réunion : tâche en `displayM`, jour et horaire, « Retirer le bloc », « Ouvrir la tâche », « Lancer le focus », « Enregistrer ».
- **Réunion récurrente** : une flèche `arrow.clockwise` devant le titre de chaque occurrence ; la fiche affiche « Réunion, chaque lundi » et une ligne « Répétition » (`RecurrenceMenu`).
- **Anneau et barre** : `ProgressRing` (voir Pomodoro) ; `ProgressBar`, hauteur 5, en capsule, plein `stateActive` sur `pomodoroTrack`.

### Barre de saisie (`HomeComponents.swift`)

- **Barre de saisie** (`CaptureBar`, avec `HomeCaptureBar` et `ListCaptureBar`) : pilule de verre de 48, 560 de large au plus, qui flotte à 18 du bas de Ma journée et des listes ; la page défile dessous.
  - À gauche, ce qu'on note en une icône : un + pour une tâche. Un clic propose Tâche, Note ou Réunion ; après une note ou une réunion, la barre revient aux tâches. Dans une liste, on ne note que des tâches, et le texte d'aide dit où elles vont : « Nouvelle tâche dans Catalogue ».
  - Texte de 14. Ce que Done reconnaît à la fin du titre s'affiche en puces à droite, trois au plus (`QuickEntryHint(isInline:)`). L'envoi est rond, de 34.
  - Entrée ajoute, Échap vide, ⌘ Entrée ouvre la saisie complète. Dans une liste, ↑ passe de la barre à la dernière ligne, et Échap y revient. Après l'ajout, « Ajoutée à l'Inbox » et une coche prennent la place du texte pendant 1,8 s.

La barre de saisie a un aperçu Xcode (`#Preview`) dans `HomeComponents.swift`.

## Ma journée

`HomeView` (⌘1), l'écran d'arrivée : la version allégée de `docs/design/macos/maquettes/ma-journee-deux-versions.html`. Une page qui défile, marges de 40 à gauche et 28 à droite, écart de 16.

- **Barre d'outils** : la salutation en titre, la phrase de faits en précision.
- **Tête** (`NextAction`, `NextAction.swift`) : posée sur le fond, sans groupe, 184 de haut au moins. À gauche, une ligne en 13 Semibold, le titre en `displayXL` sur deux lignes au plus, une ligne en `callout`, puis les boutons ; à droite, l'anneau de 172.
  - Prête : « Prochaine action, à 11:30 » (ou « bloc jusqu'à 13:00 », « hors plan »), la prochaine étape, « Deepwork, 50 min, dans Catalogue » (ou « Normale, 25 min, étape 2 sur 4 de « … » »), la note de reprise. « Lancer le focus », « Découper… », et deux boutons ronds à icône, nommés au survol : changer de tâche (`arrow.left.arrow.right`) et passer (`forward.end`). Un clic sur l'anneau change la durée.
  - En session : voir Pomodoro.
  - Sinon, le même gabarit dit quoi faire : bilan du soir (avec « Plus tard »), jour de congé (« Travailler quand même »), pas de plan, liste vide, plan bloqué, pas le temps avant une réunion, sans anneau ; plan terminé, « Plan du jour, 4 sur 4 », l'anneau fermé et sa coche. Une pause due remplace « Lancer le focus ».
- **Journée** (`GroupCard` et `DayStrip`) : la date, la prochaine réunion (`DayAgenda.headline`), et Hier, Aujourd'hui, Demain.
- **Plan du jour** (`GroupCard`) : « 1 sur 4 faites » et « Modifier » ; les tâches faites en haut, barrées, puis les autres avec leur heure. En pied, « Hors plan : 1 en retard et 2 échéances aujourd'hui » et « Voir », qui ouvrent le Plan du jour en feuille. Une tâche glissée depuis une liste rejoint le plan ; glissée dans la journée, elle y prend un bloc.
- **Express** (`GroupCard`, 300 de large) : à droite du plan, à la même hauteur ; les cinq plus anciennes, puis « + 3 autres ». Sans express, le plan prend toute la largeur. Sous 900 de large, les express passent sous le plan.
- **Barre de saisie** en bas.
- **Clavier** : ↑ ↓ parcourent le plan puis les express, Espace coche, ↩ ouvre la fiche. À l'ouverture, aucune ligne n'est choisie : la première flèche choisit la première (↓) ou la dernière (↑), comme dans les listes. Sans ligne choisie, Espace met la session en pause ou la reprend.

## Listes

La liste choisie dans la barre latérale (`TaskListView`), sur la même page que Ma journée : marges de 40 à gauche et 28 à droite, des groupes espacés de 16 qui défilent, la barre de saisie en bas. Clic droit sur un projet ou une étiquette de la barre latérale pour renommer, réordonner, ranger ou supprimer ; on y glisse une tâche pour la ranger.

- **Groupes** (`GroupCard`, `TaskStore.groups`) : la vue d'un projet montre d'abord sa documentation, ses propres tâches, puis un groupe par sous-projet, avec « 3 tâches » et un chevron qui l'ouvre. « Toutes les tâches » (⌘4) montre de même les tâches sans projet, puis un groupe par projet et sous-projet qui en a ; une tâche ajoutée là arrive dans l'Inbox. Un groupe seul n'a pas d'en-tête : la barre d'outils dit déjà où l'on est.
- **Terminées récemment** : un groupe replié, au bas de la page ; un clic sur une case rouvre la tâche. La phrase « À retenir » se lit et se corrige sous le titre ; sans phrase, un crayon au survol ouvre le champ.
- **Liste vide** : un `doneCard` avec une phrase et ce qu'il faut faire, sans pointillé.
- **Panneau de détail** (`TaskPanel`), dans l'inspecteur de macOS (`.inspector`), de 330 à 420 de large, sur `bgCanvas`. Un clic ou ↩ l'ouvre, ↑ ↓ y font défiler les tâches, Échap, ⌥⌘I ou le bouton de la barre d'outils le ferment. De haut en bas : case et titre en `displayM`, « Ajouter au plan » et « Découper… », les détails (`TaskDetailsCard(isNarrow:)`, type et échéance en menus), les notes, les étapes, les notes rattachées, « Supprimer… ».
  - Rien à valider : chaque réglage s'enregistre aussitôt, le titre et les notes une demi-seconde après la dernière frappe.
  - Une tâche rangée ailleurs reste dans le panneau, pour finir de la régler ; cochée ou supprimée, il se referme.
  - Ouvert, la liste a moins de place : les lignes passent en `compact` et les boutons de la documentation n'ont plus que leur icône.

## Plan du jour

La feuille (`PlanView`, 1000 × 680, marge 24) : le titre en `displayM` et « Bilan du soir », puis deux colonnes égales de groupes. À gauche, « Candidates » ; à droite, « Aujourd'hui », « 2 sur 3 », et les trois prochaines réunions. Un + ajoute une candidate, une croix au survol retire une ligne du plan, et une place libre est en pointillé `stateWaiting`. En bas : « Chercher une autre tâche… », « Fermer », « Valider le plan ».

## Notes

- **Écran** (`NotesView`) : à gauche, la liste, 312 de large ; un trait `borderSubtle` ; à droite, la note choisie. Aucune note n'est choisie d'office : la place vide propose d'en choisir une ou d'en commencer une.
- **Liste** : le champ « Chercher dans les notes », puis les notes par date de modification (`NoteGroups`) : « Aujourd'hui », « Hier », « 7 derniers jours », puis par mois. Une ligne (`NoteListRow`) : le titre en `bodyStrong`, l'heure (ou le jour) et le début du texte, puis « Réunion, Boutique », en `caption` ; rayon `md`, marge 8 × 12. Choisie, elle est en plein `actionPrimary`. ↑ ↓ passent d'une note à l'autre.
- **Note ouverte** (`NoteDetailView`) : 760 de large au plus, marges de 28. De haut en bas :
  - « Réunion, modifiée hier à 15:40 » en `caption`, « Modifier » (⌘E) et une corbeille ;
  - le titre en `displayL`, sans contour, puis le texte ;
  - « À faire », les tâches rattachées : cochées ici, ouvertes d'un clic, détachées par la croix au survol ;
  - les détails (`DetailRow` : type, projet, étiquettes, date, « Rattacher… » une tâche existante), « Liens » et « Liée depuis », les notes qui la citent ;
  - en bas, la barre de saisie (440 au plus) : « Ajouter une tâche à cette note ».
  - Changer de note : le contenu monte de 8 en fondu.
- **Texte d'une note** (`MarkdownView`) : en `noteBody` ; titres en `displayM` puis `title` ; cases `TaskCheckbox` ; citations avec un filet de 3 en `borderDefault` ; code sur `bgSunken` ; liens [[Titre]] en texte actif. Un double-clic ou « Modifier » passe en édition : `TextEditor` en `noteBody`, contour `focusRing` de 3, le rappel du Markdown et « Lier une note » dessous.
- **Où on en est** (`ProjectStatus`) : en tête du groupe « Documentation » d'un projet, en `Eyebrow` avec « mis à jour hier à 18:05 » en `caption`, puis le texte entier ; le début de la page suit, sans les titres encore vides du modèle. Un clic ouvre la page.
- **Ailleurs** : groupe « Documentation » en haut de la vue d'un projet ; « Prendre des notes » dans la fiche d'une réunion ; notes rattachées dans la fiche d'une tâche. Une note y est une `NoteRow` : icône du type, titre, « Réunion, Boutique, hier à 15:40 ». Elle s'ouvre dans une feuille (`NoteSheet`, 760 × 680), avec « Retour » quand on suit un lien.
- **Note d'avancement** (type Avancement, `chart.line.uptrend.xyaxis`) : « Note d'avancement » en bouton discret dans la carte Documentation d'un projet ; dans l'en-tête de la note, « Copier pour Odoo » en bouton secondaire compact, qui devient « Copiée » avec une coche pendant deux secondes.

## Calendrier

- **Colonnes** : une par jour, du lundi au vendredi, séparées par un trait `borderSubtle`, après une gouttière de 56 pour les heures (`numericS`, texte secondaire ; l'heure courante en `accentText` dans la semaine en cours). Marges de 16 à gauche et 28 à droite.
- **En-tête de jour** : « lun. » et le chiffre, blanc dans un rond `actionPrimary` de 28 pour aujourd'hui, puis une ligne `caption` : l'absence (icône `sun.max`), sinon « 2 h 10 de focus ». À droite, un + discret pour une réunion ou une absence, et le même menu au clic droit.
- **À caler** : les tâches qui tombent ce jour-là et n'ont pas encore de créneau, en retard comprises pour aujourd'hui. Une ligne de 26 sur `surfaceDefault`, rayon `sm`, titre en 12 Medium ; en retard, un triangle et `stateRiskText`. On la glisse dans la grille pour la caler, ou sur un autre jour ; un clic ouvre la fiche. Cinq visibles au plus, puis la rangée défile. Le jour survolé pendant un glisser-déposer prend la teinte active.
- **Grille** : de 8 h à 19 h, étirée sur toute la hauteur, avec au moins 60 par heure (en dessous, elle défile). Réunions en `MeetingBlock`, blocs de travail et focus passé en `DayBlock` ; deux événements qui se chevauchent se partagent la largeur ; heure courante en braise, jamais en couleur d'alerte. Un clic sur un bloc ouvre sa fiche, un clic dans le vide un créneau libre (voir plus haut). Jour d'absence : fond `bgSunken`.

## Navigation

- **Barre latérale** et barre d'outils (voir plus haut). Raccourcis : ⌘1 Ma journée, ⌘2 Calendrier, ⌘3 Notes, ⌘4 Toutes les tâches, ⌘5 Stats, ⌘N saisie complète, ⌘K recherche, ⌃⌘S barre latérale.
- **Réglages** : leur propre fenêtre (680 × 680), depuis le menu Done ou ⌘,.
- **Session** : lancer le focus reste sur Ma journée. Seule la tête change ; la journée, le plan et la barre de saisie restent utilisables, et la barre latérale ne bouge pas. Si l'on change d'écran, la session continue : le minuteur s'affiche à droite de Ma journée dans la barre latérale, et un clic dessus (ou ⌘1) y ramène.
- Le minuteur reste aussi dans la barre de menus, même fenêtre fermée.

## Pomodoro

- **Anneau** (`TimerRing`, sur `ProgressRing`) : 172, trait de 6 à bouts ronds sur `pomodoroTrack`. Il se remplit depuis midi avec le temps écoulé et glisse d'une seconde à l'autre (`DoneMotion.tick`). Au centre, le temps restant en `numericXL` et l'état en `caption` secondaire.
  - Deux tailles (`TimerRing.Size`) : 172 sur Ma journée (`page`) ; 96 dans le panneau de la barre de menus (`panel`), trait de 5, chiffres en `numericL`, état en `micro`.
  - « Prêt » : la piste seule. « Focus » : `pomodoroFocus`. « En pause » et « Interrompu » : `pomodoroPaused`. « Pause » : `pomodoroBreak`. Terminé (le plan du jour, ou un pomodoro dans la barre de menus) : fermé, avec une coche.
  - Aucune couleur d'alerte, même à la fin.
- **Session**, dans la tête de Ma journée : la ligne du haut dit l'état, « En focus » en `accentText`.
  - En focus : « Pause » en principal, « C'est fait » (⌘↩), « Interrompre… » (le menu des raisons), « Bloqué… », et « + 5 min » en discret tant que la rallonge le permet. En pause, « Reprendre » remplace « Pause ».
  - Interrompu : « Interrompu, urgence, depuis 02:10 », le champ de reprise, « Reprendre », « Choisir autre chose », « Tâche urgente… ».
  - Pause : « Lève les yeux de l'écran », « Ensuite : « … » », et « Passer la pause », sauf si elle est obligatoire.
- **Fin de pomodoro** (`OutcomeView`, composant `PomodoroDone` de la référence) : carte de verre de 300 (`doneRaised`, rayon `sheet`, marges 26 × 18 × 18), au centre de Ma journée, qui reste visible dessous. Tout est centré, et tout le texte est en `textPrimary` : `textSecondary` n'est pas assez lisible sur le verre.
  - Anneau de 64 fermé, coche en `textPrimary`. « Pomodoro terminé » en `displayM`, puis « 50 min sur « … » » en `body`, et « 3e pomodoro aujourd'hui » en `accentText`. Un pomodoro est un minuteur mené au bout, rallonges comprises (`Stats.pomodoros`).
  - Un seul champ, « À retenir, ou où tu en es » : cochée, la tâche garde cette ligne comme phrase « À retenir » ; laissée ouverte, elle la réaffiche au retour.
  - Les boutons l'un sous l'autre : « Faire une pause de 5 min » en principal (Entrée), parce qu'elle ne coche rien ; « Cocher la tâche » (⌘↩, comme pendant la session) ; puis, en `compact` sur une ligne, « + 5 min », « Bloqué… » et « Arrêter là ».
  - Étape cochée en avance : même carte, « Étape terminée », le champ « À retenir, en une phrase », ce qui vient ensuite, « Enchaîner, 12:30 restantes » en principal, « Pause d'abord » et « Arrêter là ». Toutes les étapes faites : « Cocher la tâche ».
  - Mouvement : quand le minuteur sonne, l'anneau de la page se ferme (900 ms), puis la carte monte de 40 en rebond (`settle`), la coche se trace 260 ms après et l'éclat part. Une tâche cochée d'un clic, ou un retour sur Ma journée, montre la carte tout de suite.
- **Barre de menus** : image « template » du système. Au repos, le glyphe de Done, ou `sun.max` une fois le plan du jour bouclé, monochrome comme toutes les icônes de la barre. En concentration, un mini-anneau de 16 qui se remplit comme celui de Ma journée, et le temps restant ; à l'arrêt et en pause, les icônes pause et tasse ; à la fin, l'anneau plein et « Fini ».
- **Panneau de la barre de menus** (`MenuBarView`) : Ma journée en réduction, 320 de large sur `bgCanvas`, marges 16 × 14, écart de 12. Les mêmes textes (`AppModel.nextActionLabel`, `actionLine`, `nextUp`), le même anneau et les mêmes boutons que la page.
  - La date en `title`, « semaine 46 » à la suite en `body` secondaire.
  - La saisie en pilule de 40 sur `surfaceDefault`, contour `focusRing` de 2 quand elle a le curseur : un +, le champ, l'envoi de 28. Dessous, les puces comprises, puis « Dans : Inbox » (`ListMenu`) et « Détails… ». Après un ajout, « Ajoutée à l'Inbox » et une coche prennent la place du texte, jusqu'à la saisie suivante.
  - Un groupe (`doneCard`, marge 16) qui change avec la phase : la ligne du haut en `label`, le titre, sa ligne de contexte en `caption`.
    - Au repos : la prochaine action en `displayM`, « Lancer le focus » (ou la pause due d'abord) et la réunion en cours ou dans l'heure ; sinon « Pas encore de plan », « Tout le plan attend », la réunion trop proche, « Tout le plan est fait » ou le jour de congé.
    - En session et en pause : le titre en `title` et l'anneau de 96 à droite ; Pause ou Reprendre en principal, et C'est fait ; « Passer la pause » quand elle n'est pas obligatoire.
    - En fin de pomodoro : l'anneau fermé, « Faire une pause de 5 min » en principal, « Cocher la tâche » et « + 5 min ». Le reste se fait dans Done.
  - « Plan du jour, 2 sur 5 » et le focus du jour en 12, sur une `ProgressBar`, en braise une fois le plan bouclé.
  - En pied, sous un `Hairline`, « Ouvrir Done ⌘O » et « Quitter ⌘Q » en boutons discrets.

## Saisie d'une tâche

- **Formulaire de capture** (`CaptureForm`) : la fiche d'une tâche, vide, sur 560 de large. `Eyebrow` « Nouvelle tâche », titre en `displayM` sans contour, notes, carte des détails (`TaskDetailsCard` : liste, étiquettes, priorité, type, échéance, répétition), puis la carte des étapes. Annuler et Ajouter (⌘ Entrée). La fiche d'une tâche existante (`TaskEditorSheet`) reprend les mêmes composants, avec les lignes « Bloquée » et « Préparée par Claude » en plus. Un réglage qui demande une explication la porte sous son nom, en `caption` (`DetailRow(_:note:)`).
- **Fenêtre flottante** (`QuickCapturePanel`) : 560 de large, posée un peu au-dessus du centre de l'écran où se trouve la souris, au niveau flottant, sans faire passer Done au premier plan. Fenêtre sans bordure, sur `bgCanvas`, rayon `popover`, trait `borderDefault` de 0,5 et ombre du système. Pas de verre : elle se pose sur n'importe quelle app, et ce qu'on tape doit rester lisible.
  - Elle s'ouvre en une ligne (`QuickCaptureLine`), et la fenêtre est le champ : pas de cadre dans le cadre. Même anatomie que la barre de saisie de Ma journée : un +, le texte en 17, les puces comprises, l'envoi de 34 ; dessous, « Dans : Inbox » et « Détails… ⌘↩ ». Entrée ajoute et ferme.
  - ⌘ Entrée ou « Détails… » déplie le formulaire complet (`CaptureForm`) dans la même fenêtre, qui grandit vers le bas, comme à chaque étape ajoutée. « Détails… » de la barre de menus l'ouvre directement dépliée.
- **Barre de saisie** de Ma journée et des listes : Entrée ajoute, la fin du titre est lue par `QuickEntry`.
- **Lecture du titre** (`QuickEntry`, `QuickEntryHint`) : quand la fin du titre dit une échéance, une priorité, une étiquette ou une répétition, les puces lues arrivent en rebond : à droite du texte dans les barres de saisie, sous le champ dans la barre de menus, et sous le champ après « Compris » dans le formulaire.

## Stats

- **Semaine** : la période et ses flèches sont dans la barre d'outils (`WeekNavigation`).
- **Ordre** : la semaine d'abord (chiffres, tâches faites, projets et interruptions), puis les deux groupes sur quatre semaines.
- **Bande de chiffres** (`MetricStrip`) : Tâches faites, Temps de focus, Pomodoros, Plans bouclés (« 3 sur 5 »).
- **Tâches faites**, sur toute la largeur : l'écart avec la semaine d'avant en `caption`, puis une ligne de 36 par jour (`FinishedDayRow`) : chevron, « Jeudi 17 » en `bodyStrong`, la barre, « 5 tâches », « 1 h 15 de focus ». Le dernier jour où une tâche a été cochée est déplié à l'arrivée.
  - **Barre** (`EffortBar`) : 10 de haut, bouts ronds, segments séparés de 2. `accent` pour les tâches faites avec minuteur, `stateActive` sans minuteur, `chart2` pour les express ; la légende, avec ses comptes, est à droite de l'en-tête. L'échelle va au plus grand jour de la semaine, cinq tâches au moins.
  - **Tâche** (`FinishedTaskRow`) : pastille de 8 de la même couleur, titre entier, puis le projet et le focus en `caption`, la phrase « À retenir » dessous, l'heure à droite. Un clic ouvre la fiche.
- **Temps de focus** et **Tes meilleures heures**, côte à côte, sur les quatre semaines qui finissent avec celle qu'on regarde. En tête de chaque groupe, un chiffre en `numericL` et une ligne de `caption` : le total de la semaine, l'écart avec celle d'avant et la moyenne de pomodoros par jour travaillé, les deux heures d'affilée les plus concentrées. À droite de l'en-tête de la courbe, la série, « 5 jours d'affilée », en `accentText`.
  - **Courbe** (`FocusCurve`, dessinée à la main) : 150 de haut, trait de 2,5 en `stateActive`, aire à 10 %, trois filets `borderSubtle` et leurs graduations en `micro`, la date de début de chaque semaine dessous. Un jour par point ; un week-end sans session n'y est pas. Au survol, un point de 12 et une bulle de verre de 26, « Mar. 15 déc., 2 h 55 ».
  - **Créneaux** (`SlotMap`) : une case de 26 par jour et par heure, rayon `xs`, écart de 3, de `chart0` (aucun pomodoro) à `chart4` (quatre ou plus), avec la légende dessous et la valeur au survol. De 8 h à 18 h, élargi à ce qui a servi ; le week-end seulement s'il a servi.
- **Projets et étiquettes**, sur la semaine : un tableau à deux colonnes, Tâches et Focus (`TotalRow`), huit lignes au plus, la dernière pour « Autres ». Pas de barre : un projet fait de petites tâches y paraîtrait vide. Un zéro est en `textSecondary`.
- **Interruptions**, sur la semaine : le nombre, puis une barre (`ProgressBar`) par raison, le nom et la valeur en `caption`.
- **Mouvement** : à l'arrivée et quand on change de semaine, la courbe se découvre de gauche à droite et les barres poussent (`draw`, 700 ms). Avec « Réduire les animations », tout arrive en fondu.

## Bilan du soir et découpage

- **Bilan du soir** (`ReviewSheet`, 660 × 620) : `Eyebrow`, « Ta journée » en `displayM`, une bande de chiffres (temps de focus, sessions, tâches faites, interruptions), puis « Pas terminé » et « Terminé aujourd'hui » en `GroupCard`. Ce dernier reprend tout ce qui a été coché dans la journée : le titre entier, et dessous le champ « À retenir » (`TakeawayField`), sans cadre, en `body` secondaire, enregistré au fil de la frappe ; les express à la fin, sans champ. Tant qu'on écrit, Entrée valide la phrase et ne termine pas la journée. Chaque tâche non finie va à « Demain » ou « Plus tard » (`DoneSegmented`). Plan terminé ou absent : un `NoticeBox`.
- **Découpage** (`BreakdownSheet`, 540) : la question en `displayM`, la tâche, puis les étapes numérotées (`NumberTile`) dans un groupe, sans filet entre elles. Entrée ajoute une ligne, ⌘ Entrée valide.

## Brouillons de Claude

Maquette : `docs/design/macos/maquettes/brouillons-de-claude.html`. Code : `DraftViews.swift`.

- **Feuille** (`DraftSheet`, 560 de large) : `Eyebrow` « Brouillon de Claude » ou « Question de Claude » avec le moment où Claude l'a écrit, puis la tâche en `displayM`. L'écran tient la feuille, jamais la ligne : elle reste ouverte si la prochaine action change.
- **Brouillon** : le texte en `noteBody` sur un aplat `surfaceDefault`, rayon `lg`, anneau `focusRing` de 3 quand on l'édite. Il grandit de 92 à 320, puis défile. Sans mise en forme, parce que ce qu'on lit est ce qu'on colle. Dessous, « À vérifier » en liste et « D'après » en `caption`, avec les liens vers les notes.
- **Un seul bouton bleu à la fois** : « Copier », puis « Cocher la tâche » une fois le texte copié, avec « Copié, prêt à coller » à sa gauche. Corriger le texte ramène « Copier ». Un double clic ne coche pas (0,6 s). ⌘ Entrée suit le bouton.
- **Question** : la question en `noteBody`, un champ « Ta réponse » déjà actif, puis « Ajouter à la tâche » (Entrée).
- **Refuser** : « Jeter » ou « Ignorer », en bouton simple à gauche, sans confirmation. Le fichier part à la corbeille du Mac.

## Logo

Revu avec la v8 pour rejoindre la direction macOS natif. Carré arrondi blanc, qui descend vers un gris très clair (#FFFFFF à #E9E9EE). Dessus, l'anneau du minuteur presque fermé (300° depuis midi, trait de 56 sur 824) dans le bleu des boutons (#4A9DF6 à #1166CC), sur une piste d'encre à 8 %, et une coche en encre #1D1D1F au centre : le minuteur qui se termine, et la tâche faite. L'icône se lit à 16 px sans changer de trait. Ne pas la recolorer : le bleu est celui d'`actionPrimary`, et la braise reste réservée au minuteur dans l'app.

- Sources vectorielles : `docs/design/icon.svg` (icône de l'app) et `docs/design/glyph.svg` (glyphe à une encre).
- Dans l'app : l'asset `AppIcon` (Dock et Finder) et l'asset `DoneGlyph`, image « template » de la barre de menus.
- La couleur d'accent du système (`AccentColor`) reprend `actionPrimary` : #1573DD dans les deux thèmes.

## Écarts assumés avec la référence macOS

La référence a été écrite depuis un état de Done plus ancien. Ce qu'elle ne montre pas, et que Done garde :

- **Ma journée allégée** : l'écran cible est la version à trois blocs (prochaine action, journée, plan du jour), pas la version à cinq de la fiche ; les chiffres clés restent dans Stats et les notes dans Notes.
- **Étiquettes**, dans la barre latérale sous les projets.
- **Express**, à côté du plan du jour, avec « depuis 3 j » au lieu du jour de création.
- **Salutation variée** (`DayGreeting`), à la place du seul « Bonjour ».
- **« Interrompre » et « Bloqué… »** pendant une session, et « C'est fait » plutôt que « Terminer ».
- **Changer de tâche et passer** : deux boutons à icône à côté de « Découper… ».
- **Fin de pomodoro** : la carte porte aussi le rang du pomodoro, la note de reprise, « + 5 min », « Bloqué… » et « Arrêter là ».
- **Genres de la barre de saisie** : le + ouvre le choix entre tâche, note et réunion.
- **Journée à plat sans défilement** : les heures se resserrent, et un bloc trop étroit écrit son titre à sa droite.
- **Pas de vues Jour et Mois** au calendrier : Done garde la semaine.
- **À caler** en haut de chaque jour, au lieu d'un panneau à part : l'échéance dit déjà le jour.
- **« Modifier… » dans la fiche d'un bloc**, à la place de « Fermer » : un clic à côté ou Échap la ferme.
- **Notes : le texte avant les détails**, et les tâches rattachées sous « À faire », avec leur vraie case.
- **Stats : toutes les tâches cochées**, jour par jour, avant les courbes ; la bande de chiffres montre le temps de focus plutôt que « Par jour travaillé », qui passe sous la courbe. Et la comparaison en phrase (« 45 min de plus qu'à ce moment la semaine dernière ») plutôt qu'un écart signé.
- **Bulle de la courbe avec le jour**, en plus de la valeur : la courbe n'a pas de date par point.
- **Listes en groupes**, pas en tableau triable (`Table`) : l'ordre est celui qu'on a rangé à la main.
- **macOS 14** reste le minimum : le verre du système vient avec macOS 26, un matériau le remplace avant.
- **Cocher laisse une seconde**, et la ligne cochée descend de 12 en s'effaçant.
- **Recherche ⌘K** : le raccourci est rappelé dans le texte d'aide du champ, celui du système n'ayant pas de place à droite.
- **« Nouveau projet »** : un + à droite de l'intertitre « Projets ».
- **`NavItem` à la main** dans la barre latérale, au lieu de la `List` du système, pour garder un seul bleu plein et le dépôt de tâches.
- **Pas de touche Entrée globale** pour lancer le focus : Ma journée a un champ de saisie et des listes au clavier.

## Historique

- v8 « macOS natif » (décembre 2026) : police du système, gris neutres, un seul bleu, verre sur la navigation, contenu sur des aplats. Référence dans `docs/design/macos/`.
- v7 « Mymind » (novembre 2026) : toile presque blanche, encre graphite, braise et cobalt ; Newsreader, Nunito Sans et Courier Prime ; écran Ma journée et rail. Gardée pour mémoire dans `docs/design/mymind/`.
- v6 « Jardin » : papier crème, vert profond, tournesol ; Fraunces pour l'affichage ; mouvement des réussites. Gardée pour mémoire dans `docs/design/jardin/`.
- v5 : neutres froids, indigo, une seule famille (Archivo). Gardée dans `docs/design/Done-Design-System-v5.html`.
- v4 : l'export Claude Design d'octobre 2026, gardé dans `docs/design/Done-Design-System-v4.html`.
