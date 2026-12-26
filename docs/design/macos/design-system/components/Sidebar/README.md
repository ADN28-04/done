# Sidebar

Barre latérale de verre : les écrans, puis les projets. Elle remplace le rail d'icônes.

## Contenu

1. Ma journée (⌘1), Inbox, Calendrier (⌘2), Notes (⌘3), Stats (⌘5).
2. Projets : Toutes les tâches (⌘4), puis un dossier par projet, avec le nombre de tâches ouvertes.

Les réglages restent dans le menu de l'app (⌘,).

## Règles

- Flotte à 8 du bord de la fenêtre ; son rayon (18) est celui de la fenêtre (26) moins cette marge.
- Un seul compteur parle : l'Inbox à trier. Ceux des projets sont informatifs, même gris.
- Se replie avec ⌃⌘S ou son bouton : le contenu s'élargit et la barre de saisie se recentre.

## Mesures

`sidebar-width` (228), `radius-sidebar` (18), verre `sidebarFill`, éléments `NavItem`, intertitre en 11 Semibold `textSecondary`.

## Mouvement

Elle glisse hors de la fenêtre et le contenu suit (`dur-slow`, `ease-out`).

## Dans SwiftUI

`NavigationSplitView` et une `List(selection:)` en `.listStyle(.sidebar)`. Depuis macOS 26, le système dessine le verre, la marge et le rayon : ne pas les refaire. À la place du menu de `RootView.swift`.

## Ce que fournit l'appelant

L'écran courant, les projets et les compteurs.
