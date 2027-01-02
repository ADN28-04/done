# Guide du projet Done

Ce guide explique comment faire évoluer Done sans le casser : où est quoi, comment le construire et le vérifier, et la méthode de travail suivie depuis le début. Il s'adresse à toute personne ou toute IA qui reprend le code, qu'elle tourne dans le cloud ou en local sur le Mac (voir `ia-locale.md`).

Les règles d'architecture détaillées sont dans `CLAUDE.md`, à la racine. Ce guide ne les répète pas toutes : il les met en ordre et ajoute ce qui ne se voit pas dans le code.

## Les documents du projet

| Document | Ce qu'il contient | Quand le lire |
|---|---|---|
| `README.md` | Installer, lancer, brancher Claude, où sont les données | Pour utiliser l'app |
| `CLAUDE.md` | Règles d'architecture et conventions, fichier par fichier | Avant toute modification du code |
| `AGENTS.md` | Le point d'entrée court pour une IA de code, quelle qu'elle soit | Au début de chaque session d'IA |
| `docs/vision.md` | Le problème que Done résout, et ce qui compte comme un succès | Avant de proposer une fonctionnalité |
| `docs/spec.md` | Fonctionnalités actuelles, plus tard, hors périmètre ; écrans et parcours | Avant de proposer une fonctionnalité |
| `docs/questions.md` | Les règles à valider à l'usage, et ce qui a été tranché | Avant de changer une règle de comportement |
| `docs/design-system.md` | Couleurs, typographie, mesures, mouvement, composants, écrans | Avant toute modification d'interface |
| `docs/design/macos/` | La référence du design (tokens, fiches, écran cible) et les maquettes validées ; `mymind/` et `jardin/` gardent les versions précédentes | Pour une nouvelle interface |
| `docs/dependances.md` | Tout ce dont Done dépend : système, frameworks, fichiers, réglages, outils | Pour installer, déboguer ou migrer |
| `docs/ia-locale.md` | Faire tourner la maintenance avec une IA locale | Pour travailler sans IA dans le cloud |

## Done en bref

App macOS personnelle, en SwiftUI et SwiftData, pour macOS 14 et plus récent : une liste de tâches simple et un minuteur Pomodoro. Le matin, on choisit trois tâches ; ensuite, Ma journée montre la prochaine action concrète et lance le minuteur.

Trois principes guident toutes les décisions :

1. **Tout reste sur le Mac.** Pas de serveur, pas de compte, aucun appel réseau, pas d'IA intégrée.
2. **Simple et prévisible.** Moins de charge mentale plutôt que plus de fonctions. La spec classe ce qui est hors périmètre ; on la relit avant d'ajouter quoi que ce soit.
3. **Claude passe par un connecteur local** (`Done --mcp`), et ne supprime jamais rien.

Environ 20 000 lignes de Swift, sans aucune dépendance externe.

## Organisation du code

```
Done/
  App/        point d'entrée (Launcher : l'app, ou le connecteur avec --mcp), scène, fenêtre, barre de menus
  Core/       logique pure : tâches, règles de choix, stats, notes, rituels, protocole MCP et outils
  Data/       modèles SwiftData (plan du jour, sessions, interruptions)
  State/      AppModel (tâches, plan, notes de reprise…), FocusEngine (minuteur), NoteBook, IdleWatcher
  Services/   fichiers, notifications, Rappels, raccourci global, « Ne pas déranger », appels AppKit
  Views/      écrans SwiftUI ; Theme.swift porte tout le design system
  Assets.xcassets/  icône, couleur d'accent, glyphe de la barre de menus
```

### Qui a le droit d'appeler qui

```
Views ──► State ──► Core
  │         │
  └────► Services ──► Core
App ──► tout (assemble l'app au lancement)
```

- **`Core` ne dépend de rien d'autre que Foundation.** Pas de SwiftUI, de SwiftData ni d'AppKit. C'est ce qui permet de tester la logique hors de l'app, et c'est la règle la plus importante du projet.
- **`State` porte l'état observable** (`@Observable @MainActor`) et applique les opérations pures de `Core`. Toute modification des tâches passe par `AppModel.commit`, qui relit le fichier si le connecteur l'a changé, reconstruit l'index et réécrit `tasks.json`.
- **`Services` parle au système** (fichiers, notifications, EventKit, Carbon, `/usr/bin/shortcuts`). `SystemBridge` est le seul fichier de logique qui importe AppKit.
- **`Views` n'invente aucune règle.** Une règle de calcul qui apparaît dans une vue doit descendre dans `Core`.

### Les flux à connaître

- **Une tâche est cochée :** vue → `AppModel.completeSoon` (une seconde pour l'animation) → `TaskStore.complete` (pur) → `AppModel.commit` → `TaskStorage` réécrit `tasks.json`.
- **Une session de focus :** `FocusEngine.start` → phases via `transition(to:)` (jamais en assignant `phase`) → une `FocusSession` en SwiftData → stats.
- **Claude change une tâche :** `Done --mcp` écrit `tasks.json` sous verrou → `FolderWatcher` réveille l'app → `AppModel` relit le fichier.
- **Le plan du jour :** en SwiftData dans l'app, publié dans `plan.json` pour le connecteur ; une demande de Claude arrive dans `plan-request.json`, que l'app applique puis efface.
- **Claude reprend le fil :** une session se termine → `FocusEngine.finishRecord` → `AppModel.publishActivity` réécrit `activity.json` ; `get_activity` le croise avec `tasks.json` et les notes ; `update_project_status` garde le résumé sur la page du projet, que `NoteBook` relit.

## Construire, lancer, installer

Il faut un Mac sous macOS 14 ou plus récent et Xcode 26 ou plus récent (détails dans `dependances.md`).

Toutes les commandes se lancent à la racine du dépôt, le dossier qui contient `Done.xcodeproj`. Ce dossier peut être déplacé librement : aucun fichier du projet ne contient de chemin absolu. Sur le Mac de développement, il est dans `~/Documents/Projets Perso/Done` ; le chemin contient une espace, donc des guillemets :

```bash
cd "$HOME/Documents/Projets Perso/Done"
```

| Besoin | Commande ou geste |
|---|---|
| Lancer depuis Xcode | Ouvrir `Done.xcodeproj`, ⌘R |
| Tout vérifier : règles, tests, compilation | `./scripts/verifier.sh` |
| Vérifier seulement que tout compile, sans Xcode ouvert | `xcodebuild -project Done.xcodeproj -target Done -configuration Debug SYMROOT="$PWD/build" CODE_SIGNING_ALLOWED=NO -quiet build` |
| Lancer les tests de la logique pure | `swift test` |
| Installer la version finale dans Applications | `./scripts/install.sh` |
| Remettre le logo dans les notifications | `./scripts/reset-notification-icon.sh` |

La commande `xcodebuild` est celle qu'une IA doit lancer après chaque modification : elle compile toute l'app et affiche les erreurs avec le fichier et la ligne. `CODE_SIGNING_ALLOWED=NO` évite toute question de signature ; le dossier `build/` est ignoré par git.

Le projet Xcode utilise un **dossier synchronisé** : un fichier ajouté dans `Done/` est compilé tout seul. Ne pas modifier `project.pbxproj` à la main, sauf pour un réglage de projet que l'on ne peut pas faire autrement.

## Vérifier une modification

Une modification se vérifie en trois temps. Les deux premiers tiennent en une commande, `./scripts/verifier.sh`, qui vérifie aussi deux règles d'or (`Core` n'importe que Foundation, aucun appel réseau) et garde ses journaux dans `build/verifier/`. Aucune modification ne part sans « Tout est vert ».

1. **La compilation**, avec la commande `xcodebuild` ci-dessus. Sous Linux, le script la saute : elle demande un Mac.
2. **Les tests**, avec `swift test` à la racine. `Package.swift` compile `Done/Core` seul, sans l'app, et lance les tests de `Tests/DoneCoreTests` : tâches (`TaskStore`), choix (`Planner`), blocs de travail (`TaskStore.nextWorkBlock`), stats, saisie rapide, répétitions, express, notes d'avancement, brouillons de Claude et connecteur. Ils tournent sur le Mac (Xcode installé) comme sous Linux, ce qui permet aux sessions dans le cloud de les lancer. Une règle de `Core` ajoutée ou changée vient avec son test.
3. **L'usage réel**, sur le Mac : refaire le parcours touché (cocher, lancer une session, ouvrir la feuille modifiée), en clair et en sombre, et en petite fenêtre (1100 × 680) pour une interface.

## La méthode de travail

C'est la méthode suivie depuis le début du projet. Elle vaut pour une personne comme pour une IA.

1. **Cadrer.** Relire `vision.md` et `spec.md`. Une idée hors périmètre se discute avant de se coder.
2. **Proposer un plan, puis attendre l'accord.** Le plan liste les étapes, les choix à trancher avec une recommandation, et ce qui ne sera pas fait. Rien n'est codé avant l'accord.
3. **Pour une interface nouvelle, une maquette d'abord.** Une page HTML interactive, en clair et en sombre, aux couleurs et polices du design system, rangée ensuite dans `docs/design/macos/maquettes/` avec une ligne dans son `README.md`. On code seulement la version validée.
4. **Une étape, un commit.** Chaque étape du plan se compile, se vérifie et se commite à part, avec un message en français : un titre court, puis ce qui change et pourquoi.
5. **Mettre la documentation à jour dans le même commit** (voir plus bas).
6. **S'arrêter pour le test.** Après une étape visible, on pousse et on attend le retour d'usage avant la suivante.

### Branches

Le travail se fait sur une branche, jamais directement sur la branche par défaut. Avant de commencer : `git fetch origin`, puis `git switch` sur la branche de travail et `git pull`. On pousse avec `git push -u origin <branche>`.

### Les retours d'usage

Un retour (« c'est coupé », « ce n'est pas harmonieux ») se traite comme un petit chantier : trouver la cause, la dire en une phrase, corriger à la source (souvent un composant partagé) et vérifier les autres écrans qui utilisent le même composant.

## Recettes

### Ajouter un champ à une tâche, un projet ou une réunion
1. Le champ dans la structure de `Core/Tasks.swift` (ou le fichier du type), avec une valeur par défaut.
2. Sa lecture dans `init(from:)`, tolérante : un fichier ancien sans ce champ doit s'ouvrir.
3. Son écriture dans `encode(to:)`.
4. Les opérations dans `TaskStore`, en fonctions pures.
5. Le connecteur s'il doit le lire ou l'écrire : `ConnectorTools` et `ConnectorCatalog`.
6. L'export (`TaskExport`) s'il apporte une information utile.

### Ajouter un réglage
1. La clé dans `SettingsKey` et la valeur par défaut dans `Rules` (`Core/Rules.swift`).
2. Sa lecture dans `Rules.current`, avec la valeur par défaut si la clé est absente.
3. La ligne dans `SettingsView`, avec `@AppStorage`.

### Ajouter un outil au connecteur
1. Le cas dans le `switch` de `ConnectorTools.call`.
2. Sa fiche dans `ConnectorCatalog.catalog` : nom, titre, description en français, schéma, lecture seule ou non.
3. Une erreur à montrer à Claude est une `ToolFailure`.
4. **Aucun outil ne supprime.** Pas d'exception.
5. Un outil qui rend des notes passe par `readableNotes` et `TaskStore.isReserved` : rien d'une tâche réservée ne sort, à part son titre et de quoi planifier. L'ajouter à `testReservedTaskShowsOnlyItsTitle`.

### Ajouter un écran, une carte ou un composant
1. Les règles de calcul dans `Core`, les composants dans `Theme.swift` ou `Components.swift`.
2. Seulement les rôles de couleur, les styles de texte et les mesures du design system. Aucune couleur ni police en dur.
3. `accessibilityReduceMotion` lu par toute vue animée, avec `DoneMotion` pour les durées.
4. Textes en français, courts, sans point d'exclamation.

### Ajouter une police
Le design system n'utilise que la police du système : une police embarquée se discute avant de se coder.

1. Le fichier `.ttf` statique dans `Done/Fonts`, enregistré au lancement par `CTFontManagerRegisterFontsForURL`.
2. Sa licence dans `docs/fonts/`.
3. Un accès nommé dans `Theme.swift`, documenté dans `design-system.md` et `CLAUDE.md`.

### Ajouter un test
1. Le fichier du thème dans `Tests/DoneCoreTests/` (`TaskStoreTests`, `PlannerTests`…), ou un nouveau fichier `<Sujet>Tests.swift`.
2. Des dates fabriquées par `day(_:_:)` de `TestSupport.swift` (décembre 2026, le 14 est un lundi), jamais `.now` : le résultat ne dépend ni du jour ni du fuseau horaire.
3. Un nom de test qui dit la règle (`testExpressNeverEntersPlan`), et un message en français sur les vérifications qui ne parlent pas d'elles-mêmes.
4. Le connecteur se teste sur l'espace en mémoire de `ConnectorTests.swift`, sans fichier.
5. `State`, `Services` et les vues ne sont pas couverts : ce qui mérite un test descend dans `Core`.

### Ajouter une notification
Dans `Services/Notifier.swift` : une catégorie avec ses actions, un identifiant, et le traitement de la réponse dans `userNotificationCenter(_:didReceive:)`, qui appelle un rappel (`onIdleStart`, `onWorkBlock`) relié à `AppModel` dans `DoneApp`. La règle de « quand » va dans `Core` (exemples : `MeetingReminder`, `IdleReminder`, `WorkBlockReminder`).

## Les règles à ne jamais enfreindre

- `Core` reste pur.
- Les tâches changent par `TaskStore` puis `AppModel.commit`, jamais autrement.
- Tout nouveau champ JSON a une valeur par défaut à la lecture.
- Le connecteur ne supprime rien, et ne rend jamais les notes d'une tâche réservée.
- Aucune couleur, police ou animation en dur hors de `Theme.swift`.
- Aucun appel réseau, aucune dépendance externe.
- Aucune donnée de travail réelle (tâches, noms de collègues) dans le code, les tests ou les commits.
- La sortie standard du mode `--mcp` est réservée au protocole ; les messages vont sur la sortie d'erreur.
- Les phases du minuteur changent par `FocusEngine.transition(to:)`.

## Pièges connus

Ces problèmes sont déjà arrivés ; les reconnaître fait gagner du temps.

- **« 'Done.xcodeproj' does not exist ».** La commande est lancée hors de la racine du dépôt. Faire d'abord le `cd` ci-dessus, avec les guillemets.
- **Un chemin avec une espace.** Toujours entre guillemets dans le Terminal (`"$PWD/build"`, `"$HOME/Documents/Projets Perso/Done"`). Les scripts de `scripts/` le font déjà ; un nouveau script doit faire de même.

- **Des puces qui écrasent un titre.** Dans une carte ou une feuille étroite, une rangée de puces qui ne rétrécit pas pousse le titre à zéro et élargit la carte. Dans ces endroits, `TaskRowContent` garde sa disposition `compact` : priorité, type et durée suivent la liste dans une phrase qui se coupe, et seule l'échéance reste à droite. Les colonnes fixes (`columns`) sont pour l'écran Listes, qui a la place ; il passe à `compact` quand son panneau de détail le resserre.
- **`onKeyPress` autour d'un champ de texte.** Une vue qui écoute Espace ou Entrée les reçoit avant le champ qu'elle contient : une espace tapée dans une note cocherait la tâche choisie. Poser ces raccourcis sur la liste seule, pas sur la page qui contient aussi des champs (`HomeView`, `TaskListView`).
- **Une feuille demandée depuis un popover.** Présentée pendant que la fiche est encore ouverte, elle peut ne pas apparaître. Fermer la fiche, puis demander la feuille au tour suivant (`Task { … }`), et la présenter depuis la vue qui porte la grille (`gridSheets`).
- **Une carte qui déborde de sa colonne.** Un `.frame(width:)` ne coupe pas son contenu : un enfant trop large dépasse des deux côtés. Chercher l'enfant qui ne peut pas rétrécir.
- **Une ligne choisie d'office.** Une sélection au clavier posée à l'ouverture colore une ligne sans action de la personne. La sélection n'apparaît qu'après une flèche ou un clic.
- **`@State` lu dans `App.init`.** Lire l'état d'une vue hors de son corps renvoie une valeur figée. Créer l'objet dans une variable locale, puis le passer.
- **`@Query` dans la barre de menus.** La scène `MenuBarExtra` a besoin de son propre `.modelContainer`.
- **Fenêtre flottante non activante.** Le focus clavier et la taille de la fenêtre se gèrent à la main (`QuickCapturePanel`). Elle est sans bordure : une barre de titre invisible prendrait les clics du haut de la fenêtre. Pas de matériau SwiftUI derrière un texte dans une fenêtre transparente : il ne floute pas forcément l'app du dessous.
- **Le contexte de fichiers lourds.** `Theme.swift` (1 500 lignes) et `ConnectorTools.swift` (900 lignes) sont longs : lire la partie utile, pas tout le fichier.
- **SwiftData et `#Predicate`.** Les prédicats ne capturent que des constantes locales simples. Calculer la valeur avant.

## Garder la documentation à jour

| Ce qui change | Ce qu'on met à jour |
|---|---|
| Une fonctionnalité | `docs/spec.md` (et `README.md` si l'usage change) |
| Une règle à valider à l'usage | `docs/questions.md` |
| Une règle de `Core` | Son test dans `Tests/DoneCoreTests/` |
| Une interface | `docs/design-system.md`, la maquette dans `docs/design/macos/maquettes/` |
| Un fichier, un type ou une règle d'architecture | `CLAUDE.md` |
| Une dépendance, un emplacement de données, un réglage | `docs/dependances.md` |
| La façon de travailler avec une IA | `AGENTS.md`, `docs/ia-locale.md` |
