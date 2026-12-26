# NavItem

Élément de la barre latérale : icône, nom, compteur.

## États

- Repos : `textPrimary`. Survol : `surfaceHover`.
- Choisi : `surfaceSelected`, icône et nom en `stateActiveText`, Semibold.
- Cible de dépôt : contour `focusRing`.

## Mesures

`nav-height` (32), rayon `sm` (9), marge 10, icône de 18, compteur 12 en `textSecondary`.

## Mouvement

Le compteur de l'Inbox saute (`ease-spring`) quand une tâche y entre.

## Dans SwiftUI

Un `Label` avec `.badge(3)` dans la `List` de la barre latérale. `NavItem` dans `Done/Views/Theme.swift` ne sert plus que si la liste native ne suffit pas.

## Ce que fournit l'appelant

Le nom, le symbole, le compteur, `isDropTarget`.
