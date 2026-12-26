# MetricStrip

Chiffres clés du jour ou de la période, dans un seul groupe séparé par des filets.

## Règles

- Quatre chiffres au plus : Focus du jour, Pomodoros, Faites, En retard. Dans Stats : Tâches faites, Pomodoros, Par jour travaillé, Plans bouclés.
- Nom en `caption` `textSecondary` au-dessus, valeur en `numericL` dessous.
- Seul « En retard » prend `stateRiskText`, et seulement s'il n'est pas à zéro.

## Mesures

Rayon `lg` (16), marge 12 en haut et en bas, 20 dans chaque colonne, filet `borderSubtle`. Passe à deux colonnes sous 640.

## Mouvement

Un chiffre qui change monte de 8 en fondu (`dur-base`).

## Dans SwiftUI

À construire. `.contentTransition(.numericText())` sur les valeurs.

## Ce que fournit l'appelant

Les paires nom et valeur, déjà formatées.
