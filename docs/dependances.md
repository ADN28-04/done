# Dépendances de Done

Tout ce dont Done a besoin pour se construire, tourner et parler aux autres apps du Mac. La réponse courte : **aucune bibliothèque externe**. Done n'utilise que des frameworks Apple, quelques outils du système et des polices embarquées sous licence libre.

## Pour construire

| Élément | Version | Où c'est réglé |
|---|---|---|
| macOS (pour lancer l'app) | 14 Sonoma ou plus récent | `MACOSX_DEPLOYMENT_TARGET = 14.0` dans `project.pbxproj` |
| Xcode | 26 ou plus récent | Le verre du système (`glassEffect`) demande le SDK de macOS 26 ; l'app tourne quand même à partir de macOS 14. Le projet utilise aussi les dossiers synchronisés (format 77) |
| Langage | Swift 5 (mode de langage) | `SWIFT_VERSION = 5.0` |
| Gestionnaire de paquets | aucun | Pas de Swift Package Manager, CocoaPods ni Carthage |

Réglages du projet utiles à connaître :

- **Une seule cible**, `Done`, sans schéma partagé : en ligne de commande, on passe `-target Done` à `xcodebuild` plutôt que `-scheme`.
- **Identifiant** `com.adnan.done`, version 0.1.
- **Signature automatique**, avec l'équipe du développeur. Un Apple ID gratuit (« Personal Team ») suffit. Sans équipe, macOS peut bloquer les notifications.
- **Hardened Runtime** activé, **pas de bac à sable** (App Sandbox) : Done lit et écrit dans `~/Library/Application Support` et lance `/usr/bin/shortcuts`.
- **Info.plist** généré par Xcode, complété par `Done-Info.plist` à la racine (phrases d'autorisation des Rappels).
- **Droits** dans `Done.entitlements` à la racine : `com.apple.security.personal-information.calendars`, exigé par le Hardened Runtime pour lire les Rappels.

Ces deux fichiers restent hors de `Done/` : dans le dossier synchronisé, Xcode les copierait dans l'app comme de simples ressources.

## Frameworks Apple

| Framework | Rôle | Fichiers |
|---|---|---|
| Foundation | Partout : dates, fichiers, JSON, `UserDefaults` | Tous |
| SwiftUI | Toute l'interface | `Views/`, `App/`, `State/` |
| Observation | `@Observable` pour l'état | `AppModel`, `FocusEngine`, `NoteBook` |
| SwiftData | Plan du jour, sessions, interruptions | `Data/Records.swift`, `AppModel`, `FocusEngine`, `DoneApp`, et les vues qui lisent les sessions (`@Query`) |
| AppKit | Fenêtres, presse-papiers, Dock, sons, panneau flottant | `SystemBridge` (seul côté logique), `Theme`, `MenuBarView`, `DayTimeline`, `DayStrip`, `QuickCapturePanel` |
| UserNotifications | Notifications et leurs boutons | `Notifier` |
| EventKit | Lire et vider la liste de capture de Rappels | `RemindersBridge` |
| Carbon (HIToolbox) | Raccourci global de la saisie flottante (`RegisterEventHotKey`) | `GlobalHotKey` |
| Dispatch | Surveiller le dossier des données | `FolderWatcher` |
| UniformTypeIdentifiers | Types de fichiers de l'export | `ExportViews`, `SettingsView` |
| Glibc | Seulement sous Linux, pour `flock` quand ces fichiers y sont compilés | `TaskStorage`, `ConnectorFiles` (import conditionnel) |
| XCTest | Tests de la logique pure, hors de l'app | `Tests/DoneCoreTests` |

`Done/Core/` n'importe que Foundation. C'est voulu et vérifiable : `grep -L "import Foundation" Done/Core/*.swift` ne doit rien renvoyer d'autre, et `grep -l "import SwiftUI\|import SwiftData\|import AppKit" Done/Core/*.swift` ne doit rien renvoyer du tout.

## Outils du système

| Outil | Qui l'appelle | Pourquoi |
|---|---|---|
| `/usr/bin/shortcuts` | `DoNotDisturb` | Lancer les raccourcis `Done Focus On` et `Done Focus Off` |
| `xcodebuild` | `scripts/install.sh` | Compiler la version finale |
| `osascript` | `scripts/install.sh` | Savoir si Done tourne et la fermer proprement |
| `lsregister` (LaunchServices) | `scripts/install.sh`, `scripts/reset-notification-icon.sh` | Ne laisser qu'une copie de Done connue de macOS, pour l'icône des notifications |
| `pgrep` | `scripts/install.sh` | Signaler un ancien connecteur encore lancé par Claude |

## Apps et réglages du Mac

Rien de tout cela n'est obligatoire : Done fonctionne sans, avec moins de confort.

| Élément | Pour quoi | Mise en place |
|---|---|---|
| Notifications | Fin de session, pause, réunion proche, bloc de travail, rappel quand rien n'est lancé, bilan du soir | Accepter à la première demande ; Réglages › Notifications dans Done |
| Raccourcis | « Ne pas déranger » pendant le focus | Deux raccourcis nommés exactement `Done Focus On` et `Done Focus Off` (voir `README.md`) |
| Concentration | Laisser passer les notifications de Done pendant « Ne pas déranger » | Réglages Système › Concentration, apps autorisées |
| Rappels (iCloud) | Capturer depuis l'iPhone | Une liste nommée `Done` (nom réglable), même compte iCloud sur le Mac et l'iPhone |
| Automatisation | Fermer Done pendant l'installation | macOS demande une fois au Terminal le droit de contrôler Done |

## Polices

L'interface est en SF Pro, la police du système : rien à installer, rien d'embarqué dans l'app.

`Assets.xcassets` contient l'icône de l'app (`AppIcon`), la couleur d'accent (`AccentColor`) et le glyphe de la barre de menus (`DoneGlyph`).

## Données sur le disque

Tout est dans `~/Library/Application Support/com.adnan.done/`, sauf la base SwiftData.

| Fichier ou dossier | Contenu | Qui écrit |
|---|---|---|
| `tasks.json` | Tâches, projets, étiquettes, réunions et leurs séries, blocs de travail, absences | Done et le connecteur, sous verrou |
| `.tasks.lock` | Verrou `flock` partagé | Done et le connecteur |
| `Sauvegardes/tasks-AAAA-MM-JJ.json` | Une copie par jour, gardée 30 jours | Done |
| `tasks-illisible-….json` | Fichier mis de côté s'il ne se lit plus, jamais écrasé | Done |
| `plan.json` | Le plan du jour, publié pour le connecteur | Done |
| `plan-request.json` | Un plan demandé par Claude, appliqué puis effacé par Done | Le connecteur |
| `activity.json` | Les sessions de focus terminées des 60 derniers jours (identifiants, début, durée, raisons des interruptions, sans titre), publiées pour le connecteur | Done |
| `Notes/*.md` | Une note par fichier, en-tête entre `---` puis Markdown, brouillons de Claude compris (`type: draft`), « Où on en est » en tête d'une page de projet (sa date dans la clé `status`) ; suppression vers la corbeille du Mac | Done, le connecteur, tout éditeur |
| Base SwiftData | Plan du jour, sessions de focus, interruptions | Done seulement |

La base SwiftData est créée par `ModelContainer` avec sa configuration par défaut : pour une app sans bac à sable, un fichier `default.store` (et ses compagnons `-shm`, `-wal`) directement dans `~/Library/Application Support/`. Le modèle `BacklogSnapshot` n'est plus utilisé mais reste déclaré, pour ouvrir les bases existantes sans migration.

**Sauvegarder Done**, c'est copier le dossier `com.adnan.done` et les fichiers `default.store*`, Done fermée.

## Réglages (UserDefaults)

Domaine `com.adnan.done`. Les clés des réglages sont dans `SettingsKey` (`Core/Rules.swift`) ; les valeurs par défaut viennent de `Rules`.

| Clé | Défaut | Sens |
|---|---|---|
| `rules.quickMinutes` | 15 | Durée d'une session rapide |
| `rules.defaultMinutes` | 25 | Durée d'une session normale |
| `rules.deepworkMinutes` | 50 | Durée d'une session Deepwork |
| `rules.shortBreakMinutes` | 5 | Pause courte |
| `rules.longBreakMinutes` | 10 | Pause après un Deepwork |
| `rules.horizonDays` | 3 | Horizon des candidates du matin |
| `rules.planSize` | 3 | Tâches par jour (de 1 à 5) |
| `rules.reviewHour` | 17 | Heure du bilan du soir |
| `rules.reviewReminder` | activé | Rappel du bilan, du lundi au vendredi |
| `rules.dndEnabled`, `rules.dndOnShortcut`, `rules.dndOffShortcut` | désactivé, `Done Focus On`, `Done Focus Off` | « Ne pas déranger » |
| `rules.meetingReminder`, `rules.meetingReminderMinutes` | activé, 5 (de 1 à 30) | Rappel avant une réunion |
| `rules.endSound` | activé | Son de fin de session et de pause |
| `rules.idleReminder` | activé | Rappel quand rien n'est lancé depuis 20 min |
| `capture.shortcut` | ⌃⌥N | Raccourci global (⌃⌥T, ⌃⌥Espace ou aucun) |
| `reminders.enabled`, `reminders.list` | désactivé, `Done` | Boîte d'arrivée Rappels |
| `sidebar.*` | rien de replié | Barre latérale : repliée ou non (`sidebar.hidden`), sections et projets repliés |
| `home.firstName` | vide | Prénom de la salutation (sinon celui du compte macOS) |
| `home.lastOpen`, `home.greeting.*` | vide | Mémoire de la salutation |
| `resume.notes` | vide | Notes de reprise, par tâche |
| `review.lastDay`, `review.carryOver` | vide | Bilan du soir et report vers le lendemain |

Une clé absente prend la valeur par défaut de `Rules` : on peut donc ajouter un réglage sans migration.

Pour tout remettre à zéro pendant un test : `defaults delete com.adnan.done` (Done fermée). Cela n'efface ni les tâches ni les notes.

## Connecteur Claude (MCP)

| Élément | Valeur |
|---|---|
| Exécutable | `/Applications/Done.app/Contents/MacOS/Done --mcp` |
| Transport | Entrée et sortie standard, JSON-RPC, un message par ligne ; messages humains sur la sortie d'erreur |
| Réseau | Aucun |
| Inscription dans Claude, l'app de bureau | `~/Library/Application Support/Claude/claude_desktop_config.json`, clé `mcpServers.done` (Réglages › Claude › Ajouter, l'ancien fichier gardé en `.bak`) |
| Inscription dans Claude Code | `claude mcp add --scope user done -- '/Applications/Done.app/Contents/MacOS/Done' --mcp` |
| Autres clients MCP | Même commande et mêmes arguments ; voir `docs/ia-locale.md` |

Les 25 outils, sans aucune suppression :

- **Lecture** : `get_overview`, `get_activity`, `list_tasks`, `get_task`, `list_projects`, `get_calendar`, `list_notes`, `read_note`.
- **Écriture** : `create_task`, `update_task`, `complete_task`, `reopen_task`, `set_today_plan`, `create_project`, `update_project`, `update_project_status`, `rename_tag`, `create_note`, `update_note`, `write_draft`, `add_meeting`, `update_meeting`, `add_work_block`, `update_work_block`, `set_absence`.

`write_draft` écrit le brouillon d'une tâche ou pose une question. Dans `get_overview`, `list_tasks` et `get_task`, `draft_state` dit où en est une tâche ouverte (`ready`, `question`, `edited`, `declined`), et `private` marque une tâche réservée, dont aucun outil ne rend les notes ni la phrase « À retenir » (`takeaway`).

`get_activity` rassemble ce qui s'est passé sur une période : tâches cochées et leur phrase, en cours, bloquées, ajoutées, notes, brouillons corrigés ou jetés, réunions, temps de focus, et « Où on en est » des projets qui ont bougé. Sans `since`, elle part du jour ouvré précédent, ou de la dernière mise à jour d'un « Où on en est » si elle est plus ancienne (14 jours au plus). `update_project_status` réécrit cette section, et elle seule, sur la page du projet.

Le catalogue et le mode d'emploi donné à Claude sont dans `Core/ConnectorCatalog.swift`.

## Outils de développement

| Outil | Rôle |
|---|---|
| `scripts/install.sh` | Compile en Release, remplace `/Applications/Done.app`, relance Done |
| `scripts/reset-notification-icon.sh` | Fait oublier à macOS les anciennes copies de Done |
| `scripts/verifier.sh` | Vérifie avant un commit : règles d'architecture (`Core` pur, aucun appel réseau), `swift test`, puis compilation Debug sans signature (sur le Mac seulement), dont il efface ensuite l'app produite. Journaux dans `build/verifier/` ; code de sortie 1 si quelque chose échoue |
| `.gitignore` | Ignore `build/`, `.build/`, `.swiftpm/`, `DerivedData/`, `xcuserdata/`, `*.xcuserstate` et `.DS_Store` |
| `Package.swift` | Paquet Swift (outils 5.9, macOS 14) qui compile `Done/Core` seul, sous le nom `DoneCore`, pour ses tests. Il ne touche pas au projet Xcode |
| `swift test` | Lance les tests de `Tests/DoneCoreTests`. Sur le Mac, il faut Xcode ; sous Linux, une chaîne Swift 5.10 ou plus récente suffit. Les fichiers de construction vont dans `.build/`, ignoré par git |
