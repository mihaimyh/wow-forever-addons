# Changelog

All notable changes to **LevelPulse** for **World of Warcraft: Forever (Interface 16001)** are documented in this file.

## [1.6.0] - 2026-11-29

### Added
- **Continuous-time EMA XP/hr & ETA telemetry**: upgraded `Telemetry.lua` to a 20-minute half-life exponential moving average with warmup gating (2 XP gains / 60s active), frozen rate between XP gains, automatic pause tracking (`Inn`, `Flight`, `Dead`, `AFK`, 2-minute stationary `Idle`), `>99h` ETA display cap, level-up handling, and 15-minute persistence across `/reload` and short relogs.
- **Tooltip warmup & pause status**: added warmup progress and active pause reason (`Paused: ...`) display in the HUD status tooltip (`UI.lua`).

## [1.5.3] - 2026-11-29

### Fixed
- **Stuck secure action highlight square**: hid `LevelPulseActionButton` (`clickBtn`) and unregistered its `[combat] hide; show` state driver whenever the action tray collapses to the compact pill or the HUD hides, preventing a stuck `ButtonHilight-Square` frame from lingering below the HUD after clicking an item/buff.

## [1.5.2] - 2026-11-29

### Added
- **Initial CurseForge Release** for **World of Warcraft: Forever (Interface 16001)**:
  - **1-Click XP Buff Advisor (Out of Combat)**: Smart reminders and secure 1-click casting (`UIParent`-parented, zero combat taint) for **Well Fed** (+5% kill XP), **Campfire** (`/sit` near an existing campfire or place your own), **Cozy Sleeping Bag** (3/3 stacks), and **Student Fodder**.
  - **DungeonJournal-Style HUD & Telemetry**: 3-column metrics (`XP/hr`, `ETA`, active XP bonuses), 3 icon buff pills with perimeter highlight, Adaptive Command Pill collapse, Shift+Drag placement, and corner resize grip.
  - **Interactive Food Guide Drawer (`/lp food`)**: Level- and class-scaled Well Fed food recommendations with Ctrl+C copy box, Auction House search, Cooking filter, and chat shift-click.
  - **Smart Context & Dungeon Isolation**: Suppresses consumable nags in Inns/Cities, Mounted, or on Flight Paths (while keeping opportunistic Campfire Nearby and 0-food alerts), and disables Sleeping Bag / Campfire placement inside dungeons.
  - **Optional Consumables & QoL**: Opt-in bag Weapon Stone & stat Elixir tracking, right-click snooze, hollow Masque-safe icon borders, and secret-value safety across all combat/aura reads.
