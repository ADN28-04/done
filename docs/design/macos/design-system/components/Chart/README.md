# Chart

Graphiques de Stats : une courbe pour le temps, une rampe de bleus pour les créneaux.

## Courbe

- Une seule série, `stateActive`, trait de 2,5, aire du même bleu à 10 %. Filets `borderSubtle`, graduations en `micro`.
- Au survol, un point suit le jour le plus proche et une bulle de verre dit la valeur (« 2 h 55 »).
- Le trait se découvre de gauche à droite au changement de période (`dur-draw`, `ease-in-out`).

## Créneaux

- Une case par heure et par jour, de `chart0` (aucun pomodoro) à `chart4` (quatre). Rayon `xs` (6), écart 3.
- Une légende « 0 » à « 4 pomodoros » sous la carte, et la valeur au survol.

## Règles

Deux couleurs au plus dans un écran de stats : le bleu pour les mesures, la braise pour les pomodoros. Pas de vert contre rouge : ils se confondent pour une partie des gens. Un écart s'écrit avec son signe (« + 1 h 20 »).

## Dans SwiftUI

Swift Charts : `LineMark` et `AreaMark` avec `.chartXSelection`, `RectangleMark` pour les créneaux.

## Ce que fournit l'appelant

Les valeurs par jour ou par heure, et une phrase de résumé pour VoiceOver.
