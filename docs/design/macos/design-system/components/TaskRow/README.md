# TaskRow

Ligne de tâche, sur deux lignes de texte, avec ses colonnes à droite.

## Contenu

- Case, puis titre en `bodyStrong` et projet en `caption` `textSecondary`.
- À droite, en colonnes fixes pour que l'œil descende droit : priorité (24), type et durée (112), puis l'heure ou l'échéance alignée à droite.
- Prochaine tâche : heure en `stateActiveText`. En retard : date en `stateRiskText`. Faite : « Fait » en `textSecondary`.

## États

Survol : `surfaceHover`. Choisie, dans Listes : plein `actionPrimary`, tout le texte en `actionOnPrimary`. Étape : retrait `step-indent` (28).

## Mesures

Hauteur `row-height` (46), rayon `md` (10), marge 10. Pas de filet entre les lignes dans un groupe ; un filet `borderSubtle` dans le tableau de Listes.

## Mouvement

Cocher suit `TaskCheckbox`, et le titre se barre de gauche à droite en même temps (`dur-base`, `ease-in-out`).

## Dans SwiftUI

`TaskRowContent` dans `Done/Views/Components.swift`. Dans Listes, une `Table` donne la ligne choisie et le tri.

## Ce que fournit l'appelant

La tâche (titre, projet, priorité, type, durée, échéance), son heure dans le plan et son état.
