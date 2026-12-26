# NoteCard

Une note, en tuile dans Ma journée ou en ligne dans la liste des notes.

## Genres

- **Tuile** (`.d-note`) : titre, extrait de trois lignes au plus, puis le type et la date en `caption`. Quatre dans une rangée, écart 12.
- **Ligne** (`.d-noterow`) : titre, heure et extrait sur une ligne, type et projet dessous. Choisie : plein `actionPrimary`.

## Règles

- Le type s'écrit en toutes lettres (« Réunion », « Décision », « Journal », « Personne », « Référence ») : pas de couleur par type.
- La liste est groupée : « Aujourd'hui », « Hier », « 7 derniers jours », puis par mois.

## Mesures

Tuile : rayon `lg` (16), marge 14 × 16. Ligne : rayon `md` (10), marge 8 × 12, liste `note-list-width` (312).

## Dans SwiftUI

À construire. La liste peut être une `List` en sélection simple.

## Ce que fournit l'appelant

Le type, le titre, l'extrait, la date et l'action d'ouverture.
