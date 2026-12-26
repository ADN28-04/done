# PomodoroDone

Carte de verre de fin de pomodoro, au centre de l'écran. Le moment le plus joyeux de Done.

## Contenu

- Anneau de 64 fermé en `pomodoroFocus`, coche en `textPrimary`.
- « Pomodoro terminé » en `displayM`, puis la durée et la tâche en `body`.
- « Faire une pause de 5 min » en principal, « Cocher la tâche » en secondaire, l'un au-dessus de l'autre.

## Mouvement

1. L'anneau de l'écran se ferme (900 ms).
2. La carte monte de 40 en rebond (`d-arrive`, `dur-slow`, `ease-spring`).
3. La coche se trace, et huit pétales braise partent de l'anneau (`d-burst--big`, `dur-celebrate`).

Avec « Réduire les animations », la carte apparaît en fondu, déjà cochée.

## Mesures

300 de large, marge 26 × 18 × 18, rayon `radius-sheet` (30), verre `glassFillStrong`.

## Dans SwiftUI

Dans `SessionViews.swift` : un `.overlay` avec `.glassEffect(.regular, in: .rect(cornerRadius: 30))` et une transition d'échelle et de déplacement.

## Ce que fournit l'appelant

La durée, la tâche et les deux actions.
