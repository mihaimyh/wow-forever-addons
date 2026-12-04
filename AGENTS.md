# AGENTS.md — WoW: Forever AddOns (Interface 16001)

Guidelines for agents building and maintaining addons in this repository (`RetPulse`, `ChatCopy`, and future addons targeting **World of Warcraft: Forever**).

## Repository & Local Workflow

- Each top-level folder (`RetPulse/`, `ChatCopy/`) is a standalone, zero-dependency addon linked via Windows Directory Junctions into `E:\Games\World of Warcraft\_forever_\Interface\AddOns\`.
- Folder name must match `<AddonName>.toc`. Use `## Interface: 16001`.
- New addon folders require returning to Character Select (or restarting WoW); edits to existing files apply on `/reload`.
- Run `RetPulse` offline unit tests from `RetPulse/` before committing:
  ```powershell
  npx --yes --package=fengari-node-cli fengari tests/run_tests.lua
  ```
- Local MCP server (`wow-forever-mcp`, source in `mcp-server/index.mjs`): use `client_status`, `read_saved_vars`, `read_lua_errors`, `search_wow_api`, `read_framexml`, `validate_addon`, and `capture_wow_screenshot` when debugging SavedVariables, inspecting exported `16001` API docs, or validating addons.
- **CurseForge CI/CD (`RetPulse`, Project ID `1822620`)**: `.pkgmeta` + `.github/workflows/release-retpulse.yml` run the offline Lua test suite and publish automatically via `BigWigsMods/packager@v2` using the `CF_API_KEY` GitHub secret. To release a new version, bump `## Version:` in `RetPulse/RetPulse.toc`, commit, and push a `v*` tag (`git tag vX.Y.Z && git push --tags`). Never commit API tokens.

## Shared Libraries (`Shared/` → `<Addon>/Libs/`)

Reusable WoW: Forever (`16001`) helpers live in **`Shared/`** and are embedded into each addon's private namespace (`local addonName, ns = ...`) under `<Addon>/Libs/`. **Never edit `<Addon>/Libs/*.lua` directly** — always edit the canonical files in `Shared/` and sync them with `node scripts/sync-shared.mjs`.

- **Why embedded copies?** Every addon stays 100% standalone on CurseForge (zero external dependencies, zero globals, no cross-addon version conflicts). `scripts/release-curseforge.mjs` auto-syncs `Libs/` before packaging, and CI enforces `node scripts/sync-shared.mjs --check`.
- **`Shared/PulseCore.lua`** (attaches to `ns`):
  - **Lifecycle & plumbing**: `ns.addonName`, `ns.IsForever`, `ns.ApplyDefaults(db, defaults)`, `ns.ClampScale(value, minVal, maxVal)`, `ns:Print(...)` (configurable via `ns.printColor` and optional `ns._onPrintLine`), `ns:RecordError(where, err)`, `ns:On(event, fn)` / `ns:Off(event, fn)` / `ns:IsEventBlocked(event)` (set `ns.safeEvents = true` to wrap handlers in `pcall`), `ns:RunOutOfCombat(fn)`, `ns:NewModule(name)`, `ns:GetModule(name)`, `ns:InitModules(hookName, printErrors)`.
  - **Secret-value & unit safety**: `ns.IsSecret` (supports `.` and `:` calls), `ns.IsReadable`, `ns.AreAurasSecret`, `ns.SafeBool`, `ns.Safe`, `ns.SafeUnitGUID`, `ns.SafeUnitName`, `ns.SafeUnitClass`, `ns.GetClassColorRGB`.
  - **Forever surname & group helpers**: `ns.NormalizePlayerName`, `ns.SplitPlayerName`, `ns.GetPlayerNameKeys`, `ns.SamePlayerName`, `ns.SafeNormalizedUnitName`, `ns.ForEachGroupUnit`.
  - **Spell & proc guards**: `ns.GetSpellNameByID`, `ns.IsSpellKnownByName`, `ns.SEAL_PROC_SPELL_IDS`, `ns.IsPlayerSpellCast(spellID, name, extraProcIDs)`, `ns.IsSealBuffCast(spellID, name)`.
- **`Shared/PulseUI.lua`** (attaches to `ns.PulseUI`):
  - **Pixels & color**: `SetPixelSize`, `SetPixelWidth`, `SetPixelHeight`, `SetSolid`, `ColorBorder`, `ClassColoredName(unit, name)`.
  - **Zero-taint & integrations**: `SyncSecureAnchor(btn, targetRegion, parentFrame)` (anchors a `UIParent`-parented `SecureActionButtonTemplate` out of combat), `GetMasque()`.
  - **Native Settings API**: `AddSectionHeader`, `AddCheckbox`, `AddSlider`, `AddDropdown`, `AddActionButton`, `SyncSetting`.
- **`Shared/PulseWheel.lua`** (attaches to `ns.PulseWheel`):
  - **Class-agnostic dual mouseover radial wheel**: `PulseWheel.CREATURE_TYPES`, `PulseWheel.IsUnitMatchingCreatureTypes(unit, allowedTypeIDs, allowPlayers)`, and `PulseWheel.Attach(mod, config)` providing a combat-safe cursor radial wheel (`SecureHandlerStateTemplate` + `SecureActionButtonTemplate`), strict mouseover `@focus`/`@target` locking with auto-clear, Masque skinning with zero-taint `SetScale` hover zoom, cooldown/range/OOM/creature-type states, OOC OOR guard + configurable `autoClose`, slash handler, and `mod:RegisterSettings(...)`.
- **`Shared/PulseWizard.lua`** (attaches to `ns.PulseWizard`):
  - **Class-agnostic first-run setup wizard**: `PulseWizard.NormalizeCapturedKey(...)`, `PulseWizard.GetCharacterKey()`, and `PulseWizard.Attach(mod, config)` providing an Obsidian Glass & Accent Color multi-step wizard with declarative page items (`cards`, `toggle`, `keybind` with interactive keyboard/mouse capture, `action`, `summary`, `note`), per-character first-run tracking (`wizardSeenByChar`), and combat/cinematic auto-pause & resume.
- **Adopting in a new addon**:
  1. Add `Libs\PulseCore.lua` (and `Libs\PulseUI.lua` if needed) at the top of `<Addon>/<Addon>.toc` before `Core.lua`.
  2. Run `node scripts/sync-shared.mjs` to copy the files into `<Addon>/Libs/`.
  3. In `<Addon>/tests/run_tests.lua`, load `"Libs/PulseCore.lua"` (and `"Libs/PulseUI.lua"`) before `"Core.lua"`.
- **Testing `Shared/`**: run from repo root:
  ```powershell
  npx --yes --package=fengari-node-cli fengari Shared/tests/run_tests.lua
  ```

## WoW: Forever Client Reality (Probed on `1.60.1 build 70938`, TOC `16001`)

WoW: Forever (codename *Camelot*) runs on the **Mainline 12.1.5 UI architecture** and inherits **Midnight's Secret Values restrictions**. Write Mainline 12.x code (`C_Spell`, `C_SpellBook`, `C_UnitAuras`, `C_Item`, `C_Container`, `C_Map`, `C_Timer`, `Settings`), never Classic Era globals (`GetSpellInfo`, `InterfaceOptions_AddCategory`).

- **Flavor check**: `WOW_PROJECT_ID == (WOW_PROJECT_CAMELOT or 18)`. Note that `WOW_PROJECT_ID == WOW_PROJECT_MAINLINE` is `false` on Forever. Prefer feature detection (`if Settings.CreateDropdown then`) over flavor branches.

### Blocked or Secret in Combat (Live-Verified)

| API / Feature | Behaviour on Forever 16001 |
|---|---|
| `COMBAT_LOG_EVENT_UNFILTERED` | Unavailable. Build state machines from unit/cast/swing events instead. |
| `C_UnitAuras.GetAuraDataByIndex` / `GetPlayerAuraBySpellID` | Throws `Auras cannot be accessed when secret while tainted` in combat. Scan player auras only out of combat. |
| `UnitHealth`, `UnitPower`, `UnitAttackSpeed`, `C_Spell.GetSpellCooldown` | Return **secret values** in combat (`type()` still reports `"number"`, but math, comparisons, table keys, and `tostring`/`print` throw). |
| `C_AssistedCombat` | Namespace exists, but `IsAvailable()` returns `false, "WRONG_WORLD_STATE_EXPRESSION"` (disabled on Forever realms). |
| `PlaySoundFile` on interface `.ogg` paths | Unreliable; use `PlaySound(SOUNDKIT.X)`. |

### Readable & Legal in Combat (Live-Verified)

- **Events**: `UNIT_SPELLCAST_SUCCEEDED` (player), `PLAYER_SWING` (`Enum.PlayerSwingType.MainHand`), `UNIT_COMBAT` (target), `PLAYER_REGEN_DISABLED`, `PLAYER_REGEN_ENABLED`, `PLAYER_TARGET_CHANGED`, `PLAYER_LOGOUT`, `COOLDOWN_VIEWER_DATA_LOADED`.
- **Spell state**: `C_Spell.GetSpellIDForSpellIdentifier(name)` + `C_SpellBook.IsSpellKnown(id)` (resolve the localized spell name from a reference spell ID first so both client languages and spell ranks work), `C_Spell.IsSpellUsable(name)` (returns `usable, noMana`; detects execute windows such as `Hammer of Wrath`), `C_Spell.IsSpellInRange(name, "target")`.
- **Melee / unit**: `C_SwingTimer.IsTargetWithinSwingRange(Enum.PlayerSwingType.MainHand)`, `UnitCreatureType("target")`, `UnitClass("player")`, `GetInventoryItemID("player", 16)`.
- **Action bars & bindings**: `GetActionInfo(slot)`, `GetMacroSpell(id)`, `GetBindingKey(cmd)` (rebuild on bar/binding events, never in `OnUpdate`).
- **Native Cooldown Manager**: `C_CooldownViewer` + viewer containers (`BuffIconCooldownViewer`, `BuffBarCooldownViewer`, `EssentialCooldownViewer`, `UtilityCooldownViewer`).
- **Secret-value pass-through**: whitelisted presentation widgets (`StatusBar:SetValue`, `StatusBar:SetMinMaxValues`, `Cooldown:SetCooldownFromDurationObject`) accept secret values directly for visual display without Lua inspecting them.

## Engineering Rules

1. **Guard every untrusted/combat value**: check `issecretvalue(v)` and `issecrettable(v)` before arithmetic, comparison, indexing, `gsub`, or `tostring`.
2. **Preserve last readable values**: when an API turns secret in combat (such as `UnitAttackSpeed`), keep the last readable value instead of overwriting it with `nil`.
3. **Protect frame scans**: check `frame:IsForbidden()` and wrap field reads in `pcall`; scan known Blizzard container frames before touching `UIParent`.
4. **Respect combat lockdown**: queue secure frame creation, movement, show/hide, or attribute changes when `InCombatLockdown()` and flush on `PLAYER_REGEN_ENABLED`.
5. **Zero taint**: use `hooksecurefunc(...)` and `frame:HookScript(...)` instead of replacing Blizzard functions; keep addon state inside `local addonName, ns = ...` (only SavedVariables, slash handlers, and Addon Compartment TOC callbacks may be globals).
6. **Settings & entry points**: register options with `Settings.RegisterVerticalLayoutCategory`, `Settings.RegisterAddOnSetting`, and `Settings.CreateCheckbox` / `CreateDropdown` / `CreateSlider`; wrap `CreateSettingsButtonInitializer` in `pcall` (its optional parameters shift across builds). Expose a toggle via TOC `AddonCompartmentFunc` + slash command.
7. **Keep debug telemetry opt-in**: default trace/log flags to `false` and always flush SavedVariables buffers on `PLAYER_LOGOUT`.
8. **Gate class-specific addons early**: check `select(2, UnitClass("player"))` in `ADDON_LOADED` before allocating frames or registering gameplay events.
9. **Filter triggered procs & handle cooldown-reset glows**:
   - **Never match `UNIT_SPELLCAST_SUCCEEDED` by spell name alone**: server-triggered melee, talent, and set-bonus procs emit `UNIT_SPELLCAST_SUCCEEDED` for `"player"` using a separate `spellID` that frequently shares the exact localized name of the player-cast spell (for example, `Seal of Command` buff `20375` vs. melee proc `20424`). Feeding proc casts into buff timers, GCDs, cooldown models, or `learnedCooldowns` causes 30s buffs to appear constantly refreshed and creates false GCD/CD lockouts. Always validate `spellID` against known proc IDs and `C_SpellBook.IsSpellKnown(spellID)` / `IsSpellKnownOrInSpellBook` (see `ns.IsPlayerSpellCast` / `ns.IsSealBuffCast` in `RetPulse/Core.lua`).
   - **Reset local combat cooldowns on `SPELL_ACTIVATION_OVERLAY_GLOW_SHOW`**: because `C_Spell.GetSpellCooldown` is secret in combat, a cooldown-reset proc that lights up a button will be suppressed by a stale local `cdUntil` timer (and recasting it would corrupt `learnedCooldowns`) unless `SPELL_ACTIVATION_OVERLAY_GLOW_SHOW` clears `cdUntil`/`lastCastAt` for that spell (ignoring same-tick `<= 0.25s` echoes of the player's own cast).
10. **Locale-independent gameplay (new & existing addons)**: keep addon UI/Settings text in English if desired, but drive all gameplay logic from IDs and client-resolved strings so every WoW client language (`enUS`, `ruRU`, `deDE`, `frFR`, CJK, etc.) works identically:
   - **Resolve spells from reference IDs**: resolve client-localized spell names via `ns.GetSpellNameByID` at load, `ADDON_LOADED`, and `PLAYER_LOGIN` (keeping English strings only as fallbacks), and rebuild cooldown/GCD/pair lookup tables dynamically rather than caching file-load English literals or matching/building names with `"^Seal of "`, `"^Greater "`, or `" Aura$"` patterns.
   - **Match non-spell game data by ID or Blizzard GlobalStrings**: match talents by `spellID`/`definitionID`/`nodeID`, creature types by `UnitCreatureType`'s numeric `creatureTypeID` (`3` = Demon, `6` = Undead) + `C_CreatureInfo.GetCreatureTypeInfo`, item spells by `C_Item.GetItemSpell`'s second `spellID` return, tooltip lines via escaped Blizzard globals (`SPEED`, etc.) allowing localized punctuation/comma decimals, and `UI_ERROR_MESSAGE` via localized `ERR_*` / `SPELL_FAILED_*` GlobalStrings before any English substring fallback.
   - **Persist canonical keys & handle UTF-8**: store canonical keys (not English spell names) in SavedVariables, remap or reset locale-keyed caches when `GetLocale()` changes, and truncate displayed strings/keybinds on UTF-8 codepoint boundaries.

## Verification Before Finishing

- Every modified Lua file loads cleanly and all offline tests pass (`14/14` in `RetPulse/tests/run_tests.lua`).
- Any addon or feature inspecting spells, auras, talents, creature types, tooltips, or error messages includes non-English (e.g. `ruRU`) locale test coverage verifying behavior without English client strings.
- Every new combat/unit/aura/chat read has an `issecretvalue` guard and `pcall` where client behaviour can vary.
- For in-game checks, instruct the user to run `/console scriptErrors 1` and `/reload` (and `/rp debug` for `RetPulse`, checking `RetPulseDB.lastError`). Use `/api search <Name>` in-game as the final source of truth for any unverified 16001 API.
