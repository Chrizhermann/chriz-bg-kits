"""Component 330 installer and Lua rules. Native combat is verified separately."""

from __future__ import annotations

import pathlib
import shutil

import lupa.luajit21 as lj
import pytest

from .fakegame import MOD_DIR, TP2_FILE, create_fake_game
from .harness import run_weidu
from .ie import parse_spl, read_dialog_tlk_strings
from .test_chriz_bg_kits import _read_2da_rows


@pytest.mark.parametrize("lang", ["en_US", "de_DE"])
def test_thieves_installer_rewrites_only_english_descriptions(tmp_path: pathlib.Path, lang: str) -> None:
    game = tmp_path / "game"
    create_fake_game(game, pre_mutate=True)
    if lang != "en_US":
        shutil.copytree(game / "lang" / "en_US", game / "lang" / lang)
    (game / "weidu.conf").write_text(f"lang_dir = {lang}\n", encoding="utf-8")
    ovr = game / "override"
    args = [TP2_FILE.name, "--game", str(game), "--language", "0", "--use-lang", lang]
    run_weidu([*args, "--force-install-list", "100"], game)
    # Magic may install before or after Kits. Existing assigned IDs are shared.
    with (ovr / "SPLSTATE.IDS").open("a", encoding="utf-8") as states:
        states.write("200 CBM_BONUS_TYPED\n")
    before_classes = (ovr / "CLASTEXT.2DA").read_bytes()
    before_kits = (ovr / "KITLIST.2DA").read_bytes()
    for _ in range(2):
        run_weidu([*args, "--force-install-list", "330"], game)
        assert (ovr / "M_CBKTHF.lua").is_file()
        assert (game / "EEex_scripts" / "extra_pattern_dbs" / "CBKTHF.db").is_file()
        effects = parse_spl((ovr / "CBKDTNG.SPL").read_bytes())["abilities"][0]["effects"]
        typed = [(e["opcode"], e["p1"], e["duration"]) for e in effects if e["resource"] == "CBTCURSE"]
        assert typed == [(54, -2, 12), (325, -2, 12)]
        assert [(e["p1"], e["resource"]) for e in effects if e["opcode"] == 0] == [(-1, "")]
        assert [e["p2"] for e in effects if e["opcode"] == 328] == [200]
        assert not any(e["opcode"] in {12, 24, 73} for e in effects)
        if lang == "en_US":
            tlk = read_dialog_tlk_strings(game / "lang" / lang / "dialog.tlk")
            classes = {row[0]: row for row in _read_2da_rows(ovr / "CLASTEXT.2DA")}
            swash = next(row for row in _read_2da_rows(ovr / "KITLIST.2DA") if row[1] == "SWASHBUCKLER")
            assert "Sneak Attack" in tlk[int(classes["THIEF"][4])]
            assert "Daunting Display" in tlk[int(classes["SWASHBUCKLER"][4])]
            assert classes["SWASHBUCKLER"][4] == swash[4]
            assert swash[5] == "CLABTH04"
        else:
            assert (ovr / "CLASTEXT.2DA").read_bytes() == before_classes
            assert (ovr / "KITLIST.2DA").read_bytes() == before_kits

    run_weidu([*args, "--force-uninstall-list", "330"], game)
    assert (ovr / "CLASTEXT.2DA").read_bytes() == before_classes
    assert (ovr / "KITLIST.2DA").read_bytes() == before_kits


@pytest.fixture
def runtime() -> lj.LuaRuntime:
    lua = lj.LuaRuntime()
    lua.execute("""
        EEex_Active = true
        EEex_BOr, EEex_BAnd, EEex_LShift = bit.bor, bit.band, bit.lshift
        function EEex_GameState_AddInitializedListener(f) start = f end
        function EEex_GameState_AddDestroyedListener(f) unload = f end
        function EEex_Opcode_AddListsResolvedListener(f) update = f end
        function EEex_Sprite_AddAlterBaseWeaponDamageListener(f) weaponDamage = f end
        function EEex_TryLabel(label) return label end
        function EEex_DisableCodeProtection() end
        function EEex_EnableCodeProtection() end
        function EEex_HookAfterCallWithLabels() end
        function EEex_HookBeforeRestoreWithLabels() end
        function EEex_GenLuaCall() return {} end
        function EEex_FlattenTable(v) return v end
        EEex_HookIntegrityWatchdogRegister = {}
        local nativePointer = 2000
        function EEex_Malloc() return nativePointer end
        local function swing()
            local source, target = memory[nativePointer], memory[nativePointer+8]
            assert(memory[source + 0x4BAC] == 0)
            attempts[#attempts + 1] = {source, target, memory[nativePointer+16]}
            CBKThieves_OnHit(objects[source], objects[target], melee, counterLands and 1 or 0)
            if counterLands then
                weaponDamage({attacker=objects[source], target=objects[target], ability=melee})
            end
        end
        function EEex_JITNearAsLuaFunction(name) _G[name] = swing end
        memory, objects, portraits, attempts, saves = {}, {}, {}, {}, {}
        local areaPointer = 3000
        game = {m_worldTime = {m_gameTime = 100}}
        EngineGlobals = {g_pBaldurChitin = {m_pObjectGame = game}}
        function EEex_UDToPtr(s) return s.pointer or s.m_id or 1000 end
        function EEex_ReadU8(p)
            return p == "EEex::CGameSprite_Hit_Roll" and (roll or 12) or memory[p] or 0
        end
        function EEex_ReadU32(p) return memory[p] or 0 end
        EEex_ReadU16 = EEex_ReadU32
        function EEex_Write32(p, val) memory[p] = val end
        EEex_Write64 = EEex_Write32
        function Infinity_GetINIValue(section, key, default)
            assert(section == "Game Options" and key == "3E Thief Sneak Attack")
            return nativeOption or default
        end
        function EEex_GameObject_Get(id) return objects[id] end
        function EEex_GameObject_IsSprite(s) return s ~= nil and s.m_baseStats ~= nil end
        function EEex_Sprite_GetNumCharacters() return #portraits end
        function EEex_Sprite_GetInPortrait(i) return portraits[i+1] end
        function EEex_Trigger_ParseConditionalString(src)
            return {src = src, free = function() end}
        end
        function EEex_Trigger_EvalScriptFileConditionalAsAIBase(t, s)
            if t.src == "CombatCounter(0)" then return combatIdle end
            assert(s.watching and s.watching.m_id)
            return s.sees
        end
        function EEex_AIBase_SetStoredScriptingTarget(s, _, target)
            assert(target == nil or EEex_GameObject_IsSprite(target))
            s.watching = target
        end
        function EEex_Utility_IterateCPtrList(list, f)
            for _, e in ipairs(list) do if f(e) then return end end
        end
        function EEex_GameObject_ApplyEffect(s, effect)
            saves[#saves + 1] = {id = s.m_id, modifier = effect.saveMod, kind = effect.savingThrow}
        end
        melee, ranged = {type=1, range=1}, {type=2, range=10}
        weapon = {pRes={pHeader={notUsableBy=0, proficiencyType=91}}}
        function sprite(id, level, kit, x, inParty)
            local s = {
                m_id=id, m_pArea={pointer=areaPointer}, m_pos={x=x,y=100}, stat={}, localInts={}, space=3,
                m_baseStats={m_level1=level, m_mageSpecUpperWord=0, m_mageSpecialization=kit, m_flags=0},
                m_typeAI={m_Class=4, m_EnemyAlly=inParty and 2 or 255},
                m_curAction={m_actionID=3}, state=0, sees=true, weaponAbility=melee, immunities={},
                m_equipment={m_selectedWeapon=1, m_selectedWeaponAbility=0},
            }
            s.m_equipment.m_items = { get=function()
                return {getAbility=function() return s.weaponAbility end}
            end }
            function s:getCharacterIndex() return inParty and 0 or -1 end
            function s:getPersonalSpace() return self.space end
            function s:getState() return self.state end
            function s:getStat(i) return self.stat[i] or 0 end
            function s:getSpellState(i) return i == 106 and self.resistFear end
            function s:getActiveStats() return {m_cImmunitiesEffect=self.immunities} end
            function s:getLocalInt(k) return self.localInts[k] or 0 end
            function s:setLocalInt(k, v) self.localInts[k]=v end
            function s:getAllOfTypeStringInRange() return witnesses or {} end
            objects[id] = s
            if inParty then portraits[#portraits + 1] = s end
            return s
        end
        function tick(t) game.m_worldTime.m_gameTime=t end
        function damage(thief, enemy, approach, backstab, ability)
            local effect = {m_effectAmount=17, m_dWFlags=0x10000}
            memory[nativePointer+20], memory[nativePointer+22], memory[nativePointer+24] = backstab or 0, 0, approach
            weaponDamage({attacker=thief, target=enemy, weapon=weapon, ability=ability or melee, effect=effect})
            assert(effect.m_dWFlags==0x10000)
            return effect.m_effectAmount-17
        end
    """)
    lua.execute((MOD_DIR / "lua" / "M_CBKTHF.lua").read_text(encoding="utf-8"))
    lua.execute("start()")
    return lua


def test_sneak_attack_geometry_progression_and_shared_cooldown(runtime: lj.LuaRuntime) -> None:
    runtime.execute("""
        local thief=sprite(1,3,0x4000,100,true)
        local enemy=sprite(2,3,0,127,false)
        local other=sprite(3,3,0,130,false)
        local ally=sprite(4,3,0,500,true)
        enemy.m_targetId=4
        assert(damage(thief,enemy,4)==0) -- chasing an ally outside weapon reach
        assert(damage(thief,enemy,0,0,ranged)==0)
        assert(damage(thief,enemy,2)==3)
        assert(damage(thief,other,0)==0)
        tick(189)
        assert(damage(thief,other,0)==0)
        tick(190)
        assert(damage(thief,enemy,1,1)==0) -- vanilla Backstab spends the window
        assert(thief:getLocalInt("CBKSNEAK")==280)
        assert(damage(thief,enemy,0)==0)
        tick(280)
        ally.m_pos.x=126
        thief.m_baseStats.m_level1=9
        ally.m_pArea.pointer=4000
        assert(damage(thief,enemy,4)==0)
        ally.m_pArea.pointer=3000
        assert(damage(thief,enemy,4)==4)
        tick(370)
        thief.m_baseStats.m_level1=15
        assert(damage(thief,enemy,2)==6)
        tick(460)
        weapon.pRes.pHeader.proficiencyType=96
        local dice={}
        math.random=function(sides) dice[#dice+1]=sides; return sides end
        assert(damage(thief,enemy,0)==12)
        assert(#dice==2 and dice[1]==6 and dice[2]==6)
        tick(550)
        thief.m_baseStats.m_level1=9
        assert(damage(thief,enemy,0)==8 and #dice==4 and dice[3]==4 and dice[4]==4)
        tick(640)
        thief.m_baseStats.m_level1=3
        assert(damage(thief,enemy,0)==6 and #dice==5 and dice[5]==6)
        tick(730)
        thief.m_baseStats.m_level1=15
        weapon.pRes.pHeader.proficiencyType=95
        assert(damage(thief,enemy,0)==4)
        tick(820)
        nativeOption=1
        assert(damage(thief,enemy,0)==0)
        nativeOption=0
        enemy.stat[175]=1
        assert(damage(thief,enemy,0)==0)
        enemy.stat[175]=0
        weapon.pRes.pHeader.notUsableBy=0x400000
        assert(damage(thief,enemy,0)==0)
        weapon.pRes.pHeader.notUsableBy=0
        thief.m_baseStats.m_flags=0x20
        assert(damage(thief,enemy,0)==0)
        thief.m_baseStats.m_flags=0
        thief.m_typeAI.m_Class=9
        assert(damage(thief,enemy,0)==0)
        thief.m_typeAI.m_Class=4
        thief.m_baseStats.m_mageSpecialization=0x400A
        assert(damage(thief,enemy,0)==0)
    """)


def test_riposte_own_roll_scope_and_daunting_display(runtime: lj.LuaRuntime) -> None:
    runtime.execute("""
        local swash=sprite(1,1,0x400C,100,true)
        local ally=sprite(2,3,0,180,true)
        local enemy=sprite(3,3,0,127,false)
        local visible=sprite(4,1,0,340,false)
        local blocked=sprite(5,1,0,180,false); blocked.sees=false
        local far=sprite(6,1,0,341,false)
        local fearImmune=sprite(7,1,0,190,false); fearImmune.immunities={{m_effectId=24}}
        witnesses={enemy,visible,blocked,far,fearImmune}
        swash.stat[42]=20
        local function attack(target, didHit, rawRoll, ability)
            roll=rawRoll
            CBKThieves_OnHit(enemy,target,ability or melee,didHit and 1 or 0)
            update(swash)
        end
        memory[1+0x4BAC]=1
        attack(swash,true,3)
        attack(ally,false,3)
        attack(swash,false,3,ranged)
        assert(#attempts==0)
        enemy.space,swash.space,enemy.m_pos.x=1,1,500
        attack(swash,false,3)
        assert(#attempts==0) -- never wraps a negative space adjustment into distant reach
        enemy.space,swash.space,enemy.m_pos.x=3,3,127
        enemy.m_pArea.pointer=4000
        attack(swash,false,3)
        assert(#attempts==0)
        enemy.m_pArea.pointer=3000
        attack(swash,false,3)
        assert(#attempts==1 and attempts[1][3]==0 and #saves==0 and memory[1+0x4BAC]==1)
        attack(swash,false,3)
        assert(#attempts==1) -- a missed riposte has spent the attempt
        swash.m_baseStats.m_level1=6
        counterLands=true
        tick(190)
        attack(swash,false,13)
        assert(#attempts==2 and attempts[2][3]==1 and #saves==2)
        assert(saves[1].modifier==-3 and saves[1].kind==4 and visible.watching==nil)
        swash.m_baseStats.m_level1=10
        tick(280)
        attack(ally,true,4)
        assert(#attempts==3 and attempts[3][3]==2 and #saves==2)
        swash.m_baseStats.m_level1=15
        combatIdle=true
        update(swash)
        combatIdle=false
        tick(370)
        attack(ally,true,5)
        assert(#attempts==3)
        ally.m_pos.x=181
        attack(ally,true,4)
        assert(#attempts==3)
        ally.m_pos.x=180
        swash.state=0x20
        attack(ally,true,4)
        assert(#attempts==3)
        swash.state=0
        attack(ally,true,4)
        assert(#attempts==4 and attempts[4][3]==3 and #saves==4 and saves[4].modifier==-5)
        tick(460)
        CBKThieves_OnHit(enemy,swash,melee,0)
        unload()
        assert(swash:getLocalInt("CBKDISPL")==1)
        update(swash)
        assert(#attempts==4) -- an old target never reaches a new game
    """)
