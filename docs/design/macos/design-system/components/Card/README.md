# Card

Groupe : l'aplat gris clair qui porte tout le contenu. Sans contour, sans ombre, jamais en verre.

## Règles

- `surfaceDefault` sur `bgCanvas`, rayon `lg` (16), marge 12 × 16. Avec des lignes (`.d-card--rows`), marge 8 pour que le survol ait sa place.
- En-tête de 30 : titre en `title`, précision en `body` `textSecondary` à la suite, contrôle à droite.
- Pas de groupe dans un groupe. Écart de 16 entre deux groupes.

## Dans SwiftUI

`doneCard` dans `Done/Views/Theme.swift` : retirer le contour et l'ombre. `doneRaised` laisse sa place à `.glassEffect`.

## Ce que fournit l'appelant

Le titre, la précision ou le contrôle éventuels, et le contenu.
