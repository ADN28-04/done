# CaptureBar

Barre de saisie en verre, flottante au bas de l'écran : noter une tâche sans quitter ce qu'on fait.

## Où

- **Ma journée** : la tâche part dans l'Inbox. Exemple affiché : « Appeler le transporteur demain P2 ».
- **Notes** : la tâche s'ajoute à la note ouverte, dans sa partie « À faire ». Exemple affiché : « Ajouter une tâche à cette note ».

## Règles

- Entrée ajoute, Échap vide le champ.
- Pendant la saisie, ce que Done reconnaît (« demain », un jour, « P1 » à « P4 ») s'affiche en puce `stateActiveTint` à droite.
- Le bouton d'envoi passe en `actionPrimary` dès qu'il y a un texte.
- Après l'ajout, la barre dit « Ajoutée à l'Inbox » avec une coche, 1,8 s, puis revient vide.
- Le contenu défile dessous : garder 92 de marge basse dans l'écran.

## Mesures

Hauteur `capture-height` (48), 560 de large au plus (440 dans Notes), à 18 du bas, centrée sur le contenu et non sur la fenêtre. Texte 14.

## Mouvement

Les puces arrivent en rebond (`dur-slow`, `ease-spring`). Le compteur de l'Inbox saute quand la tâche y entre.

## Dans SwiftUI

Un `TextField` dans un `HStack`, `.glassEffect(.regular, in: .capsule)`, posé par `.safeAreaInset(edge: .bottom)`.

## Ce que fournit l'appelant

Le texte lié, la destination, l'analyse du texte et l'action d'ajout.
