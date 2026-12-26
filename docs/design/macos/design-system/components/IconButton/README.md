# IconButton

Bouton rond qui ne porte qu'une icône : barre d'outils, barre latérale, envoi d'une saisie.

## Genres

- **Verre** (`.d-iconbtn.d-glass`) : 36, dans la barre d'outils. Nouvelle note, semaine précédente ou suivante, panneau de détail.
- **Nu** (`.d-iconbtn--plain`) : 32, sans fond, `surfaceHover` au survol. Afficher ou masquer la barre latérale.
- **Envoi** (`.d-iconbtn--send`) : 34, dans `CaptureBar`. Gris tant que le champ est vide, `actionPrimary` (`.is-ready`) dès qu'il y a un texte.

## Mesures

Rayon `pill`, icône de 17 en `textPrimary`. Désactivé : icône en `textDisabled`.

## Mouvement

Appui : `scale(.95)`, `dur-instant`.

## Dans SwiftUI

Un `Button` avec un SF Symbol placé dans `.toolbar` : macOS dessine le verre et regroupe les boutons voisins. Ailleurs, `.buttonStyle(.glass)` et `.buttonBorderShape(.circle)`.

## Ce que fournit l'appelant

Le symbole, l'action et une aide au survol qui dit ce que fait le bouton.
