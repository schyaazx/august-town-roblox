$ErrorActionPreference = "Stop"

if (-not (Test-Path "globalTypes.d.luau")) {
    Write-Host "==> Downloading globalTypes.d.luau..." -ForegroundColor Cyan
    Invoke-WebRequest "https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/main/scripts/globalTypes.d.luau" -OutFile "globalTypes.d.luau"
}

Write-Host "==> 1. StyLua check" -ForegroundColor Cyan
stylua --check src/ lobby-only/src/

Write-Host "==> 2. Selene lint" -ForegroundColor Cyan
selene src/ lobby-only/src/

Write-Host "==> 3. Blink compile" -ForegroundColor Cyan
blink network/city.blink

Write-Host "==> 4. Rojo sourcemaps + Luau-LSP analyze" -ForegroundColor Cyan
rojo sourcemap city.project.json -o city.sourcemap.json
luau-lsp analyze --definitions=globalTypes.d.luau --sourcemap=city.sourcemap.json src/shared src/serverShared src/city

rojo sourcemap lobby.project.json -o lobby.sourcemap.json
luau-lsp analyze --definitions=globalTypes.d.luau --sourcemap=lobby.sourcemap.json src/shared/Config.luau src/shared/Net.luau src/shared/UI.luau src/shared/TeleportUI.luau src/serverShared src/lobby

rojo sourcemap lobby-only/default.project.json -o lobby_only.sourcemap.json
luau-lsp analyze --definitions=globalTypes.d.luau --sourcemap=lobby_only.sourcemap.json lobby-only/src

Write-Host "==> 5. Rojo builds" -ForegroundColor Cyan
rojo build city.project.json -o City.rbxl
rojo build lobby.project.json -o Lobby.rbxl
rojo build lobby-only/default.project.json -o lobby-only/LobbyOnly.rbxl

Write-Host "==> ALL CHECKS PASSED!" -ForegroundColor Green
