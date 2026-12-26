# StateChip

État d'une tâche : une icône et un mot, sans fond ni contour.

## Genres

- **En retard** : `exclamationmark.triangle`, `stateRiskText`. Échéance dépassée seulement.
- **Dans le plan** : `sun.max`, `textSecondary`.
- **À faire** : `circle`, `textSecondary`.
- **Bloquée** : `nosign`, `textPrimary`.
- **Faite** : `checkmark`, `textSecondary`.

## Mesures

`chip-height` (22), icône de 14, texte 12 Semibold, espace 5. L'icône double toujours la couleur.

## Dans SwiftUI

`StateChip` dans `Done/Views/Theme.swift`. Les genres « Aujourd'hui » et « Fait » sur teinte disparaissent.

## Ce que fournit l'appelant

Le genre.
