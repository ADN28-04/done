# InfoChip

Date, durée ou heure : du texte, avec une icône quand le contexte ne suffit pas.

## Règles

- Texte 12 en `textSecondary`. Prochaine heure : `stateActiveText`. Échéance dépassée : `stateRiskText` et triangle.
- Dans une colonne qui a un en-tête, pas d'icône.
- La puce sur teinte (`.d-chip--found`) n'existe que dans `CaptureBar`, pour montrer ce que Done a compris.

## Formats

« Auj. », « Demain », « Hier », « jeu. 7 janv. », « 50 min », « 1 h 30 », « 14:00 à 15:30 ».

## Dans SwiftUI

`InfoChip` dans `Done/Views/Theme.swift`.

## Ce que fournit l'appelant

Le texte déjà formaté, le symbole éventuel et `isAlert`.
