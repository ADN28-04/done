# Button

Bouton texte, en pilule et sans contour : principal en bleu plein, secondaire en gris.

## Quand l'utiliser

- **Principal** (`.d-btn--primary`) : l'action qui fait avancer l'écran, en `actionPrimary` et `actionOnPrimary`. Un seul visible par écran : « Lancer le focus » dans Ma journée, « Lancer le focus » dans le panneau de détail de Listes. Une fiche ou une carte de verre peut avoir le sien tant qu'elle est ouverte.
- **Secondaire** (`.d-btn`) : tout le reste, en `actionSecondary` et `textPrimary`.
- **Compact** (`.d-btn--compact`) : dans une ligne (« Caler », « Ajouter au plan ») et dans le stepper.
- Une icône à gauche seulement pour lancer (`play.fill`, 13).

## Mesures

Hauteur `control-height` (36), compact `control-compact` (28), rayon `pill`, marge 16 (compact 12), texte 14 Semibold en principal, 14 Medium en secondaire, 12 Medium en compact. Désactivé : `actionDisabled` et `textDisabled`.

## Mouvement

L'appui tasse le bouton (`scale(.95)`, `dur-instant`). Survol : `actionPrimaryHover`, ou un gris un peu plus soutenu, en `dur-fast`.

## Dans SwiftUI

`DoneButtonStyle` dans `Done/Views/Theme.swift`, sur une `Capsule()`. Dans la barre d'outils, laisser macOS poser son verre : pas de `DoneButtonStyle` là-bas.

## Ce que fournit l'appelant

Le libellé (verbe à l'infinitif), l'icône éventuelle et l'action.
