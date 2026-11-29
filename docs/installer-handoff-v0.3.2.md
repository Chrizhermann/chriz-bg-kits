# CEBG Installer & Playground Handoff: `chriz-bg-kits` `v0.3.2`

**Date:** 2026-11-30  
**Repository:** `C:\src\private\chriz-bg-kits` (`setup-chriz-bg-kits.tp2`, version `v0.3.2`)  
**Target Games:** BG2:EE and EET (`v2.7.3.0+`) with `EEex` (`v1.2.0+` / `v1.3.1`, providing `M___EEex.lua` and `EEex_scripts/extra_pattern_dbs/`)

---

## Summary of Changes Over `v0.3.1`

- **Fire/Frost Shield & Elemental Form Insect-Swarm Immunity (`203`, `220`):**
  - `CBKUMB2.SPL` (*Priest of Umberlee — Tempest Shroud*): disperses active insect swarms (`op321 SPPR319a/b/c`, `SPPR517a/b/c`, `SPPR717a/b/c`) and applies `stat 125 = 2`, `BLUE_FIRESHIELD`, and `op206 SPPR319a/517a/717a`.
  - `CBKEL43.SPL` (*Elementalist — Elemental Ward (Fire)*): disperses active insect swarms and applies `stat 125 = 1`, `RED_FIRESHIELD`, and `op206 SPPR319a/517a/717a`.
  - `CBKELF1`–`4` (`CBKEF13`/`14`, `CBKEF23`/`24`, `CBKEF33`/`34`, `CBKEF43`/`44`): Level 12+ Elementalist Fire, Earth, Air, and Water Elemental forms disperse active insect swarms and block incoming swarms (`stat 125 = 1` + `RED_FIRESHIELD` on Fire forms).
- **Engine `op232` Self-Immunity Effect-Order Fix (`CBKUMB2.SPL`, `CBKEL43.SPL`):**
  - In `BG2:EE 2.7.3.0`, `CGameEffectCastSpellOnCondition::ApplyEffect` (`op232` from `.SPL`) pushes an immediate `m_SpellImmunityList` entry for its own parent spell, silently blocking any trailing effect in the same `.SPL` ability. Moving `op232` to the final effect index in `CBKUMB2.SPL` and `CBKEL43.SPL` ensures icon `69`, `stat 125`, `RED/BLUE_FIRESHIELD`, and `op206` all persist on cast.
- **Recommended CEBG Install List & Order:** Unchanged from `v0.3.1` (`100 110 200 201 202 203 204 210 220 300 310 320`).
