# NextAction

La tête de Ma journée : ce qu'il y a à faire maintenant, et le minuteur. Elle remplace la phrase d'accueil en serif.

## États

- **Prêt** : « Prochaine action, à 11:30 » en `textSecondary`, titre en `displayXL`, type, durée et projet en `callout`. « Lancer le focus » et « Découper… ».
- **En focus** : « En focus » en `accentText`, « Pause », « Terminer », « Abandonner ». L'anneau se remplit.
- **En pause** : l'anneau passe en gris, « Reprendre ».
- **Pause de 5 min** : « Lever les yeux de l'écran », anneau bleu, « Passer la pause ».
- **Plan terminé** : « Plan du jour, 4 sur 4 », « Tout le plan est fait », anneau fermé, coche et grand éclat ; « Choisir dans l'Inbox ».
- **Jour d'absence** : « Jour de congé », et « Travailler quand même » en secondaire.

## Règles

Posée directement sur `bgCanvas`, sans groupe : c'est l'élément le plus fort de l'écran. « Lancer le focus » est le seul bouton bleu de Ma journée.

## Mesures

184 de haut, anneau `ring-size` (172) à droite, à 28 du bord. Titre sur deux lignes au plus.

## Mouvement

Au changement de tâche, le texte monte de 8 (`d-rise`, `dur-slow`). Au lancement, la ligne du haut passe en braise et l'anneau part (`dur-celebrate`).

## Dans SwiftUI

À construire à partir de `FocusView`, avec `ProgressRing`.

## Ce que fournit l'appelant

L'étape proposée, son heure dans le plan, l'état de la session.
