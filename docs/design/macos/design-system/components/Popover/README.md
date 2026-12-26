# Popover

Fiche en verre : le détail d'un bloc du calendrier, ouvert depuis le bloc.

## Contenu

Genre et projet en `caption`, titre en `displayM`, jour et horaire en `body`, puis une action principale (« Voir la tâche », « Ouvrir la note ») et « Fermer ».

## Règles

- Le bloc ouvert porte un contour `focusRing`.
- La fiche s'ouvre du côté où il y a de la place et ne couvre pas son bloc.
- Texte en `textPrimary` sur le verre : `textSecondary` n'y est pas assez lisible.

## Mesures

252 de large, marge 16, rayon `radius-popover` (22), verre `glassFillStrong`, boutons de 32.

## Mouvement

Arrive en rebond depuis le bloc (`dur-slow`, `ease-spring`).

## Dans SwiftUI

`.popover(item:arrowEdge:)` : macOS fournit le verre, le placement et la fermeture.

## Ce que fournit l'appelant

Le bloc choisi et ses deux actions.
