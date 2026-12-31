#!/usr/bin/env bash
set -euo pipefail

export PATH="$HOME/.local/bin:$HOME/.rokit/bin:$PATH"

GLOBAL_TYPES="globalTypes.d.luau"
if [[ ! -s "$GLOBAL_TYPES" && -s /tmp/globalTypes.d.luau ]]; then
  GLOBAL_TYPES="/tmp/globalTypes.d.luau"
elif [[ ! -s "$GLOBAL_TYPES" ]]; then
  curl -fsSL "https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/main/scripts/globalTypes.d.luau" -o /tmp/globalTypes.d.luau
  GLOBAL_TYPES="/tmp/globalTypes.d.luau"
fi

echo "==> 1. StyLua check"
stylua --check src/ lobby-only/src/

echo "==> 2. Selene lint"
selene src/ lobby-only/src/

echo "==> 3. Blink compile"
blink network/city.blink

echo "==> 4. Rojo sourcemaps + Luau-LSP analyze"
rojo sourcemap city.project.json -o /tmp/city.sourcemap.json
luau-lsp analyze --definitions="$GLOBAL_TYPES" --sourcemap=/tmp/city.sourcemap.json src/shared src/serverShared src/city

rojo sourcemap lobby.project.json -o /tmp/lobby.sourcemap.json
luau-lsp analyze --definitions="$GLOBAL_TYPES" --sourcemap=/tmp/lobby.sourcemap.json src/shared/Config.luau src/shared/Net.luau src/shared/UI.luau src/shared/TeleportUI.luau src/serverShared src/lobby

rojo sourcemap lobby-only/default.project.json -o /tmp/lobby_only.sourcemap.json
luau-lsp analyze --definitions="$GLOBAL_TYPES" --sourcemap=/tmp/lobby_only.sourcemap.json lobby-only/src

echo "==> 5. Rojo builds"
rojo build city.project.json -o City.rbxl
rojo build lobby.project.json -o Lobby.rbxl
rojo build lobby-only/default.project.json -o lobby-only/LobbyOnly.rbxl

echo "==> ALL CHECKS PASSED!"
