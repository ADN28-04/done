# AGENTS.md

Point d'entrée pour toute IA qui travaille sur ce dépôt, locale ou dans le cloud. Lire ce fichier en entier avant de toucher au code.

## Le projet

Done est une app macOS personnelle (SwiftUI, SwiftData, macOS 14+) : une liste de tâches simple et un minuteur Pomodoro. Tout reste sur le Mac. L'objectif est de garder l'app simple : moins de charge mentale plutôt que plus de fonctions.

## Où lire quoi

| Besoin | Fichier |
|---|---|
| Règles d'architecture, fichier par fichier | `CLAUDE.md` (à lire avant toute modification du code) |
| Méthode de travail, recettes, pièges connus | `docs/guide-du-projet.md` |
| Frameworks, fichiers de données, réglages, connecteur | `docs/dependances.md` |
| Ce qui est dans le périmètre ou non | `docs/spec.md`, `docs/vision.md` |
| Règles encore à valider à l'usage | `docs/questions.md` |
| Interface : couleurs, polices, composants | `docs/design-system.md` |
| Travailler avec un modèle local | `docs/ia-locale.md` |

Les gros fichiers (`Done/Views/Theme.swift`, `HomeView.swift`, `NoteViews.swift`, `Done/Core/ConnectorTools.swift`) se lisent par morceaux : chercher d'abord le symbole avec `grep -n`.

## Commandes

Toutes se lancent à la racine du dépôt (le dossier qui contient `Done.xcodeproj`). Un chemin qui contient une espace s'écrit entre guillemets.

Vérifier tout, après chaque modification et avant de rendre la main : règles d'architecture, tests, puis compilation de l'app (sautée sous Linux). Le script se place seul à la racine, choisit Xcode s'il le faut, finit par « Tout est vert » ou par les erreurs avec fichier et ligne, et sort en erreur si quelque chose échoue :

```bash
./scripts/verifier.sh
```

Les mêmes étapes, une par une. Compiler toute l'app, sans signature :

```bash
xcodebuild -project Done.xcodeproj -target Done -configuration Debug SYMROOT="$PWD/build" CODE_SIGNING_ALLOWED=NO -quiet build
```

Lancer les tests de la logique pure (`Done/Core`), sur le Mac comme sous Linux :

```bash
swift test
```

Installer la version finale dans `/Applications` (seulement si la personne le demande) :

```bash
./scripts/install.sh
```

`Package.swift` compile `Done/Core` seul ; les tests sont dans `Tests/DoneCoreTests`. Une règle ajoutée ou modifiée dans `Core` vient avec son test. Un fichier ajouté dans `Done/` est compilé tout seul (dossier synchronisé) : ne pas modifier `Done.xcodeproj/project.pbxproj`.

## Méthode

1. Lire la spec. Une idée hors périmètre se discute, elle ne se code pas.
2. Proposer un plan en petites étapes (fichiers touchés, ce qui change, questions avec recommandation), puis **attendre l'accord**.
3. Pour une interface nouvelle : une maquette HTML d'abord, validée avant de coder.
4. Une étape à la fois : coder, lancer `./scripts/verifier.sh`, corriger jusqu'à « Tout est vert », relire `git diff`.
5. Mettre à jour la documentation concernée dans la même étape.
6. Laisser la personne tester et commiter. Ne jamais pousser ni réécrire l'historique sans qu'elle le demande.
7. Terminer la réponse comme indiqué ci-dessous.

## À la fin de chaque réponse qui modifie un fichier

Toujours, sans exception, même si tu as déjà lancé le script toi-même : terminer en demandant à la personne de vérifier sur son Mac avec ces deux commandes, recopiées telles quelles (les guillemets sont nécessaires, le chemin contient une espace).

```bash
cd "$HOME/Documents/Projets Perso/Done"
./scripts/verifier.sh
```

Si la modification a été poussée depuis une autre machine (une session dans le cloud par exemple), ajouter `git pull` entre les deux lignes.

Puis demander si le script affiche « Tout est vert ». Si ce n'est pas le cas, lui demander de coller la sortie et corriger à partir des erreurs (fichier et ligne). Ne pas proposer de commit avant « Tout est vert ».

## Règles d'or

- `Done/Core/` n'importe que Foundation : pas de SwiftUI, SwiftData ni AppKit.
- Les tâches changent par une fonction pure de `TaskStore`, appliquée par `AppModel.commit`. Jamais autrement.
- Tout nouveau champ lu dans `tasks.json` a une valeur par défaut dans `init(from:)`.
- Le connecteur (`Done --mcp`) n'a aucun outil qui supprime. N'en ajouter aucun. Il ne rend jamais les notes d'une tâche réservée (`TaskStore.isReserved`).
- Aucune couleur, police ou animation en dur : seulement les rôles, styles et composants de `Done/Views/Theme.swift`.
- Aucun appel réseau, aucune dépendance externe, Swift 5.
- Interface, commentaires et documentation en français ; identifiants Swift en anglais. Textes d'interface courts, sans point d'exclamation.
- Aucune donnée de travail réelle (tâches, noms de collègues) dans le code, les exemples ou les commits.
- Les phases du minuteur changent par `FocusEngine.transition(to:)`.
- La sortie standard du mode `--mcp` est réservée au protocole.
