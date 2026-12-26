# ProgressRing

Anneau du minuteur : il se remplit depuis midi avec le temps écoulé, et se ferme à la fin du pomodoro.

## États

- **Prêt** : piste seule, « 50:00 ».
- **Focus** : `pomodoroFocus`.
- **En pause** : `pomodoroPaused`, le temps ne bouge plus.
- **Repos** (pause de 5 min) : `pomodoroBreak`.
- **Fini** (plan du jour terminé) : anneau fermé en `pomodoroFocus`, une coche à la place des chiffres.

## Mesures

`ring-size` (172), trait `border-ring` (6) à bouts ronds, chiffres en `numericXL`, état en `caption` `textSecondary`.

## Mouvement

À la fin d'un pomodoro, l'anneau se ferme (`dur-celebrate`, `ease-out`). Le passage en pause change la couleur en `dur-slow`. En session, il avance d'une seconde à l'autre.

## Dans SwiftUI

`ProgressRing` dans `Done/Views/Theme.swift`, chiffres en `.monospacedDigit()`.

## Ce que fournit l'appelant

La fraction écoulée, l'état et le texte du centre.
