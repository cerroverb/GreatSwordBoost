-- Boost Bracer moves for the retail Wilds great sword, back-ported from the Ascendance beta. TEST v2.
-- L3 + R3 = boost on / off. RB + Y + B = Boost Driver. Each costs one gauge stock (200 of 600).
-- While boosted: Offset Rising Slash, its follow-up, the Offset Return Stroke and True Charged Slash: Destruction.
-- The game's own actions run untouched (charge levels, offset, hits); only their animations are replaced, from our own
-- bank (natives/STM/gs_bracr/motion). No vanilla file is replaced. Numbers marked "beta" were measured in the beta log.
-- Works next to the Surge Slash Combo mod: GS_BRACER_BUSY tells it to stand down while a bracer move runs.
local CONFIG = "gs_bracer.json"
local cfg = { enabled = true, log = true, guide = true, hud = true, hud_x = 0.04, hud_y = 0.17, free_gauge = false }
do local s = json.load_file(CONFIG); if s then for k, v in pairs(cfg) do if type(s[k]) == type(v) then cfg[k] = s[k] end end end end
local now = 0
local function logf(fmt, ...)
    if not cfg.log then return end
    local f = io.open("gs_bracer_log.txt", "a"); if f then f:write(string.format("%d " .. fmt .. "\n", now, ...)); f:close() end
end
logf("--- bracer script v2 loaded %s", os.date("%Y-%m-%d %H:%M:%S"))
local function enum(tn, name, fallback)
    local ok, v = pcall(function() return sdk.find_type_definition(tn):get_field(name):get_data(nil) end)
    if ok and type(v) == "number" then return v end
    logf("enum %s.%s not found, using %s", tn, name, tostring(fallback)); return fallback
end
local BANK, PATH = 9511, "gs_bracr/motion/gs_bracr_v02.motbank"
-- our animation numbers and lengths; all frames below are our frames (the beta's playback speed is built into the clips)
local M = { d1 = 300, mid = 301, d2 = 303, bdCharge = 304, charge = 305, loop = 308, slash = 309, offset = 310, ret = 311,
    follow = 312, retHit = 313, rs1 = 314, rs2 = 315, rs3 = 316, followCharge = 317, side = 318, on = 319, off = 320 }
local LEN = { [300] = 249, [301] = 34, [303] = 299, [304] = 116, [305] = 74, [308] = 113, [309] = 326, [310] = 185,
    [311] = 234, [312] = 358, [313] = 100, [314] = 47, [315] = 100, [316] = 61, [317] = 89, [318] = 47, [319] = 110, [320] = 120 }
-- beta: boost gauge. max / cost / time / regen / wound reward / attack: BoostAbilityParam.user.3 (agrees with the log);
-- hit gain per motion value and the 1.2 raise of the beta's motion values over retail: fitted to the log
local G = { max = 600, cost = 200, time = 24.0, regen = 4.0, hit = 0.06, hitBoosted = 0.015, betaRaise = 1.2,
    woundGauge = 50, woundTime = 10.0, attack = 1.05, onDelay = 0.45 }
-- beta: frames where the follow-ups open
local F = { d1End = 55, midEnd = 32, d2Start = 112, d2Y = 156, d2Any = 162, slashOut = 165, offsetRs = 51, offsetRsEnd = 57,
    offsetOut = 62, retOut = 62, followOut = 142,
    chargeFromDriver = 99, chargeFromFollow = 104, chargeFull = 74 }
-- Boost Driver swings use the game's hit set 6 (attack 83); beta motion values 38 and 127, divided by the beta's general 1.2 raise
local HIT_VALUE = { d1 = 38 / G.betaRaise, d2 = 127 / G.betaRaise }
-- Destruction is one hit of 300 in the beta whatever the charge time; the game's value is used when it is higher
local DESTRUCTION, MAIN_HIT = 300 / G.betaRaise, 90

local KEY_Y, KEY_B = enum("app.PlayerKey.PAD", "ATTACK_00", 0), enum("app.PlayerKey.PAD", "ATTACK_01", 1)
local MODE, CURVE = enum("via.motion.InterpolationMode", "CrossFade", 1), enum("via.motion.InterpolationCurve", "Smooth", 1)
local CHANGE = "changeMotion(System.UInt32, System.UInt32, System.Single, System.Single, via.motion.InterpolationMode, via.motion.InterpolationCurve)"
local TURN = "turnDirection_MotionSequence(via.vec3, System.Single)"
local motion_t = sdk.typeof("via.motion.Motion")
local pad_t = sdk.find_type_definition("via.hid.GamePad")
local BTN_RB = enum("via.hid.GamePadButton", "RTrigTop", 1024)
local BTN_STICKS = 0x3000          -- L3 + R3, read from the beta log
local LAYER_BASE = enum("app.AppActionDef.LAYER", "BASE", 0)
local action_id_t = sdk.find_type_definition("ace.ACTION_ID")
local REQUESTS = { "changeActionRequestWithDamageCheck(app.AppActionDef.LAYER, ace.ACTION_ID, System.Boolean)",
    "changeActionRequest(app.AppActionDef.LAYER, ace.ACTION_ID, System.Boolean)" }
local NEUTRAL = { cIdle = true, cMove = true, cMoveStop = true, cIdleTurn = true, cAttackToWalk = true, cAttackToWalkLater = true }
local IDX = {}
pcall(function()
    for _, f in ipairs(sdk.find_type_definition("app.Wp00Action.ID"):get_fields()) do
        if f:is_static() then
            local key = f:get_name():gsub("_", ""):upper()
            if IDX[key] == nil then IDX[key] = f:get_data(nil) end
        end
    end
end)
for _, k in ipairs({ "SIDESLASH", "SPIRITCHARGE", "SPIRITVERTICALSLASH", "SPIRITSIDESLASH", "PARRYCHARGE", "PARRYSLASH", "PENETRATESLASH" }) do
    logf("action %s = %s", k, tostring(IDX[k]))
end

-- br.phase: d1 mid d2 (Boost Driver) | wait entry loop (charge) | slash (Destruction) | offset
--           rswait rscharge return rshit (Offset Return Stroke) | follow | side (Leaping Wide Slash) | toggle
local br = { status = "idle", gauge = G.max, timer = 0, boosted = false }
local own, skipRet = false, false
local DRIVER = { d1 = true, mid = true, d2 = true }
local TCS = { cSpiritVerticalSlash = true, cSpiritVerticalSlash2 = true }
local OFFSET = { cParrySlash = true, cParrySlashForward = true }
local OFFCHARGE = { cParryCharge = true, cIdleToParryCharge = true }
local function busy(v) GS_BRACER_BUSY = v or nil end
local function pad_buttons()
    local ok, b = pcall(function()
        local dev = sdk.call_native_func(sdk.get_native_singleton("via.hid.GamePad"), pad_t, "get_MergedDevice")
        return dev and dev:get_Button()
    end)
    return ok and type(b) == "number" and math.floor(b) or 0
end
local res, holder, attachedTo
local function ensure_bank(m)
    if m:call("findMotionBank", BANK) then return true end
    if attachedTo == m:get_address() then return false end
    attachedTo = m:get_address()
    if not holder then
        res = sdk.create_resource("via.motion.MotionBankResource", PATH); if not res then error("bank resource missing: " .. PATH) end
        res = res:add_ref(); holder = res:create_holder("via.motion.MotionBankResourceHolder"):add_ref()
    end
    local n = m:call("getDynamicMotionBankCount")
    local d = sdk.create_instance("via.motion.DynamicMotionBank"):add_ref()
    d:call("set_MotionBank", holder)
    m:call("setDynamicMotionBankCount", n + 1); m:call("setDynamicMotionBank", n, d); m:call("setupMotionBank")
    local ok = m:call("findMotionBank", BANK) ~= nil
    logf("bank attached at slot %d, found=%s", n, tostring(ok)); return ok
end
local function layer_of(hunter)
    local obj = hunter:get_GameObject(); local m = obj and obj:call("getComponent(System.Type)", motion_t)
    if not m or not ensure_bank(m) then return nil end
    return m:call("getLayer", 0), obj
end
local function start(layer, id, frame, interp)
    br.id, br.frame = id, frame
    layer:call(CHANGE, BANK, id, frame + 0.0, interp + 0.0, MODE, CURVE)
end
-- keeps our animation running; when the game has put its own one on (charge level-up, action start) ours goes back on
local function keep(layer, ahead)
    if layer:call("get_MotionBankID") == BANK and layer:call("get_MotionID") == br.id then br.frame = layer:call("get_Frame")
    else start(layer, br.id, math.min(br.frame + (ahead or 1), LEN[br.id] - 1), 0) end
    return br.frame
end
local function request_action(hunter, index, what)
    if not index then logf("%s: action not in this game version", what); return false end
    for i, sig in ipairs(REQUESTS) do
        own = true
        local ok, r = pcall(function()
            local id = ValueType.new(action_id_t)
            id:set_field("_Category", 2); id:set_field("_Index", index)
            return hunter:call(sig, LAYER_BASE, id, false)
        end)
        own = false
        logf("%s request %d: ok=%s result=%s", what, i, tostring(ok), tostring(r))
        if ok and r == true then return true end
    end
    return false
end
local function end_turn(hunter) if br.turned then br.turned = false; pcall(function() hunter:call("disableActionTurnDirection") end) end end
local function turn(hunter, obj, controller)
    local okd, d = pcall(function() return controller:get_field("_InputWorldDir") end)
    if not okd or not d or d.x * d.x + d.z * d.z <= 0.04 or br.turnErr then return end
    local ok, err = pcall(function()
        local len = math.sqrt(d.x * d.x + d.z * d.z); local tx, tz = d.x / len, d.z / len
        local f = obj:get_Transform():call("get_AxisZ"); local fl = math.sqrt(f.x * f.x + f.z * f.z)
        if fl > 0.001 then
            local fx, fz = f.x / fl, f.z / fl
            local ang, stepv = math.acos(math.max(-1, math.min(1, fx * tx + fz * tz))), math.rad(5.73)
            if ang > stepv then
                local a = (fx * tz - fz * tx >= 0) and stepv or -stepv
                tx, tz = fx * math.cos(a) - fz * math.sin(a), fx * math.sin(a) + fz * math.cos(a)
            end
        end
        hunter:call(TURN, Vector3f.new(tx, 0, tz), 180.0); br.turned = true
    end)
    if not ok then br.turnErr = true; logf("turning failed: %s", tostring(err)) end
end
local function finish(hunter, why)
    logf("ended: %s (phase %s, frame %.0f)", why, tostring(br.phase), br.frame or 0)
    end_turn(hunter); br.phase, br.lock, br.asked, br.relOff, br.next, br.yOff, br.from, br.gate = nil, nil, nil, nil, nil, nil, nil, nil
    br.status = "idle (" .. why .. ")"; busy(false)
end
local function enter(phase, status)
    br.phase, br.t0, br.status, br.asked, br.relOff = phase, now, status, nil, nil
    busy(true); logf("%s (gauge %.0f, boost %.1f s)", status, br.gauge, br.timer)
end

---------------------------------------------------------------- gauge
local function can_pay() return cfg.free_gauge or br.gauge >= G.cost end
local function spend() if not cfg.free_gauge then br.gauge = br.gauge - G.cost end end
local function boost_on() br.boosted, br.timer, br.onAt = true, G.time, nil; logf("boost on (gauge %.0f)", br.gauge) end
local function boost_off(why) br.onAt = nil; if br.boosted then br.boosted, br.timer = false, 0; logf("boost off: %s", why) end end
-- beta: the timer stands still during the Boost Driver, a landed offset up to the end of its follow-up, and focus strikes that hit
local function timer_held()
    local p, s = br.phase, br.short or ""
    return DRIVER[p or ""] or p == "follow" or s == "cParrySlashHitL" or s == "cCloseMove" or s:find("^cPenetrateSlash.*Hit") ~= nil
end
local function game_paused()
    local ok, v = pcall(function() return sdk.get_managed_singleton("app.PlayerManager"):get_field("_IsCurrentFramePause") end)
    return ok and v == true
end
local lastClock
local function gauge_step(hunter)
    local t = os.clock(); local dt = lastClock and math.min(math.max(t - lastClock, 0), 0.1) or 0; lastClock = t
    br.seen = t
    if game_paused() then if br.onAt then br.onAt = br.onAt + dt end return end
    local addr = hunter:get_address()
    if br.hunterAddr ~= addr then br.hunterAddr, br.gauge = addr, G.max; boost_off("new area") end
    if br.onAt and t >= br.onAt then boost_on() end
    if br.boosted then
        if not timer_held() then br.timer = math.max(0, br.timer - dt) end
        if br.timer <= 0 and not br.phase then boost_off("time") end         -- beta: a move that is running finishes boosted
    else br.gauge = math.min(G.max, br.gauge + G.regen * dt) end
end

---------------------------------------------------------------- moves
local function start_driver(hunter, name)
    if not can_pay() then logf("Boost Driver: not enough gauge (%.0f)", br.gauge); br.status = "not enough gauge"; return false end
    if not br.drawn then return false end
    local before = br.phase
    busy(true)
    if not request_action(hunter, IDX.SIDESLASH, "Boost Driver") then logf("carrier refused from %s", name); busy(before ~= nil); return false end
    spend(); boost_on(); enter("d1", "Boost Driver")
    br.id, br.frame, br.lock, br.started, br.bPress = M.d1, 0, true, false, nil
    return true
end
local function ask_charge(hunter)
    if br.asked then return end
    br.asked = true
    if request_action(hunter, IDX.SPIRITCHARGE, "Destruction charge") then br.from, br.phase, br.t0, br.lock = br.phase, "wait", now, nil end
end
local function ask_offset(hunter, returnStroke)
    if br.asked then return end
    br.asked = true
    if not request_action(hunter, IDX.PARRYCHARGE, returnStroke and "Return Stroke charge" or "offset charge") then return end
    if returnStroke then br.phase, br.t0 = "rswait", now else finish(hunter, "offset charge") end
end
-- charge and release: the game's own True Charge / True Charged Slash, only their animations are replaced
local function charge_step(controller, hunter, short, fromHook)
    local layer = layer_of(hunter); if not layer then return end
    if short == "cSpiritCharge" then
        if br.phase == "wait" then
            local first = br.from == "d2" and M.bdCharge or br.from == "follow" and M.followCharge or M.charge
            br.phase, br.next, br.yOff, br.charged = "entry", first ~= M.charge and M.charge or nil, nil, 0
            -- beta: after the Boost Driver or the follow-up an early release waits for this frame, and is always Destruction
            br.gate = br.from == "d2" and F.chargeFromDriver or br.from == "follow" and F.chargeFromFollow or 0
            br.early = false; start(layer, first, 0, 8); return
        end
        local f = keep(layer, 1)
        br.total = br.charged + f
        if f >= LEN[br.id] - 2 then
            br.charged = br.charged + f
            if br.next then local n = br.next; br.next = nil; start(layer, n, 0, 0)
            else br.phase = "loop"; start(layer, M.loop, 0, 0) end
        end
        if fromHook then return end
        local okk, on = pcall(function() return controller:get_MergedVirtualInput():getKey(KEY_Y):get_On() end)
        if okk and on == false then br.yOff = true end
        if br.yOff and br.total >= br.gate and br.yOff ~= "asked" then
            br.yOff, br.gate = "asked", 0; request_action(hunter, IDX.SPIRITVERTICALSLASH, "charge release")
        end
    else    -- cSpiritVerticalSlash / cSpiritVerticalSlash2
        if br.phase ~= "slash" then
            -- beta: an ordinary True Charge let go before it is full stays the normal True Charged Slash
            if br.from ~= "d2" and br.from ~= "follow" and (br.total or 0) < F.chargeFull then return finish(hunter, "released early: normal True Charged Slash") end
            enter("slash", "True Charged Slash: Destruction"); start(layer, M.slash, 0, 8); return
        end
        keep(layer, fromHook and 1 or 2)
    end
end
-- a boosted action of the game has just begun: put the beta animation on it. Returns true when one was started.
local function overlay_start(hunter, short)
    local p, live, phase, text, id, interp = br.phase, br.boosted, nil, nil, nil, 3
    if OFFSET[short] then
        if p == "rscharge" then phase, text, id = "return", "Offset Return Stroke", M.ret
        elseif live and p ~= "offset" and p ~= "return" then phase, text, id = "offset", "Boosted Offset Rising Slash", M.offset end
    elseif short == "cParrySlashHitL" and p == "return" then phase, text, id = "rshit", "Return Stroke landed its offset", M.retHit
    elseif short == "cCloseSlash" and live and p ~= "follow" then phase, text, id, interp = "follow", "Boosted offset follow-up", M.follow, 4
    elseif short == "cSpiritCharge" and (p == "follow" or live and p ~= "wait" and p ~= "entry" and p ~= "loop") then
        enter("wait", "Destruction charge"); br.from = p; return false       -- the charge itself starts in charge_step
    end
    if not phase or DRIVER[p or ""] then return false end
    local layer = layer_of(hunter); if not layer then return false end
    enter(phase, text); br.followPaid = nil; start(layer, id, 0, interp)
    return true
end
local function toggle(hunter, name)
    if br.onAt then return end
    local id
    if br.boosted then boost_off("L3 + R3"); id = M.off
    elseif can_pay() then spend(); br.onAt = os.clock() + G.onDelay; id = M.on
    else logf("boost: not enough gauge (%.0f)", br.gauge); br.status = "not enough gauge"; return end
    logf("boost toggle from %s", name)
    if name ~= "cIdle" or br.phase or not br.drawn then return end           -- moving, attacking or sheathed: only the state changes
    local layer = layer_of(hunter); if not layer then return end
    br.backBank, br.backId = layer:call("get_MotionBankID"), layer:call("get_MotionID")
    enter("toggle", id == M.on and "Boost on" or "Boost off"); start(layer, id, 0, 8)
end

local RUN = {}
local function charge_phase(c, hunter, short, name)
    if short == "cSpiritCharge" and br.phase ~= "slash" or TCS[short] then charge_step(c, hunter, short, false)
    elseif br.phase ~= "wait" or now - br.t0 > 15 then finish(hunter, "left for " .. name) end
end
RUN.wait, RUN.entry, RUN.loop, RUN.slash = charge_phase, charge_phase, charge_phase, charge_phase
function RUN.toggle(_, hunter, _, name)
    if name ~= "cIdle" then return finish(hunter, "left for " .. name) end
    local layer = layer_of(hunter); if not layer then return end
    if layer:call("get_MotionBankID") ~= BANK then return finish(hunter, "the game changed the animation") end
    if keep(layer) >= LEN[br.id] - 2 then layer:call(CHANGE, br.backBank, br.backId, 0.0, 10.0, MODE, CURVE); finish(hunter, "done") end
end
function RUN.offset(_, hunter, short, name, yOn, bOn, chord)
    if not OFFSET[short] then return finish(hunter, "left for " .. name) end
    local layer = layer_of(hunter); if not layer then return end
    local f = keep(layer)
    if br.phase == "offset" and yOn and bOn and not chord and f >= F.offsetRs and f <= F.offsetRsEnd then ask_offset(hunter, true) end
end
RUN["return"] = RUN.offset
function RUN.rswait(_, hunter, short, name)
    if not OFFCHARGE[short] then if now - br.t0 > 15 then finish(hunter, "left for " .. name) end return end
    local layer = layer_of(hunter); if not layer then return end
    enter("rscharge", "Return Stroke charge"); br.rsMax = false; start(layer, M.rs1, 0, 6)
end
function RUN.rscharge(_, hunter, short, name, yOn, bOn)
    if not OFFCHARGE[short] then return finish(hunter, "left for " .. name) end
    local layer = layer_of(hunter); if not layer then return end
    local f = keep(layer)
    if br.id == M.rs1 and f >= LEN[M.rs1] - 2 then start(layer, M.rs2, 0, 0)
    elseif br.id == M.rs2 and not br.rsMax and f >= 87 then br.rsMax = true; start(layer, M.rs3, 0, 0)     -- beta: 055 f87 -> 057
    elseif br.id ~= M.rs1 and f >= LEN[br.id] - 2 then start(layer, M.rs2, 0, 0) end
    -- the game releases the charge by itself; ask only when it has not once the buttons are up
    if yOn or bOn then br.relOff = 0 else br.relOff = (br.relOff or 0) + 1 end
    if br.relOff >= 4 and not br.asked and (br.id ~= M.rs1 or br.frame >= 30) then br.asked = true; request_action(hunter, IDX.PARRYSLASH, "Return Stroke release") end
end
function RUN.rshit(_, hunter, short, name)
    if short ~= "cParrySlashHitL" then return finish(hunter, "left for " .. name) end
    if br.frame < LEN[M.retHit] - 3 then local layer = layer_of(hunter); if layer then keep(layer, 0) end end
end
function RUN.follow(_, hunter, short, name, yOn, bOn, chord)
    if short ~= "cCloseSlash" then return finish(hunter, "left for " .. name) end
    local layer = layer_of(hunter); if not layer then return end
    if keep(layer) < F.followOut or chord then return end
    if yOn and bOn then ask_offset(hunter) elseif yOn then ask_charge(hunter) else br.asked = nil end
end
function RUN.side(_, hunter, short, name)
    if short ~= "cSpiritSideSlash" then if br.sideOn or now - br.t0 > 15 then finish(hunter, "left for " .. name) end return end
    local layer = layer_of(hunter); if not layer then return end
    if not br.sideOn then br.sideOn = true; start(layer, M.side, 0, 6); return end
    if keep(layer) >= LEN[M.side] - 2 then layer:call(CHANGE, 20, 218, 33.0, 0.0, MODE, CURVE); finish(hunter, "joined the game's Leaping Wide Slash") end
end
local function driver_phase(controller, hunter, short, name, yOn, bOn, _, bFresh)
    if short ~= "cSideSlash" then if now - br.t0 > 5 then finish(hunter, "left for " .. name) end return end
    local layer, obj = layer_of(hunter); if not layer then return end
    if not br.started then br.started = true; start(layer, M.d1, 0, 6); return end
    local f = keep(layer)
    if br.phase == "d1" then
        if f < F.d1End - 5 then turn(hunter, obj, controller) end
        if f >= F.d1End then end_turn(hunter); br.phase = "mid"; start(layer, M.mid, 0, 0) end
    elseif br.phase == "mid" then
        if f >= F.midEnd then br.phase = "d2"; start(layer, M.d2, F.d2Start, 0) end
    else
        if bFresh then br.bPress = true end
        if yOn and bOn then if f >= F.d2Any then ask_offset(hunter) end
        elseif yOn then if f >= F.d2Y then ask_charge(hunter) end
        elseif br.bPress then
            if f >= F.d2Any and not br.asked then
                br.asked, br.bPress = true, nil
                if request_action(hunter, IDX.SPIRITSIDESLASH, "Leaping Wide Slash") then br.lock, br.sideOn = nil, nil; enter("side", "Leaping Wide Slash") end
            end
        elseif not bOn then br.asked = nil end
    end
end
RUN.d1, RUN.mid, RUN.d2 = driver_phase, driver_phase, driver_phase

-- from which frame a running bracer move can be cancelled into another Boost Driver
local OUT = { toggle = 0, slash = F.slashOut, offset = F.offsetOut, ["return"] = F.retOut, follow = F.followOut }
local function step(controller, hunter)
    now = now + 1
    if hunter:get_WeaponType() ~= 0 or not cfg.enabled then
        br.show = false
        if br.phase then finish(hunter, "switched off / not great sword") end
        boost_off("switched off / not great sword"); return
    end
    br.show = true
    local action = hunter:get_BaseActionController():get_CurrentAction()
    local full = action and action:get_type_definition():get_full_name() or "none"
    local short, name = full:match("^app%.Wp00Action%.(.+)$"), full:match("%.(c%w+)$") or ""
    local input = controller:get_MergedVirtualInput()
    local yOn, bOn = input:getKey(KEY_Y):get_On(), input:getKey(KEY_B):get_On()
    local pad = pad_buttons()
    br.hunter, br.controller, br.short, br.name = hunter, controller, short, name
    br.drawn = hunter:get_IsWeaponOn() == true
    gauge_step(hunter)

    local sticks, chord = (pad & BTN_STICKS) == BTN_STICKS, yOn and bOn and (pad & BTN_RB) ~= 0
    local sticksFresh, chordFresh, bFresh = sticks and not br.sticksWas, chord and not br.chordWas, bOn and not br.bWas
    br.sticksWas, br.chordWas, br.bWas = sticks, chord, bOn
    local free = short or NEUTRAL[name]
    if sticksFresh and free and not DRIVER[br.phase or ""] then toggle(hunter, name); if br.phase == "toggle" then return end end
    if chordFresh and free and (not br.phase or OUT[br.phase] and (br.frame or 0) >= OUT[br.phase]) and start_driver(hunter, name) then return end
    if overlay_start(hunter, short) or not br.phase then return end
    RUN[br.phase](controller, hunter, short, name, yOn, bOn, chord, bFresh)
end

---------------------------------------------------------------- hooks
local function hook(tn, mn, pre, post)
    local ok, err = pcall(function()
        local td = sdk.find_type_definition(tn); local m = td and td:get_method(mn)
        if not m then error("not found") end
        sdk.hook(m, pre, post)
    end)
    if not ok then logf("hook %s.%s: %s", tn, mn, tostring(err)) end
    return ok
end
local function pass(r) return r end
-- weapon-action requests from the game are dropped while the Boost Driver swings (dodges are a different category);
-- focus strikes pass once its follow-ups are open
for _, sig in ipairs(REQUESTS) do
    hook("app.HunterCharacter", sig, function(args)
        local early = br.phase == "entry" and (br.gate or 0) > 0                 -- the charge may not be let go yet
        if own or not (early or br.lock and DRIVER[br.phase or ""]) then return end
        local skip = false
        pcall(function()
            local h = sdk.to_managed_object(args[2])
            if not h or not h:get_IsMaster() or sdk.to_int64(args[3]) ~= LAYER_BASE then return end
            if sdk.get_native_field(args[4], action_id_t, "_Category") ~= 2 then return end
            if early then
                local i = sdk.get_native_field(args[4], action_id_t, "_Index"); skip = i == IDX.SPIRITVERTICALSLASH or i == IDX.SPIRITVERTICALSLASH2; return
            end
            if br.phase == "d2" and br.frame >= F.d2Any and IDX.PENETRATESLASH
                and sdk.get_native_field(args[4], action_id_t, "_Index") == IDX.PENETRATESLASH then return end
            skip = true
        end)
        if skip then skipRet = true; return sdk.PreHookResult.SKIP_ORIGINAL end
    end, function(r) if skipRet then skipRet = false; return sdk.to_ptr(0) end return r end)
end
-- same-frame restore when the game switches its own charge animation (release, second stage, level-up): no flicker
do
    local this
    hook("app.Wp00Action.cChargeAttackBase", "doEnter", function(args) this = args[2] end, function(r)
        local t = this; this = nil
        if t and br.hunter and br.show and (br.phase == "entry" or br.phase == "loop" or br.phase == "slash") then pcall(function()
            local n = sdk.to_managed_object(t):get_type_definition():get_full_name():match("%.(c%w+)$")
            if TCS[n] then charge_step(br.controller, br.hunter, n, true) end
        end) end
        return r
    end)
    hook("app.Wp00Action.cChargeBase", "checkSetJustMotion", function() end, function(r)
        if (br.phase == "entry" or br.phase == "loop") and br.hunter then pcall(charge_step, br.controller, br.hunter, "cSpiritCharge", true) end
        return r
    end)
end

---------------------------------------------------------------- hits: gauge gain and Boost Driver damage
local hitErr
local function my_hit(hunterPtr, hitPtr)
    local h = sdk.to_managed_object(hunterPtr)
    if not h or not br.show or h:get_address() ~= br.hunterAddr then return nil end
    local hit = sdk.to_managed_object(hitPtr); if not hit then return nil end
    local dmg = hit:get_field("<DamageData>k__BackingField")
    if not dmg or not dmg:get_type_definition():is_a("app.cDamageParamEm") then return nil end
    local atk = hit:get_field("<AttackData>k__BackingField")
    if not atk or not atk:get_type_definition():is_a("app.cAttackParamPl") or atk:get_field("_WeaponType") ~= 0 or atk:get_field("_IsSensor") then return nil end
    return hit, atk
end
local function guarded(fn)
    return function(...)
        if hitErr or not cfg.enabled then return end
        local ok, err = pcall(fn, ...); if not ok then hitErr = tostring(err); logf("ERROR in hit handling, switched off: %s", hitErr) end
    end
end
-- the hit's motion value is only readable before the game multiplies it with the weapon's attack, so it is noted first
local values, order, copies = {}, {}, {}
local function note(key, rec) values[key] = rec; order[#order + 1] = key; if #order > 64 then local k = table.remove(order, 1); if values[k] and not values[k].fresh then values[k] = nil end end end
local before = guarded(function(h, i)
    local hit, atk = my_hit(h, i); if not hit then return end
    local old = copies[atk:get_address()]
    if old and old.copy:get_address() == atk:get_address() then                  -- the same hit again: start from the game's own data
        hit:set_field("<AttackData>k__BackingField", old.source); atk = old.source
    end
    note(hit:get_address(), { mv = atk:get_field("_Attack") or 0, boosted = br.boosted, phase = br.phase })
end)
local copyOrder = {}
local after = guarded(function(h, i)
    local hit, atk = my_hit(h, i); local rec = hit and values[hit:get_address()]; if not rec or rec.mv <= 0 then return end
    local k = rec.boosted and G.attack or 1
    if HIT_VALUE[rec.phase or ""] then k = k * HIT_VALUE[rec.phase] / rec.mv
    elseif rec.phase == "slash" and rec.mv >= MAIN_HIT and rec.mv < DESTRUCTION then k = k * DESTRUCTION / rec.mv end
    if k == 1 then return end
    local a = atk:get_field("_Attack"); if type(a) ~= "number" or a <= 0 then return end
    local c = atk:call("MemberwiseClone()"):add_ref()
    c:set_field("_Attack", a * k)
    local v = c:get_field("_FixAttack"); if type(v) == "number" and v > 0 then c:set_field("_FixAttack", v * k) end
    local d = hit:get_field("<DamageAttackData>k__BackingField")
    hit:set_field("<AttackData>k__BackingField", c)
    if d and d:get_address() == atk:get_address() then hit:set_field("<DamageAttackData>k__BackingField", c) end
    local ad = c:get_address(); copies[ad] = { copy = c, source = atk:add_ref() }; copyOrder[#copyOrder + 1] = ad
    if #copyOrder > 64 then copies[table.remove(copyOrder, 1)] = nil end
    logf("hit value %.0f (%s): attack %.1f -> %.1f", rec.mv, tostring(rec.phase), a, a * k)
end)
do
    hook("app.HunterCharacter", "makeActualAttackParam(app.HitInfo, System.Boolean)", function(args)
        local st = thread.get_hook_storage(); st.gsb_h, st.gsb_i = args[2], args[3]; before(args[2], args[3])
    end, function(r)
        local st = thread.get_hook_storage(); if st.gsb_h then after(st.gsb_h, st.gsb_i) end
        return r
    end)
    hook("app.HunterCharacter", "evHit_AttackPostProcess(app.HitInfo)", guarded(function(args)
        local hit = my_hit(args[2], args[3]); if not hit then return end
        local key = hit:get_address(); local rec = values[key]; if not rec then return end
        values[key] = nil; br.lastHit = os.clock()
        local gain = rec.mv * G.betaRaise * (rec.boosted and G.hitBoosted or G.hit)
        br.gauge = math.min(G.max, br.gauge + gain)
        logf("hit: value %.0f, gauge +%.1f = %.0f, phase %s, our frame %.0f", rec.mv, gain, br.gauge, tostring(br.phase), br.frame or 0)
    end), pass)
end
-- a wound destroyed by us: +50 gauge and, while boosted, +10 s (beta)
do
    local SCAR = "app.cEmModuleScar.cScarParts"
    local RAW, OLD = enum(SCAR .. ".STATE", "RAW", -1), enum(SCAR .. ".STATE", "OLD", -1)
    local scarErr
    if RAW ~= -1 and OLD ~= -1 then hook(SCAR, "changeState(app.cEmModuleScar.cScarParts.STATE, app.TARGET_ACCESS_KEY, System.Boolean)", function(args)
        local st = thread.get_hook_storage(); st.gsb_scar = nil
        if scarErr or not (cfg.enabled and br.show) then return end
        local ok, err = pcall(function()
            local part = sdk.to_managed_object(args[2])
            if part and (sdk.to_int64(args[3]) & 0xffffffff) == OLD and part:get_field("_State") == RAW then st.gsb_scar = part end
        end)
        if not ok then scarErr = tostring(err); logf("wound reward switched off: %s", scarErr) end
    end, function(r)
        local part = thread.get_hook_storage().gsb_scar
        if part then pcall(function()
            if part:get_field("_State") ~= OLD or not br.lastHit or os.clock() - br.lastHit > 2.0 and not timer_held() then return end
            br.gauge = math.min(G.max, br.gauge + G.woundGauge)
            if br.boosted then br.timer = br.timer + G.woundTime end
            logf("wound destroyed: gauge %.0f, boost %.1f s", br.gauge, br.timer)
        end) end
        return r
    end) end
end
-- tent: full gauge, boost off (beta: resting at camp fills it)
do
    hook("app.HunterCharacter", "enterTent(app.mcHunterTentAction.TENT_TYPE)", function(args)
        pcall(function()
            local h = sdk.to_managed_object(args[2])
            if h and h:get_IsMaster() then br.gauge = G.max; boost_off("tent") end
        end)
    end, pass)
end

---------------------------------------------------------------- live action guide: our rows are added below the game's own
-- buttons: 0 = Y, 1 = B, 9 = RB, 10 / 12 = stick clicks; kinds: 0 press, 1 hold, 2 release
local CMD = { driver = { { 9, 0, 1 }, 0 }, sticks = { { 10, 12 }, 0 }, pressY = { { 0 }, 0 }, pressB = { { 1 }, 0 }, holdY = { { 0 }, 1 },
    relY = { { 0 }, 2 }, holdYB = { { 0, 1 }, 1 }, relYB = { { 0, 1 }, 2 } }
local PANEL = { "BUTTON", "TWOBUTTONS", "THREEBUTTONS" }
local N = { driver = "Boost Driver", on = "Boost On", off = "Boost Off", destr = "True Charged Slash: Destruction", offset = "Boosted Offset Rising Slash",
    ret = "Offset Return Stroke", follow = "Boosted Offset Follow-up", side = "Leaping Wide Slash", charge = "Offset Charge" }
local function guide_rows()
    local out, p, s = {}, br.phase, br.short
    local function add(cmd, text) out[#out + 1] = { cmd = cmd, text = text } end
    if DRIVER[p or ""] then add("holdY", N.destr); add("pressB", N.side); add("holdYB", N.charge)
    elseif p == "wait" or p == "entry" or p == "loop" then add("relY", N.destr)
    elseif p == "rswait" or p == "rscharge" then add("relYB", N.ret)
    elseif p == "offset" then add("holdYB", N.ret)
    elseif p == "follow" then add("holdY", N.destr); add("holdYB", N.charge)
    elseif br.boosted and OFFCHARGE[s or ""] then add("relYB", N.offset)
    elseif br.boosted and (s == "cParrySlashHitL" or s == "cCloseMove") then add("pressY", N.follow) end
    if (s or NEUTRAL[br.name or ""]) and (not p or (OUT[p] or 0) > 0) then
        if can_pay() and br.drawn then add("driver", N.driver) end
        if br.boosted then add("sticks", N.off) elseif can_pay() then add("sticks", N.on) end
    end
    return out
end
local params, guideErr = {}, nil
local function guide_param(cmd)
    if params[cmd] then return params[cmd] end
    local v = sdk.create_instance("app.ACTION_GUIDE_VIEW_PARAM"):add_ref()
    v:call(".ctor()")
    v.ParamType = 4; v.ViewType = 1; v.ActionGuideID = -1; v.MultiInputType = 0; v.LStickType = -1; v.RStickType = -1
    for i = 0, 2 do
        v.PadKeys[i] = CMD[cmd][1][i + 1] or -1; v.MkbKeys[i] = -1
        v.PadKeyInputTypes[i] = CMD[cmd][2]; v.MkbKeyInputTypes[i] = CMD[cmd][2]
    end
    params[cmd] = v; return v
end
local function parts_of(pg, part)
    if pg.training then local icon = part:get_field("_GuideIcon"); return part:get_field("_BtnGuideR"), icon, icon and icon:get_field("_Guide_Text") end
    return part:call("get__PNL_Guide"), part:call("get__Icon"), part:call("get__Text_Guide")
end
local function guide_forget(pg) pg.address, pg.edits, pg.key, pg.second, pg.bg, pg.bgOld = nil, nil, nil, nil, nil, nil end
local function guide_clear(pg, g, count)
    local a = pg.edits and g:get_field(pg.list)
    for at, e in pairs(a and pg.edits or {}) do
        local part = a:get_element(at)
        local node, _, text = nil, nil, nil
        if part then node, _, text = parts_of(pg, part) end
        if text and text:call("get_Message") == e.message then
            text:call("set_Message", e.text or "")
            if node and at >= count then node:call("set_Visible", false) end
        end
    end
    if pg.second then
        local n = g:call("get__PNL_ControlGuide01"); if n and count <= 5 then n:call("set_Visible", false) end
    end
    if pg.bg then local n = g:get_field("_BtnGuide_Num_R"); if n and n:call("getValue") == pg.bg then n:call("setValue", pg.bgOld) end end
    pg.edits, pg.key, pg.second, pg.bg, pg.bgOld = nil, nil, nil, nil, nil
end
local function guide_update(pg, g)
    if pg.address ~= g:get_address() then guide_forget(pg); pg.address = g:get_address() end
    local count
    if pg.training then count = g:call("getDispTransitionActionGuideNum")
    else count = g:call("getActionGuideViewCount", g:get_field("_DisplayActionGuideViewParams")) end
    count = type(count) == "number" and count or 0
    local root
    if pg.training then root = g:get_field("_TransitionGuide") else root = g:call("get__PNL_ControlGuide00") end
    local a = g:get_field(pg.list)
    local live = cfg.enabled and cfg.guide and br.show and br.seen and os.clock() - br.seen < 0.25 and g:get_field("_LastInputDevice") == 0
        and (count > 0 or br.phase) and count < pg.limit and a and a:get_size() == pg.limit and root and root:call("get_ActualVisible")
    local rows = live and guide_rows() or {}
    while #rows > pg.limit - count do table.remove(rows) end
    local key = tostring(count); for _, r in ipairs(rows) do key = key .. "/" .. r.cmd .. r.text end
    if pg.edits and pg.key ~= key then guide_clear(pg, g, count) end
    if #rows == 0 then return end
    pg.edits, pg.key = pg.edits or {}, key
    if not pg.training and count + #rows > 5 and count <= 5 then
        local n = g:call("get__PNL_ControlGuide01"); if n and not n:call("get_Visible") then n:call("set_Visible", true); pg.second = true end
    end
    local first = parts_of(pg, a:get_element(0)); local fade = first and first:call("get_PlayState")
    for i, r in ipairs(rows) do
        local at = count + i - 1; local part = a:get_element(at)
        local node, icon, text = nil, nil, nil
        if part then node, icon, text = parts_of(pg, part) end
        if node and icon and text then
            local e = pg.edits[at]
            if not e then
                e = { text = text:call("get_Message"), message = "<COLOR F0C281>" .. r.text .. "</COLOR>" }; pg.edits[at] = e
                if pg.training then part:call("updateButtonDisp", guide_param(r.cmd))
                else
                    icon:call("setGuideIcons", guide_param(r.cmd))
                    local w = part:get_field("_GUIParam_State_Btn"); if w then w:call("setValue", PANEL[#CMD[r.cmd][1]]) end
                end
            end
            if text:call("get_Message") ~= e.message then text:call("set_Message", e.message) end
            if not node:call("get_Visible") then
                node:call("set_Visible", true)
                if pg.training then part:call("fadeIn") elseif fade ~= "FADE_IN" and fade ~= "FADE_OUT" then part:call("setState", 0) end
            end
        end
    end
    if pg.training then
        local n = g:get_field("_BtnGuide_Num_R"); local want = count + #rows - 1.0
        if n then local cur = n:call("getValue"); if cur ~= want then if cur ~= pg.bg then pg.bgOld = cur end; pg.bg = want; n:call("setValue", want) end end
    end
end
-- name of the running move, where the game shows its own move names
local NAME = { d1 = N.driver, mid = N.driver, d2 = N.driver, slash = N.destr, offset = N.offset, ["return"] = N.ret, follow = N.follow, side = N.side }
local shown = {}
local function name_update(g)
    local pv = g:get_field("_PlayerActionViewParts"); local text = pv and pv:get_field("_Name"); if not text then return end
    local want, msg = cfg.enabled and cfg.guide and br.show and NAME[br.phase or ""] or nil, text:call("get_Message")
    if want then
        if msg and msg ~= "" and msg ~= want then if msg ~= shown.ours then shown.orig = msg end; shown.ours = want; text:call("set_Message", want) end
    elseif shown.ours then
        if msg == shown.ours and shown.orig then text:call("set_Message", shown.orig) end
        shown.ours, shown.orig = nil, nil
    end
end
for _, pg in ipairs({ { tn = "app.GUI020014", up = "guiHudUpdate", close = "guiHudDestroy", list = "_ActionGuidePanel", limit = 10 },
        { tn = "app.GUI600100", up = "guiUpdate", close = "onClose", list = "_ActionGuideParts", limit = 8, training = true } }) do
    local this
    hook(pg.tn, pg.up, function(args) this = args[2] end, function(r)
        local t = this; this = nil
        if not t or pg.err then return r end
        local g
        local ok, err = pcall(function() g = sdk.to_managed_object(t); guide_update(pg, g) end)
        if not ok then
            pg.err = tostring(err); guideErr = pg.err; logf("ERROR in the action guide (%s), switched off: %s", pg.tn, pg.err)
            pcall(guide_clear, pg, g, 0)
        end
        if not pg.training and not pg.nameErr then
            local o, e = pcall(name_update, g); if not o then pg.nameErr = true; logf("move name display switched off: %s", tostring(e)) end
        end
        return r
    end)
    hook(pg.tn, pg.close, function() guide_forget(pg) end, pass)
end

---------------------------------------------------------------- main
local merging, lastErr
sdk.hook(sdk.find_type_definition("app.cPlayerCommandController"):get_method("mergeAndUpdateInput"), function(args)
    merging = sdk.to_managed_object(args[2])
end, function(retval)
    local controller = merging; merging = nil
    local ok, err = pcall(function()
        local hunter = controller and controller:get_Character()
        if not hunter or not hunter:get_IsMaster() or not hunter:get_IsUserControl() then return end
        step(controller, hunter)
    end)
    if not ok then
        if tostring(err) ~= lastErr then lastErr = tostring(err); logf("ERROR %s", lastErr) end
        br.phase, br.lock = nil, nil; busy(false)
    end
    return retval
end)

local hudErr
re.on_frame(function()
    if hudErr or not (cfg.enabled and cfg.hud and br.show and br.seen) or os.clock() - br.seen > 0.25 then return end
    local ok, err = pcall(function()
        local d = imgui.get_display_size(); local u = d.y / 1080
        local x, y, w, h, gap = d.x * cfg.hud_x, d.y * cfg.hud_y, 62 * u, 8 * u, 5 * u
        for i = 0, 2 do
            local part = math.max(0, math.min(1, (br.gauge - i * G.cost) / G.cost)); local sx = x + i * (w + gap)
            draw.filled_rect(sx, y, w, h, 0x90202020)
            if part > 0 then draw.filled_rect(sx, y, w * part, h, part >= 1 and 0xFF3C9CD8 or 0xFF6E7C86) end
        end
        if br.boosted then draw.filled_rect(x, y + h + 3 * u, (3 * w + 2 * gap) * math.min(1, br.timer / G.time), 4 * u, 0xFF5AC8F0) end
    end)
    if not ok then hudErr = tostring(err); logf("HUD switched off: %s", hudErr) end
end)

re.on_draw_ui(function()
    if imgui.tree_node("Great Sword: Boost Bracer moves (beta back-port test v2)") then
        local changed = false
        local function set(k, c, v) if c then cfg[k] = v; changed = true end end
        set("enabled", imgui.checkbox("Enabled", cfg.enabled))
        set("guide", imgui.checkbox("Show the moves in the action guide", cfg.guide))
        set("hud", imgui.checkbox("Show the boost gauge", cfg.hud))
        set("hud_x", imgui.slider_float("Gauge position X", cfg.hud_x, 0.0, 0.9))
        set("hud_y", imgui.slider_float("Gauge position Y", cfg.hud_y, 0.0, 0.95))
        set("free_gauge", imgui.checkbox("Moves cost no gauge (for testing)", cfg.free_gauge))
        if changed then json.dump_file(CONFIG, cfg) end
        imgui.text("L3 + R3 = boost on / off.  RB + Y + B = Boost Driver (aim with the stick).  Each costs one gauge stock.")
        imgui.text("After the Boost Driver: hold Y = Destruction, B = Leaping Wide Slash, hold Y + B = offset charge.")
        imgui.text("Boosted: release Y + B = Offset Rising Slash. If it lands: Y. If it misses: hold Y + B again = Offset Return Stroke.")
        imgui.text(string.format("State: %s   gauge %.0f   boost %.1f s", tostring(br.status), br.gauge, br.timer))
        for _, e in ipairs({ lastErr or "", hitErr or "", guideErr or "", hudErr or "" }) do if e ~= "" then imgui.text("error: " .. e) end end
        imgui.tree_pop()
    end
end)
