-- Component 330. The native seams below are matched to BG2:EE 2.7.3.0.
if not EEex_Active then return end

CBKThieves = CBKThieves or { Status = "waiting for engine" }
local mod = CBKThieves
if mod.registered then return end

local THIEF, TRUECLASS, SWASHBUCKLER = 4, 0x4000, 0x400C
local DAGGER, SHORT_SWORD = 96, 91
local DEATH_STATES, UNABLE_TO_REACT = 0xFC0, 0xFC0 + 0x29 + 0x4 + 0x100000
local ROUND_TICKS, FOOT = 90, 16
local SNEAK_COOLDOWN, RIPOSTE_COOLDOWN = "CBKSNEAK", "CBKRIPST"
local DISPLAY_USED = "CBKDISPL"
local DISPLAY_TARGET = "CBK_DauntingDisplay"
local ATTACK_ACTION = { [3] = true, [98] = true, [105] = true, [134] = true }
local pending = {}
local reaction, native
local idleTrigger, seeTrigger

local function currentTick()
    return EngineGlobals.g_pBaldurChitin.m_pObjectGame.m_worldTime.m_gameTime
end

local function kit(sprite)
    local base = sprite.m_baseStats
    return EEex_BOr(EEex_LShift(base.m_mageSpecUpperWord, 16), base.m_mageSpecialization)
end

local function partyLevel(sprite, wantedKit)
    if sprite.m_typeAI.m_Class ~= THIEF or EEex_BAnd(sprite.m_baseStats.m_flags, 0x1F8) ~= 0 then return end
    local id = kit(sprite)
    if id ~= wantedKit and (wantedKit ~= TRUECLASS or id ~= 0) then return end
    if sprite:getCharacterIndex() < 0 then return end
    return sprite.m_baseStats.m_level1
end

local function hostile(sprite)
    return sprite.m_typeAI.m_EnemyAlly >= 200
end

local function alive(sprite)
    return EEex_BAnd(sprite:getState(), DEATH_STATES) == 0
end

local function mainMelee(sprite)
    local equipment = sprite.m_equipment
    local item = equipment.m_items:get(equipment.m_selectedWeapon)
    local ability = item and item:getAbility(equipment.m_selectedWeaponAbility)
    if ability and ability.type == 1 then return ability end
end

local function sameArea(a, b)
    local first, second = a.m_pArea, b.m_pArea
    return first and second and EEex_UDToPtr(first) == EEex_UDToPtr(second)
end

local function inFeet(a, b, feet)
    if not sameArea(a, b) then return false end
    local dx = a.m_pos.x - b.m_pos.x
    local dy = (a.m_pos.y - b.m_pos.y) * 4 / 3
    return dx * dx + dy * dy <= (feet * FOOT) ^ 2
end

local function inReach(a, b, ability)
    if not sameArea(a, b) then return false end
    -- CGameSprite::Attack uses CountSquares on the search grid, then adds
    -- both animation personal spaces to the selected melee ability's range.
    local dx = math.abs(math.floor(a.m_pos.x / 16) - math.floor(b.m_pos.x / 16))
    local dy = math.abs(math.floor(a.m_pos.y / 12) - math.floor(b.m_pos.y / 12))
    local space = math.floor((a:getPersonalSpace() - 1) / 2)
        + math.floor((b:getPersonalSpace() - 1) / 2) - 1
    return math.max(dx, dy) <= ability.range + 1 + math.max(0, space)
end

local function attackingAllyInMelee(enemy, thief)
    if not ATTACK_ACTION[enemy.m_curAction.m_actionID] then return false end
    local ability = mainMelee(enemy)
    if not ability then return false end
    local target = EEex_GameObject_Get(enemy.m_targetId)
    return EEex_GameObject_IsSprite(target) and target.m_id ~= thief.m_id
        and target:getCharacterIndex() >= 0 and alive(target) and inReach(enemy, target, ability)
end

local function sneakBonus(level, proficiency)
    local tier = level >= 15 and 3 or level >= 9 and 2 or 1
    if proficiency == DAGGER then
        if tier == 1 then return math.random(6) end
        local sides = tier == 2 and 4 or 6
        return math.random(sides) + math.random(sides)
    end
    if proficiency == SHORT_SWORD then return tier == 3 and 6 or tier + 2 end
    return tier + 1
end

local function criticalExtra(level)
    return (level >= 6 and 1 or 0) + (level >= 10 and 1 or 0) + (level >= 15 and 1 or 0)
end

local function savePenalty(level, charisma)
    return -((level >= 10 and 1 or 0) + (level >= 15 and 1 or 0)
        + (charisma >= 15 and 1 or 0) + (charisma >= 18 and 1 or 0) + (charisma >= 20 and 1 or 0))
end

local function immuneToFear(sprite)
    if sprite:getSpellState(106) then return true end -- RESIST_FEAR
    local immune = false
    EEex_Utility_IterateCPtrList(sprite:getActiveStats().m_cImmunitiesEffect, function(effect)
        if effect.m_effectId == 24 then
            immune = true
            return true
        end
    end)
    return immune
end

local function applyDisplay(swash, level)
    local modifier = savePenalty(level, swash:getStat(42)) -- CHR
    seeTrigger = seeTrigger or EEex_Trigger_ParseConditionalString('See(EEex_Target("CBK_DauntingDisplay"))')
    for _, witness in ipairs(swash:getAllOfTypeStringInRange("[EVILCUTOFF]", 15 * FOOT, 0, 0)) do
        if alive(witness) and hostile(witness) and inFeet(swash, witness, 15) and not immuneToFear(witness) then
            EEex_AIBase_SetStoredScriptingTarget(witness, DISPLAY_TARGET, swash)
            local ok, sees = pcall(EEex_Trigger_EvalScriptFileConditionalAsAIBase, seeTrigger, witness)
            EEex_AIBase_SetStoredScriptingTarget(witness, DISPLAY_TARGET, nil)
            if not ok then error(sees) end
            if sees then
                -- One native Save vs. Death gates the whole nonmagical package.
                EEex_GameObject_ApplyEffect(witness, {
                    effectID = 146, durationType = 1, dwFlags = 1, res = "CBKDTNG",
                    savingThrow = 4, saveMod = modifier,
                    sourceID = swash.m_id, sourceTarget = witness.m_id,
                    m_sourceRes = "CBKDTNG",
                })
            end
        end
    end
end

-- Swing invokes Hit before enchantment immunity, so Riposte sees a genuine roll
-- even when the struck defender subsequently takes no damage. Native reactions
-- are tagged across the whole call, including on-hit effects.
function CBKThieves_OnHit(attacker, defender, ability, hit)
    if not mod.ready or not attacker or not defender or not ability or ability.type ~= 1 then return end
    if reaction then
        if reaction.source == attacker.m_id and reaction.target == defender.m_id then
            reaction.rolled = true
            EEex_Write32(native.pointer + 16, 0)
        end
        return
    end
    if defender:getCharacterIndex() < 0 or not hostile(attacker) then return end
    local roll = EEex_ReadU8(native.roll)
    local now = currentTick()
    for i = 0, EEex_Sprite_GetNumCharacters() - 1 do
        local swash = EEex_Sprite_GetInPortrait(i)
        local level = swash and partyLevel(swash, SWASHBUCKLER)
        if level and (hit == 0 or (level >= 10 and roll >= 1 and roll <= 4))
            and (swash.m_id == defender.m_id or (level >= 10 and inFeet(swash, defender, 5)))
            and EEex_BAnd(swash:getState(), UNABLE_TO_REACT) == 0
            and swash:getLocalInt(RIPOSTE_COOLDOWN) <= now and not pending[swash.m_id]
        then
            local ability = mainMelee(swash)
            if ability and inReach(swash, attacker, ability) then
                pending[swash.m_id] = { target = attacker.m_id, tick = now }
            end
        end
    end
end

-- Damage runs only after the engine accepts a weapon hit. Add to the original
-- effect after critical/backstab arithmetic. Its type and damage protections
-- remain those of the native hit, including hybrid physical types.
local function onDamage(context)
    local attacker, target, ability = context.attacker, context.target, context.ability
    if not mod.ready or not attacker or not target or not ability or ability.type ~= 1 then return end
    if reaction then
        if reaction.source == attacker.m_id and reaction.target == target.m_id then reaction.landed = true end
        return
    end
    local level = partyLevel(attacker, TRUECLASS)
    if not level or level < 3 or not hostile(target) then return end
    if tonumber(Infinity_GetINIValue("Game Options", "3E Thief Sneak Attack", 0)) == 1
        or EEex_ReadU32(EEex_UDToPtr(EngineGlobals.g_pBaldurChitin.m_pObjectGame) + 0x7ED4) ~= 0
    then return end
    local item = context.weapon
    local header = item and item.pRes and item.pRes.pHeader
    if not header or EEex_BAnd(header.notUsableBy, 0x400000) ~= 0 then return end
    if target:getStat(175) ~= 0 or EEex_BAnd(kit(target), 0x40000000) ~= 0 then return end
    local now = currentTick()
    if attacker:getLocalInt(SNEAK_COOLDOWN) > now then return end
    if EEex_ReadU8(native.pointer + 20) ~= 0 then
        attacker:setLocalInt(SNEAK_COOLDOWN, now + ROUND_TICKS)
        return
    end
    local sector = (EEex_ReadU16(native.pointer + 22) - EEex_ReadU16(native.pointer + 24)) % 16
    local offset = math.min(sector, 16 - sector)
    if offset <= 2 or (offset <= 5 and attackingAllyInMelee(target, attacker)) then
        local effect = context.effect
        effect.m_effectAmount = effect.m_effectAmount + sneakBonus(level, header.proficiencyType)
        attacker:setLocalInt(SNEAK_COOLDOWN, now + ROUND_TICKS)
    end
end

local function update(swash)
    if not mod.ready or reaction then return end
    local level = partyLevel(swash, SWASHBUCKLER)
    if not level then return end
    if swash:getLocalInt(DISPLAY_USED) ~= 0 then
        idleTrigger = idleTrigger or EEex_Trigger_ParseConditionalString("CombatCounter(0)")
        if EEex_Trigger_EvalScriptFileConditionalAsAIBase(idleTrigger, swash) then
            swash:setLocalInt(DISPLAY_USED, 0)
        end
    end
    local id = swash.m_id
    local request = pending[id]
    if not request then return end
    pending[id] = nil
    local now = currentTick()
    if now < request.tick or now - request.tick >= ROUND_TICKS or swash:getLocalInt(RIPOSTE_COOLDOWN) > now
        or EEex_BAnd(swash:getState(), UNABLE_TO_REACT) ~= 0 then return end
    local attacker = EEex_GameObject_Get(request.target)
    if not EEex_GameObject_IsSprite(attacker) or not alive(attacker) or not hostile(attacker) then return end
    local ability = mainMelee(swash)
    if not ability or not inReach(swash, attacker, ability) then return end

    local sourcePtr = EEex_UDToPtr(swash)
    -- The Swing routine reads this field before selecting a hand. Save it
    -- around the explicit main-hand counterattack, leaving the APR schedule.
    local lastSwing = sourcePtr + 0x4BAC
    local original = EEex_ReadU32(lastSwing)
    reaction = { source = id, target = attacker.m_id }
    EEex_Write64(native.pointer, sourcePtr)
    EEex_Write64(native.pointer + 8, EEex_UDToPtr(attacker))
    EEex_Write32(native.pointer + 16, criticalExtra(level))
    EEex_Write32(lastSwing, 0)
    local ok, cause = pcall(CBKThieves_ResolveRiposte)
    EEex_Write32(lastSwing, original)
    EEex_Write64(native.pointer, 0)
    EEex_Write64(native.pointer + 8, 0)
    EEex_Write32(native.pointer + 16, 0)
    local result = reaction
    reaction = nil
    if not ok then error(cause) end
    if result.rolled then swash:setLocalInt(RIPOSTE_COOLDOWN, now + ROUND_TICKS) end
    if result.landed and level >= 6 and swash:getLocalInt(DISPLAY_USED) == 0 then
        swash:setLocalInt(DISPLAY_USED, 1)
        applyDisplay(swash, level)
    end
end

local function reg(name)
    return EEex_HookIntegrityWatchdogRegister[name]
end

local function ignores(...)
    local registers = {}
    for i = 1, select("#", ...) do registers[i] = reg(select(i, ...)) end
    return { { "hook_integrity_watchdog_ignore_registers", registers } }
end

local function arg(op, usertype)
    return function(off)
        return { op, " #ENDL", "mov qword ptr ss:[rsp+#$(1)], r10 #ENDL", { off } }, usertype
    end
end

local function installNative(sites, pointer)
    EEex_JITNearAsLuaFunction("CBKThieves_ResolveRiposte", {
        [[
            #STACK_MOD(8)
            #MAKE_PROLOG(0)
            mov rax, ]], pointer, [[ #ENDL
            mov rcx, qword ptr ds:[rax]
            mov rdx, qword ptr ds:[rax+8]
            test rcx, rcx
            jz cbkth_native_done
            test rdx, rdx
            jz cbkth_native_done
            call ]], sites.swing, [[ #ENDL
            cbkth_native_done:
            xor eax, eax
            #DESTROY_PROLOG
            ret
        ]]
    })
    local protectedCallRegisters = ignores("RCX", "RDX", "R8", "R9", "R10", "R11")
    for _, site in ipairs({ sites.hitMelee, sites.hitProjectile }) do
        EEex_HookAfterCallWithLabels(site, protectedCallRegisters, EEex_FlattenTable({
            [[
                #MAKE_SHADOW_SPACE(72)
                mov qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-8)], rax
                mov r11, qword ptr ss:[rsp+#LAST_FRAME_TOP(0x68)]
            ]],
            EEex_GenLuaCall("CBKThieves_OnHit", {
                labelSuffix = "_cbkth_hit",
                args = {
                    arg("mov r10, rbx", "CGameSprite"),
                    arg("mov r10, r15", "CGameSprite"),
                    arg("mov r10, r11", "Item_ability_st"),
                    arg("movzx r10d, al"),
                },
            }),
            [[
                call_error_cbkth_hit:
                mov rax, qword ptr ss:[rsp+#SHADOW_SPACE_BOTTOM(-8)]
                #DESTROY_SHADOW_SPACE
            ]]
        }))
    end

    EEex_HookAfterCallWithLabels(sites.criticalHit, ignores("RAX", "R10"), {
        "mov r10, ", pointer, [[ #ENDL
        cmp qword ptr ds:[r10], rbx
        jne cbkth_crit_out
        cmp qword ptr ds:[r10+8], r14
        jne cbkth_crit_out
        add eax, dword ptr ds:[r10+16]
        mov dword ptr ds:[r10+16], 0
        cbkth_crit_out:
    ]] })

    local dispatchLabels = ignores("R10")
    dispatchLabels[#dispatchLabels + 1] = { "manual_hook_integrity_exit", true }
    EEex_HookBeforeRestoreWithLabels(sites.dispatch, 0, 8, 8, dispatchLabels, {
        "mov r10, ", pointer, [[ #ENDL
        cmp qword ptr ds:[r10], rbx
        jne cbkth_swing_normal
        cmp qword ptr ds:[r10+8], r15
        jne cbkth_swing_normal
        #MANUAL_HOOK_EXIT(0)
        jmp ]], sites.meleeResolve, [[ #ENDL
        cbkth_swing_normal:
        #MANUAL_HOOK_EXIT(0)
    ]] })

    -- Damage's facing arguments are captured before the stock routine touches
    -- them. EEex's separate final-effect listener receives the returned effect.
    EEex_HookBeforeRestoreWithLabels(sites.damageStart, 0, 7, 7, ignores("R10", "R11"), {
        "mov r10, ", pointer, [[ #ENDL
        mov byte ptr ds:[r10+20], 0
        movzx r11d, word ptr ss:[rbp+0x7F]
        mov word ptr ds:[r10+22], r11w
        movzx r11d, word ptr ss:[rbp+0x87]
        mov word ptr ds:[r10+24], r11w
    ]] })

    EEex_HookBeforeRestoreWithLabels(sites.backstab, 0, 6, 6, ignores("R10"), {
        "mov r10, ", pointer, [[ #ENDL
        cmp ecx, 1
        setg byte ptr ds:[r10+20]
    ]] })
end

local function initialize()
    if mod.ready or mod.attempted then return end
    mod.attempted = true
    local names = {
        swing = "Swing", dispatch = "Swing-Dispatch", meleeResolve = "Melee-Resolve",
        hitMelee = "Hit-Melee", hitProjectile = "Hit-Projectile", criticalHit = "Critical-Hit",
        damageStart = "Damage-Start", backstab = "Backstab",
    }
    local sites = {}
    local function unavailable(reason)
        mod.Status = reason
        print("CBK Thief and Swashbuckler: " .. reason)
    end
    for key, name in pairs(names) do
        sites[key] = EEex_TryLabel("CBK-Thief-" .. name)
        if not sites[key] then return unavailable("missing 2.7.3.0 site " .. name) end
    end
    local roll = EEex_TryLabel("EEex::CGameSprite_Hit_Roll")
    if not roll or not EEex_Sprite_AddAlterBaseWeaponDamageListener then
        return unavailable("requires EEex 1.3.1")
    end
    -- Native scratch, never stored in a save. Swing source/target are nonzero
    -- only for the synchronous reaction. The final fields describe one hit.
    local pointer = EEex_Malloc(32)
    if not pointer or pointer == 0 then return unavailable("cannot allocate reaction state") end
    for offset = 0, 24, 8 do EEex_Write64(pointer + offset, 0) end
    native = { pointer = pointer, roll = roll }
    EEex_DisableCodeProtection()
    local hooked, cause = pcall(installNative, sites, pointer)
    EEex_EnableCodeProtection()
    if not hooked then return unavailable(tostring(cause)) end
    EEex_Sprite_AddAlterBaseWeaponDamageListener(onDamage)
    mod.ready = true
    mod.Status = "installed"
end

EEex_GameState_AddInitializedListener(initialize)
EEex_GameState_AddDestroyedListener(function()
    pending = {}
    if idleTrigger then idleTrigger:free(); idleTrigger = nil end
    if seeTrigger then seeTrigger:free(); seeTrigger = nil end
end)
EEex_Opcode_AddListsResolvedListener(update)
mod.registered = true
