# Changelog

All notable changes to **RetPulse** for **World of Warcraft: Forever (Interface 16001)** are documented in this file.

## [2.8.1] - 2026-12-15

### Added
- **Unsealed Wrath PvP Echo burst (`PriorityQueue.lua`, `Config.lua`, `Core.lua`)**: added `pvpEchoTwist` (Settings → PvP → *Unsealed Wrath Echo burst (SoC -> SoR)*, enabled by default) to detonate 3× `Echo of Command` (or 2+ expiring stacks with ≤ 4s remaining) with 1× `Seal of Righteousness` in melee while protecting `STUN COMBO!` / `JUDGE STUN!` and keeping `Seal of Fury` strictly blocked in PvP.

### Fixed
- **PvP seal recovery & priority polish (`PriorityQueue.lua`)**: automatically returns to `Seal of Command` after a `Seal of Righteousness` detonation swing or after `Seal of Justice` (`STOP RUNNER`) when back in melee; `GetEchoTarget()` always returns `3` in PvP (fixing `X/2` pips on medium weapons); `Holy Strike` outranks Auto-AoE `Consecration` in PvP (while `UNSTEALTH!` remains top priority); `FINISH!` (`Hammer of Wrath`) uses `howWindowOpen` in melee.

## [2.8.0] - 2026-12-15

### Added
- **`Never (Nameplate / FX only)` HUD visibility mode** (`UI.lua`, `Config.lua`, `Core.lua`, `SetupWizard.lua`): completely hides the classic square HUD box (including out-of-combat reminders and click-to-cast) while keeping enemy nameplate icons, Echo detonation FX, Portrait Rings, and CC Wheel active; also available via `/rp vis never` (`off`/`hide`) and Step 1 of the Setup Wizard.
- **In-game Feedback & Bug Report dialog** (`Shared/PulseUI.lua`, `Core.lua`, `Config.lua`, `SetupWizard.lua`): copyable CurseForge Comments & GitHub Issues links plus a secret-safe Markdown Diagnostic Snapshot (`/rp feedback`, `/rp bug`, **Settings → Feedback & Support**), and a once-per-session chat hint if a runtime error is recorded.

### Fixed
- **Post-combat Nameplate HUD flash** (`UI.lua`): eliminated the ~1-second Classic HUD flash when a mob dies or the target clears right before `PLAYER_REGEN_ENABLED` in Nameplate Mode.
- **Immediate Settings refresh & disabled cleanup** (`Config.lua`, `UI.lua`): changing **HUD visibility** in Settings now refreshes the HUD immediately out of combat, and disabling RetPulse (`enabled = false`) immediately hides the compact nameplate widget (`npFrame`) and disarms `clickBtn`.

## [2.7.4] - 2026-12-11

### Fixed
- **Parry-Hasted swings no longer dropped (`CombatTracker.lua`)**: replace the fixed `remaining > 0.25` duplicate filter with a proportional minimum swing interval (`18%` of swing duration, `>= 0.20s`), so real swings shortened by Parry Haste are counted instead of leaving Echo pips stuck below the server count during multi-mob combat.
- **Delayed solo miss/dodge/parry rollback (`CombatTracker.lua`)**: snapshot pre-swing Echo state on `UNIT_AURA`-unconfirmed swings and roll back cleanly when delayed `UNIT_COMBAT` `MISS`/`DODGE`/`PARRY`/`IMMUNE` events arrive up to `1.05s` after `PLAYER_SWING`, preventing phantom stacks and false detonation resets (cleared on target switch, combat end, and aura/CDM sync).
- **Same-frame cast + `WOUND` + `UNIT_AURA` confirmation & 3/3 duration refresh (`CombatTracker.lua`)**: allow `UNIT_AURA player` to confirm landed swings alongside a same-frame `WOUND` even when `Holy Strike` or a Seal is cast in the same frame, and refresh the 15s Echo decay timer on landed swings at 3/3 stacks.

## [2.7.3] - 2026-12-11

### Added
- **Configurable Echo detonation screen effect** (`FX.lua`, `CombatTracker.lua`, `Config.lua`, `Core.lua`): optional radiant holy burst on screen whenever Unsealed Wrath echoes are consumed by a seal twist (works in both Nameplate Mode and Classic HUD), with Settings controls for 5 visual styles (`Radiant Burst`, `Holy Shockwave`, `Starburst Sparks`, `Minimal Crest`, `Pure Holy Burst`), intensity (`0.3–1.8`), X/Y screen position, live preview above Settings, and `/rp detonate [test | style <name> | reset | on | off]`.

### Fixed
- **Prevent primary ↔ secondary seal ping-pong** (`CombatTracker.lua`, `PriorityQueue.lua`): track which seal owns the stored echoes (`GetEchoSeal()`) so swapping to the primary seal to detonate 3 echoes built under the secondary seal never immediately recommends swapping back to the secondary seal.
- **Late previous-seal swing confirmation** (`CombatTracker.lua`): delayed swing confirmations from the previous seal after a fast seal swap no longer increment `swingsWithSeal` on the newly cast seal.
- **Expired echoes on secondary seal, boss `IMMUNE` swings, and live CDM sync** (`PriorityQueue.lua`, `CombatTracker.lua`): return to the primary seal immediately if stored echoes expire while on the secondary seal; block phantom echoes during target `IMMUNE` windows even when healer buffs fire `UNIT_AURA`; sync live Blizzard Cooldown Manager stacks on `UNIT_AURA` in combat.
- **Verified WoW: Forever 16001 Echo spell IDs (all locales)** (`CombatTracker.lua`): match `Echo of Fury` (`1311701`), `Echo of Command` (`1311703`), `Echo of Righteousness` (`1311704`), and `Echo of Justice` (`1311705`) directly by spell ID for reliable English and non-English (`ruRU`, etc.) support.

## [2.7.2] - 2026-12-10

### Fixed
- **Unsealed Wrath killing-blow echo retention** (`CombatTracker.lua`): capture melee swing range at `PLAYER_SWING` time so killing blows where the target dies before swing confirmation no longer drop the earned echo.
- **Real `Echo of …` aura sync** (`CombatTracker.lua`, `Core.lua`): recognize WoW: Forever's real `Echo of Command` (`1311703`) and dynamically discovered `Echo of …` buffs (including localized clients), resync exact echo stacks and expiration timers out of combat on `PLAYER_REGEN_ENABLED` / `RefreshSeal`, and update `/rp debug` to probe `ReadAuraEchoes()`.
- **Party/raid `UNIT_COMBAT` false-miss filtering** (`CombatTracker.lua`): tighten swing confirmation from `0.9s` to `0.25s` (`0.08s` in groups) and confirm landed Echo hits via `UNIT_AURA player` so teammates' `MISS`/`PARRY`/`DODGE` events on a shared target no longer cancel the Paladin's echoes.

## [2.7.1] - 2026-12-10

### Changed
- **12/8/31 Talent Advisor presets** (`Talents.lua`, `Config.lua`, `SetupWizard.lua`): updated the DPS and Leveling presets to 31 Retribution / 12 Holy / 8 Protection (`Divine Intellect` + `Precision`), removing nerfed `Vindication` and adding verified WoW: Forever 16001 talent IDs.

### Fixed
- **Off-build Retribution filler & capstone handling** (`Talents.lua`): off-build Retribution points (such as `Vindication` or `Eye for an Eye`) now satisfy the 1-point Retribution filler instead of stranding `RP NEXT` on `Benediction`/`Deflection`, prioritize `Unsealed Wrath` at 30+ Retribution points, and advance into Holy (`Divine Strength`) once 31 Retribution points with `Unsealed Wrath` are spent.

## [2.7.0] - 2026-12-08

### Added
- **Weapon tooltip seal hint** (`WeaponEngine.lua`): 1-line melee weapon tooltip speed bracket & recommended seal hint (`weaponTooltipHint` toggle).
- **Compact nameplate seal expiration bar** (`UI.lua`): draining seal timer bar with color shifts (`<=5s` / `<=3s`) and `SEAL` tag under `nameplateBars`.
- **Unit-frame mouse binding forwarding** (`Libs/PulseWheel.lua`, `CCWheel.lua`): forwards bound mouse keybinds on Blizzard Party, CompactParty, CompactRaid, ClickCastFrames, and dynamic unit frames.

### Fixed
- **Non-blocking Righteous Fury warning** (`UI.lua`): active Righteous Fury in a group no longer hides missing self Blessings, Paladin Auras, group/target Blessings, Nameplate Mode, or pre-combat rotation; displays a compact `RF ON!` pill beside the header (and `RF ON!` tag in Nameplate Mode) while actionable reminders or rotation are shown, falling back to the full `THREAT BUFF ON!` card only when idle with all buffs active.
- **Compact HUD header alignment** (`UI.lua`): aligned the `RETPULSE` header caption with the text/pip column so it no longer overlaps the main icon border in compact height.
- **`LEARNED_SPELL_IN_SKILL_LINE` event handling** (`Libs/PulseCore.lua`, `Core.lua`): fixed spell-learning refresh handling.

## [2.6.0] - 2026-12-04

### Added
- **4-Step First-Run Setup Wizard** (`SetupWizard.lua`):
  - Obsidian Glass & Holy Gold onboarding wizard running once per character (`wizardSeenByChar`, ~2s after login, never during combat or cinematics with automatic pause and resume on the same step).
  - Covers HUD layout (`Classic HUD` vs `Nameplate Mode`) & visibility + `Unlock & Move`, interactive click-to-capture CC & Support Wheel keybinding (keyboard keys, modifier combos, Middle-Click/Mouse4/5 + `Clear`), wheel locking & `Auto-close on click`, Talent Advisor preset (`DPS` vs `Leveling`), `PvP Mode` / `Auto-AoE` / `Blessing & Aura reminders` toggles, and a live configuration summary.
  - Re-open anytime via `/rp setup` (or `/rp wizard`) or **Settings → Setup Wizard → Run Setup Wizard**.
- **Shared `PulseWizard` library** (`Shared/PulseWizard.lua` → `Libs/PulseWizard.lua`): class-agnostic multi-step wizard engine reusable across any `*Pulse` addon.

## [2.5.0] - 2026-12-04

### Added
- **Dual Mouseover CC & Support Radial Wheel** (`CCWheel.lua`, `Bindings.xml`):
  - Combat-safe cursor-anchored radial wheel triggered via native keybinding (`Options -> Keybindings -> RetPulse -> Open CC / Support Wheel (Mouseover)` or `/rp wheel bind <KEY>`).
  - Strict mouseover gating (`[@mouseover,harm,nodead][@mouseover,help,nodead]`) with `@focus` default locking and automatic `/clearfocus` (keeping your current DPS target and auto-attack untouched), plus an optional `@target` locking mode in Settings.
  - **Hostile CC Wheel** (`Hammer of Justice`, `Repentance`, `Turn Undead`, `Judgement`, `Hammer of Wrath`, `Exorcism`) and **Friendly Support Wheel** (`Blessing of Protection`, `Blessing of Freedom`, `Blessing of Sacrifice`, `Cleanse` with automatic `Purify` fallback, `Lay on Hands`), automatically filtered to learned spells and individually toggleable in Settings.
  - Live secret-safe cooldown swipes, enhanced out-of-range red tinting and `(Out of range)` hover caption, mana tinting, creature-type compatibility dimming (`Turn Undead` for Undead, `Exorcism` for Undead/Demon, `Repentance` for Humanoid/Player), out-of-combat OOR/CD/incompatible click guard (`oocBlocked`) + configurable in-combat `Auto-close on click` toggle (`ccWheelAutoClose`), full Masque skinning (`RetPulse -> CC Wheel`) with zero-taint `SetScale` hover zoom, dedicated `CC & Support Wheel` Settings subcategory, and `/rp wheel` slash commands.
- **Shared `PulseWheel` library** (`Shared/PulseWheel.lua` → `Libs/PulseWheel.lua`): extracted the class-agnostic radial wheel engine so other `*Pulse` addons can adopt it without duplicating code.

### Fixed
- **Undead creature type ID** (`Core.lua`): corrected `IsUndeadCreatureType` / `UNDEAD_CREATURE_TYPES` to WoW DB2 ID `6` (`3` = Demon, `6` = Undead).
- **CurseForge packaging** (`scripts/release-curseforge.mjs`): bundle `Bindings.xml` automatically when present in an addon directory.

## [2.4.1] - 2026-12-04

### Added
- **Out-of-range alert**: shows `OUT OF RANGE` / `RANGE!` (spell range) and `MOVE CLOSER` / `MOVE IN` (melee swing range) warnings on the HUD and nameplate widget, with a Settings toggle (`rangeAlert`).

### Fixed
- **Full non-English client support (Russian `ruRU` & all locales)**:
  - **ID-backed spell resolution** (`Core.lua`, `Libs/PulseCore.lua`): `ns.SPELLS` now resolves client-localized spell names from reference WoW: Forever 16001 spell IDs at load/login (with English fallbacks), keeping ranked-spell APIs (`C_Spell.*`, `SecureActionButtonTemplate`, `Keybinds`), `PriorityQueue` cooldown/GCD tables, and `WeaponEngine` seal pairs working in every client language.
  - **Locale-independent Seal, Blessing, Greater Blessing, & Aura matching** (`Core.lua`, `CombatTracker.lua`): replaced hardcoded `"^Seal of "`, `"^Blessing of "`, `"^Greater "`, and `" Aura$"` string matches and concatenations with ID-derived lookup sets and `Base <-> Greater` Blessing mappings, and auto-stripped the shared localized Seal prefix on the compact HUD status line (`UI.lua`).
  - **Exorcism creature types & error messages** (`CombatTracker.lua`, `PriorityQueue.lua`): uses `UnitCreatureType`'s numeric `creatureTypeID` (`3` = Demon, `6` = Undead) and `C_CreatureInfo.GetCreatureTypeInfo` localized names instead of English `"Undead"`/`"Demon"`, plus localized Blizzard `UI_ERROR_MESSAGE` GlobalStrings for buff failures and invalid Exorcism targets.
  - **PvP Engine** (`PvPEngine.lua`): matches enemy heals (13 healing spell IDs), Mage `Blink` (`1953`), and PvP trinket equip-spells (`23273`–`23278`, `5579`, `42292`, `59752`) by spell ID first, with localized-name and English fallbacks.
  - **Talent Advisor** (`Talents.lua`): matches all 20 RetPulse preset talents using verified WoW: Forever 16001 `spellID`, `definitionID`, and `nodeID` values.
  - **Keybinds & tooltip weapon speed** (`Keybinds.lua`, `WeaponEngine.lua`): UTF-8-safe 4-character keybind truncation for Cyrillic/CJK/accented keys, plus locale-safe tooltip `SPEED` pattern matching with comma decimal and colon support.
  - **SavedVariables migration (`schema = 7`)**: converts legacy English `manual.sealA`/`sealB` entries to canonical keys and safely remaps `learnedCooldowns` and `lastOwnBlessing` across client locales.

## [2.4.0] - 2026-11-29

### Added
- **Class-colored mouseover tooltip border**: tints `GameTooltip` borders with hovered player class colors (including secret hostile players in PvP/combat), with a `tooltipClassBorder` Settings toggle.
- **Multi-Paladin Battleground Blessing & Aura coordination**: handles secret-aura BG blessing duty (Kings duty deprioritization, overwrite recovery, `"more powerful spell"` bounce pivot, `GetAuraDataBySpellName` NeverSecret queries, Forever surname matching) and subgroup-aware Aura tracking with Concentration Aura fallback.

### Fixed
- **In-combat Seal expiration & false GCD on Seal procs**: filtered out triggered Seal melee proc casts (such as `Seal of Command` proc `20424` and other known/unlearned Seal-named proc spell IDs via `ns.IsSealBuffCast`) so melee procs no longer reset the 30s Seal expiration timer, trigger a fake 1.5s GCD, or overwrite an active twist; preserved cast-tracked Seal expiry on `0`/secret out-of-combat aura scans; ensured deterministic Seal preview ordering during active GCDs.

## [2.3.0] - 2026-11-29

### Added
- **Class-colored portrait rings** (`PortraitRing.lua` + `Media/portrait_ring.tga`): crisp Paladin-only circular ring around `PlayerFrame` and player `TargetFrame` portraits (hidden on NPCs), with optional subtle glow, Settings checkboxes under `HUD & Visuals`, and `/rp rings` toggle.
- **Secret-safe enemy player colors**: passes WoW: Forever secret `UnitClassBase`/`UnitClass` values directly through `C_ClassColor.GetClassColor` into `Texture:SetVertexColor` so hostile players display their class color in PvP/combat.
- **Shape-aware Masque integration**: exposes `RetPulse -> Portrait Rings` (`Strict = true`, `IconBorder`) for circular Masque skins (`Shape == "Circle"`) while cleanly falling back to the native circular ring when Masque is absent, disabled, or using square skins.

### Fixed
- **Release packaging**: bundled `Media/` textures in CurseForge release ZIPs.

## [2.2.1] - 2026-11-29

### Fixed
- **Friendly target Blessing tracking & Forever surnames**: stopped storing the volatile `"target"` unit token in `castBuffedByUnit` / `buffSkipUntil` so buffing one friendly player no longer skips scanning the next friendly player for 10 seconds, added Forever surname matching (`First Surname` ↔ `First`), and rejected stale `lastClickedBuff` matches.
- **Out-of-combat Seal & Consecration gating**: stopped recommending combat Seals, twists, and `Consecration` out of combat when no hostile target is selected, and gated `SEAL <3s` warning borders to combat or hostile targets.
- **Friendly target HUD state**: out-of-combat friendly targets already covered by Paladin blessings now display `Target buffed` / `Blessings active` (or `Friendly target`) with click-to-cast disarmed instead of falling back to passive Seal display, while keeping dead enemy corpses, neutral NPCs, and self-targets excluded.
- **Nameplate Mode combat taint**: anchored `clickBtn` strictly to `UIParent` via `UI:SyncClickBtnAnchor()` instead of `btn:SetAllPoints(main)`, eliminating `Frame:Hide()` `ADDON_ACTION_BLOCKED` entries in `taint.log`.

## [2.2.0] - 2026-11-26

### Added
- **Imminent-swing PvE Seal Twist scheduling**: aligns Unsealed Wrath twisting with Ebon Hold / Icy Veins / Maxroll priority — `Judgement` (off-GCD) always fires before seal swaps, rotational damage abilities fire first when swing time permits, and seal swaps jump ahead of on-GCD abilities only when the next white swing is imminent (`<= 1.75s`).
- **Leveling single-seal intelligence (levels 1–59)**: without `Unsealed Wrath`, automatically selects `Seal of Command` on two-handed weapons (`>= 2.6s`) and `Seal of Righteousness` on fast weapons (`<= 2.55s`), switching to the 3-bracket twist table once `Unsealed Wrath` is learned.
- **Dynamic `Hammer of Wrath` cast-time check**: reads `C_Spell.GetSpellInfo("Hammer of Wrath").castTime` so baseline `1.0s` casts at lvl 44–48 wait for an open swing window while `5/5 Champion of the Light` (`0s` instant cast) fires freely.
- **Secret-safe `Exorcism` / `Holy Wrath` dungeon tracking**: preserves readable pre-combat `UnitCreatureType` observations and confirms Undead/Demon pulls on manual `Exorcism` casts when `UnitCreatureType` is secret in combat.
- **Tooltip base weapon speed reader**: extracts printed weapon speed via `C_TooltipInfo.GetInventoryItem` out of combat and migrates `schema = 6` to clear any `Seal of the Crusader` distorted `weaponSpeedCache` entries.

### Fixed
- **Medium bracket (`2.6–3.2s`) Windfury lock**: removed the `echoes < primaryStacks` check on secondary-to-primary seal return that could strand the rotation in `Seal of Command` after a Windfury proc.
- **Fast bracket (`<= 2.5s`) Judgement lockout**: prevented twisting into `Seal of Fury` before firing ready off-GCD `Judgement`.
- **HUD `SWAP NOW` & `X/2` echo pips**: `SWAP NOW` status/sound now triggers only when the recommended icon is the seal swap itself, previews pending twists during GCD, and displays `X/2` target pips in the medium bracket.
- **Strict PvP seal firewall**: ensured PvE secondary seal twists never leak onto hostile player targets.

## [2.1.0] - 2026-11-25

### Added
- **PvP Engine expansion** (`PvPEngine.lua` + new Settings toggles): anti-immunity hold (`IMMUNE!`), 30yd execute snipe (`FINISH!`), smart matchup (Healer / Mage / Burst gate), focused survival (`TRINKET!` / `BUBBLE!` / `DEFENSIVE!`), off-target cast radar (`OFF-KICK!`), teammate peel (`PEEL!` / BoP), and anti-stealth Consecration (`UNSTEALTH!`).
- **Battleground buff reliability**: cast-tracked teammate blessings when auras are secret, self-buff click-to-cast, skip dead/out-of-range/failed buff targets, and persist own blessing across `/reload`.
- **Weapon speed cache**: persists readable `UnitAttackSpeed` per weapon item ID so BG reloads keep the correct swing model when speed turns secret.

### Fixed
- **STUN COMBO! GCD preview**: while holding Judgement after Seal of Command, the HUD now previews `Hammer of Justice` (waiting on GCD) with `NEXT = Judgement` instead of briefly flashing `Holy Strike`.
- **Secret-safe combat reads**: boolean/unit helpers and BG cooldown fallbacks no longer taint or throw when Forever returns secret values inside Battlegrounds.
- **Range propagation**: out-of-range abilities keep `currentInRange = false` (never coerced to `nil`), so the HUD range tint stays accurate live.
- **Class-colored buff targets**: `BUFF:` / `DISPEL:` HUD status names render in the teammate's class color.

## [2.0.0] - 2026-11-24

### Added
- **PvP Intelligence Suite** (new `PvP` Settings subcategory, strictly isolated from PvE via enemy player / Battleground detection and gated by known spells for low-level compatibility):
  - **Auto-PvP Seal of Command & Burst**: automatically favors burst `Seal of Command` and offensive cooldowns against enemy players and inside Battlegrounds.
  - **Stun Combo (`STUN COMBO!`)**: prioritizes `Hammer of Justice` into `Judgement of Command` when the target is stunned or ready for a burst window.
  - **CC Breaker (`BREAK CC!`) & Mobility (`FREEDOM!`)**: detects loss-of-control and roots/snares (`C_LossOfControl`) to prompt `Will of the Forsaken` or `Blessing of Freedom` when needed.
  - **Repentance (`GAP CLOSE` / 2nd `INTERRUPT`)**: prompts `Repentance` at range to close the gap or as a backup interrupt against enemy healers/casters.
  - **Anti-Runner (`STOP RUNNER`)**: suggests `Seal of Justice` against fleeing or high-mobility enemy players.

## [1.9.0] - 2026-11-24

### Added
- **Nameplate Swing Bar & Echo Pips** (`nameplateBars`): compact swing timer bar and 3 Unsealed Wrath Echo pips attached directly below the Nameplate Mode icons.
- **Early Buff Refresh & Greater Blessings** (`buffRefreshEarly`, `preferGreaterBlessings`): refreshes Blessings with `< 60s` remaining out of combat and prefers `Greater Blessings` in raids.
- **Alert Sounds** (`alertSounds`): optional rising-edge `SOUNDKIT` audio cues for critical prompts (interrupts, facing alerts, CC/burst alerts).
- **Out-of-Combat Dispel Advisor** (`remindDispel`): suggests `Purify` / `Cleanse` on party/raid members or target with click-to-cast support.
- **Righteous Fury Anti-Aggro Warning** (`warnRighteousFury`): warns non-tank Paladins in groups when `Righteous Fury` is active.
- **Boss Burst Prompt** (`suggestBurst`): suggests `Avenging Wrath`, offensive racials, and on-use trinkets during boss encounters.

## [1.8.0] - 2026-11-24

### Added
- **Facing Target Alert**: displays `FACE TARGET` on the HUD and `FACE!` on the nameplate widget when `UI_ERROR_MESSAGE` reports you are not facing your target; automatically clears on melee swing, spell cast, target switch, or after 2 seconds.

## [1.7.5] - 2026-11-24

### Added
- **Nameplate Y Offset Slider**: `-40` to `+40 px` vertical positioning offset in Settings.

## [1.7.4] - 2026-11-24

### Added
- **Nameplate X Offset Slider**: `-40` to `+40 px` horizontal positioning offset in Settings.

## [1.7.3] - 2026-11-24

### Fixed
- **Nameplate Anchoring**: anchored nameplate rotation icons directly to `UnitFrame.healthBar` with a `-4 px` horizontal offset for tighter alignment across nameplate scales.

## [1.7.2] - 2026-11-24

### Added
- **Friendly Target Blessing Advisor**: suggests and click-to-casts the optimal Blessing on friendly non-party player targets (skipping other Paladins' active buffs).

## [1.7.1] - 2026-11-24

### Added
- **Masque Skinning Support**: optional integration registering `RetPulse` → `Nameplate Icons` and `HUD Icons` button groups.

## [1.7.0] - 2026-11-24

### Added
- **Nameplate Mode (`Attach to target nameplate`)**: compact `34x34` Main + `22x22` NEXT icons beside the selected enemy's nameplate, automatically falling back to the classic HUD out of combat or when no nameplate is visible.

## [1.6.2] - 2026-11-24

### Fixed
- Restored `ns:OpenOptions()` so `/rp config` and the Addon Compartment reliably open the Settings panel.

## [1.6.1] - 2026-11-24

### Changed
- Reorganized Settings into native subcategories (`RetPulse`, `Rotation & Mana`, `Buffs & Talents`, `Debug`) with clean section headers.

## [1.6.0] - 2026-11-24

### Added
- **Dungeon Mana-Saving Controls**:
  - Configurable **Auto-AoE enemy threshold** (`2+`, `3+`, or `4+` nearby enemies).
  - **Boss-only Crusader opener** option to save mana on trash packs.
  - **Low-Mana combat guard** using `insufficientPower` detection on `Consecration`.

## [1.5.2] - 2026-11-23

### Fixed
- Replaced icon pop `Frame:SetScale()` animation with `SetTexCoord` zoom to eliminate combat taint.

## [1.5.1] - 2026-11-22

### Fixed
- Parented the click-to-cast secure button to `UIParent` so HUD scale animations never trigger combat taint.

## [1.5.0] - 2026-11-22

### Added
- **Party & Raid Blessing Advisor**: scans group members for missing Blessings using class/power-type priority (`Kings` / `Might` / `Wisdom`), skips other Paladins' Blessings, and supports direct click-to-cast targeting.

## [1.4.5] - 2026-11-22

### Fixed
- Preserved true base weapon speed while `Seal of the Crusader` (+40% swing speed) is active.
- Limited the `Seal of the Crusader` boss/elite opener prompt to once per pull rather than re-prompting on every tab-target.

## [1.4.4] - 2026-11-22

### Fixed
- Fixed Auto-AoE melee enemy counting on WoW: Forever (16001) using `plate.unitToken`, `NAME_PLATE_UNIT_ADDED`/`REMOVED`, and `CheckInteractDistance` fallback.

## [1.4.3] - 2026-11-22

### Changed
- Redesigned the HUD into the Forever-safe **Command Plate** dark-glass layout with unified design tokens (`UITheme.lua`).

## [1.3.6] - 2026-11-22

### Fixed
- Restored Talent Advisor badges behind `PlayerSpellsFrame`.

## [1.3.5] - 2026-11-22

### Changed
- Internal code cleanup: shared spell/build/position helpers and unified `PriorityQueue:IsTwistReady()`.

## [1.3.4] - 2026-11-22

### Fixed
- Click-to-cast now works even while the HUD is unlocked and supports `ActionButtonUseKeyDown` (`LeftButtonDown` + `LeftButtonUp`).

## [1.3.3] - 2026-11-22

### Added
- **Out-of-Combat Click-to-Cast**: click the HUD icon out of combat (`SecureActionButtonTemplate`) to cast the recommended Seal, Blessing, or Aura directly.

## [1.3.2] - 2026-11-22

### Fixed
- Fixed 3+1 Unsealed Wrath detonation echo counting and rapid-swing `ConfirmSwing` handling.
- Prevented false 1.5s GCD lockouts on off-GCD casts and ensured learned cooldowns use `math.min`.
- Added secret-value (`ns.IsSecret`) and `IsForbidden()` safety guards across frame and interrupt checks (`notInterruptible`).
- Cleared cached seal state properly when buffs are cancelled, fixed Settings `Defaults`, and respected the `effects = false` FX toggle.

## [1.3.1] - 2026-11-22

### Fixed
- Stripped melee haste (`GetMeleeHaste()`) when computing base weapon speed so haste buffs (such as Warchief's Blessing) do not downgrade slow 2H weapons into fast-weapon seal logic.

## [1.3.0] - 2026-11-22

### Added
- **Initial CurseForge Release** for WoW: Forever (Interface 16001):
  - Unsealed Wrath echo tracker and weapon-speed Seal pairing engine.
  - Retribution priority queue with Auto-AoE, `Hammer of Justice` interrupt alerts, and Boss/Elite Crusader opener.
  - Secret-safe mana bar, swing timer bar, and animated FX feedback.
  - Interactive **Talent Advisor** (`RP NEXT` / `RP X/Y` / `RP ✓`) on the talent tree.
  - Out-of-combat Blessing & Aura reminders with persisted learned cooldowns.
