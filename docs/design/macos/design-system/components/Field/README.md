# Field

Champ de saisie d'une ligne, dans une feuille ou les réglages.

## Mesures

Hauteur 32, rayon `sm` (9), fond `bgCanvas`, contour 1 `borderControl`, marge 10, texte `body`. Texte d'aide en `textSecondary`. Focus : contour `border-focus` (3) en `focusRing`.

## Dans SwiftUI

`doneField(focused:height:)` dans `Done/Views/Theme.swift`. Pour une tâche rapide, utiliser `CaptureBar`.

## Ce que fournit l'appelant

Le texte lié, l'état de focus et un texte d'aide qui dit quoi saisir.
