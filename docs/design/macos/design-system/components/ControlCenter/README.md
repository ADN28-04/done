# ControlCenter

Ma journée, l'écran d'accueil de Done, assemblé avec les composants de ce design system.

## Disposition (fenêtre de 1384 × 944)

- `Sidebar` à gauche, à 8 du bord. `Toolbar` en haut, `CaptureBar` en bas, toutes deux sur le contenu.
- Le contenu défile, marges de 72 en haut, 92 en bas, 40 après la barre latérale, 28 à droite. Écart de 16 :
  1. `NextAction`.
  2. `MetricStrip` : Focus du jour, Pomodoros, Faites, En retard.
  3. `DayTimeline`.
  4. Plan du jour ou Inbox (`TaskRow`, avec un `Segmented`), à côté d'Échéances et retards.
  5. Quatre `NoteCard` récentes.

## Comportement

- Lancer le focus reste dans cet écran : la tête change d'état, le reste continue de vivre.
- Cocher la tâche en cours passe à la suivante, ajoute son temps aux chiffres clés et la grise dans la ligne de temps.
- Sous 900 de large, la barre latérale se replie et les groupes passent l'un sous l'autre.

## Dans SwiftUI

Remplace `FocusView`, `TodayView` et `PlanView` comme écran d'arrivée.

## Ce que fournit l'appelant

Les données de `AppModel` (plan, tâches, réunions, sessions, notes) et le prénom.
