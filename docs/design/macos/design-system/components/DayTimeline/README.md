# DayTimeline

La journée à plat, en trois rangs : réunions, travail, pomodoros.

## Contenu

- Heures de 8:00 à 18:00 en colonnes, filets `borderSubtle`.
- Rangs Réunions et Travail : `MeetingBlock`. Rang Pomodoros : un trait `pomodoroFocus` par pomodoro fait.
- Heure courante : trait de 1,5 et point de 8 en `accent`, sur aujourd'hui seulement.
- En-tête : la date, puis ce qui vient (« prochaine réunion à 14:00 »), et un `Segmented` Hier, Aujourd'hui, Demain.

## Mesures

Rangs de 44, 44 et 30, colonne des noms de 84. Sous 860 de large, la grille défile à l'horizontale.

## Mouvement

Changer de jour fait monter les blocs de 8 (`d-rise`, `dur-slow`, `ease-out`).

## Dans SwiftUI

`DayTimeline` dans `Done/Views/DayTimeline.swift`, à passer de vertical à horizontal.

## Ce que fournit l'appelant

Les réunions, les blocs de travail, les sessions du jour et l'heure courante.
