$ErrorActionPreference = "Stop"

try {
    [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
} catch {
}

function Invoke-Native {
    param(
        [string]$File,
        [string[]]$Arguments
    )
    & $File @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "$File failed with exit code $LASTEXITCODE"
    }
}

$rokitBin = "$env:USERPROFILE\.rokit\bin"
if (Test-Path $rokitBin) {
    $entries = $env:PATH -split ';'
    if ($entries -notcontains $rokitBin) {
        $env:PATH = "$rokitBin;$env:PATH"
    }
}

if (-not (Test-Path "globalTypes.d.luau")) {
    Write-Host "==> Downloading globalTypes.d.luau..." -ForegroundColor Cyan
    Invoke-WebRequest "https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/main/scripts/globalTypes.d.luau" -OutFile "globalTypes.d.luau" -UseBasicParsing -ErrorAction Stop
}

Write-Host "==> 1. StyLua check" -ForegroundColor Cyan
Invoke-Native "stylua" @("--check", "src/", "lobby-only/src/")

Write-Host "==> 2. Selene lint" -ForegroundColor Cyan
Invoke-Native "selene" @("src/", "lobby-only/src/")

Write-Host "==> 3. Blink compile" -ForegroundColor Cyan
Invoke-Native "blink" @("network/city.blink")

Write-Host "==> 4. Rojo sourcemaps + Luau-LSP analyze" -ForegroundColor Cyan
Invoke-Native "rojo" @("sourcemap", "city.project.json", "-o", "city.sourcemap.json")
Invoke-Native "luau-lsp" @("analyze", "--definitions=globalTypes.d.luau", "--sourcemap=city.sourcemap.json", "src/shared", "src/serverShared", "src/city")

Invoke-Native "rojo" @("sourcemap", "lobby.project.json", "-o", "lobby.sourcemap.json")
Invoke-Native "luau-lsp" @("analyze", "--definitions=globalTypes.d.luau", "--sourcemap=lobby.sourcemap.json", "src/shared/Config.luau", "src/shared/Net.luau", "src/shared/UI.luau", "src/shared/TeleportUI.luau", "src/serverShared", "src/lobby")

Invoke-Native "rojo" @("sourcemap", "lobby-only/default.project.json", "-o", "lobby_only.sourcemap.json")
Invoke-Native "luau-lsp" @("analyze", "--definitions=globalTypes.d.luau", "--sourcemap=lobby_only.sourcemap.json", "lobby-only/src")

Write-Host "==> 5. Rojo builds" -ForegroundColor Cyan
Invoke-Native "rojo" @("build", "city.project.json", "-o", "City.rbxl")
Invoke-Native "rojo" @("build", "lobby.project.json", "-o", "Lobby.rbxl")
Invoke-Native "rojo" @("build", "lobby-only/default.project.json", "-o", "lobby-only/LobbyOnly.rbxl")

Write-Host "==> ALL CHECKS PASSED!" -ForegroundColor Green
