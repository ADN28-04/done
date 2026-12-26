# SearchField

Recherche globale dans la barre d'outils : tâches, notes et réunions.

## Mesures

210 × `control-height` (36), verre, loupe de 16, texte 13 en `textSecondary`, raccourci ⌘K à droite.

## Comportement

⌘K y place le curseur depuis tous les écrans. Les résultats sont groupés : Tâches, Notes, Réunions. Échap ferme.

## Dans SwiftUI

`.searchable(text:placement: .toolbar)` : macOS dessine le champ et son verre.

## Ce que fournit l'appelant

La requête liée et les résultats.
