#!/bin/bash
# Vérifie Done avant un commit : règles d'architecture, tests de la logique pure, compilation de l'app.
# Usage, depuis le dossier du projet : ./scripts/verifier.sh
# ou depuis n'importe où : "$HOME/Documents/Projets Perso/Done/scripts/verifier.sh"
# Sous Linux (sessions dans le cloud), la compilation est sautée : elle demande un Mac.
# Les journaux complets vont dans build/verifier/. Code de sortie 0 si tout passe, 1 sinon.
set -uo pipefail
cd "$(dirname "$0")/.."

LOGS="build/verifier"
mkdir -p "$LOGS"
FAILED=0

# Sur le Mac, utilise Xcode même quand ce sont les outils de ligne de commande qui sont sélectionnés.
if [ "$(uname)" = "Darwin" ] && ! xcodebuild -version > /dev/null 2>&1; then
  XCODE_APP=$(ls -d /Applications/Xcode*.app 2> /dev/null | head -n 1 || true)
  if [ -z "$XCODE_APP" ]; then
    echo "Xcode est introuvable dans Applications." >&2
    exit 1
  fi
  export DEVELOPER_DIR="$XCODE_APP/Contents/Developer"
fi

# 1. Règles d'or vérifiables d'un coup d'œil.
echo "Règles d'architecture…"
RULES_OK=1
IMPURE=$(grep -lE "^import (SwiftUI|SwiftData|AppKit)" Done/Core/*.swift 2> /dev/null || true)
if [ -n "$IMPURE" ]; then
  RULES_OK=0
  echo "  Done/Core doit rester pur (Foundation seulement) :"
  echo "$IMPURE" | sed 's/^/    /'
fi
NETWORK=$(grep -rlE "URLSession|URLRequest" Done 2> /dev/null || true)
if [ -n "$NETWORK" ]; then
  RULES_OK=0
  echo "  Done ne fait aucun appel réseau :"
  echo "$NETWORK" | sed 's/^/    /'
fi
if [ "$RULES_OK" = 1 ]; then
  echo "  Respectées."
else
  FAILED=1
fi

# 2. Tests de la logique pure (Package.swift, Tests/DoneCoreTests).
echo "Tests de la logique…"
if swift test > "$LOGS/tests.log" 2>&1; then
  COUNT=$(grep -E "Executed [0-9]+ tests?" "$LOGS/tests.log" | tail -n 1 | sed -E 's/.*Executed ([0-9]+) tests?.*/\1/')
  if [ "${COUNT:-}" = "1" ]; then
    echo "  1 test réussi."
  else
    echo "  ${COUNT:-Tous les} tests réussis."
  fi
else
  FAILED=1
  echo "  Échec :"
  grep -E "error:" "$LOGS/tests.log" | sort -u | head -n 20 | sed 's/^/    /'
  echo "  Journal complet : $LOGS/tests.log"
fi

# 3. Compilation de toute l'app, sans signature.
if [ "$(uname)" = "Darwin" ]; then
  echo "Compilation de l'app…"
  if xcodebuild -project Done.xcodeproj -target Done -configuration Debug \
    SYMROOT="$PWD/build" CODE_SIGNING_ALLOWED=NO -quiet build > "$LOGS/compilation.log" 2>&1; then
    echo "  L'app compile."
  else
    FAILED=1
    echo "  Échec :"
    grep -E "error:" "$LOGS/compilation.log" | sort -u | head -n 20 | sed 's/^/    /'
    echo "  Journal complet : $LOGS/compilation.log"
  fi
  # Cette copie ne sert qu'à vérifier : macOS ne doit connaître que celle d'Applications
  # (voir install.sh et reset-notification-icon.sh).
  rm -rf build/Debug/Done.app
else
  echo "Compilation de l'app : sautée, elle demande un Mac."
fi

echo
if [ "$FAILED" = 0 ]; then
  echo "Tout est vert."
else
  echo "À corriger avant de commiter."
fi
exit "$FAILED"
