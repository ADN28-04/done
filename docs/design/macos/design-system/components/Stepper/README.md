# Stepper

Deux boutons « − » et « + » dans une même pilule, pour faire varier un nombre dans les réglages.

## Mesures

Hauteur `control-compact` (28), 36 de large par bouton, fond `actionSecondary`, trait `borderDefault` entre les deux. La valeur est à gauche, en `numericM`, avec son unité.

## Règles

Le bouton qui sortirait de l'intervalle est désactivé. L'app a le contrôle `Stepper` de macOS : le garder s'il suffit.

## Dans SwiftUI

`DoneStepper` dans `Done/Views/Theme.swift`.

## Ce que fournit l'appelant

La valeur liée, `range` et `step`.
