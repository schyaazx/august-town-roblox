# AUGUST TOWN — Roblox Studio Agent & Toolchain Guide

This repository uses the full **14-tool modern Roblox development stack** managed via **Rokit** and **Wally**, plus curated workspace skills under `.agents/skills/`.

## Installed Stack

| Tool / Library | Role | Location |
| --- | --- | --- |
| **Roblox Studio MCP** | Connect AI coding agents directly to Studio | `mcp/mcp_config.windows.json` (enable in Studio: *Assistant -> ... -> Manage MCP Servers*) |
| **Rokit** `1.2.0` | Toolchain manager pinning all CLI versions | `rokit.toml` |
| **Rojo** `7.8.1` | Live filesystem-to-Studio sync & `.rbxl` builds | `city.project.json`, `lobby.project.json`, `lobby-only/` |
| **Wally** `0.3.2` + **wally-package-types** `1.7.0` | Package manager & strict Luau type wrappers | `wally.toml`, `Packages/`, `ServerPackages/` |
| **ProfileStore** `1.0.3` | Session-locked DataStore saving with `.Mock` fallback | `ServerPackages/ProfileStore` -> `src/city/server/PlayerData.luau` |
| **Fusion** `0.3.0` | Reactive declarative Luau UI library | `Packages/Fusion` -> `src/shared/FusionUI.luau` |
| **Blink** `0.18.9` | Typed buffer networking IDL compiler | `network/city.blink` -> `BlinkServer.luau`, `BlinkClient.luau`, `BlinkTypes.luau` |
| **Selene** `0.33.0` | Roblox Luau static linter | `selene.toml` |
| **StyLua** `2.7.0` | Deterministic Luau formatter | `stylua.toml` |
| **Luau-LSP** `1.71.0` | Type checking & IDE diagnostics | `.luaurc`, `.vscode/settings.json` |
| **Roblox Game Boilerplate** | Clean starter template for new games | `boilerplate/` |
| **Roblox Dev Skill** | Studio-tested Luau/engine/MCP reference (`MSayib`) | `.agents/skills/roblox-dev-skill/` |
| **Roblox Agent Skills** | `luau-expert`, `roblox-agent-dev`, `roblox-toolchain`, `roblox-agent-ui` (`afrxo`) | `.agents/skills/` |
| **Roblox Brain** `v3.0.1` | 23 curated Roblox engine/gameplay/design/tool skills (`TabooHarmony`) | `.agents/skills/roblox-*/` |

## Standard Verification Workflow

Run before every commit or handoff:
- **Linux / macOS**: `./scripts/check.sh`
- **Windows PowerShell**: `.\scripts\check.ps1`

The check pipeline runs: `stylua --check`, `selene`, `blink`, `rojo sourcemap`, `luau-lsp analyze` (City, Lobby, Lobby-only), and `rojo build`.

## Hard Project Rules
- Keep ShiftLock bound to `Alt`.
- Keep all animations as native `.rbxmx` `KeyframeSequence` assets for **both R15 and R6** (supporting `AnimationConstraint` AJU and `Motor6D`).
- Preserve combat rules: face-to-face Bat = guaranteed 100 insta-down (other angles random), Knife emote = random chance only.
- Never edit generated files directly: `Packages/`, `ServerPackages/`, `src/city/server/BlinkServer.luau`, `src/city/client/BlinkClient.luau`, `src/shared/BlinkTypes.luau`.
- Edit `network/city.blink` and re-run `blink network/city.blink` when changing Blink events.
- For Lobby-only work without combat scripts, use `lobby-only/`.
