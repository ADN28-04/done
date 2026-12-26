# Toolbar

Barre d'outils : le titre de l'écran à gauche, les contrôles de verre à droite, posés sur le contenu qui défile.

## Contenu

- Titre en 15 Bold, précision en 12 `textSecondary`. Dans Ma journée : « Bonjour Adnan », puis la journée en une phrase de faits (« Trois tâches et deux réunions aujourd'hui »). Ailleurs : le nom de l'écran et la date.
- À droite, dans cet ordre : navigation (semaine précédente, Aujourd'hui, suivante), vue (`Segmented` de verre), `SearchField`, puis une action (nouvelle note, panneau de détail).

## Mesures

`toolbar-height` (60), contrôles de `control-height` (36), écart 10, 12 du bord droit.

## Règles

Pas de fond : le contenu passe dessous et se dissout sur les 80 premiers points quand on défile. Pas de bouton principal ici.

## Dans SwiftUI

`.navigationTitle`, `.navigationSubtitle` et `.toolbar`, avec `ToolbarSpacer` pour séparer les groupes. L'effet de bord au défilement vient avec.

## Ce que fournit l'appelant

Le titre, la précision et les contrôles de l'écran.
