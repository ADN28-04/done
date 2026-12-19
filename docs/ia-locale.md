# Faire tourner Done avec une IA locale

Ce guide explique comment confier la maintenance de Done à une IA qui tourne sur le Mac, sans service dans le cloud : le modèle, l'agent qui lit et modifie le code, les réglages, la façon de travailler avec, et ses limites. Une dernière partie montre comment brancher le connecteur de Done (`Done --mcp`) à cette même IA, pour gérer ses tâches.

Les outils d'IA locale changent vite. Les noms de modèles, les commandes d'installation et les formats de configuration ci-dessous étaient justes fin 2026 ; en cas de doute, la documentation de l'outil fait foi (liens en fin de page).

## Ce qu'il faut savoir avant de commencer

Une IA locale lit le même dépôt et suit les mêmes règles qu'une IA dans le cloud : `AGENTS.md` à la racine lui donne le point d'entrée, `CLAUDE.md` les règles d'architecture, `docs/guide-du-projet.md` la méthode. Rien dans le dépôt ne dépend d'un fournisseur.

La différence est dans la capacité. Done fait environ 20 000 lignes de Swift, avec des fichiers de 900 à 1 400 lignes et un design system précis. Un modèle qui tient dans la mémoire d'un Mac s'en sort bien sur des tâches **courtes et bien délimitées** (une règle de `Core`, un texte, un réglage, un outil du connecteur, un bug localisé). Il est nettement moins fiable sur un chantier qui traverse dix fichiers ou sur un travail d'interface fin. La méthode plus bas tient compte de cette limite : découper davantage, nommer les fichiers, compiler après chaque changement.

## Le matériel

Un Mac Apple Silicon (M1 ou plus récent). Le modèle partage la mémoire avec macOS, Xcode et le reste : il faut compter large.

| Mémoire | Ce qui est réaliste |
|---|---|
| 16 Go | Trop juste pour un agent de code. Un petit modèle pour poser des questions sur le code, pas pour le modifier. |
| 32 Go | Un modèle de code d'environ 30 milliards de paramètres, de type « mélange d'experts » (seule une petite partie travaille à chaque mot, ce qui le rend rapide), quantifié en 4 bits, avec un contexte de 32 000 à 64 000 jetons. Fermer les aperçus SwiftUI d'Xcode pendant que l'agent tourne. |
| 64 Go et plus | Confortable : des modèles plus gros ou un contexte plus long, Xcode ouvert à côté. |

Pour le choix du modèle, prendre un modèle **entraîné pour le code et pour l'appel d'outils** (sans cela, l'agent ne sait pas lire un fichier ni lancer une commande). Fin 2026, la famille Qwen3-Coder (par exemple `qwen3-coder:30b` dans Ollama sur 32 Go) était le choix le plus cité ; Devstral, de Mistral, est une autre option courante. Vérifier dans la bibliothèque d'Ollama ou de LM Studio ce qui est disponible au moment de l'installation, et faire un essai sur une petite tâche de Done avant de lui confier plus.

## Les trois briques

1. **Un serveur de modèles**, qui fait tourner le modèle et l'expose sur le Mac : **Ollama** (le plus simple, port 11434) ou **LM Studio** (interface graphique, modèles au format MLX optimisés pour Apple Silicon, port 1234). Les deux parlent le même protocole que l'API d'OpenAI, que tous les agents comprennent.
2. **Un agent de code**, qui lit les fichiers, propose et applique des modifications, lance des commandes : **OpenCode** (recommandé : il lit `AGENTS.md` tout seul, lance la compilation et se branche à des serveurs MCP) ou **Aider** (plus simple, travaille par différences et s'appuie sur git).
3. **Xcode**, pour compiler et lancer l'app. Depuis Xcode 26, son panneau d'assistance (Réglages › Intelligence) accepte aussi un modèle local : pratique pour une question sur un fichier ouvert, moins adapté à un chantier complet.

## Installation recommandée : Ollama et OpenCode

### 1. Ollama et le modèle

```bash
brew install ollama          # ou l'app depuis ollama.com
ollama serve                 # inutile si l'app Ollama tourne déjà
ollama pull qwen3-coder:30b  # adapter au modèle choisi
```

Le contexte par défaut d'Ollama est trop court pour un agent : `AGENTS.md`, `CLAUDE.md` et deux fichiers de vues dépassent vite 20 000 jetons, et un modèle à court de contexte oublie les règles sans prévenir. Lancer le serveur avec un contexte plus long :

```bash
OLLAMA_CONTEXT_LENGTH=32768 ollama serve
```

Avec l'app Ollama, le même réglage se trouve dans ses préférences. Sur 64 Go, 65536 donne plus de marge.

**Rester local** : Ollama propose aussi des modèles hébergés chez lui, reconnaissables au suffixe `cloud` dans leur nom. Ceux-là envoient le code hors du Mac. N'utiliser que des modèles téléchargés (`ollama list` les montre).

### 2. OpenCode

```bash
brew install sst/tap/opencode   # ou : npm install -g opencode-ai
```

La configuration va dans le dossier personnel, `~/.config/opencode/opencode.json`, et pas dans le dépôt : elle décrit la machine, pas le projet.

```json
{
  "$schema": "https://opencode.ai/config.json",
  "provider": {
    "ollama": {
      "npm": "@ai-sdk/openai-compatible",
      "name": "Ollama (local)",
      "options": { "baseURL": "http://localhost:11434/v1" },
      "models": {
        "qwen3-coder:30b": { "name": "Qwen3 Coder 30B" }
      }
    }
  }
}
```

Avec LM Studio, remplacer l'adresse par `http://localhost:1234/v1` et le nom du modèle par celui que LM Studio affiche, après avoir démarré son serveur local.

### 3. Premier lancement

```bash
cd "$HOME/Documents/Projets Perso/Done"
git switch -c ia/essai
opencode
```

Les guillemets sont obligatoires : le chemin contient une espace. L'agent doit être lancé depuis ce dossier, la racine du dépôt, pour trouver `AGENTS.md`.

Choisir le modèle local dans OpenCode, puis faire un premier essai sans risque : « Lis AGENTS.md et résume en cinq lignes les règles à respecter. » Si la réponse cite `Core` pur, `TaskStore` et `AppModel.commit`, l'agent a bien trouvé et lu les règles. Ensuite : « Lance la commande de compilation d'AGENTS.md et dis-moi si elle passe. » L'agent demande l'autorisation avant chaque commande ; c'est voulu.

## Alternative : Aider

Aider convient bien aux modèles plus modestes, parce qu'il travaille par petites différences et montre tout dans git.

```bash
python -m pip install aider-install && aider-install
export OLLAMA_API_BASE=http://127.0.0.1:11434
aider --model ollama_chat/qwen3-coder:30b \
      --read AGENTS.md --read CLAUDE.md \
      --no-auto-commits
```

- `--read` donne les règles en lecture seule à chaque échange.
- `--no-auto-commits` garde la règle « une étape, un commit », relu par une personne. Sans cette option, Aider commite chaque modification tout seul.
- Pour vérifier après chaque modification, ajouter `--test-cmd "./scripts/verifier.sh" --auto-test` : Aider relance règles, tests et compilation, et tente de corriger ce qui échoue.
- Ajouter ensuite au fil de la discussion les seuls fichiers à modifier (`/add Done/Core/Planner.swift`).

Aider règle lui-même la taille du contexte d'Ollama. Pour la fixer, l'option `num_ctx` va dans `~/.aider.model.settings.yml` (voir sa documentation).

## Préparer chaque session

Le contexte d'un modèle local est court : ce qu'on lui donne compte plus que ce qu'on lui demande.

- **Commencer par `AGENTS.md`**, qui est court. Laisser l'agent ouvrir `CLAUDE.md` et les guides quand la tâche le demande, plutôt que tout charger d'emblée.
- **Nommer les fichiers.** « Modifie `Planner.suggest` dans `Done/Core/Planner.swift` » vaut mieux que « change la façon dont Done choisit les tâches ».
- **Lire par morceaux les gros fichiers** : `Theme.swift` (1 400 lignes), `HomeView.swift`, `ConnectorTools.swift`, `NoteViews.swift` (900 lignes chacun). Demander d'abord à l'agent de chercher le symbole avec `grep -n`, puis de lire les lignes utiles.
- **Une session par étape.** Après un commit, repartir d'une session neuve plutôt que d'enchaîner dans un contexte plein.

## La méthode, adaptée à une IA locale

C'est la méthode de `guide-du-projet.md`, avec des étapes plus petites.

1. **Cadrer** (sans coder) : le modèle lit la spec et propose un plan.
2. **Valider le plan** soi-même. Couper toute étape qui touche plus de deux ou trois fichiers.
3. **Coder une étape**, lancer `./scripts/verifier.sh`, corriger jusqu'à « Tout est vert ».
4. **Relire le diff** (`git diff`) avec les garde-fous ci-dessous.
5. **Vérifier et tester sur le Mac.** L'agent termine chaque réponse qui modifie un fichier en donnant les deux commandes de vérification (`cd` dans le dossier du projet, puis `./scripts/verifier.sh`) et en demandant si tout est vert : c'est une règle d'`AGENTS.md`. Ensuite, refaire le parcours touché dans l'app.
6. **Commiter** soi-même, avec un message en français, seulement après « Tout est vert ».

Un modèle local suit moins bien les consignes qu'un grand modèle. S'il oublie de donner les commandes, le lui rappeler : « Termine comme le demande AGENTS.md. »

### Modèles de demandes

Cadrer :

> Lis AGENTS.md, puis docs/spec.md et docs/vision.md. Je voudrais [besoin]. Ne code rien. Dis-moi si c'est dans le périmètre de la spec, puis propose un plan en petites étapes : pour chaque étape, les fichiers touchés et ce qui change. Termine par les questions à trancher, avec ta recommandation.

Coder une étape :

> Fais seulement l'étape 1 du plan. Touche uniquement [fichiers]. Respecte les règles d'AGENTS.md. Si tu changes une règle de Done/Core, ajoute ou adapte son test dans Tests/DoneCoreTests. Ensuite, lance `./scripts/verifier.sh` et corrige jusqu'à ce qu'il affiche « Tout est vert ». Ne commite pas.

Corriger une erreur de compilation :

> La compilation échoue avec cette erreur : [ligne d'erreur, fichier et numéro]. Lis les 40 lignes autour, explique la cause en une phrase, puis corrige sans rien changer d'autre.

Relire :

> Relis `git diff` comme un relecteur exigeant. Vérifie chaque règle de la section « Règles d'or » d'AGENTS.md et dis-moi celles qui ne sont pas respectées, avec le fichier et la ligne. Ne corrige rien pour l'instant.

Préparer le commit :

> Écris le message de commit en français : un titre de moins de 60 caractères, une ligne vide, puis deux à quatre lignes sur ce qui change et pourquoi. Pas de nom de modèle, pas de donnée de travail réelle.

Mettre à jour la documentation :

> D'après `git diff`, quels documents de la table « Garder la documentation à jour » de docs/guide-du-projet.md faut-il modifier ? Propose les modifications, en gardant le ton et la structure de chaque document.

## Garde-fous

- **Toujours sur une branche** (`git switch -c ia/<sujet>`), jamais sur la branche principale. Une étape ratée se jette avec `git restore .` ou `git switch -`.
- **Ne jamais laisser l'agent pousser** ni réécrire l'historique. Le commit et le push restent à la personne.
- **Refuser les autorisations larges.** OpenCode et Aider demandent avant de lancer une commande ; accepter la compilation et `grep`, refuser le reste sans l'avoir lu.
- **Vérifications rapides avant de commiter** :

  ```bash
  # Core reste pur : aucune ligne attendue
  grep -l "import SwiftUI\|import SwiftData\|import AppKit" Done/Core/*.swift
  # Aucun appel réseau : aucune ligne attendue
  grep -rn "URLSession\|URLRequest" Done/
  # Couleurs en dur hors du thème : seul le mini-anneau de la barre de menus (image modèle) est attendu
  grep -rn "Color\.\(red\|blue\|green\|orange\|black\|white\)\|Color(red:\|NSColor\." Done/ --include=*.swift | grep -v Theme.swift
  # Points d'exclamation dans les textes : à relire un par un
  git diff | grep '^+' | grep '!"'
  ```

  Les `.font(.system(size:))` posés sur des `Image(systemName:)` sont normaux : ils dimensionnent une icône, pas un texte.
- **Le connecteur ne supprime rien.** Refuser toute modification de `ConnectorTools` ou `ConnectorCatalog` qui ajoute une suppression.
- **Aucune donnée réelle** dans le code, les exemples ou les commits, même pour un test.

## Brancher le connecteur Done à l'IA locale

Le connecteur `Done --mcp` suit le protocole MCP standard : tout client MCP peut l'utiliser, pas seulement Claude. Une IA locale peut alors faire le point sur la journée, ranger l'Inbox ou préparer le plan du lendemain, sans rien supprimer.

**Attention** : le connecteur travaille sur les vraies données (`~/Library/Application Support/com.adnan.done/`). Une version lancée depuis Xcode a le même identifiant et lit les mêmes fichiers. Il ne supprime jamais rien et une sauvegarde est faite chaque jour, mais un modèle local peut se tromper de tâche ou de date : relire ce qu'il propose avant de le laisser écrire.

Dans OpenCode, ajouter à `~/.config/opencode/opencode.json` :

```json
"mcp": {
  "done": {
    "type": "local",
    "command": ["/Applications/Done.app/Contents/MacOS/Done", "--mcp"],
    "enabled": true
  }
}
```

La forme de la clé `mcp` a changé entre les versions d'OpenCode : vérifier la page « MCP servers » de sa documentation pour la version installée.

Dans LM Studio et la plupart des autres clients, le format est celui de Claude Desktop :

```json
{
  "mcpServers": {
    "done": { "command": "/Applications/Done.app/Contents/MacOS/Done", "args": ["--mcp"] }
  }
}
```

Le connecteur envoie au client un mode d'emploi en français (dans `Core/ConnectorCatalog.swift`). Un grand modèle le suit bien ; un modèle local le suit moins bien. Demandes qui marchent mieux avec lui :

- « Avec l'outil get_overview de Done, résume ma journée en cinq lignes. » (lecture seule)
- « Liste les tâches de l'Inbox avec list_tasks. Pour chacune, propose un projet ou une étiquette. N'écris rien avant mon accord. »
- « Prépare le plan de demain : trois tâches parmi les P1 et P2, avec une raison chacune. Montre-le moi avant d'appeler set_today_plan. »

## Dépannage

| Symptôme | Cause probable | Que faire |
|---|---|---|
| L'agent répond mais ne lit aucun fichier, n'appelle aucun outil | Le modèle n'est pas entraîné pour l'appel d'outils, ou le contexte est trop court | Prendre un modèle de code récent ; augmenter `OLLAMA_CONTEXT_LENGTH` |
| Il oublie les règles au milieu de la session | Contexte plein, les premières instructions sont sorties | Nouvelle session, étape plus petite, `AGENTS.md` relu en tête |
| Il réécrit tout un fichier au lieu de changer quelques lignes | Fichier trop long pour lui | Lui faire chercher le symbole, puis modifier une fonction précise |
| La même erreur de compilation revient | Il corrige le symptôme | Lui donner l'erreur exacte et lui demander la cause en une phrase avant de corriger |
| Tout est lent, le Mac rame | Mémoire saturée | Modèle plus petit ou quantifié plus fort, fermer les aperçus d'Xcode, contexte plus court |
| Xcode ne propose pas le modèle local | Apple Intelligence désactivée, ou fournisseur non ajouté | Activer Apple Intelligence avant d'ouvrir Xcode ; Réglages › Intelligence › ajouter un fournisseur local avec le port (11434 ou 1234), puis choisir le modèle dans le panneau |

## Confidentialité

Avec Ollama ou LM Studio et un modèle téléchargé, le code et les tâches ne quittent pas le Mac. Points à surveiller :

- les modèles marqués `cloud` dans Ollama, et les fournisseurs en ligne proposés par défaut dans OpenCode : les écarter ;
- la télémétrie éventuelle des agents : la couper si l'outil le permet (voir sa documentation) ;
- Done lui-même ne fait aucun appel réseau, et cela ne change pas.

## Pour aller plus loin

- Ollama : [docs.ollama.com](https://docs.ollama.com), dont les pages d'intégration avec OpenCode et Xcode.
- OpenCode : [opencode.ai/docs](https://opencode.ai/docs), en particulier « Providers » et « MCP servers ».
- Aider : [aider.chat/docs/llms/ollama.html](https://aider.chat/docs/llms/ollama.html).
- LM Studio : [lmstudio.ai/docs](https://lmstudio.ai/docs).
- Xcode : la page d'Apple « Setting up coding intelligence ».
