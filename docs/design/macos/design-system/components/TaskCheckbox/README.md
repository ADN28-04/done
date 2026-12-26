# TaskCheckbox

Case ronde : le geste le plus fréquent de Done, et la première réussite de la journée.

## États

- Ouverte : contour `border-checkbox` (1,5) en `borderControl`, sans fond.
- Cochée : plein `actionPrimary`, coche `actionOnPrimary`.
- Sur une ligne choisie : contour `actionOnPrimary`.
- Désactivée : `actionDisabled`.

## Mouvement

1. La case rebondit de 0,7 à 1 (`d-pop`, `dur-base`, `ease-spring`).
2. La coche se trace dans le même temps (`d-draw`, `ease-in-out`).
3. Huit pétales braise partent et s'effacent (`d-burst`, `dur-celebrate`).

Rouvrir ne rejoue rien.

## Mesures

`checkbox-size` (20), coche de 13. Zone de clic de 36.

## Dans SwiftUI

`TaskCheckbox` dans `Done/Views/Theme.swift`. Rebond : `.spring(response: 0.3, dampingFraction: 0.55)`. Coche : une forme avec `.trim` animé.

## Ce que fournit l'appelant

`isDone`, l'action, et le titre de la tâche pour VoiceOver (« Cocher Relire trois fiches produit »). Sert aussi aux cases d'une note.
