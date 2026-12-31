# One-command Windows installer for the complete 14-tool AUGUST TOWN Roblox Studio stack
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

function Add-RokitToPath {
    $rokitBin = "$env:USERPROFILE\.rokit\bin"
    if (Test-Path $rokitBin) {
        $entries = $env:PATH -split ';'
        if ($entries -notcontains $rokitBin) {
            $env:PATH = "$rokitBin;$env:PATH"
        }
    }
}

Add-RokitToPath

Write-Host "=== AUGUST TOWN: Installing Full Roblox Studio Dev Stack ===" -ForegroundColor Cyan

# 1. Install Rokit if missing
if (-not (Get-Command rokit -ErrorAction SilentlyContinue)) {
    Write-Host "==> Installing Rokit..." -ForegroundColor Yellow
    $rokitTmp = "$env:TEMP\rokit_install.ps1"
    Invoke-WebRequest "https://raw.githubusercontent.com/rojo-rbx/rokit/main/scripts/install.ps1" -OutFile $rokitTmp -UseBasicParsing -ErrorAction Stop
    & $rokitTmp
    Add-RokitToPath
}

# 2. Trust & install all pinned tools in rokit.toml
Write-Host "==> Trusting and installing tools via Rokit..." -ForegroundColor Yellow
$tools = @(
    "rojo-rbx/rojo",
    "UpliftGames/wally",
    "JohnnyMorganz/wally-package-types",
    "Kampfkarren/selene",
    "JohnnyMorganz/StyLua",
    "JohnnyMorganz/luau-lsp",
    "1Axen/blink"
)
foreach ($t in $tools) {
    rokit trust $t | Out-Null
}
Invoke-Native "rokit" @("install", "--no-trust-check")

# 3. Download Roblox globalTypes.d.luau for Luau-LSP
Write-Host "==> Downloading globalTypes.d.luau..." -ForegroundColor Yellow
Invoke-WebRequest "https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/main/scripts/globalTypes.d.luau" -OutFile "globalTypes.d.luau" -UseBasicParsing -ErrorAction Stop

# 4. Install Wally packages (Fusion, ProfileStore, Signal, Trove) + generate strict types
Write-Host "==> Running wally install + wally-package-types..." -ForegroundColor Yellow
Invoke-Native "wally" @("install")
Invoke-Native "rojo" @("sourcemap", "city.project.json", "-o", "city.sourcemap.json")
Invoke-Native "wally-package-types" @("--sourcemap", "city.sourcemap.json", "Packages/")
Invoke-Native "wally-package-types" @("--sourcemap", "city.sourcemap.json", "ServerPackages/")

# 5. Compile Blink buffer networking files
Write-Host "==> Compiling Blink IDL..." -ForegroundColor Yellow
Invoke-Native "blink" @("network/city.blink")

# 6. Install Blink Studio plugin (optional, best-effort)
$pluginsDir = "$env:LOCALAPPDATA\Roblox\Plugins"
if (Test-Path $pluginsDir) {
    try {
        Invoke-WebRequest "https://github.com/1Axen/blink/releases/download/v0.18.9/blink-plugin.rbxm" -OutFile "$pluginsDir\blink-plugin.rbxm" -UseBasicParsing -ErrorAction Stop
        Write-Host "==> Installed Blink Studio plugin to $pluginsDir\blink-plugin.rbxm" -ForegroundColor Green
    } catch {
        Write-Host "==> Skipped Blink Studio plugin download: $($_.Exception.Message)" -ForegroundColor DarkYellow
    }
}

# 7. Configure Antigravity MCP config for built-in Roblox Studio MCP
$mcpDir = "$env:USERPROFILE\.gemini\config"
$mcpFile = "$mcpDir\mcp_config.json"
if (-not (Test-Path $mcpDir)) {
    New-Item -ItemType Directory -Path $mcpDir -Force | Out-Null
}
if (-not (Test-Path $mcpFile)) {
    Copy-Item "mcp\mcp_config.windows.json" $mcpFile
    Write-Host "==> Created $mcpFile with Roblox Studio MCP config" -ForegroundColor Green
} else {
    Write-Host "==> $mcpFile already exists - merge entries from mcp\mcp_config.windows.json manually if needed." -ForegroundColor Yellow
}

Write-Host ""
Write-Host "=== DONE! Next steps in Roblox Studio ===" -ForegroundColor Green
Write-Host "1. Open Roblox Studio -> Assistant -> ... -> Manage MCP Servers -> Enable Studio as MCP server -> Quick connect -> Antigravity"
Write-Host "2. Run '.\scripts\check.ps1' to verify StyLua, Selene, Blink, Luau-LSP, and Rojo builds"
Write-Host "3. Run 'rojo serve city.project.json' (or 'cd lobby-only; rojo serve')"
