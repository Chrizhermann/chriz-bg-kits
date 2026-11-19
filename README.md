# chriz-bg-kits

Clean-room EEex-native kit overhaul, racial class/kit rulebook, and class-rebalance mod for **BG2:EE / EET (2.7.3.0+)**.

Designed for the **CEBG Collection**, **chriz-bg-magic**, **chriz-bg-playable-races**, and **chriz-bg-script-engine (BGSE)**.
Mutually exclusive with `ArtisansKitpack` and `BardicWonders`.

## Components
- `100` — **Core EEex Kit Kernel** (`M_CBKWPN`, `M_CBKKP`, `M_CBKAPR` Global Non-Warrior Proficiency APR, `M_CBKSP`, `M_CBKSTR`, `M_CBKCMB` Scoped CheckSave/Damage Dispatcher)
- `110` / `111` — **Racial Class, Kit & Multiclass Rules** (`SUBCOMPONENT`):
  - `110` — *Forgotten Realms Racial Class, Kit & Multiclass Rules (Recommended)* (lore-grounded expansions, never stricter than Vanilla, dynamic `HOBGOBLIN` `K_*_HB` tables, `Barbarian` dual-classing, race-filtered dual-class UI, Halfling Mage & non-Human Monk animation clones, plus **Human `Second Wind`**, **Elf `+1` Save vs. Spell**, **Half-Elf `Silver Tongue`**, and **Halfling `Finesse`**)
  - `111` — *Unlock All Classes, Kits, Dual-Classes & Multiclasses for All Races*
- `200` — **Cleric Overhaul: Priest of Tempus** (`OHTEMPUS` Lore-Pip, Holy Power, Chaos of Battle, Divination Toll, Branwen sync)
- `210` — **Sorcerer Kit: Stonefire Sorcerer** (`CBK_STONEFIRE`: Dwarf Sorcerer kit with `d6` HP, Warhammer & Battle Axe specialization, shields/helmets & armored arcane casting up to Chain Mail, physical/fire/knockdown resilience, *Magma Eruption*, `-1` spell cast/level, and Illusion opposition)
- `220` — **Druid Kit: Elementalist** (`CBK_ELEMENTALIST`: curated Priest L1–L7 arcane elemental spellbook, shared daily *Fire / Water / Air / Earth Elemental Forms* with `personal_space=3`, non-additive stat/DR floors, Water *Tidal Healing* 1-for-1 fast Cure swap, and *Primal Penetration* + *Tectonic Strikes* HLA)
- `300` — **Standalone Fighter Kit: Bloodrager** (`CBKBLDRG`: In Extremis `<76/50/26%`, focused Enrage, Melee Refresh with 60s/120s cap, Winded)
- `310` — **Bard Overhaul: Jester & Skald** (Piercing Mockery, Heckle, Mad Ramble, The Fool's Journey HLA, Skald martial prowess, CBRSP spell progression)
- `320` — **Core Kit & HLA Fixes** (Archer L12 Called Shot STR>=1 clamp, 40% physical Hardiness, 50% Resist Magic floor, Deathblow 12/16 HD, Dual-Classes Keep Kit Names)
- `330` — **Thief and Swashbuckler** (unreleased). Requires the core kit kernel (`100`) and the weapon-damage listener in EEex 1.3.1. Tested in BG2:EE 2.7.3.0.

## Thief and Swashbuckler

These abilities are exclusive to single-class characters and apply to the protagonist and companions alike. Starting a dual class permanently ends eligibility, including after the first class reactivates.

### Unkitted Thief — Sneak Attack

From level 3, a melee hit from behind can deal extra damage even while the Thief is visible or fighting alone. A hit from the side also qualifies while the target is attacking a party ally in melee.

| Weapon used for the hit | Levels 3–8 | Levels 9–14 | Level 15+ |
| --- | ---: | ---: | ---: |
| Dagger in melee | +1d6 | +2d4 | +2d6 |
| Short sword | +3 | +4 | +6 |
| Other backstab-capable melee weapon | +2 | +3 | +4 |

The Thief can earn this bonus once every six game seconds across both hands and all targets. A miss leaves it available. A normal backstab takes precedence and spends the same opportunity. The extra damage has the hit's physical damage type, applies once on a critical hit, and respects backstab immunity and weapon protections. Enabling the game's **3E Thief Sneak Attack** option gives that ruleset precedence.

### Swashbuckler — Riposte and Daunting Display

When a foe misses the Swashbuckler in melee, the Swashbuckler can immediately make an extra main-hand attack against that foe if the weapon can reach. The counter has its own attack roll. Each Swashbuckler can attempt one Riposte every six game seconds across all attackers and allies, including under Haste.

| Swashbuckler level | 1–5 | 6–9 | 10–14 | 15+ |
| --- | ---: | ---: | ---: | ---: |
| Riposte critical range with a base-20 weapon | 20 | 19–20 | 18–20 | 17–20 |

From level 10, the Swashbuckler can also counter a melee miss against a party member within 5 ft. of the Swashbuckler. Against either target, a natural enemy attack roll of 1–4 opens a Riposte even if the blow hits. That blow deals its normal damage. The Riposte still requires the attacker to be within main-hand reach and respects critical-hit immunity.

From level 6, the first Riposte that lands in each fight triggers **Daunting Display**. Hostile witnesses within 15 ft. of the Swashbuckler must save vs. Death or suffer −2 to attack rolls, −2 to all saving throws and one point worse AC for two rounds. Fear immunity protects against this nonmagical effect. The initial save takes a cumulative −1 at Swashbuckler levels 10 and 15 and at Charisma 15, 18 and 20, reaching −5 at level 15 with Charisma 20.

With Chriz BG Magic's spell bonus types enabled, Doom and Daunting Display share one −2 penalty to attack rolls and saving throws. Doom also supplies its damage penalty and the Display supplies its AC penalty. An existing Doom can make the initial save against the Display effectively −7.

The current Chriz BG Magic stacking rule has an edge case near the saving throw cap of 20. In BG2:EE 2.7.3.0, a target that normally needed 15 to save needed 17 with either or both effects. A target that normally needed 20 still needed 20 under Doom alone, but needed only 18 while Display overlapped. The spell overhaul removes the duplicate penalty after the engine caps the value. Its v0.2.1 rule reproduces this outcome in either application order.

## Build & Test
```powershell
python tools/build_resources.py --check
python tests/run_tests.py
```
