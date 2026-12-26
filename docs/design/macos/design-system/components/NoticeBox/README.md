# NoticeBox

Message court dans le contenu : un groupe, une icône, une phrase.

## Tons

- `info` : `info.circle`, icône en `textSecondary`.
- `success` : `checkmark`, icône en `textSecondary`. La fête du plan terminé est dans `NextAction`, pas ici.
- `error` : `exclamationmark.triangle`, icône et texte en `stateRiskText`. Réservé aux erreurs.

## Mesures

Hauteur minimale `row-height` (46), rayon `lg` (16), marge 10 × 16. Arrive en fondu (`dur-base`).

## Dans SwiftUI

`NoticeBox` dans `Done/Views/Theme.swift`. Une erreur qui bloque passe par `.alert`.

## Ce que fournit l'appelant

Une ou deux phrases courtes et le ton.
