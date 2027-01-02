# Done

App macOS personnelle qui réunit une liste de tâches et un minuteur Pomodoro. Le matin, je choisis mes trois tâches les plus importantes. Ensuite, Ma journée me montre d'abord une chose : la prochaine action concrète, avec un minuteur adapté, et autour, la journée sur un seul écran.

Tout reste sur le Mac : pas de compte, pas de synchro, pas de service tiers.

Le cadrage est dans `docs/` : `vision.md` (le problème), `spec.md` (fonctionnalités, écrans, données) et `questions.md` (ce qui reste ouvert). Le design est décrit dans `design-system.md` (v8 « macOS natif », mise en place étape par étape), avec sa référence dans `docs/design/macos/` et les versions précédentes dans `docs/design/` (la v7 dans `mymind/`, la v6 dans `jardin/`).

Pour faire évoluer l'app : `docs/guide-du-projet.md` (méthode, recettes, pièges connus), `docs/dependances.md` (frameworks, fichiers de données, réglages, connecteur), `docs/ia-locale.md` (maintenance avec une IA qui tourne sur le Mac). `AGENTS.md`, à la racine, est le point d'entrée de toute IA de code ; `CLAUDE.md` porte les règles d'architecture.

## Lancer l'app

Il faut un Mac sous macOS 14 ou plus récent, et Xcode 26 ou plus récent.

1. Ouvrir `Done.xcodeproj` dans Xcode.
2. Dans la cible **Done**, onglet **Signing & Capabilities**, choisir son équipe (un Apple ID gratuit, « Personal Team », suffit). Sans équipe, Xcode signe en local, ce qui marche aussi, mais macOS peut bloquer les notifications.
3. Lancer avec ⌘R.
4. Accepter les notifications quand macOS les demande.
5. Ajouter ses tâches avec la barre de saisie en bas de Ma journée, avec ⌘N depuis n'importe quel écran, ou avec ⌃⌥N depuis n'importe quelle app, tant que Done tourne (raccourci réglable dans Réglages › Saisie rapide). Le raccourci global ouvre une seule ligne ; ⌘ Entrée ou « Détails… » déplie la saisie complète : liste, priorité, type, échéance, répétition, notes et étapes. La fin du titre se lit en français : « Relire la spec demain p1 #Shop », « Reporting chaque lundi », et « vite » pour une tâche express (« Répondre au message vite »).

### Installer ou mettre à jour l'app dans Applications

Depuis le Terminal, dans le dossier du projet (guillemets obligatoires, le chemin contient une espace) :

```bash
cd "$HOME/Documents/Projets Perso/Done"
./scripts/install.sh
```

Le script compile la version finale, ferme Done si elle tourne, remplace `/Applications/Done.app` et relance l'app. Les tâches et l'historique sont conservés. À relancer après chaque modification du code (ou après un `git pull`).

Pour vérifier le code après une modification, sans rien installer : `./scripts/verifier.sh`. Il contrôle deux règles d'architecture, lance les tests, compile l'app et finit par « Tout est vert » ou par la liste des erreurs.

Le script trouve Xcode tout seul, même si ce sont les outils de ligne de commande qui sont sélectionnés. La première fois, macOS peut demander au Terminal l'autorisation de contrôler Done : c'est ce qui permet de la fermer proprement.

### Activer « Ne pas déranger » pendant les sessions (facultatif)

macOS ne laisse pas une app piloter les modes de concentration. Done passe par l'app Raccourcis :

1. Dans Raccourcis, créer un raccourci nommé exactement `Done Focus On`, avec l'action « Définir la concentration » (Set Focus) : « Ne pas déranger », Activé, jusqu'à désactivation.
2. Créer un second raccourci nommé `Done Focus Off`, avec la même action réglée sur Désactivé.
3. Lancer chaque raccourci une fois à la main, pour accepter les autorisations éventuelles.
4. Dans Done, Réglages › Ne pas déranger : activer l'option, puis cliquer sur Vérifier et Tester.

Done active le mode quand le minuteur de focus tourne, et le coupe en pause, en interruption, en fin de session et quand l'app se ferme. Si Done est arrêté brutalement (par exemple avec le bouton Stop d'Xcode), le mode reste actif : il faut le couper dans le Centre de contrôle.

### Capturer depuis l'iPhone (facultatif)

Done lit une liste de l'app Rappels, remplie depuis l'iPhone, et en fait des tâches.

1. Dans Rappels, créer une liste nommée `Done`. Mac et iPhone doivent utiliser le même compte iCloud, avec Rappels activé.
2. Dans Done, Réglages › Rappels de l'iPhone : activer « Lire la liste Rappels », puis accepter l'accès aux Rappels quand macOS le demande.
3. Sur l'iPhone, noter dans la liste « Done » : l'app Rappels, Siri (« Ajoute… à Done »), le widget ou le menu Partager.

Un rappel au titre d'une tâche ouverte met cette tâche à jour (échéance, priorité, notes), ou la coche s'il est coché ; sinon il devient une tâche de l'Inbox. Le rappel est ensuite supprimé de Rappels. Si l'accès a été refusé, le bouton Réglages de cette section ouvre Confidentialité › Rappels.

### Brancher Claude (facultatif)

Claude sur ce Mac peut lire Done et y écrire : tâches, projets, étiquettes, notes, réunions, absences et plan du jour. Il ne supprime rien. Done n'a pas besoin d'être ouvert : Claude lance l'exécutable de l'app en mode connecteur (`Done --mcp`), sans fenêtre. Si Done est ouvert, il reprend les changements aussitôt.

- **Claude, l'app de bureau** (projets compris) : Réglages › Claude › Ajouter, puis quitter et relancer Claude. Done s'inscrit dans `~/Library/Application Support/Claude/claude_desktop_config.json`, sans toucher aux autres réglages (l'ancien fichier est gardé en `.bak`). À la main, l'entrée à ajouter dans `mcpServers` est :

  ```json
  "done": { "command": "/Applications/Done.app/Contents/MacOS/Done", "args": ["--mcp"] }
  ```

- **Claude Code** : Réglages › Claude › Copier la commande, puis la coller dans le Terminal. Elle vaut :

  ```bash
  claude mcp add --scope user done -- '/Applications/Done.app/Contents/MacOS/Done' --mcp
  ```

Inscrire Done depuis la version installée dans Applications (`./scripts/install.sh`), pas depuis Xcode : le chemin enregistré est celui de l'app qui fait l'inscription. Après une mise à jour, relancer Claude pour qu'il lance le nouveau connecteur.

Pour commencer, demander par exemple à Claude : « Fais le point sur ma journée dans Done », « Range les tâches de l'Inbox », « Crée la page du projet X à partir de ces notes », « Prépare mon plan de demain ».

### Faire préparer la journée par Claude (facultatif)

Dans l'app Claude sur ce Mac, partie Code, créer une tâche planifiée locale (« Only on this computer ») pour chaque matin de semaine, puis la lancer une fois avec « Run now » pour autoriser les outils de Done. Elle tourne si l'app est ouverte et le Mac réveillé. Son texte :

```text
Prépare ma journée dans Done. Commence par get_overview (plan, express, échéances), puis get_activity pour savoir ce qui s'est passé et où en sont mes projets.
Passe les tâches private et celles qui ont déjà un draft_state. Pour chaque autre tâche, lis-la avec get_task.
- Si tu as de quoi répondre, écris le brouillon avec write_draft : le texte prêt à coller, ce que je dois vérifier, d'où ça vient.
- S'il te manque une information, pose une seule question avec write_draft.
- Si la tâche ne demande aucun texte (un appel, un déplacement), passe.
Ne coche rien, ne change ni le plan ni les tâches. Termine par une ligne : combien de brouillons, combien de questions.
```

Dans Done, « Brouillon prêt » ou « Question de Claude » apparaît alors sous le titre de la tâche. Un clic dessus ouvre le brouillon, à relire, corriger et copier, ou la question. Pour qu'une tâche reste à l'écart, couper « Préparée par Claude » dans sa fiche.

### Tenir Claude au courant (facultatif)

Une seconde tâche planifiée, créée de la même façon pour chaque soir de semaine, après le bilan (vers 18 h par exemple), met à jour « Où on en est » sur la page des projets qui ont bougé. C'est la mémoire de Claude d'un jour à l'autre. Son texte :

```text
Mets à jour « Où on en est » sur mes projets dans Done. Commence par get_activity.
Pour chaque projet de la liste projects, écris 3 à 6 lignes avec update_project_status : ce qui vient d'être fait, ce qui bloque, la suite.
- Pars du status actuel : garde ce qui est encore vrai et ce que j'y ai corrigé, retire ce qui est dépassé.
- N'écris que ce que tu as lu dans Done. Pas de chiffre ni de date supposés.
- Si rien d'important n'a changé pour un projet, laisse son texte.
Ne coche rien, ne change ni le plan ni les tâches. Termine par une ligne : les projets mis à jour.
```

Le texte s'affiche en haut de la vue du projet, et se corrige sur sa page : Claude repart de la version corrigée. Pour qu'il ait de quoi écrire, noter en une phrase ce qu'il faut retenir d'une tâche, à la fin d'un pomodoro ou le soir dans le bilan. Un soir manqué se rattrape : Claude relit alors depuis la dernière mise à jour, sur 14 jours au plus.

### Si les notifications n'arrivent pas

Dans Done, Réglages › Notifications indique ce que macOS autorise, avec un bouton Tester.

- **« Refusées » ou « sans bannière »** : bouton Réglages, puis autoriser Done et choisir le style Bannières.
- **« macOS bloque les notifications de Done »** : l'app est probablement signée seulement en local. Dans Xcode, cible Done › Signing & Capabilities, choisir une équipe (un Apple ID gratuit suffit), puis relancer `./scripts/install.sh`.
- **Pendant « Ne pas déranger »** : macOS masque les notifications, sauf si Done fait partie des apps autorisées de ce mode (Réglages Système › Concentration).
- **Notification sans logo** : macOS a gardé l'icône d'une copie de Done antérieure au logo (première version, build d'Xcode, copie téléchargée). Depuis le dossier du projet, lancer `./scripts/reset-notification-icon.sh` : il fait oublier les autres copies à macOS, réenregistre celle d'Applications et relance le centre de notifications. Si le logo manque encore, fermer la session macOS et la rouvrir.

Dans tous les cas, Done joue un son à la fin des sessions et des pauses, et son icône rebondit dans le Dock jusqu'à ce que tu reviennes dans l'app.

### Où sont les notes

Un fichier Markdown par note, dans `~/Library/Application Support/com.adnan.done/Notes/`, nommé d'après son titre. Ils s'ouvrent dans n'importe quel éditeur : Done relit le dossier dès qu'il change. L'en-tête entre deux lignes `---` porte le type et les rattachements ; un fichier ajouté sans en-tête devient une note simple. Une note supprimée depuis Done part à la corbeille.

### Où sont les tâches

Dans un seul fichier, `~/Library/Application Support/com.adnan.done/tasks.json`, réécrit à chaque changement. Done en garde une copie par jour, sur 30 jours, dans le dossier `Sauvegardes` à côté. Réglages › Données › « Afficher dans le Finder » ouvre le dossier.

Pour revenir à une sauvegarde : quitter Done, remplacer `tasks.json` par la copie voulue (renommée `tasks.json`), relancer Done. Si le fichier devient illisible, Done le met de côté (`tasks-illisible-…json`), repart d'une liste vide et le signale.

L'historique des sessions et le plan du jour restent dans la base SwiftData de l'app, comme avant. Pour le connecteur Claude, Done publie le plan du jour dans `plan.json`, à côté ; un plan demandé par Claude arrive dans `plan-request.json`, que Done applique puis efface. Les sessions de focus des 60 derniers jours sont publiées de la même façon dans `activity.json`, sans titre de tâche. `.tasks.lock` sert de verrou quand Done et Claude écrivent dans `tasks.json`.

## Organisation du code

```
Done/
  App/        point d'entrée (Launcher : l'app, ou le connecteur Claude avec --mcp), fenêtre et barre de menus
  Core/       logique pure, sans SwiftUI : tâches et projets (TaskStore), règles, choix de la tâche, stats, notes, brouillons de Claude, protocole MCP et outils du connecteur
  Data/       modèles SwiftData (plan du jour, sessions, interruptions)
  Services/   fichiers des tâches et des notes, connecteur Claude, notifications, « Ne pas déranger », Rappels, appels AppKit
  State/      AppModel (tâches, réunions, plan) et FocusEngine (minuteur)
  Views/      écrans SwiftUI (Ma journée dans HomeView), Theme.swift pour les tokens, le mouvement et les composants du design system v8 « macOS natif », Sidebar.swift et Toolbar.swift pour la barre latérale, la semaine et la recherche, HomeComponents.swift pour la barre de saisie
  Assets.xcassets/  icône de l'app, couleur d'accent et glyphe de la barre de menus
Tests/
  DoneCoreTests/    tests de la logique pure, lancés par `swift test` (Package.swift compile Done/Core seul)
```

Le projet utilise un dossier synchronisé : tout fichier ajouté dans `Done/` est compilé, sans modifier le projet Xcode.

## Règles de l'app

- **Tâches** : un titre, des notes, une liste (Inbox ou projet), des étiquettes, une priorité de P1 à P4, un type (normale, rapide, Deepwork, express), une échéance facultative, des étapes (sous-tâches). Tout se choisit dès la saisie. Une tâche peut être marquée bloquée.
- **Express** : une tâche de moins de 5 minutes (répondre à un mail, à un message), sans minuteur. Elle se coche d'un clic sur Ma journée, à côté du plan, et n'entre jamais dans le plan du jour ni dans la prochaine action.
- **Projets et étiquettes** : un projet pour chaque chantier qui a une fin, avec des sous-projets sur un niveau (la vue du projet les regroupe) ; une étiquette pour le reste (le run, « Plus tard », une personne). Chacun a sa vue, ouverte depuis la barre latérale ; « Toutes les tâches » (⌘4) les montre groupées par projet. Les sections Projets et Étiquettes se replient. L'Inbox ne garde que ce qui n'a ni projet ni étiquette.
- **Claude** : par le connecteur local, Claude sur ce Mac lit Done, crée et modifie tâches, projets, étiquettes, notes, réunions, absences et plan du jour. Il peut aussi préparer une tâche : un brouillon de réponse à relire, ou une question, signalé sous le titre de la tâche. Il ne supprime rien et n'envoie rien.
- **Ma journée** (⌘1) : l'écran d'arrivée, en une page pour peu de charge mentale. Une salutation qui suit le moment de la journée et une phrase de faits, puis la prochaine action avec « Lancer le focus » et son minuteur, la journée à plat (réunions, blocs de travail, pomodoros faits ; hier, aujourd'hui, demain), le plan du jour et les express, et une ligne « Hors plan » pour les échéances qui n'y sont pas. La barre de saisie flotte en bas. Le Plan du jour s'y ouvre en feuille.
- **Notes** (⌘3) : des pages Markdown typées (Note, Réunion, Décision, Personne, Référence, Avancement), en liste par date à côté de la note ouverte, rattachées à un projet, des étiquettes ou des tâches, et liées entre elles par [[Titre]]. Une saisie au bas de chaque note lui ajoute une tâche. Chaque projet a sa page de documentation, chaque réunion sa note préremplie, chaque jour sa note du jour.
- **Notes d'avancement** : depuis la page d'un projet, « Note d'avancement » rédige ce qui est fait, en cours, bloqué et la suite depuis la note précédente, avec le temps passé. « Copier pour Odoo » la copie en texte simple, à coller dans la carte du Kanban. Done n'écrit jamais dans Odoo.
- **Navigation** : une barre latérale (⌃⌘S la replie) avec les écrans, les projets et les étiquettes. ⌘1 Ma journée, ⌘2 Calendrier, ⌘3 Notes, ⌘4 Toutes les tâches, ⌘5 Stats, ⌘K recherche, ⌘N nouvelle tâche, ⌘, Réglages. Une session se déroule en tête de Ma journée, sans rien masquer.
- **Listes** : un clic ou ↩ ouvre la tâche dans un panneau, à droite, sans quitter la liste (⌥⌘I l'ouvre et le ferme). Tout s'y règle et s'enregistre aussitôt. La barre de saisie, en bas, ajoute dans la liste affichée.
- **Clavier** : dans une liste ou sur Ma journée, ↑ ↓ choisissent une tâche, Espace la coche, ↩ l'ouvre ; dans une liste, ⌘↑ ⌘↓ la déplacent, et Échap va à la barre de saisie.
- **Saisie hors de Done** : le raccourci global ouvre une ligne flottante par-dessus l'app en cours, sans la quitter. Entrée ajoute et ferme, ⌘ Entrée ou « Détails… » déplie la saisie complète, Échap annule, un clic ailleurs masque la fenêtre en gardant la saisie.
- **Candidates du matin** : les tâches P1 et P2, et toutes celles dont l'échéance tombe dans les 3 jours ou est dépassée. Ni bloquées, ni datées plus loin.
- **Dates lointaines** : une tâche datée au-delà de ces 3 jours n'est pas proposée (ni candidate, ni prochaine action, ni tâche rapide avant une réunion). Elle reste trouvable avec « Chercher une autre tâche », en fin de liste.
- **Prochaine action** : la première étape ni bloquée ni datée plus tard, dans l'ordre de la liste.
- **Durée** : 15 min pour une tâche rapide, 50 min pour une tâche Deepwork, 25 min sinon. Pause de 10 min après une session Deepwork, 5 min sinon.
- **Enchaînement** : « C'est fait » coche l'action tout de suite. S'il reste au moins une minute et qu'une étape suit dans la même tâche, Done propose de l'enchaîner dans le même pomodoro ; sinon, pause. Chaque étape garde sa propre session dans les stats.
- **Rallonge** : « + 5 min » pendant la session ou à la fin, 10 min au plus par pomodoro. Au-delà, une pause avant de continuer la même étape.
- **Fin de pomodoro** : une carte propose d'abord la pause (Entrée), qui ne coche rien ; ⌘↩ coche la tâche.
- **Étape bloquée** : « Bloqué… » marque l'étape bloquée, garde la raison en note de reprise, puis passe à l'étape suivante de la même tâche. On la débloque dans sa liste (clic droit ou fiche de la tâche).
- **Pause obligatoire** : changer de tâche principale passe par une pause qui ne se passe pas. Après une tâche cochée, elle démarre seule ; après « Arrêter là » ou une pause passée, Ma journée propose « Démarrer la pause » avant une autre tâche. Une interruption n'en impose pas, pour laisser passer une urgence.
- **Réunions** : saisies à la main dans la ligne de temps de Ma journée, le calendrier ou la barre de saisie (titre, jour, début, fin). Done ne propose pas de session qui déborde sur la prochaine réunion, et prévient 5 minutes avant (réglable). Elles restent visibles jusqu'à la fin de la semaine.
- **Calendrier** (⌘2) : la semaine du lundi au vendredi, avec en haut de chaque jour les tâches à caler, celles qui tombent ce jour-là et n'ont pas de créneau : on les glisse dans la grille, ou d'un jour à l'autre. Dessous, les réunions, les blocs de travail et le focus déjà fait, de 8 h à 19 h. Un clic sur un bloc ouvre sa fiche ; sur un créneau libre, il propose d'y caler une tâche ou une réunion.
- **Jours d'absence** : congé ou férié, posés depuis le menu d'un jour du calendrier. Ce jour-là, Ma journée ne propose rien.
- **Ne pas déranger** (si activé) : seulement pendant que le minuteur de focus tourne.
- **Note de reprise** : en fin de session ou pendant une interruption, une ligne « Où tu en es ? », réaffichée la prochaine fois que la tâche revient. Effacée quand la tâche est cochée ou supprimée.
- **Découpage** : « Découper… » sur Ma journée ou dans une liste (clic droit) ajoute les étapes qui mènent la tâche au bout, dans l'ordre. Après chaque étape cochée, Done propose la suivante ; une fois toutes faites, la tâche elle-même, pour la clore.
- **Bilan du soir** : à partir de 17 h, Ma journée propose de clore la journée ; les tâches non finies marquées « Demain » sont reprises dans le plan du lendemain.
- **Avant une réunion** : si la tâche prévue ne tient pas, Done propose la suivante du plan qui tient, puis une tâche rapide, puis la préparation de la réunion ou une pause.

Le prénom de la salutation, les durées, le nombre de tâches par jour, l'horizon des candidates, le bilan, les notifications et « Ne pas déranger » se règlent dans les Réglages (⌘,).
