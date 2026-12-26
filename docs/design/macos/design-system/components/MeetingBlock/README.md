# MeetingBlock

Bloc du calendrier et de la ligne de temps : une réunion ou du travail réservé. Des aplats, sans hachures.

## États

- **Réunion à venir** (`--meeting`) : `meetingBg`, `textPrimary`.
- **Travail réservé** (`--planned`) : `blockPlanned`, `blockPlannedText`.
- **Travail suivant** (`--next`) : `actionPrimary`, `actionOnPrimary`. Un seul à la fois.
- **Passé** (`--past`) : `stateDone`, `stateOnDone`, réunion ou travail.
- **Créneau libre** (`--free`) : pointillé `stateWaiting`, pendant qu'on cale une tâche.
- **Ouvert** (`.is-open`) : contour `focusRing`.

## Mesures

Rayon `sm` (9), marge 5 × 8, titre 12 Semibold, horaire 11 (« 14:00 à 15:30 »). `hour-height` (60) par heure dans la semaine, 35 de haut dans la ligne de temps.

## Mouvement

Une tâche calée arrive en rebond dans son créneau (`dur-slow`, `ease-spring`).

## Dans SwiftUI

`MeetingBlock` dans `Done/Views/Theme.swift` : retirer `Hatching` et l'état plein encre.

## Ce que fournit l'appelant

Le bloc, l'heure courante et l'horaire formaté. Jamais de couleur d'alerte.
