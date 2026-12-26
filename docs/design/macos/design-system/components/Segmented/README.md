# Segmented

Choix exclusif entre deux à cinq options courtes : une piste en pilule, le segment choisi posé dessus, qui glisse.

## Genres

- **Dans le contenu** (`.d-seg`) : piste `bgSunken`. Hier, Aujourd'hui, Demain ; Plan du jour, Inbox ; les filtres de Listes.
- **Dans la barre d'outils** (`.d-seg.d-glass`) : piste de verre. Jour, Semaine, Mois.

## Mesures

Segment `segment-height` (26), marge 2 autour (4 sur le verre), rayon `pill`, largeurs égales. Segment choisi : `surfaceThumb`, `shadowControl`, texte 13 Semibold ; les autres en 13 Regular, même couleur.

## Mouvement

Le segment glisse (`dur-base`, `ease-in-out`) et s'étire un peu en route (`scale(1.12, .92)` au milieu, 300 ms, `ease-spring`).

## Dans SwiftUI

`DoneSegmented` dans `Done/Views/Theme.swift`, avec `matchedGeometryEffect`. Dans la barre d'outils, un `Picker` en `.pickerStyle(.segmented)`.

## Ce que fournit l'appelant

La sélection liée, la liste `(valeur, titre)` et un nom pour VoiceOver (« Jour affiché »).
