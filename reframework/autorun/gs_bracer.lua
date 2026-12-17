-- Great Sword Boost: boosted moves for the great sword.
-- L3 + R3 = boost. RB + Y + B = Boost Driver. Each costs one gauge stock (200 of 600).
-- While boosted: Offset Rising Slash, its follow-up, the Offset Return Stroke and True Charged Slash: Destruction.
-- The sword's effects are started by the animations themselves through the weapon's effect list (epvr_it00.pfb).
-- The game's own actions carry the moves.
-- Works together with the Surge Slash Combo mod through four globals. GS_BRACER_STEP: that mod runs this one first, so both always read
-- the buttons in the same order. GS_BRACER_BUSY: true = hands off, "open" = a bracer move plays, but what follows it is the Surge moveset's.
-- GS_BRACER_OWN: this mod is asking the game for an action. GS_BRACER_BOOST: boosted (True Charged Slash is Destruction, not Rage Slash).
local CONFIG = "gs_bracer.json"
local cfg = { enabled = true, log = false, free_gauge = false, short_boost = false, online = false }
do local s = json.load_file(CONFIG); if s then for k, v in pairs(cfg) do if type(s[k]) == type(v) then cfg[k] = s[k] end end end end
local now = 0
local VERSION = "1.0"
local logf, watch
do
    -- The file stays open and is written in the background of the game's frames: opening and closing it for each line can make a frame late.
    local FLUSH_SECONDS, LATE_FRAME = 2.0, 0.05
    local file, written, last_flush, last_frame = nil, false, 0, nil
    function logf(fmt, ...)
        if not cfg.log then return end
        file = file or io.open("gs_bracer_log.txt", "a"); if not file then return end
        file:write(string.format("%d " .. fmt .. "\n", now, ...)); written = true
    end
    -- once per frame: notes frames that came late, with the share of this mod, and saves the log
    function watch(own_seconds, what)
        local clock = os.clock()
        local gap = last_frame and clock - last_frame or 0; last_frame = clock
        if gap > LATE_FRAME then logf("late frame at %.2f s: %.0f ms, this mod %.0f ms, during %s", clock, gap * 1000, own_seconds * 1000, tostring(what)) end
        if written and clock - last_flush > FLUSH_SECONDS then file:flush(); written, last_flush = false, clock end
    end
    re.on_script_reset(function() if file then file:close(); file = nil end end)
end
logf("--- Great Sword Boost %s loaded %s", VERSION, os.date("%Y-%m-%d %H:%M:%S"))
local function enum(tn, name, fallback)
    local ok, v = pcall(function() return sdk.find_type_definition(tn):get_field(name):get_data(nil) end)
    if ok and type(v) == "number" then return v end
    logf("enum %s.%s not found, using %s", tn, name, tostring(fallback)); return fallback
end
local BANK, PATH = 9511, "gs_bracr/motion/gs_bracr_v15.motbank"
-- our animation numbers = beta animations 040 045 044 080 078 076 075 050 056 053 013 054 055 057 085 016 030 032 020 021 087 081 082 083 086 015, 218 and 017, 000 003 004, 060 061 034
-- and for the upper body alone 030 032 034 and the two sheathed ones, 013 and 007 of the list all weapons share. Then 014 077 084, 010 011,
-- and the beta's versions of this game's own 129 131 137 373 660, and 062
local M = { driver = 300, turnDown = 301, turnUp = 302, charge = 304, full = 305, loop = 308, slash = 309, offset = 310, ret = 311,
    follow = 312, retHit = 313, rs1 = 314, rs2 = 315, rs3 = 316, hitCharge = 317, side = 318, landedCharged = 321, landedStrong = 322, slashHit = 323,
    tackleCharge = 324, wideCharge = 325, charge339 = 326, retCharge = 327, retStrong = 328, wide = 329, wideHit = 330, walkDrawn = 331, walkSheathed = 332, walkStop = 333, guard = 334, guardLoop = 335,
    onUpper = 337, offUpper = 338, failedUpper = 339, sheathedOn = 340, sheathedOff = 341,
    swing = 342, perfectCharge = 343, charge340 = 344, guardCharge = 345, guardSwing = 346,
    guardHit = 347, guardHitFar = 348, clashWon = 350, sheathing = 352, recovery = 354, guardEnd = 363 }
local LEN = { [300] = 299, [301] = 45, [302] = 45, [304] = 146, [305] = 74, [308] = 113, [309] = 326, [310] = 241, [311] = 234,
    [312] = 358, [313] = 100, [314] = 47, [315] = 100, [316] = 61, [317] = 89, [318] = 47, [321] = 86, [322] = 81, [323] = 125,
    [324] = 100, [325] = 107, [326] = 84, [327] = 106, [328] = 70, [329] = 210, [330] = 88, [331] = 198, [332] = 192, [333] = 82, [334] = 50, [335] = 198,
    [337] = 110, [338] = 120, [339] = 130, [340] = 129, [341] = 130, [342] = 40, [343] = 133, [344] = 88, [345] = 83, [346] = 56 }
-- beta gauge: BoostAbilityParam.user.3 and the beta log. Gain is per point of beta motion value.
-- attack is not from a beta file, the notes say how it was estimated. Small monsters pay a tenth, and one boost can be made longer three times.
local G = { max = 600, start = 200, cost = 200, time = 24.0, regen = 4.0, hit = 0.05, hitBoosted = 0.01, raise = 1.2,
    woundGauge = 50, woundTime = 10.0, clashGauge = 20, clashTime = 4.0, extensions = 3, attack = 1.05, smallMonster = 0.1,
    pressDelay = 0.3, onDelay = 0.45, guardDelay = 0.05, interval = 1.25 }       -- L3 + R3 until the motion, the motion until the boost, RB in a guard until the boost, and until the next boost
-- beta cancel frames
local F = { driverTurn = 14, driverSplit = 66, driverJoin = 112, driverB = 131, driverY = 156, driverAny = 162, splitAngle = 45.0,
    strongJoin = 66, retFrom = 66, retTo = 140, rsOut = 27, rsFull = 87, followAny = 142, wideJoin = 33 }
-- The boosted True Charge begins with an animation that depends on the move before it, and the button only counts from frame `out`.
-- From the beta's connection table (wpEX00_00_mct), like the blend lengths.
local CHARGE_ENTRY = {
    default = { id = M.charge, from = 0 }, follow = { id = M.hitCharge, from = 0 }, strong = { id = M.hitCharge, from = 1, blend = 0 },
    offset = { id = M.wideCharge, from = 8 }, ["return"] = { id = M.retCharge, from = 0 },
    cTackle = { id = M.tackleCharge, from = 0 }, cStrongSideSlash = { id = M.wideCharge, from = 0 }, perfect = { id = M.perfectCharge, from = 0 },
    -- the boosted versions of the animations this game begins a True Charge with, by their number
    [327] = { id = M.tackleCharge, from = 0 }, [328] = { id = M.wideCharge, from = 0 }, [339] = { id = M.charge339, from = 0 }, [340] = { id = M.charge340, from = 0 } }
local CHARGE_OUT = { [M.charge] = 123, [M.tackleCharge] = 81, [M.wideCharge] = 91, [M.charge339] = 68, [M.charge340] = 68, [M.retCharge] = 88, [M.perfectCharge] = 28 }
local BLEND, SLASH_BLEND = 10, 15
-- A charge that is boosted while it runs goes on at the same moment of the boosted animation, whose charging part ends at this frame.
local MIDWAY = { last = 120, blend = 20, surgeLoops = { [340] = true, [341] = true } }       -- the Surge mod's charge loops
function MIDWAY.frame(hunter)
    return math.min(hunter:call("get_WeaponHandling"):get_field("_ChargeTimer") * 60, MIDWAY.last)
end
-- { a press is remembered from this frame, and acts from this one }
local BOOST_WINDOW = { d2 = { 162, 162 }, slash = { 120, 165 }, offset = { 88, 88 }, ["return"] = { 49, 49 }, follow = { 126, 126 }, landed = { 0, 0 }, wide = { 130, 130 } }
local DRIVER_WINDOW = { slash = { 120, 165 }, offset = { 60, 88 }, ["return"] = { 10, 49 }, follow = { 112, 142 }, landed = { 0, 0 }, wide = { 100, 130 } }
-- The same for the game's own animations (bank 20), from the beta's versions of them. The draw (1) is missing on purpose, it gives way at once.
local GAME_DRIVER_WINDOW = {
    [60] = { 0, 37 }, [61] = { 15, 28 }, [62] = { 15, 28 }, [63] = { 10, 49 }, [67] = { 0, 20 }, [68] = { 0, 12 }, [93] = { 0, 7 }, [94] = { 0, 29 },
    [95] = { 0, 35 }, [96] = { 5, 37 }, [97] = { 14, 54 }, [98] = { 20, 78 }, [99] = { 0, 32 }, [103] = { 12, 37 }, [104] = { 24, 54 },
    [105] = { 58, 77 }, [122] = { 0, 9 }, [126] = { 0, 20 }, [127] = { 15, 55 }, [128] = { 0, 40 }, [129] = { 0, 24 }, [131] = { 16, 48 },
    [137] = { 51, 78 }, [154] = { 9, 29 }, [161] = { 50, 70 }, [163] = { 50, 70 }, [165] = { 50, 70 }, [166] = { 50, 70 }, [167] = { 49, 70 },
    [168] = { 50, 70 }, [169] = { 50, 70 }, [170] = { 50, 70 }, [213] = { 10, 48 }, [214] = { 44, 70 }, [215] = { 85, 103 }, [216] = { 70, 110 },
    [217] = { 20, 42 }, [218] = { 100, 130 }, [219] = { 34, 56 }, [220] = { 5, 25 }, [237] = { 30, 60 }, [248] = { 80, 167 }, [404] = { 0, 19 },
    [408] = { 0, 22 }, [476] = { 50, 78 }, [479] = { 32, 86 }, [480] = { 32, 58 }, [483] = { 53, 72 }, [484] = { 24, 39 } }
-- moves of this game that only the beta lets go on to an offset charge, or lets do so earlier
local GAME_OFFSET_WINDOW = { [216] = { 80, 110 }, [218] = { 90, 130 }, [219] = { 44, 56 }, [220] = { 15, 25 }, [408] = { 11, 22 }, [512] = { 0, 30 }, [635] = { 10, 30 } }
-- our animations that are the beta's versions of this game's own, with the game's number for them (more are added below)
local GAME_NUMBER = { [M.wide] = 218 }
-- beta motion values by charge level 0-4. woundHit is the game's own late hit on a wound after a charged slash, no other hit has
-- this value. It is not part of the move.
local V = { woundHit = 45, d1 = 60, d2 = 190, slash = { 140, 180, 260, 350, 445 }, slashSmall = 15, smallHit = 12, offset = { 105, 128, 158, 192, 226 }, offsetWeak = { 5, 5, 10, 15, 20 },
    charged = { cVerticalSlash = 253, cStrongVerticalSlash = 270 },      -- level 4 only, levels 1 to 3 are this game's own
    wide = { 112, 134, 162, 200, 240 }, 
    parry = { slash = { 50, 75, 100, 125, 150 }, wide = { 50, 75, 100, 125, 150 }, offset = { 150, 150, 150, 150, 150 }, ["return"] = { 75, 75, 75, 75, 75 } },      -- what a hit adds towards an offset
    ret = { 88, 115, 148, 185, 222 }, follow = { { 30, 30, 40, 50, 51 }, { 50, 50, 60, 72, 74 }, { 190, 190, 200, 213, 215 } } }
-- Beta charge times (s) of levels 1-4, from Wp00GlobalActionParam and Param02. The normal ones are also this game's own for levels 1-3.
-- Param02 shortens them by a rate after the Boost Driver and after a perfect tackle. The two after a landed hit are from the beta log.
local CHARGE = { normal = { 0.80, 1.55, 2.30, 3.05 }, driverRate = 0.57, timedRate = 0.57, tackleRate = 0.55, afterStrong = { 1.25, 1.77, 2.29, 2.82 },
    afterLanded = { 0.80, 1.32, 1.85, 2.37 }, offset = { 0.60, 1.40, 2.00, 2.60 }, ret = { 0.60, 1.40, 2.00, 2.60 },
    -- a charge held this long while boosted lets go by itself, still at full level
    limit = { plain = 4.0, spirit = 5.5, offset = 3.0 }, release = { cCharge = "VERTICALSLASH", cStrongCharge = "STRONGVERTICALSLASH" } }
local QUICK, QUICK_SPEED = 1 / CHARGE.driverRate, 1.25
-- walking offset charge: when letting go of the stick stops it, and when the game's charge loop takes over
local WALK = { [M.walkDrawn] = { stop = { 8, 108 }, done = 116, risingFrom = 30 }, [M.walkSheathed] = { stop = { 8, 99 }, done = 122, risingFrom = 30 }, [M.walkStop] = { done = 30, risingFrom = 25 }, rising = 215 }
local PRESS_MEMORY = 10             -- frames a press may come before the game's own draw
local CHARGE_TOP = 2.4              -- just past level 3, before this game lets an overcharge go by itself
-- The game's charges and the attacks they end in. A charge right after such an attack has landed is faster, with an animation of its own,
-- and then goes on in the game's charge loop (bank 21).
local GAME_CHARGE = { cIdleToCharge = true, cCharge = true, cStrongCharge = true, cSpiritCharge = true }
local LANDED = {
    cVerticalSlash = { charge = "cStrongCharge", id = M.landedCharged, loop = 12, release = "STRONGVERTICALSLASH", hitEnd = 46, join = 63, joinBlend = 20, joinMode = "CrossFade" },
    cStrongVerticalSlash = { charge = "cSpiritCharge", id = M.landedStrong, loop = 14, release = "SPIRITVERTICALSLASH", hitEnd = 55, join = 63, joinBlend = 40, joinMode = "CrossFade" } }
-- The beta goes on from the Return Stroke with the Strong Charge, this game would begin with the plain one again.
local AFTER = { stroke = { charge = "cStrongCharge", id = M.retStrong, loop = 12, release = "STRONGVERTICALSLASH", join = LEN[M.retStrong] - 2, joinBlend = 10, joinMode = "FrontFade" } }
-- Beta: after a perfect guard Y is the Strong Charge and B the Strong Wide Slash. `out` = from here on letting go counts.
AFTER.guard = { charge = "cStrongCharge", id = M.guardCharge, loop = 12, release = "STRONGVERTICALSLASH", out = 59, join = LEN[M.guardCharge] - 2, joinBlend = 10, joinMode = "FrontFade" }
local LOOP_BANK, OFFSET_LOOP = 21, 18
local ATTACK_BANK, GAME_WIDE, SURGE_BANK = 20, 218, 9500     -- the Surge mod lists its own windows in GS_SURGE_DRIVER_WINDOW
local GAME_STRONG_WIDE, GAME_LANDED_OFFSET = 216, 482
local SWING_JOIN = { [M.swing] = { frame = 40, blend = 10 }, [M.guardSwing] = { frame = 36, blend = 6 } }      -- as in the beta's connection table
-- Where an animation starts and how it blends in after a certain other one, from the beta's connection tables. This game only knows
-- its own, where most begin at the start. Each row counts up to the frame `upto` of the animation before. Bank, id and frame of that one
-- are noted once per frame.
local starts = {
    of_game = {
        -- a short animation of the game leads from the offset slash into the Wide Slash. The game plays it only after its own offset slash.
        [214] = { after_ours = { [M.offset] = { { through = { id = 313, last = 32 }, frame = 44, blend = 6 } } } },
        [327] = { after_game = { [480] = { { frame = 10, blend = 12 } } } },
        [341] = { after_ours = {
            [M.slash] = { { upto = 249, frame = 20, blend = 45, curve = "Smooth" }, { frame = 45, blend = 20, mode = "CrossFade", curve = "Smooth" } },
            [M.follow] = { { upto = 230, frame = 0, blend = 20, mode = "CrossFade", curve = "Smooth" }, { upto = 285, frame = 30, blend = 20, mode = "CrossFade", curve = "Smooth" },
                { frame = 50, blend = 20, mode = "CrossFade", curve = "Smooth" } } } },
        [344] = { default = { { frame = 10, blend = 20, mode = "CrossFade" } }, after_game = {
            [216] = { { upto = 140, frame = 20, blend = 30, mode = "CrossFade" }, { upto = 155, frame = 45, blend = 30, mode = "CrossFade" },
                { frame = 65, blend = 30, mode = "CrossFade", curve = "Smooth" } } } },
        [345] = { after_game = { [480] = { { frame = 14, blend = 20, mode = "CrossFade", curve = "Smooth" } } } },
        [476] = { after_ours = { [M.walkDrawn] = { { frame = 10, blend = 10, mode = "CrossFade" } }, [M.walkSheathed] = { { frame = 10, blend = 10, mode = "CrossFade" } } } },
        [482] = { after_ours = {
            [M.offset] = { { frame = 3, blend = 10 } },
            [M.retHit] = { { frame = 95, blend = 5, mode = "CrossFade" } },
            [M.slashHit] = { { frame = 95, blend = 5, mode = "CrossFade" } },
            [M.wideHit] = { { frame = 100, blend = 5, mode = "CrossFade" } } } } },
    of_ours = {
        [M.full] = { after_ours = { [M.wideCharge] = { { frame = 0, blend = 5, curve = "Smooth" } } } },
        [M.wideCharge] = { after_game = { [344] = { { upto = 55, frame = 0, blend = 15, mode = "CrossFade", curve = "Smooth" }, { frame = 0, blend = 20, mode = "CrossFade", curve = "Smooth" } } } },
        [M.slashHit] = { after_ours = { [M.slash] = { { upto = 75, frame = 0, blend = 10 }, { upto = 85, frame = 10, blend = 10 }, { upto = 95, frame = 20, blend = 10 }, { frame = 41, blend = 10 } } } } } }
starts.after_wide_hit = starts.of_game[482].after_ours[M.wideHit][1]
function starts.row(bank, id)
    local entry = (bank == BANK and starts.of_ours or starts.of_game)[id]
    if not entry or not starts.id or starts.bank == SURGE_BANK then return nil end
    local after = starts.bank == BANK and entry.after_ours or starts.bank == ATTACK_BANK and entry.after_game
    for _, row in ipairs(after and after[starts.id] or entry.default or {}) do
        if starts.frame <= (row.upto or math.huge) then return row end
    end
end
local SIDE_FROM_STEP = { frame = 8, blend = 15 }        -- the way into the Leaping Wide Slash out of a step, also from there
local LOST_FRAMES = 10
-- The full charge stance comes this long before the last level, which is the fourth while boosted. This game knows three and takes it earlier.
local STANCE_BEFORE_TOP = 0.36

local KEY_Y, KEY_B = enum("app.PlayerKey.PAD", "ATTACK_00", 0), enum("app.PlayerKey.PAD", "ATTACK_01", 1)
local MODE = { FrontFade = enum("via.motion.InterpolationMode", "FrontFade", 1), CrossFade = enum("via.motion.InterpolationMode", "CrossFade", 2) }
local CURVE = { Linear = enum("via.motion.InterpolationCurve", "Linear", 0), Smooth = enum("via.motion.InterpolationCurve", "Smooth", 1) }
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
local NEUTRAL = { cIdle = true, cMove = true, cMoveStop = true, cIdleTurn = true, cAttackToWalk = true, cAttackToWalkLater = true, cRunStop = true }
local IDX = {}
pcall(function()
    for _, f in ipairs(sdk.find_type_definition("app.Wp00Action.ID"):get_fields()) do
        if f:is_static() then
            local key = f:get_name():gsub("_", ""):upper()
            if IDX[key] == nil then IDX[key] = f:get_data(nil) end
        end
    end
end)
for _, k in ipairs({ "SIDESLASH", "SPIRITCHARGE", "SPIRITVERTICALSLASH", "STRONGVERTICALSLASH", "SPIRITSIDESLASH", "STORNGCHARGE", "PARRYCHARGE", "IDLETOPARRYCHARGE", "PARRYSLASH", "PARRYSLASHHITL", "PENETRATESLASH", "PENETRATESLASHHIGH" }) do
    logf("action %s = %s", k, tostring(IDX[k]))
end

-- br.phase: d1 mid d2 (Boost Driver) | wait entry loop (charge) | slash (Destruction) | offset
--           rswait rscharge return (Offset Return Stroke) | offsethit (Return Stroke or Destruction landed its offset) | follow
--           swingwait swing (Strong Wide Slash after the Return Stroke)
--           side (way into the Leaping Wide Slash) | wide (Leaping Wide Slash) | widehit (it landed its offset)
local br = { status = "idle", gauge = G.start, timer = 0, boosted = false, level = 0, plainLevel = 0, offHeld = 0, dt = 0, lostFrames = 0, shown = {} }
local own, skipRet = false, false
local DRIVER = { d1 = true, mid = true, d2 = true }
local TCS = { cSpiritVerticalSlash = true, cSpiritVerticalSlash2 = true }
local OFFSET = { cParrySlash = true, cParrySlashForward = true }
local PARRY_SUCCESS = enum("app.HunterDef.PARRY_STATE", "SUCCESS", 3)
local DRAW = { cWpOn = true, cWpMoveOn = true }
local CATEGORY = { common = 1, weapon = 2 }          -- of ace.ACTION_ID
local OFFCHARGE = { cParryCharge = true, cIdleToParryCharge = true }
local busy
do
    local OPEN = { slash = true, offset = true, ["return"] = true, offsethit = true, follow = true, side = true, widehit = true }
    -- phases in which the game and the Surge mod keep the buttons
    local UNLOCKED = { wide = true, walk = true }
    function busy(v) if v and UNLOCKED[br.phase] then v = nil end; GS_BRACER_BUSY = v and (OPEN[br.phase or ""] and "open" or true) or nil end
end
local function level_at(t, times) local n = 0; for i = 1, 4 do if t >= times[i] then n = i end end return n end
local function pad_buttons()
    local ok, b = pcall(function()
        local dev = sdk.call_native_func(sdk.get_native_singleton("via.hid.GamePad"), pad_t, "get_MergedDevice")
        return dev and dev:get_Button()
    end)
    return ok and type(b) == "number" and math.floor(b) or 0
end
local res, holder
local attached = {}                 -- by address of the motion component, there is one for every hunter
local function ensure_bank(m)
    if m:call("findMotionBank", BANK) then attached[m:get_address()] = nil; return true end     -- nil: attach again should it ever get lost
    if attached[m:get_address()] then return false end
    attached[m:get_address()] = true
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
-- Asked for many times in one update. `br.known` keeps the answer only until that update ends, because a hunter can be gone after it.
local function layer_of(hunter)
    local known = br.known
    if known and known.layer and known.hunter == hunter then return known.layer, known.object end
    local object = hunter:get_GameObject(); local motion = object and object:call("getComponent(System.Type)", motion_t)
    if not motion or not ensure_bank(motion) then return nil end
    local layer = motion:call("getLayer", 0)
    if known then known.hunter, known.layer, known.object = hunter, layer, object end
    return layer, object
end
-- playback speed of the beta's quick charge; given back to the game as soon as another animation starts
local function set_speed(layer, v)
    if not layer or br.speedErr or not v and not br.speedSet then return end
    local ok, err = pcall(function() layer:call("set_Speed", v or 1.0) end)
    br.speedSet = ok and v ~= nil or nil
    if not ok then br.speedErr = true; logf("playback speed not settable: %s", tostring(err)) end
end
local function play(layer, bank, id, frame, blend, mode, curve)
    layer:call(CHANGE, bank, id, frame + 0.0, blend + 0.0, MODE[mode or "FrontFade"], CURVE[curve or "Linear"])
end
-- One number for the other players' copies of the mod: mark, version, clip, start frame, quick.
local online = {}
do
    local MARK, SURGE_MARK, VERSION, FIRST_CLIP = 0xB5, 0x5E, 1, 255
    local SEND = "sendPacket_ActionInternalSync(System.Boolean, System.UInt32)"
    -- Some actions of the game (idle, guard, tackle) read this number themselves. These were checked and do not.
    local CARRIERS = {}
    for _, name in ipairs({ "cSideSlash", "cSpiritSideSlash", "cSpiritCharge", "cSpiritVerticalSlash", "cSpiritVerticalSlash2", "cIdleToParryCharge", "cParryCharge",
        "cParrySlash", "cParrySlashForward", "cParrySlashHitL", "cCloseSlash", "cCharge", "cStrongCharge", "cStrongSideSlash" }) do CARRIERS["app.Wp00Action." .. name] = true end
    local waiting
    local function send_waiting()
        local player = sdk.get_managed_singleton("app.PlayerManager"):call("getMasterPlayer")
        local action = player:call("get_Character"):call("get_BaseActionController"):call("get_CurrentAction")
        if not action or not CARRIERS[action:get_type_definition():get_full_name()] then return end
        local network = player:call("get_Entity"):call("get_MasterControllerEntity"):call("get_Network")
        network:call(SEND, true, MARK << 24 | VERSION << 16 | waiting)
    end
    function online.send(id, frame, quick)
        if cfg.online then waiting = (id - FIRST_CLIP) << 8 | math.floor(frame / 2) << 1 | (quick and 1 or 0) end
    end
    function online.cancel() waiting = nil end
    -- The game adds the action that runs at this moment, so it goes out once the action has really changed.
    re.on_pre_application_entry("LateUpdateBehavior", function()
        if not waiting or online.err then return end
        local ok, err = pcall(send_waiting); waiting = nil
        if not ok then online.err = tostring(err); logf("ERROR online, sending switched off: %s", online.err) end
    end)
    function online.is_ours(value) return value >> 16 == MARK << 8 | VERSION end
    function online.is_surge(value) return value >> 24 == SURGE_MARK end
    function online.unpack(value) return (value >> 8 & 0xFF) + FIRST_CLIP, (value >> 1 & 0x7F) * 2, value & 1 == 1 end
end
local function start(layer, id, frame, interp, again, mode, curve)
    br.id, br.frame = id, frame
    if not again then online.send(id, frame, br.speed) end
    play(layer, BANK, id, frame, interp, mode, curve)
    set_speed(layer, br.speed)
end
-- one of ours, where the beta begins it after the animation before
function starts.begin(layer, id, frame, blend)
    local row = starts.row(BANK, id)
    if row then start(layer, id, row.frame, row.blend, false, row.mode, row.curve) else start(layer, id, frame, blend) end
end
-- bank and number of the running animation. The beta's versions of the game's own animations count as those.
local function running_clip(layer)
    local bank, id = layer:call("get_MotionBankID"), layer:call("get_MotionID")
    if bank == BANK and GAME_NUMBER[id] then return ATTACK_BANK, GAME_NUMBER[id] end
    return bank, id
end
-- keeps our animation running; when the game has put its own one on (charge level-up, action start) ours goes back on
local function keep(layer, ahead)
    if layer:call("get_MotionBankID") == BANK and layer:call("get_MotionID") == br.id then
        br.frame = layer:call("get_Frame"); if br.speed then set_speed(layer, br.speed) end
    else start(layer, br.id, math.min(br.frame + (ahead or 1), LEN[br.id] - 1), 0, true) end
    return br.frame
end
local function request_action(hunter, index, what, category)
    if not index then logf("%s: action not in this game version", what); return false end
    for i, sig in ipairs(REQUESTS) do
        own, GS_BRACER_OWN = true, true
        local ok, r = pcall(function()
            local id = ValueType.new(action_id_t)
            id:set_field("_Category", category or CATEGORY.weapon); id:set_field("_Index", index)
            return hunter:call(sig, LAYER_BASE, id, false)
        end)
        own, GS_BRACER_OWN = false, nil
        logf("%s request %d: ok=%s result=%s", what, i, tostring(ok), tostring(r))
        if ok and r == true then return true end
    end
    return false
end

---------------------------------------------------------------- turning (Boost Driver)
local function wrap(a) while a > math.pi do a = a - 2 * math.pi end while a < -math.pi do a = a + 2 * math.pi end return a end
local function facing(obj) local f = obj:get_Transform():call("get_AxisZ"); return math.atan(f.x, f.z) end
local function stick_yaw(controller)
    local ok, d = pcall(function() return controller:get_field("_InputWorldDir") end)
    if not ok or not d or d.x * d.x + d.z * d.z <= 0.04 then return nil end
    return math.atan(d.x, d.z)
end
local function turn_to(hunter, yaw)
    if br.turnErr then return end
    local ok, err = pcall(function() hunter:call(TURN, Vector3f.new(math.sin(yaw), 0, math.cos(yaw)), 180.0); br.turned = true end)
    if not ok then br.turnErr = true; logf("turning failed: %s", tostring(err)) end
end
local function end_turn(hunter)
    br.aim = nil
    if br.turned then br.turned = false; pcall(function() hunter:call("disableActionTurnDirection") end) end
end
-- beta: the angle left to turn shrinks with (1 - progress)^3
local function ease_turn(hunter, progress)
    local a = br.aim; if not a then return end
    local left = (1 - math.max(0, math.min(1, progress))) ^ 3
    turn_to(hunter, a.from + a.delta * (1 - left))
end

local function finish(hunter, why)
    logf("ended: %s (phase %s, frame %.0f)", why, tostring(br.phase), br.frame or 0)
    end_turn(hunter); online.cancel()
    if br.speedSet then pcall(function() set_speed((layer_of(hunter)), nil) end) end
    br.phase, br.lock, br.asked, br.relOff, br.yOff, br.from = nil, nil, nil, nil, nil, nil
    br.speed, br.id, br.buf = nil, nil, nil
    br.status = "idle (" .. why .. ")"; busy(false)
end
local function enter(phase, status)
    br.phase, br.t0, br.status, br.asked, br.relOff, br.buf = phase, now, status, nil, nil, nil
    busy(true); logf("%s (gauge %.0f, boost %.1f s)", status, br.gauge, br.timer)
end

---------------------------------------------------------------- sounds: the beta's two banks and its lists of what they play, loaded for this hunter only
-- The animations start theirs through their own sound tracks. Here are only those that the beta starts from code.
local snd = {}
local sound, hum_off, sound_t
do
    local SND_LOAD, SND_UNLOAD = "requestDynamicLoad(soundlib.SoundContainableUserData)", "requestDynamicUnload(soundlib.SoundContainableUserData)"
    local BANK_LIST = { class = "soundlib.SoundBankListData", items = "_BankList" }
    local TRIGGER_LIST = { class = "soundlib.SoundTriggerInfoListData", items = "_TriggerInfoList" }
    local SOUND_FILES = {
        { kind = BANK_LIST, file = "gs_bracr/sound/gs_bracr_wp_v1.user", bank = "sound/wwise/gs_bracr_wp_v1.sbnk" },
        { kind = BANK_LIST, file = "gs_bracr/sound/gs_bracr_br_v1.user", bank = "sound/wwise/gs_bracr_br_v1.sbnk" },
        { kind = TRIGGER_LIST, file = "gs_bracr/sound/gs_bracr_wp_triggers.user" },
        { kind = TRIGGER_LIST, file = "gs_bracr/sound/gs_bracr_br_triggers.user" } }
    -- trigger numbers of the beta's lists
    local SOUND = { level4 = 255570385, boostOn = 2101543221, boostOff = 2069489993, arm = 2210627607, noGauge = 1025126091,
        hum = 1967292974, hum2 = 124797141, humStop = 1201306593, guard = 4216259119, blast = 1279173042 }
    local function path_is(b, want) local p = b and b:call("get_ResourcePath"); return type(p) == "string" and p:lower():gsub("\\", "/") == want end
    function snd.reset()
        for _, f in ipairs(SOUND_FILES) do
            if f.asked and snd.box then pcall(snd.box.call, snd.box, SND_UNLOAD, f.data) end
            f.asked = nil
        end
        snd.box, snd.ready, snd.since, snd.next, snd.checked = nil, nil, nil, nil, nil
    end
    function snd.fail(err) snd.err = tostring(err); logf("ERROR in the sounds, switched off: %s", snd.err); pcall(snd.reset) end
    -- A list file is filled a moment after it is created.
    local function snd_filled(f)
        local items = f.data:get_field(f.kind.items)
        return items and items:call("get_Length") > 0 and (not f.bank or path_is(items:get_element(0), f.bank))
    end
    local function snd_bank_loaded(box, bank)
        local loaded = box:call("get_BankResourceList")
        for i = 0, (loaded and loaded:call("get_Count") or 0) - 1 do if path_is(loaded:call("get_Item", i), bank) then return true end end
        return false
    end
    local function snd_load(box)
        local ready = true
        for _, f in ipairs(SOUND_FILES) do
            f.data = f.data or assert(sdk.create_userdata(f.kind.class, f.file), "missing " .. f.file):add_ref()
            if not f.asked and snd_filled(f) then box:call(SND_LOAD, f.data); f.asked = true end
            ready = ready and f.asked and (not f.bank or snd_bank_loaded(box, f.bank))
        end
        return ready
    end
    -- Without its lists in the hunter's container the sound tracks of the animations stay silent, so the log says whether they are there.
    local function snd_check_lists(box)
        local lists, found = box:call("get_AllTriggerInfoListData"), 0
        for i = 0, (lists and lists:call("get_Count") or 0) - 1 do
            for _, f in ipairs(SOUND_FILES) do if f.kind == TRIGGER_LIST and lists:call("get_Item", i):get_address() == f.data:get_address() then found = found + 1 end end
        end
        logf("sound lists in the hunter's container: %d of 2", found)
    end
    function snd.prepare(hunter)
        if snd.err then return end
        local t = os.clock(); if t < (snd.next or 0) then return end
        snd.next = t + (snd.ready and 2.0 or 0.1)
        sound_t = sound_t or sdk.typeof("soundlib.SoundContainer")
        local object = hunter:get_GameObject(); local box = object and object:call("getComponent(System.Type)", sound_t); if not box then return end
        if snd.box and snd.box:get_address() ~= box:get_address() then snd.reset() end
        snd.box, snd.since = box, snd.since or t
        if snd.ready then
            if not snd.checked then snd.checked = true; snd_check_lists(box) end
            return
        end
        snd.ready = snd_load(box)
        if snd.ready then snd.next = t + 2.0; logf("sound banks ready after %.1f s", t - snd.since)
        elseif not snd.late and t - snd.since > 10 then snd.late = true; logf("sound banks still missing after 10 s") end
    end
    function sound(name)
        if snd.err then return end
        if not snd.ready then logf("sound %s skipped: banks not loaded yet", name); return end
        local ok, err = pcall(snd.box.call, snd.box, "trigger(System.UInt32)", SOUND[name])
        if not ok then snd.fail(err) end
    end
    function hum_off()
        if br.hum and br.hum ~= "silent" then sound("humStop") end
        br.hum = nil
    end
end

---------------------------------------------------------------- effects: the flames during the moves and the blasts are in the animations (effect list section 14).
-- The script starts only what the beta also starts from code, as entries of the same list.
local fx = { live = {} }
local FX = { boosting = 2, flash = 3, aura = 4, timedBlast = 21 }
local quat_t = sdk.find_type_definition("via.Quaternion")
local function fx_current(row) return row.box:get_field("SerialNo") == row.serial end
local function fx_end(row, kill)            -- containers are pooled by the game: only touch one that is still ours
    pcall(function() if fx_current(row) then row.box:call(kill and "killAll()" or "finishAll()") end end)
end
local function fx_stop(kind) local row = fx.live[kind]; fx.live[kind] = nil; if row then fx_end(row) end end
local function fx_reset()
    for _, row in pairs(fx.live) do fx_end(row, true) end
    fx.live, br.shown = {}, {}
end
local function fx_fail(err) fx.err = tostring(err); logf("ERROR in the effects, switched off: %s", fx.err); pcall(fx_reset) end

-- one entry of the weapon's effect list, as the animations start them. Section 14 holds the beta's bracer effects, 13 those of charge level 4.
do
    local BRACER_SECTION, WEAPON_LIST_ID = 14, 0
    local LIST_EFFECT = "requestEffect(via.effect.script.EffectID, via.vec3, via.Quaternion, via.GameObject, System.String, via.effect.script.EffectManager.WwiseTriggerInfo)"
    local ARM = "L_ForearmTwist_HJ_02"
    local JOINT, ON_WEAPON, ON_BLADE = { [1] = ARM, [2] = ARM, [3] = ARM, [4] = "Spine_2", [21] = ARM }, "root", "VFX_Attack"
    function fx.from_list(hunter, number, section)
        local effects = hunter:get_field("_HunterEffect"):get_field("_OEM2")
        local list = effects:call("getExternalDataContainerIndexFromId(System.Int32)", WEAPON_LIST_ID)
        local id = sdk.create_instance("via.effect.script.EffectID"):add_ref()
        -- without the list's number the game finds no effect
        id:call(".ctor(System.Int32, System.UInt32, System.UInt32)", list, section or BRACER_SECTION, number)
        -- a request without a joint's name puts the effect at the hunter's feet
        local arm = not section and JOINT[number]
        local owner = arm and hunter or hunter:get_Weapon()
        local upright = ValueType.new(quat_t)
        upright:set_field("x", 0.0); upright:set_field("y", 0.0); upright:set_field("z", 0.0); upright:set_field("w", 1.0)
        return effects:call(LIST_EFFECT, id, Vector3f.new(0, 0, 0), upright, owner:get_GameObject(), arm or section and ON_BLADE or ON_WEAPON, nil)
    end
end
local function fx_play(hunter, kind)
    local box = fx.from_list(hunter, FX[kind]); if not box then return false end
    box = box:add_ref(); fx.live[kind] = { box = box, serial = box:get_field("SerialNo") }
    return true
end
-- true = done (or effects are off), false = not possible yet
local function fx_try(hunter, kind)
    if fx.err then return true end
    local ok, r = pcall(fx_play, hunter, kind)
    if not ok then fx_fail(r); return true end
    return r
end
local present, present_off
do
    -- when the bracer hums: the frames of the beta's flame tracks
    local RANGES = { [300] = { 25, 130 }, [301] = { 0, 45 }, [302] = { 0, 45 }, [304] = { 110, 146 }, [305] = { 0, 74 }, [308] = { 0, 113 }, [309] = { 0, 71 },
        [310] = { 26, 65 }, [311] = { 0, 55 }, [312] = { 21, 110 }, [314] = { 0, 47 }, [315] = { 0, 100 }, [316] = { 0, 61 }, [317] = { 52, 89 },
        [324] = { 66, 100 }, [325] = { 74, 107 }, [326] = { 52, 84 }, [327] = { 73, 106 }, [343] = { 0, 133 }, [344] = { 52, 88 } }
    -- the bracer's hum: which of its sounds starts depends on the moment it lights up (the beta's sound junctions)
    local function hum_sound(id, f)
        if id == 300 and f <= 94 then return nil end
        if id == 312 and f >= 81 or id == 309 and f >= 45 and f <= 115 then return "hum2" end
        return "hum"
    end
    do
        -- The beta's bracer effects in the game's own animations (bank 20) while boosted: the flame from frame to frame, the blast at a frame
        -- with its entry in the effect list. 133, 136 and 353 are loops. The two charged slashes only blast at charge level 4, and the sword with them.
        local GAME_FLAME = { [132] = { 10, 115 }, [133] = { 0, 240 }, [135] = { 0, 50 }, [136] = { 0, 180 }, [137] = { 0, 30 }, [138] = { 0, 124 },
            [210] = { 0, 55 }, [352] = { 0, 60 }, [353] = { 0, 60 }, [402] = { 0, 97 } }
        local GAME_BLAST = { [137] = { 33, 22 }, [213] = { 35, 19, level4 = true }, [237] = { 42, 20, level4 = true }, [352] = { 14, 22 }, [402] = { 14, 22 } }
        local LEVEL4_SECTION, LEVEL4_BURST, LEVEL4_FRAMES = 13, 5, { [213] = { 30, 40 }, [237] = { 35, 50 } }
        -- Charging: the flame burns in the charge loops (bank 21) and in the clips around them, with the effect's OptionA except for the offset charge.
        local OFFSET_FLAME, CHARGE_FLAME = { [474] = true, [475] = true }, { [221] = true, [478] = true }
        for _, range in ipairs({ { 227, 232 }, { 238, 243 }, { 249, 254 }, { 520, 527 } }) do for id = range[1], range[2] do CHARGE_FLAME[id] = true end end
        local FLAME = 1
        local running = {}
        -- Beta: a boosted guard burns from its start. Neither a perfect guard nor a Power Clash interrupts a flame.
        local OPTION = { option = "OptionA", guard = "IsGuard" }
        local KEEPS_FLAME = { cGuardReaction_Tech = true, cGuardReaction_Block = true }
        local function game_flame(short, bank, id, frame)
            if short == "cGuard" then return "guard" end
            if KEEPS_FLAME[short] and running.look then return running.look end
            if OFFCHARGE[short] then return (bank == LOOP_BANK or bank == ATTACK_BANK and OFFSET_FLAME[id]) and "plain" end
            if GAME_CHARGE[short] then return (bank == LOOP_BANK or bank == SURGE_BANK and MIDWAY.surgeLoops[id] or bank == ATTACK_BANK and CHARGE_FLAME[id]) and "option" end
            local range = bank == ATTACK_BANK and GAME_FLAME[id]
            return range and frame >= range[1] and frame <= range[2] and "plain"
        end
        function fx.stop_flame()
            if running.row then fx_end(running.row) end
            running.row, running.look = nil, nil
        end
        local function passed(at, frame) return at and running.frame < at and frame >= at end
        -- This effect burns until it is ended, so it has to be ended whatever comes after the swing.
        local function level4_burst(hunter, id, frame)
            local frames = LEVEL4_FRAMES[id]
            if fx.live.burst and not (frames and frame >= frames[1] and frame <= frames[2]) then fx_stop("burst") end
            if not frames or br.plainLevel ~= 4 or not passed(frames[1], frame) then return end
            fx_stop("burst")
            local box = fx.from_list(hunter, LEVEL4_BURST, LEVEL4_SECTION); if not box then return end
            box = box:add_ref(); fx.live.burst = { box = box, serial = box:get_field("SerialNo") }
        end
        -- Returns which flame burns, nil without one.
        local function show_game_effects(hunter)
            local layer = br.boosted and (not br.phase or br.phase == "walk") and layer_of(hunter)
            if not layer then fx.stop_flame(); fx_stop("burst"); running.id = nil; return nil end
            local bank, id = running_clip(layer)
            local frame = layer:call("get_Frame")
            local look = br.phase == "walk" and br.id == M.walkSheathed and "plain" or game_flame(br.short or "", bank, id, frame)
            if running.id ~= id or frame < running.frame then running.id, running.frame = id, frame end
            local blast = bank == ATTACK_BANK and GAME_BLAST[id]
            if blast and (br.plainLevel == 4 or not blast.level4) and passed(blast[1], frame) then sound("blast"); fx.from_list(hunter, blast[2]) end
            level4_burst(hunter, bank == ATTACK_BANK and id, frame)
            running.frame = frame
            if not look then fx.stop_flame()
            elseif not running.look then         -- a burning flame goes on into the next move, as in the beta
                local box = fx.from_list(hunter, FLAME)
                if box then
                    box = box:add_ref(); running.row = { box = box, serial = box:get_field("SerialNo") }
                    if OPTION[look] then box:call("setExternParameter(System.String, System.Boolean)", OPTION[look], true) end
                end
                running.look = look
            end
            return running.look
        end
        -- The beta's bracer flashes once when a charge reaches the moment for a timed boost, if the gauge can pay for one.
        local TIMING_START = { [474] = 25 }
        local function timing_open(hunter)
            local short = br.short or ""
            if br.phase or not (OFFCHARGE[short] or GAME_CHARGE[short]) then return false end
            local layer = layer_of(hunter); if not layer then return false end
            local bank, id = running_clip(layer)
            return game_flame(short, bank, id, 0) and (bank ~= ATTACK_BANK or layer:call("get_Frame") >= (TIMING_START[id] or 0)) or false
        end
        function fx.timing(hunter)
            local open = timing_open(hunter)
            if open and not fx.open and not br.boosted and (cfg.free_gauge or br.gauge >= G.cost) then fx_try(hunter, "flash") end
            if fx.live.flash and (br.boosted or not open) then fx_stop("flash") end
            fx.open = open
        end
        function fx.of_moves(hunter)
            if fx.movesErr then return false end
            local ok, look = pcall(show_game_effects, hunter)
            if not ok then fx.movesErr = tostring(look); pcall(fx.stop_flame); logf("ERROR in the effects of the ordinary moves, switched off: %s", fx.movesErr) end
            return ok and look
        end
    end
    -- Sounds the beta plays in three of the game's own animations (bank 20) and this game's version of them leaves out.
    -- The game still has them in its lists: the great sword's in the weapon's container, the armour's in the hunter's.
    local WEAPON_CONTAINER = 3080540548 -- the target the beta's animation tracks name
    local GAME_SOUND = { [248] = { { 157, 1722898954, "hunter" }, { 268, 4223591458, "weapon" } },
        [480] = { { 27, 370309340, "weapon" } }, [482] = { { 20, 370309340, "weapon" } } }
    local heard = {}
    local function play_listed(hunter, id, from)
        local container = hunter:get_GameObject():call("getComponent(System.Type)", sound_t)
        if from == "weapon" then container = container:call("getRegisteredContainerById(System.UInt32)", WEAPON_CONTAINER) end
        container:call("trigger(System.UInt32)", id)
    end
    local function play_game_sounds(hunter)
        local layer = layer_of(hunter); if not layer then return end
        local bank, id = running_clip(layer); local sounds = bank == ATTACK_BANK and GAME_SOUND[id]
        if not sounds then heard.id = nil; return end
        local frame = layer:call("get_Frame")
        if heard.id ~= id or frame < heard.frame then heard.id, heard.frame = id, frame end
        for _, s in ipairs(sounds) do if heard.frame < s[1] and frame >= s[1] then play_listed(hunter, s[2], s[3]) end end
        heard.frame = frame
    end
    function snd.of_moves(hunter)
        if snd.movesErr or not snd.ready then return end
        local ok, err = pcall(play_game_sounds, hunter)
        if not ok then snd.movesErr = tostring(err); logf("ERROR in the sounds of the ordinary moves, switched off: %s", snd.movesErr) end
    end
    -- beta: the red outline of charge level 4 lasts from reaching the level until the hit is over
    local AURA = { slash = 110, offset = 65, ["return"] = 55, wide = 65 }
    local function aura_wanted(f)
        local p = br.phase
        if OFFCHARGE[br.short or ""] then return (br.boosted or p == "rscharge") and br.offHeld >= (p == "rscharge" and CHARGE.ret or CHARGE.offset)[4] end
        if br.plainLevel == 4 then return true end
        if br.level ~= 4 then return false end
        return p == "entry" or p == "loop" or (AURA[p or ""] or -1) >= f and br.id ~= nil
    end
    local function hold(hunter, kind, want)
        if want then if not br.shown[kind] and fx_try(hunter, kind) then br.shown[kind] = true end
        elseif br.shown[kind] then fx_stop(kind); br.shown[kind] = nil end
    end
    function present(hunter)
        local addr = hunter:get_address()
        if fx.owner ~= addr then if fx.owner then fx_reset() end fx.owner = addr end
        fx.timing(hunter)
        snd.of_moves(hunter)
        if not br.phase and not br.boosted and not br.hum and not next(br.shown) and not fx.live.boosting and not fx.live.burst and not br.aura and not OFFCHARGE[br.short or ""] then return end
        local id, f = br.id, br.frame or 0
        if not br.phase or br.phase == "wait" or br.phase == "rswait" then id = nil end
        local r = id and RANGES[id]; local burn = r ~= nil and f >= r[1] and f <= r[2]
        local look = fx.of_moves(hunter)
        burn = burn or look
        local aura = aura_wanted(f)
        if aura and not br.aura then local h = hunter:call("get_WeaponHandling"); br.aura = h and h:get_address() or true; sound("level4"); logf("level 4 aura on")
        elseif br.aura and not aura then br.aura = nil; logf("level 4 aura off, the game's own aura was held back %d times", br.auraHeld or 0); br.auraHeld = nil end
        hold(hunter, "aura", aura)
        -- Between two charge animations the hum goes on without a break. A boosted guard has its own sound.
        local guarding = look == "guard"
        if br.hum and (not burn or guarding ~= (br.hum == "guard")) then hum_off() end
        if burn and not br.hum then br.hum = guarding and "guard" or hum_sound(id, f) or "silent"; if br.hum ~= "silent" then sound(br.hum) end end
        local glow = fx.live.boosting
        if glow then local ok, alive = pcall(fx_current, glow); if not ok or not alive then fx.live.boosting, glow = nil, nil end end
        if br.boosted and not glow then fx_try(hunter, "boosting") elseif glow and not br.boosted then fx_stop("boosting") end
    end
    function present_off()
        fx.stop_flame(); fx_reset(); br.aura = nil; hum_off()
    end
end
---------------------------------------------------------------- gauge
local function can_pay() return cfg.free_gauge or br.gauge >= G.cost end
local hud = { flash = function() end }          -- filled in by the gauge part below
local function spend() if not cfg.free_gauge then br.gauge = br.gauge - G.cost; hud.flash("State_Consume", "CONSUME") end end
-- what a destroyed wound and a won Power Clash pay
local function earn(gauge, seconds)
    br.gauge = math.min(G.max, br.gauge + gauge); hud.flash("State_GaugeHeal", "HEAL")
    if br.boosted and br.extended < G.extensions then
        br.extended = br.extended + 1
        br.timer = br.timer + seconds; br.limit = br.timer; hud.flash("State_TimerHeal", "HEAL")
    end
end
local function boost_on()
    sound("boostOn")         -- beta: also when a boost is already running
    br.extended = 0
    br.boosted, br.timer, br.limit, br.onAt, br.readyAt = true, G.time, G.time, nil, os.clock() + G.interval; GS_BRACER_BOOST = true; logf("boost on (gauge %.0f)", br.gauge)
end
local function boost_off(why)
    br.onAt = nil
    if br.boosted then br.boosted, br.timer = false, 0; GS_BRACER_BOOST = nil; sound("boostOff"); logf("boost off: %s", why) end
end
-- beta: the timer stands still during the Boost Driver, a landed offset up to the end of its follow-up, a Power Clash, and focus strikes that hit
local function timer_held()
    local p, s = br.phase, br.short or ""
    return DRIVER[p or ""] or p == "follow" or s == "cParrySlashHitL" or s == "cCloseMove" or s == "cGuardReaction_Block" or s == "cBlockFinish" or s:find("^cPenetrateSlash.*Hit") ~= nil
end
-- returns true when the boost has just run out
local gauge_step
do
    local function game_paused()
        local ok, v = pcall(function() return sdk.get_managed_singleton("app.PlayerManager"):get_field("_IsCurrentFramePause") end)
        return ok and v == true
    end
    local lastClock
    function gauge_step(hunter)
        local t = os.clock(); local dt = lastClock and math.min(math.max(t - lastClock, 0), 0.1) or 0; lastClock = t
        br.seen, br.dt = t, 0
        if game_paused() then if br.onAt then br.onAt = br.onAt + dt end return end
        br.dt = dt
        local addr = hunter:get_address()
        if br.hunterAddr ~= addr then br.hunterAddr, br.gauge = addr, G.start; boost_off("new area") end
        if br.onAt and t >= br.onAt then
            fx_stop("boosting")         -- beta: every paid press lights the arm again, the burst is the start of the flame
            if fx.open and not br.boosted then
                fx_try(hunter, "timedBlast")
                if br.clock then br.clock.gain = 1 / CHARGE.timedRate end        -- beta: the rest of this charge goes faster
            end
            br.guardOpens, br.guardBoost = br.guardBoost, nil; spend(); boost_on()
        end
        if br.boosted then
            if not timer_held() then br.timer = math.max(0, br.timer - dt) end
            if br.timer <= 0 and not br.phase and not br.onAt then boost_off("time"); return true end       -- beta: a move that is running finishes boosted
        else br.gauge = math.min(G.max, br.gauge + G.regen * dt) end
    end
end
---------------------------------------------------------------- charging
-- The game's own charge runs underneath (levels 1-3, flashes, hit shapes). It is sped up where the beta charges faster, and held
-- just past level 3 while boosted: the beta's level 4 comes later than the moment this game would let an overcharge go by itself.
local function charge_tick(hunter, extra, top)
    if br.chargeErr or br.dt <= 0 then return end
    local ok, err = pcall(function()
        local h = hunter:call("get_WeaponHandling"); local t = h and h:get_field("_ChargeTimer")
        if type(t) ~= "number" or t <= 0 then return end
        local want = math.min(t + extra * br.dt, top)
        if want ~= t then h:set_field("_ChargeTimer", want) end
    end)
    if not ok then br.chargeErr = true; logf("charge timer not reachable: %s", tostring(err)) end
end
-- The game's charge clock is set so that its levels, with their flashes, sounds and hit shapes, come at the beta's times.
-- `held` counts in the game's own steps, so a skill that speeds up charging still does.
local function game_clock(held, times)
    local fromTime, fromGame = 0, 0
    for level, time in ipairs(times) do
        local game = CHARGE.normal[level]
        if held < time then return fromGame + (held - fromTime) / (time - fromTime) * (game - fromGame) end
        fromTime, fromGame = time, game
    end
    return fromGame + held - fromTime
end
local function clock_start(times, rate)
    if rate then times = { times[1] * rate, times[2] * rate, times[3] * rate, times[4] * rate } end
    br.clock = { times = times, held = 0, seconds = 0, gain = 1 }
end
local function clock_tick(hunter, top)
    local clock = br.clock; clock.seconds = clock.seconds + br.dt
    if br.chargeErr then return clock.held end
    local ok, err = pcall(function()
        local handling = hunter:call("get_WeaponHandling")
        local timer = handling:get_field("_ChargeTimer")
        if not clock.last or timer < clock.last - 0.01 then clock.held = timer           -- just begun, or started anew by the game
        else clock.held = clock.held + math.max(0, timer - clock.last) * clock.gain end
        local wanted = math.min(game_clock(clock.held, clock.times), top)
        if timer > 0 and wanted > 0 and math.abs(wanted - timer) > 0.0001 then handling:set_field("_ChargeTimer", wanted); timer = wanted end
        clock.last = timer
    end)
    if not ok then br.chargeErr = true; logf("ERROR charge timer not reachable: %s", tostring(err)) end
    return clock.held
end
-- beta: the button only counts once the charge animation allows it (CHARGE_OUT, 085 not at all, then always).
-- A charge that was already in its loop when the boost came on can be let go at any time.
local function gate_open() return br.free or br.id == M.full or br.id == M.loop or br.frame >= (CHARGE_OUT[br.id] or math.huge) end

---------------------------------------------------------------- moves
-- "now", "later" (the press is remembered) or nil, for a press during one of the game's own animations
local function game_window(hunter, list)
    local layer = layer_of(hunter)
    if not layer then return nil end
    local bank, id = running_clip(layer)
    local window = bank == ATTACK_BANK and list[id]
        or bank == SURGE_BANK and list == GAME_DRIVER_WINDOW and GS_SURGE_DRIVER_WINDOW and GS_SURGE_DRIVER_WINDOW[id]
    if not window then return list == GAME_DRIVER_WINDOW and "now" or nil end
    local frame = layer:call("get_Frame")
    if frame < window[1] then return nil end
    return frame >= window[2] and "now" or "later"
end
local guard = {}                    -- filled in below
local function start_driver(hunter, name)
    guard.take_back_boost()
    if not can_pay() then logf("Boost Driver: not enough gauge (%.0f)", br.gauge); br.status = "not enough gauge"; return false end
    local before = br.phase
    GS_BRACER_BUSY = true
    if not request_action(hunter, IDX.SIDESLASH, "Boost Driver") and name ~= "cSideSlash" then      -- already on that action (a Surge slash): it carries the move as it is
        logf("carrier refused from %s", name); busy(before ~= nil); return false
    end
    if br.speedSet then pcall(function() set_speed((layer_of(hunter)), nil) end) end
    spend(); boost_on(); enter("d1", "Boosted Leaping Slash"); br.keepSword, br.askedAgain = true, nil
    br.id, br.frame, br.lock, br.started, br.bPress, br.speed, br.aim = M.driver, 0, true, false, nil, nil, nil
    return true
end
local function ask_charge(hunter)
    if br.asked then return end
    br.asked = true
    if request_action(hunter, IDX.SPIRITCHARGE, "Destruction charge") then
        end_turn(hunter); br.from, br.phase, br.t0, br.lock = br.phase or "d2", "wait", now, nil; busy(true)
    end
end
local function ask_offset(hunter, returnStroke)
    if br.asked then return end
    br.asked = true
    local quick = br.phase == "d2" or br.quick
    -- After the Boosted Leaping Slash and the Follow-up Cross Slash the beta starts this charge with the same animation as from a standing start,
    -- which here belongs to the idle version.
    local charge = (quick or br.phase == "follow") and IDX.IDLETOPARRYCHARGE or IDX.PARRYCHARGE
    if not request_action(hunter, charge, returnStroke and "Return Stroke charge" or "offset charge") then return end
    if returnStroke then br.phase, br.t0 = "rswait", now; busy(true) else finish(hunter, "offset charge") end
    br.offNext = quick
end
-- charge and release: the game's own True Charge / True Charged Slash, only their animations are replaced
local function charge_step(controller, hunter, short, fromHook)
    local layer = layer_of(hunter); if not layer then return end
    if short == "cSpiritCharge" then
        if br.phase == "wait" then
            br.phase, br.yOff, br.level, br.speed = "entry", nil, 0, nil
            clock_start(br.from == "strong" and CHARGE.afterStrong or CHARGE.normal, br.from == "d2" and CHARGE.driverRate or br.from == "perfect" and CHARGE.tackleRate)
            if br.from == "d2" or br.from == "perfect" then br.speed = QUICK_SPEED end
            local bank, clip = layer:call("get_MotionBankID"), layer:call("get_MotionID")
            local game = bank == ATTACK_BANK and clip or 0
            br.free = br.from == "midway" and (bank == LOOP_BANK or bank == SURGE_BANK and MIDWAY.surgeLoops[clip])
            if br.from == "midway" then
                start(layer, M.charge, MIDWAY.frame(hunter), MIDWAY.blend, false, "CrossFade")
                logf("boosted during the charge: goes on at frame %.0f", br.frame); return
            end
            local entry = CHARGE_ENTRY[br.from] or CHARGE_ENTRY[br.prevShort] or CHARGE_ENTRY[game] or CHARGE_ENTRY.default
            starts.begin(layer, entry.id, entry.from, entry.blend or BLEND)
            logf("charge from %s: animation %d for the game's %d", tostring(br.from or "stance"), br.id, game); return
        end
        local f = keep(layer, 1)
        if fromHook then return end
        local held = clock_tick(hunter, CHARGE_TOP)
        if br.id == M.hitCharge and br.from == "strong" and f >= F.strongJoin then start(layer, M.full, 0, BLEND)
        elseif f >= LEN[br.id] - 2 then
            if br.phase == "entry" and br.id ~= M.full then starts.begin(layer, M.full, 0, BLEND) else br.phase = "loop"; start(layer, M.loop, 0, BLEND) end
        end
        local lv = level_at(held, br.clock.times)
        if lv ~= br.level then br.level = lv; logf("charge level %d at %.2f s", lv, held) end
        local okk, on = pcall(function() return controller:get_MergedVirtualInput():getKey(KEY_Y):get_On() end)
        if (okk and on == false or br.clock.seconds >= CHARGE.limit.spirit) and not br.yOff then br.yOff = 0 end
        if br.yOff and gate_open() and now >= br.yOff then
            br.yOff = now + 12; request_action(hunter, IDX.SPIRITVERTICALSLASH, "charge release")
        end
    else    -- cSpiritVerticalSlash / cSpiritVerticalSlash2; beta: every charge held while boosted ends in Destruction
        if br.phase ~= "slash" then
            br.speed = nil; enter("slash", "True Charged Slash: Destruction, level " .. tostring(br.level)); start(layer, M.slash, 0, SLASH_BLEND); return
        end
        keep(layer, fromHook and 1 or 2)
    end
end
local ways = {}                     -- the beta's own ways from one move into the next
-- The surge mod has its own animations for the charge after a Strong Charged Slash.
function ways.landed_charge(hunter, short)
    local landed = br.landed and LANDED[br.prevShort or ""]
    if not landed or landed.charge ~= short or short == "cSpiritCharge" and GS_SURGE_RAGE then return false end
    local layer = layer_of(hunter); if not layer then return false end
    enter("landed", "Faster charge after a landed hit"); clock_start(CHARGE.afterLanded)
    br.speed, br.join = nil, landed; start(layer, landed.id, 1, 0)
    return true
end
-- Beta: the Strong Charge comes right after the Return Stroke and after a perfect guard, this game begins with the plain one.
-- The Surge moveset has its own move on Y after a perfect guard.
function ways.strong_charge(hunter, short, fresh)
    if not fresh or short ~= "cCharge" and short ~= "cStrongCharge" then return false end
    local origin = br.phase == "return" and AFTER.stroke or br.phase == "strongwait" and br.join
        or not br.phase and br.afterGuard and not GS_SURGE_MOVES and AFTER.guard
    if not origin then return false end
    if short == "cCharge" then
        if br.phase == "strongwait" or not request_action(hunter, IDX.STORNGCHARGE, "Strong Charge") then return false end
        enter("strongwait", "Strong Charge asked"); br.join = origin; return true
    end
    local layer = layer_of(hunter); if not layer then return false end
    enter("landed", origin == AFTER.guard and "Strong Charge after a perfect guard" or "Strong Charge after the Return Stroke"); clock_start(CHARGE.normal)
    br.speed, br.join = nil, origin; start(layer, origin.id, 0, BLEND)
    return true
end
-- the game's own charges: faster after a landed hit, a fourth level while boosted
local function plain_charge(hunter, short, fresh)
    if fresh and LANDED[short or ""] then br.plainLevel = br.clock and br.boosted and br.plainLevel or 0 end
    if not GAME_CHARGE[short or ""] then
        br.clock = nil
        if short == "cTackle" then                                           -- a tackle keeps the charge for the Leaping Wide Slash
            if fresh and br.prevShort == "cSpiritCharge" and br.boosted and br.level == 4 then br.plainLevel = 4 end
            return
        end
        if br.plainLevel == 0 or fresh then return end
        local attack, layer = LANDED[short or ""], layer_of(hunter)
        if not (attack and layer and layer:call("get_Frame") <= attack.hitEnd) then br.plainLevel = 0 end
        return
    end
    if br.phase and br.phase ~= "landed" then return end
    if fresh and br.prevShort ~= "cIdleToCharge" and br.phase ~= "landed" or not br.clock then br.plainLevel = 0; clock_start(CHARGE.normal) end
    if fresh then return end                                                  -- the game starts its timer anew within this frame
    if not br.boosted and br.clock.times == CHARGE.normal then br.clock.last = nil; return end
    local level = level_at(clock_tick(hunter, br.boosted and CHARGE_TOP or math.huge), br.clock.times)
    if level ~= br.plainLevel then br.plainLevel = level; logf("%s: charge level %d at %.2f s", short, level, br.clock.held) end
    local release = br.boosted and not br.clock.out and br.clock.seconds >= CHARGE.limit.plain and CHARGE.release[short]
    if release then br.clock.out = true; request_action(hunter, IDX[release], "charge limit") end
end
local function enter_wide()
    local level = br.plainLevel
    enter("wide", "Leaping Wide Slash"); br.id, br.frame, br.speed, br.level, br.plainLevel = nil, 0, nil, level, 0
end
-- Beta: B after the Return Stroke and after a perfect guard is the Strong Wide Slash, with a way into it of its own.
-- The Surge moveset has its own move on B.
function ways.strong_swing(hunter, short, fresh)
    if not fresh or GS_SURGE_MOVES then return false end
    local fromGuard = not br.phase and br.afterGuard
    if not fromGuard and br.phase ~= "return" and br.phase ~= "swingwait" then return false end
    if short == "cSideSlash" and br.phase ~= "swingwait" then
        if not request_action(hunter, IDX.STRONGSIDESLASH, "Strong Wide Slash") then return false end
        enter("swingwait", "Strong Wide Slash asked"); br.swingClip = fromGuard and M.guardSwing or M.swing; return true
    end
    local layer = short == "cStrongSideSlash" and layer_of(hunter); if not layer then return false end
    local clip = fromGuard and M.guardSwing or br.phase == "swingwait" and br.swingClip or M.swing
    enter("swing", "Strong Wide Slash"); br.speed = nil; start(layer, clip, 0, BLEND)
    return true
end
-- Beta: a walking offset charge let go before level 1 joins the Rising Slash part way in.
function ways.to_rising_slash(hunter, short, fresh)
    if not fresh or br.phase ~= "walk" or short ~= "cUpSlash" then return false end
    local layer = layer_of(hunter); if not layer then return false end
    play(layer, ATTACK_BANK, WALK.rising, WALK[br.id].risingFrom, BLEND, "CrossFade"); finish(hunter, "joined the game's Rising Slash")
    return true
end
-- a boosted action of the game has just begun: put the beta animation on it. Returns true when one was started.
local function overlay_start(hunter, short, fresh)
    local p, live, phase, text, id = br.phase, br.boosted, nil, nil, nil
    if OFFSET[short] then
        if p == "rscharge" then
            phase, text, id = "return", "Offset Return Stroke", M.ret; br.level = level_at(br.offHeld, CHARGE.ret)
        elseif fresh and not OFFSET[br.prevShort or ""] then
            br.level = live and level_at(br.offHeld, CHARGE.offset) or 0             -- beta: below level 1 it stays the normal Rising Slash
            logf("offset released after %.2f s of charge%s", br.offHeld, br.offQuick and " (quick)" or "")
            if br.level >= 1 then phase, text, id = "offset", "Offset Rising Slash", M.offset end
        end
    elseif short == "cParrySlashHitL" and p == "return" then phase, text, id = "offsethit", "Return Stroke landed its offset", M.retHit
    elseif short == "cParrySlashHitL" and p == "slash" then phase, text, id = "offsethit", "Destruction landed its offset", M.slashHit
    elseif short == "cParrySlashHitL" and p == "wide" then phase, text, id = "widehit", "Leaping Wide Slash landed its offset", M.wideHit
    elseif short == "cCloseSlash" and live and p ~= "follow" then phase, text, id = "follow", "Follow-up Cross Slash", M.follow
    elseif short == "cSpiritCharge" and (p == "follow" or live and p ~= "wait" and p ~= "entry" and p ~= "loop") then
        local origin = p ~= "landed" and p or br.quick and "d2" or not fresh and "midway" or br.prevShort == "cStrongVerticalSlash" and br.landed and "strong" or br.perfectTackle and "perfect" or nil
        enter("wait", "Destruction charge"); br.from = origin; return false       -- the charge itself starts in charge_step
    end
    if short == "cSpiritSideSlash" and fresh and p ~= "side" then enter_wide(); return false end
    if ways.strong_charge(hunter, short, fresh) or ways.strong_swing(hunter, short, fresh) or ways.to_rising_slash(hunter, short, fresh) then return true end
    if fresh and not p and short == "cIdleToParryCharge" then
        local walk = br.walkFrom or br.prevShort == "cMove" and M.walkDrawn or nil
        br.walkFrom = nil
        if walk then phase, text, id = "walk", "Walking offset charge", walk end
    end
    if fresh and not phase and not p and ways.landed_charge(hunter, short) then return true end
    if not phase or DRIVER[p or ""] then return false end
    local layer = layer_of(hunter); if not layer then return false end
    enter(phase, text .. ", level " .. tostring(br.level)); br.speed, br.let = nil, false; starts.begin(layer, id, 0, BLEND)
    return true
end
-- The boost on and off motions also run on a spare upper body layer, so that they go on while the hunter walks and turns.
-- The way to borrow such a layer comes from Long Sword Boost.
local gesture = {}
do
    local SPARE_LAYERS, LAYER_COUNT = { 17, 16, 15, 14, 13 }, 18
    local FADE_STEP, LAST_FRAMES = 1 / 6, 8
    -- With the sword put away the game has its own actions for moving. The motion goes on through all of them.
    local MOVING = { cMove = true, cWalk = true, cRun = true, cDash = true }
    local STOPPING = { cWalkStop = true, cDashStop = true, cLandMoving2 = true }
    local function goes_on(name) return NEUTRAL[name] or MOVING[name] or STOPPING[name] end
    gesture.goes_on = goes_on
    -- yield = frames over which the motion gives way to walking.
    local MOTION = {
        on = { id = M.onUpper, yield = { 75, 87 }, sound = 2 },
        off = { id = M.offUpper, yield = { 68, 80 } },
        empty = { id = M.failedUpper, yield = { 90, 102 }, sound = 30, cue = "noGauge" },
        sheathedOn = { id = M.sheathedOn, yield = { 47, 91 }, sound = 5 },
        sheathedOff = { id = M.sheathedOff, yield = { 47, 75 } } }
    -- The beta's windows in the game's own animations (bank 20). `from` = any switch comes with its motion.
    -- `early` = before that the boost can already be switched on, without the motion. `press` = an earlier press is remembered from this frame.
    local SWITCH = {
        [1] = { from = 38, press = 0 }, [60] = { from = 37, press = 15, early = true }, [61] = { from = 28, press = 15, early = true },
        [62] = { from = 28, press = 15, early = true }, [63] = { from = 49, press = 25, early = true }, [67] = { from = 20, press = 0 }, [68] = { from = 12, press = 0 },
        [129] = { from = 24, press = 0 }, [131] = { from = 48, press = 16 }, [137] = { from = 78, press = 51 } }
    for _, id in ipairs({ 161, 163, 165, 166, 167, 168, 169, 170 }) do SWITCH[id] = { from = 70, press = 50 } end
    for id, from in pairs({ [213] = 54, [214] = 85, [215] = 108, [216] = 154, [217] = 58, [218] = 130, [219] = 56, [220] = 32, [237] = 70, [248] = 167,
        [408] = 51, [476] = 78, [479] = 108, [480] = 108, [483] = 72, [484] = 39, [505] = 106, [506] = 63, [507] = 95, [508] = 145, [509] = 95, [510] = 105,
        [511] = 140, [512] = 95, [513] = 95, [514] = 63, [532] = 105, [534] = 52, [535] = 54, [537] = 137, [538] = 137, [547] = 95 }) do
        SWITCH[id] = { from = from, early = true }
    end
    local function switch_in(hunter)
        local layer = layer_of(hunter); if not layer then return nil end
        local bank, id = running_clip(layer)
        local surge_from = bank == SURGE_BANK and GS_SURGE_SWITCH_FROM and GS_SURGE_SWITCH_FROM[id]       -- the Surge mod lists its slashes there
        return bank == ATTACK_BANK and SWITCH[id] or surge_from and { from = surge_from, early = true } or nil, layer:call("get_Frame")
    end
    local now_playing

    local function spare_layer(hunter)
        local motion = hunter:get_GameObject():call("getComponent(System.Type)", motion_t)
        if motion:call("getLayerCount") < LAYER_COUNT then return nil end
        for _, slot in ipairs(SPARE_LAYERS) do
            local layer = motion:call("getLayer", slot)
            if layer and not layer:call("get_Enabled") and layer:call("get_BlendMode") == 0 and layer:call("get_JointMaskID") == 0 then return layer end
        end
    end
    local function still_ours(layer, id) return layer:call("get_MotionBankID") == BANK and layer:call("get_MotionID") == id end
    function gesture.stop()
        local g = now_playing; now_playing = nil
        if not g or not still_ours(g.layer, g.motion.id) then return end
        g.layer:call("set_Enabled", false); g.layer:call("set_BlendRate", g.rate)
    end
    function gesture.allowed(hunter, name)
        if br.phase then return false end
        if goes_on(name) then return true end
        local switch, frame = switch_in(hunter)
        return switch ~= nil and frame >= switch.from
    end
    -- the answer to a press in the game's own moves, as from `window`. Moves without a window in the beta's files take it at any time.
    function gesture.window(hunter, name)
        local switch, frame = switch_in(hunter)
        if NEUTRAL[name] or not switch or frame >= switch.from or switch.early then return "now" end
        return switch.press and frame >= switch.press and "later" or nil
    end
    function gesture.start(hunter, kind)
        gesture.stop()
        local motion = MOTION[kind]; if not motion or not layer_of(hunter) then return end
        local layer = spare_layer(hunter); if not layer then logf("no spare layer for the %s motion", kind); return end
        now_playing = { layer = layer, motion = motion, rate = layer:call("get_BlendRate"), weight = 0, seen = -1, action = br.name, drawn = br.drawn }
        layer:call(CHANGE, BANK, motion.id, 0.0, 0.0, MODE.FrontFade, CURVE.Linear)
        layer:call("set_Speed", 1.0); layer:call("set_BlendRate", 0.0); layer:call("set_Enabled", true)
    end
    function gesture.step(hunter, name)
        local g = now_playing; if not g then return end
        local motion, frame = g.motion, g.layer:call("get_Frame")
        if not still_ours(g.layer, motion.id) then now_playing = nil; return end
        if frame >= LEN[motion.id] - 2 or g.drawn ~= br.drawn or not goes_on(name) and g.action ~= name then return gesture.stop() end
        local wanted = frame >= LEN[motion.id] - LAST_FRAMES and 0 or 1
        if MOVING[name] then wanted = math.min(wanted, math.max(0, (motion.yield[2] - frame) / (motion.yield[2] - motion.yield[1]))) end
        g.weight = g.weight + math.max(-FADE_STEP, math.min(FADE_STEP, wanted - g.weight))
        g.layer:call("set_BlendRate", g.weight * g.weight * (3.0 - 2.0 * g.weight))
        local function passed(at) return at and at > g.seen and at <= frame end
        if passed(motion.sound) then sound(motion.cue or "arm") end
        g.seen = frame
    end
    local function guarded_call(name)
        local call = gesture[name]
        gesture[name] = function(...)
            if gesture.err then return end
            local ok, err = pcall(call, ...)
            if not ok then gesture.err = tostring(err); now_playing = nil; logf("ERROR in the boost motions, switched off: %s", gesture.err) end
            return ok and err or nil
        end
    end
    for _, name in ipairs({ "stop", "allowed", "start", "step" }) do guarded_call(name) end
    re.on_script_reset(gesture.stop)
end

local function show_toggle(hunter, name, kind)
    if not gesture.allowed(hunter, name) then return end           -- earlier in an attack only the state changes
    local SHEATHED = { on = "sheathedOn", off = "sheathedOff" }
    gesture.start(hunter, br.drawn and kind or SHEATHED[kind])
end
-- Beta: while boosted, L3 + R3 pays again and starts a new full boost. Only running out ends a boost.
local function toggle(hunter, name)
    local clock = os.clock()
    if br.onAt or clock < (br.readyAt or 0) then return end
    local kind = can_pay() and "on" or "empty"
    if kind == "on" then br.onAt, br.readyAt = clock + G.onDelay, clock + G.interval
    else br.status = "not enough gauge" end
    logf("boost from %s: %s (gauge %.0f)", name, kind, br.gauge)
    show_toggle(hunter, name, kind)
end
-- Beta: RB + Y + B with too little gauge shows the failed boost and the sword stays out, also when RB has just begun to put it away.
do
    ways.BACK_TO = { cWpOff = enum("app.WpCommonAction.ID", "Idle", 14), cWpMoveOff = enum("app.WpCommonAction.ID", "Move", 15) }
    local FRAMES_TO_CHANGE = 5
    local asked
    function ways.fail_driver(hunter, name, pressed)
        if pressed and not br.phase and br.drawn and not can_pay() then
            if ways.BACK_TO[name] then asked = request_action(hunter, ways.BACK_TO[name], "sword stays out", CATEGORY.common) and now or nil
            elseif NEUTRAL[name] then asked = now end
        end
        if not asked then return end
        if NEUTRAL[name] then asked = nil; br.keepSword, br.dropAttack = "held", true; show_toggle(hunter, name, "empty")
        elseif now - asked > FRAMES_TO_CHANGE then asked = nil end
    end
end

do
    -- Beta: RB turns the boost on during a guard and during a Power Clash.
    local GUARDING = { cGuard = true, cGuardReaction_Block = true }
    function guard.boost(short, pressed)
        if not pressed or not GUARDING[short or ""] or br.boosted or br.onAt or not can_pay() then return end
        br.onAt, br.guardBoost = os.clock() + G.guardDelay, true; logf("boost on from %s", short)
    end
    -- Beta: while the bracer flashes in a charge, RB turns the boost on in the same frame.
    function guard.boost_charge(short, pressed)
        if not pressed or not GAME_CHARGE[short or ""] or not fx.open or br.boosted or br.onAt or not can_pay() then return end
        br.onAt = os.clock(); logf("boost on from %s with RB", short)
    end
    -- The Boost Driver turns the boost on itself. When its RB came first during a guard, that press must not cost anything.
    function guard.take_back_boost()
        if not (br.guardBoost and br.onAt) then return end
        br.onAt = nil
    end
    -- Beta: a boosted Power Clash is won as soon as its opening is over. The game ends a clash by itself when its button mashing value is full.
    local CLASH_OPENING = sdk.find_type_definition("app.WpCommonActions.cGuardReaction_Block.PHASE"):get_field("START"):get_data(nil)
    function guard.win_clash(short, action)
        if short ~= "cGuardReaction_Block" then br.clash = nil; return end
        if not br.boosted or action:get_field("_Phase") == CLASH_OPENING then return end
        local full = action:get_field("_MashingFinishThreshold")
        if not br.clash then br.clash = true; logf("boosted Power Clash: mashing %.2f of %.2f", action:get_field("_MashingValue"), full) end
        action:set_field("_MashingValue", full)
    end
    function guard.pay_clash(short, fresh)
        if fresh and short == "cBlockFinish" then earn(G.clashGauge, G.clashTime); logf("Power Clash won: gauge %.0f, boost %.1f s", br.gauge, br.timer) end
    end
    -- Animations of this game that the beta only changed in what may follow them: the two perfect guards (they also stay a perfect guard
    -- throughout), the won Power Clash, 373 and 660. The beta's version takes over from frame `from`, after the hit where there is one.
    local BETA_VERSION = { [129] = { id = M.guardHit, from = 0 }, [131] = { id = M.guardHitFar, from = 0 }, [137] = { id = M.clashWon, from = 45 },
        [373] = { id = M.sheathing, from = 0 }, [660] = { id = M.recovery, from = 0 } }
    for game, version in pairs(BETA_VERSION) do GAME_NUMBER[version.id] = game end
    -- The Surge moveset has its own follow-ups and reads them from the game's animations.
    function guard.show_beta_version(hunter)
        if br.phase or GS_SURGE_MOVES then return end
        local layer = layer_of(hunter); if not layer or layer:call("get_MotionBankID") ~= ATTACK_BANK then return end
        local version, frame = BETA_VERSION[layer:call("get_MotionID")], layer:call("get_Frame")
        if version and frame >= version.from then play(layer, BANK, version.id, frame, math.max(0, BLEND - frame)) end
    end

    -- Beta: while boosted the game's own guard shows these clips. Their tracks keep the perfect guard open for as long as the guard is held.
    local GAME_GUARD, GAME_GUARD_END, GUARD_START = { [120] = M.guard, [121] = M.guardLoop }, 122, 3
    -- Beta: a guard that RB has boosted also ends with a motion of its own. One begun while boosted ends like any other.
    local function show_guard_end(hunter, short)
        if short == "cGuard" or not br.guardRaised then return end
        br.guardRaised = nil
        local layer = short == "cGuardEnd" and layer_of(hunter)
        if layer and layer:call("get_MotionBankID") == ATTACK_BANK and layer:call("get_MotionID") == GAME_GUARD_END then play(layer, BANK, M.guardEnd, 0, BLEND) end
    end
    function guard.show(hunter, short)
        show_guard_end(hunter, short)
        if short ~= "cGuard" or br.phase then br.guardId, br.guardOpens = nil, nil; return end
        local layer = layer_of(hunter); if not layer then return end
        local bank, id = layer:call("get_MotionBankID"), layer:call("get_MotionID")
        local ours = bank == BANK and id == br.guardId
        if not br.boosted then
            if ours then play(layer, ATTACK_BANK, 120, 0, 4) end
            br.guardId = nil; return
        end
        if ours then
            br.guardFrame = layer:call("get_Frame")
            if br.guardFrame >= LEN[id] - 2 then br.guardId, br.guardFrame = M.guardLoop, 0; play(layer, BANK, M.guardLoop, 0, BLEND) end
            return
        end
        local clip = bank == ATTACK_BANK and GAME_GUARD[id]; if not clip then return end
        if br.guardOpens then clip, br.guardOpens, br.guardRaised = M.guard, nil, true end             -- beta: RB in a guard raises the sword anew
        if clip == br.guardId then return play(layer, BANK, clip, br.guardFrame + 1, 0) end      -- the game put its own clip back on
        if clip == M.guardLoop and br.guardId == M.guard then return play(layer, BANK, M.guard, br.guardFrame + 1, 0) end
        br.guardId, br.guardFrame = clip, clip == M.guard and GUARD_START or 0
        play(layer, BANK, clip, br.guardFrame, BLEND); logf("boosted guard")
    end
end

local RUN = {}
local function charge_phase(c, hunter, short, name)
    if short == "cSpiritCharge" and br.phase ~= "slash" or TCS[short] and br.phase ~= "wait" then charge_step(c, hunter, short, false)
    elseif br.phase ~= "wait" or now - br.t0 > 15 then finish(hunter, "left for " .. name) end
end
RUN.wait, RUN.entry, RUN.loop = charge_phase, charge_phase, charge_phase
-- This game only goes on to the landed offset from its own offset attack, the beta also from these moves.
local function follow_landed_offset(hunter, what)
    local weapon = hunter:call("get_WeaponHandling")
    if br.asked or weapon:call("get_ParryState") ~= PARRY_SUCCESS then return end
    br.asked = true
    weapon:call("set_IsParryInfoContinue", true)      -- the next action needs the monster that was hit
    request_action(hunter, IDX.PARRYSLASHHITL, what .. " offset")
end
function RUN.slash(controller, hunter, short, name)
    if TCS[short] then follow_landed_offset(hunter, "Destruction") end
    charge_phase(controller, hunter, short, name)
end
function RUN.strongwait(_, hunter, short, name)
    if short ~= "cCharge" or now - br.t0 > 15 then finish(hunter, "left for " .. name) end
end
function RUN.swingwait(_, hunter, short, name)
    if short ~= "cSideSlash" or now - br.t0 > 15 then finish(hunter, "left for " .. name) end
end
function RUN.swing(_, hunter, short, name)
    if short ~= "cStrongSideSlash" then return finish(hunter, "left for " .. name) end
    local layer = layer_of(hunter); if not layer or keep(layer) < LEN[br.id] - 2 then return end
    local join = SWING_JOIN[br.id]
    play(layer, ATTACK_BANK, GAME_STRONG_WIDE, join.frame, join.blend, "CrossFade"); finish(hunter, "joined the game's Strong Wide Slash")
end
function RUN.landed(_, hunter, short, name, yOn)
    local join = br.join
    if short ~= join.charge then return finish(hunter, "left for " .. name) end
    local layer = layer_of(hunter); if not layer then return end
    local frame = keep(layer)
    if join.out and frame >= join.out and not yOn and not br.asked then br.asked = true; request_action(hunter, IDX[join.release], "charge release") end
    if frame < join.join then return end
    play(layer, LOOP_BANK, join.loop, 1, join.joinBlend, join.joinMode)
    finish(hunter, "joined the game's charge")
    if not yOn and not join.out then request_action(hunter, IDX[join.release], "charge release") end     -- let go during the animation
end
function RUN.offset(_, hunter, short, name, yOn, bOn, chord)
    if not OFFSET[short] then return finish(hunter, "left for " .. name) end
    local layer = layer_of(hunter); if not layer then return end
    local f = keep(layer)
    if br.phase ~= "offset" then return end
    if not (yOn and bOn) then br.let = true end                               -- the buttons must be pressed anew after the release
    if br.let and yOn and bOn and not chord and not br.buf and f >= F.retFrom and f <= F.retTo then ask_offset(hunter, true) end
end
RUN["return"] = RUN.offset
function RUN.rswait(_, hunter, short, name)
    if not OFFCHARGE[short] then if now - br.t0 > 15 then finish(hunter, "left for " .. name) end return end
    local layer = layer_of(hunter); if not layer then return end
    enter("rscharge", "Return Stroke charge"); br.rsMax = false; start(layer, M.rs1, 0, BLEND)
end
function RUN.rscharge(_, hunter, short, name, yOn, bOn)
    if not OFFCHARGE[short] then return finish(hunter, "left for " .. name) end
    local layer = layer_of(hunter); if not layer then return end
    local f = keep(layer)
    if br.id == M.rs1 and f >= LEN[M.rs1] - 2 then start(layer, M.rs2, 0, BLEND)
    elseif br.id == M.rs2 and not br.rsMax and f >= F.rsFull then br.rsMax = true; start(layer, M.rs3, 0, BLEND)     -- beta: 055 f87 -> 057
    elseif br.id ~= M.rs1 and f >= LEN[br.id] - 2 then start(layer, M.rs2, 0, BLEND) end
    -- the game releases the charge by itself; ask only when it has not once the buttons are up
    if yOn or bOn then br.relOff = 0 else br.relOff = (br.relOff or 0) + 1 end
    if br.relOff >= 4 and not br.asked and (br.id ~= M.rs1 or br.frame >= F.rsOut + 3) then br.asked = true; request_action(hunter, IDX.PARRYSLASH, "Return Stroke release") end
end
function RUN.walk(controller, hunter, short, name)
    if not OFFCHARGE[short] then return finish(hunter, "left for " .. name) end
    local layer = layer_of(hunter); if not layer then return end
    local frame, walk = keep(layer), WALK[br.id]
    if frame >= walk.done then
        play(layer, LOOP_BANK, OFFSET_LOOP, 1, BLEND); finish(hunter, "joined the game's offset charge")
    elseif walk.stop and frame >= walk.stop[1] and frame < walk.stop[2] and not stick_yaw(controller) then start(layer, M.walkStop, 0, BLEND) end
end
function RUN.offsethit(_, hunter, short, name)
    if short ~= "cParrySlashHitL" then return finish(hunter, "left for " .. name) end
    if br.frame < LEN[br.id] - 3 then local layer = layer_of(hunter); if layer then keep(layer, 0) end end
end
function RUN.follow(_, hunter, short, name, yOn, bOn, chord)
    if short ~= "cCloseSlash" then return finish(hunter, "left for " .. name) end
    local layer = layer_of(hunter); if not layer then return end
    if keep(layer) < F.followAny or chord or br.buf then return end
    if yOn and bOn then ask_offset(hunter) elseif yOn then ask_charge(hunter) else br.asked = nil end
end
function RUN.side(_, hunter, short, name)
    if short ~= "cSpiritSideSlash" then
        -- a step with the stick can win over the request, in the beta the slash goes first
        if not br.sideOn and not br.askedAgain and short ~= br.askedFrom and (name == "cMove" or name:find("^cAttackToWalk")) then
            br.askedAgain = true
            if request_action(hunter, IDX.SPIRITSIDESLASH, "Leaping Wide Slash again") then br.t0 = now; return end
        end
        if br.sideOn or now - br.t0 > 15 then finish(hunter, "left for " .. name) end
        return
    end
    local layer = layer_of(hunter); if not layer then return end
    if not br.sideOn then
        br.sideOn = true
        if br.prevShort == "cAttackToWalk" then start(layer, M.side, SIDE_FROM_STEP.frame, SIDE_FROM_STEP.blend, false, "CrossFade") else start(layer, M.side, 0, BLEND) end
        return
    end
    if keep(layer) >= LEN[M.side] - 2 then enter_wide(); start(layer, M.wide, F.wideJoin, BLEND, false, "CrossFade") end
end
-- The game's own move with the beta's version of its animation, which carries the offset.
function RUN.wide(_, hunter, short, name)
    if short ~= "cSpiritSideSlash" then return finish(hunter, "left for " .. name) end
    local layer = layer_of(hunter); if not layer then return end
    if not br.id then
        if layer:call("get_MotionBankID") == ATTACK_BANK and layer:call("get_MotionID") == GAME_WIDE then start(layer, M.wide, layer:call("get_Frame"), BLEND) end
        return
    end
    br.level = math.max(br.level, hunter:call("get_WeaponHandling"):call("get_ChargeLevel"))
    if keep(layer) >= LEN[M.wide] - 2 then return finish(hunter, "done") end
    follow_landed_offset(hunter, "Leaping Wide Slash")
end
function RUN.widehit(_, hunter, short, name)
    if short ~= "cParrySlashHitL" then return finish(hunter, "left for " .. name) end
    local layer = layer_of(hunter); if not layer then return end
    if keep(layer, 0) < LEN[M.wideHit] - 2 then return end
    local row = starts.after_wide_hit
    play(layer, ATTACK_BANK, GAME_LANDED_OFFSET, row.frame, row.blend, row.mode); finish(hunter, "joined the game's landed offset")
end
-- The game has just put on another of its own animations: start it where the beta does.
function starts.join_next_clip(hunter)
    local layer = layer_of(hunter); if not layer then starts.id = nil; return end
    local bank, id, frame = layer:call("get_MotionBankID"), layer:call("get_MotionID"), layer:call("get_Frame")
    if bank == ATTACK_BANK and (id ~= starts.id or bank ~= starts.bank) then
        local row, way = starts.row(bank, id), starts.way
        starts.way = nil
        if row and row.through then
            play(layer, bank, row.through.id, 0, BLEND); starts.way = { to = id, row = row }
        elseif way and id == way.row.through.id then starts.way = way
        elseif row and frame < row.frame then play(layer, bank, id, row.frame, row.blend, row.mode, row.curve) end
    end
    local way = starts.way
    if way and bank == ATTACK_BANK and id == way.row.through.id and frame >= way.row.through.last then
        play(layer, bank, way.to, way.row.frame, way.row.blend); starts.way = nil
    end
    starts.bank, starts.id, starts.frame = bank, id, frame
end
-- Beta: for the first frames of a step out of the Boosted Leaping Slash its follow-ups stay open. The game takes that step for one out of its
-- Wide Slash, so its own requests for those buttons are dropped meanwhile.
-- The Surge moveset has its own moves on them.
local STEP = { clip = 341, open = 55 }
function ways.step_is_open(hunter)
    local layer = br.quick and not br.phase and not GS_SURGE_MOVES and br.short == "cAttackToWalk" and layer_of(hunter)
    return layer and layer:call("get_MotionID") == STEP.clip and layer:call("get_Frame") <= STEP.open
end
function ways.ask_wide(hunter)
    if not request_action(hunter, IDX.SPIRITSIDESLASH, "Leaping Wide Slash") then return false end
    br.sideOn, br.askedAgain, br.askedFrom = nil, nil, br.short
    enter("side", "Leaping Wide Slash"); return true
end
function ways.out_of_step(hunter, yOn, bOn, chord)
    if not ways.step_is_open(hunter) then return end
    if not (yOn or bOn) then br.asked = nil; return end
    if chord or br.buf then return end
    if yOn and bOn then ask_offset(hunter)
    elseif yOn then ask_charge(hunter)
    elseif not br.asked then
        br.asked = true
        ways.ask_wide(hunter)
    end
end
local function driver_begin(layer, obj) br.started = true; br.face0 = facing(obj); start(layer, M.driver, 0, BLEND) end
local function driver_phase(controller, hunter, short, name, yOn, bOn, chord, bFresh)
    if short ~= "cSideSlash" then
        -- putting the sword away can win over the request. The driver also starts out of that, so it is asked for once more.
        if not br.started and not br.askedAgain and ways.BACK_TO[name] then
            br.askedAgain = true
            if request_action(hunter, IDX.SIDESLASH, "Boost Driver again") then br.t0 = now; return end
        end
        if br.started or now - br.t0 > 5 then
            local walked = br.phase == "d2" and name:find("^cAttackToWalk") ~= nil
            finish(hunter, "left for " .. name); br.quick = walked
        end
        return
    end
    local layer, obj = layer_of(hunter); if not layer then return end
    if not br.started then driver_begin(layer, obj); return end
    local f = keep(layer)
    if br.phase == "d1" then
        if f < F.driverTurn then                                              -- beta: the first 14 frames turn to the stick
            local s = stick_yaw(controller)
            if s then br.aim = { from = br.face0, delta = wrap(s - br.face0) } end
            ease_turn(hunter, f / F.driverTurn)
        elseif br.aim then ease_turn(hunter, 1); br.aim = nil
        elseif br.turned then end_turn(hunter) end
        if f >= F.driverSplit then
            local s, here = stick_yaw(controller), facing(obj); local d = s and wrap(s - here) or 0
            br.turnT = 0
            if math.abs(math.deg(d)) < F.splitAngle then br.phase = "d2"; logf("second swing: straight")
            else
                br.phase, br.aim = "mid", { from = here, delta = d }; logf("second swing: turn %.0f degrees", math.deg(d))
                start(layer, d > 0 and M.turnUp or M.turnDown, 0, 0)
            end
        end
        return
    end
    if br.aim then
        br.turnT = br.turnT + br.dt; ease_turn(hunter, br.turnT / 1.0)         -- beta: one second, easing out
        if br.turnT >= 1.0 then end_turn(hunter) end
    end
    if br.phase == "mid" then
        if f >= LEN[br.id] - 2 then br.phase = "d2"; start(layer, M.driver, F.driverJoin, 0) end
        return
    end
    if bFresh and f >= F.driverB then br.bPress = true end
    if chord or br.buf then return end
    if yOn and bOn then br.bPress = nil; if f >= F.driverAny then ask_offset(hunter) end
    elseif yOn then if f >= F.driverY then ask_charge(hunter) end
    elseif br.bPress then
        if f >= F.driverAny and not br.asked then
            br.asked, br.bPress = true, nil
            if ways.ask_wide(hunter) then br.lock = nil; end_turn(hunter) end
        end
    elseif not bOn then br.asked = nil end
end
RUN.d1, RUN.mid, RUN.d2 = driver_phase, driver_phase, driver_phase

-- a press inside a running bracer move: acts now, is remembered until the beta's window opens, or is ignored
local function window(hunter, list)
    if not br.phase and list == DRIVER_WINDOW then return game_window(hunter, GAME_DRIVER_WINDOW) end
    if not br.phase then return "now" end
    local w, f = list[br.phase], br.frame or 0
    if not w or f < w[1] then return nil end
    return f >= w[2] and "now" or "later"
end
-- The beta starts the offset charge from sheathed and out of a few more moves. The Surge moveset has its own moves on Y + B.
local function start_offset_charge(hunter, short, both)
    local pressed = both and not br.bothWas
    br.bothWas = both
    if br.phase and br.phase ~= "wide" or GS_SURGE_MOVES or not both then return end
    if pressed then br.bothAt = now end
    if DRAW[short or ""] and now - (br.bothAt or -PRESS_MEMORY) < PRESS_MEMORY then
        br.bothAt = nil
        if request_action(hunter, IDX.IDLETOPARRYCHARGE, "offset charge from sheathed") then br.walkFrom = short == "cWpMoveOn" and M.walkSheathed or nil end
    elseif pressed and short and game_window(hunter, GAME_OFFSET_WINDOW) then br.buf = "offset" end
end
-- Beta: LT + RB is the Focus Strike with the weapon sheathed too. The draw comes first, as in the beta. Not where the game keeps weapons away.
local start_sheathed_focus_strike
do
    local BTN_LT, DRAW_ACTION = enum("via.hid.GamePadButton", "LTrigBottom", 512), enum("app.WpCommonAction.ID", "WpOn", 0)
    function start_sheathed_focus_strike(hunter, short, name, pad, rbFresh)
        local pressed = rbFresh and (pad & BTN_LT) ~= 0
        if DRAW[short or ""] then
            if br.focusAt and now - br.focusAt < PRESS_MEMORY then br.focusAt = nil; request_action(hunter, IDX.PENETRATESLASHHIGH, "Focus Strike from sheathed") end
            return
        end
        if not pressed or short or br.drawn or br.phase or not (NEUTRAL[name] or name == "cDash") then return end
        if hunter:get_IsInBaseCamp() or hunter:get_IsInLifeArea() or hunter:isDisabledWpAction() then return end
        if request_action(hunter, DRAW_ACTION, "draw for the Focus Strike", CATEGORY.common) then br.focusAt = now end
    end
end
-- Beta: the landed offsets let the boost be switched on throughout.
local LANDED_OFFSET = { offsethit = true, widehit = true }
local function switch_window(hunter, name)
    if not br.phase then return gesture.window(hunter, name) end
    if LANDED_OFFSET[br.phase] then return "now" end
    return window(hunter, BOOST_WINDOW)
end
local function run_moves(controller, hunter, short, name, yOn, bOn, fresh, chord, bFresh, sticksFresh, chordFresh)
    local free = short or NEUTRAL[name]
    if fresh and not br.phase then br.buf = nil end
    local switches = free or gesture.goes_on(name)
    if sticksFresh and switches and not br.pressedAt then br.pressedAt, br.keepSword = os.clock(), br.drawn end
    if br.pressedAt and os.clock() - br.pressedAt >= G.pressDelay then
        br.pressedAt = nil
        local w = switches and switch_window(hunter, name)
        if w == "now" then toggle(hunter, name) elseif w then br.buf = "toggle" end
    end
    if chordFresh and free and not (br.drawn or short) then br.drawChord = now end        -- sheathed: the game draws first
    if chordFresh and free and (br.drawn or short) or chord and DRAW[short or ""] and now - (br.drawChord or -PRESS_MEMORY) < PRESS_MEMORY then
        br.drawChord = nil
        local w = window(hunter, DRIVER_WINDOW)
        if w == "now" then if start_driver(hunter, name) then return end; ways.fail_driver(hunter, name, true) elseif w and can_pay() then br.buf = "driver" end
    end
    ways.fail_driver(hunter, name)
    if br.buf == "offset" then
        if game_window(hunter, GAME_OFFSET_WINDOW) == "now" then br.buf = nil; request_action(hunter, IDX.PARRYCHARGE, "offset charge") end
    elseif br.buf == "toggle" then
        if switch_window(hunter, name) == "now" then br.buf = nil; toggle(hunter, name) end
    elseif br.buf and window(hunter, DRIVER_WINDOW) == "now" then
        br.buf = nil; if start_driver(hunter, name) then return end
    end
    ways.out_of_step(hunter, yOn, bOn, chord)
    if overlay_start(hunter, short, fresh) or not br.phase then return end
    RUN[br.phase](controller, hunter, short, name, yOn, bOn, chord, bFresh)
end
-- RB and L3 also put the sword away. Pressed in the same frame as the rest of the command, that would win over the move.
local keep_sword_out
do
    local KEYS = { enum("app.PlayerKey.PAD", "WEAPON_OFF", 6), enum("app.PlayerKey.PAD", "DASH_TOGGLE", 10) }
    -- DASH is what sheathes. It comes back after two frames, so that RB held on still dashes. After a failed driver no move
    -- protects the sword, so there it stays away until RB is let go.
    local DASH, DASH_FRAMES = enum("app.PlayerKey.PAD", "DASH", 9), 2
    local held, dash_until
    function keep_sword_out(input, pad)
        if br.keepSword then held, dash_until, br.keepSword = true, br.keepSword == "held" and math.huge or now + DASH_FRAMES, nil end
        if held and (pad & (BTN_RB | BTN_STICKS)) == 0 then
            held = nil; if dash_until == math.huge then dash_until = nil end
        end
        if held then for _, key in ipairs(KEYS) do input:getKey(key):clear() end end
        if dash_until and now < dash_until then input:getKey(DASH):clear() end
    end
end
-- Without its animations a move would never end, and the buttons would stay locked with it.
local function release_when_lost(hunter)
    if not br.phase or layer_of(hunter) then br.lostFrames = 0; return end
    br.lostFrames = br.lostFrames + 1
    if br.lostFrames > LOST_FRAMES then finish(hunter, "animations missing") end
end
-- For testing: the boost runs out as soon as the hits of a charged attack are over, so the next charge begins without it.
local function shorten_boost(hunter, short, fresh)
    if not cfg.short_boost or not br.boosted then br.chargedBoost = nil; return end
    if GAME_CHARGE[short or ""] then br.chargedBoost = true; return end
    if fresh or br.phase or not br.chargedBoost then return end
    local attack, layer = LANDED[short or ""], layer_of(hunter)
    if attack and layer and layer:call("get_Frame") <= attack.hitEnd then return end
    br.timer = 0
end
local function step(controller, hunter)
    now = now + 1
    if hunter:get_WeaponType() ~= 0 or not cfg.enabled then
        if br.phase then finish(hunter, "switched off / not great sword") end
        boost_off("switched off / not great sword"); br.pressedAt = nil
        if br.show then present_off(); snd.reset(); gesture.stop() end
        br.show = false; return
    end
    if not br.show then layer_of(hunter) end     -- the animation bank is only found a frame after it is attached, so not with the first move
    br.show = true
    local action = hunter:get_BaseActionController():get_CurrentAction()
    local full = action and action:get_type_definition():get_full_name() or "none"
    local short, name = full:match("^app%.Wp00Action%.(.+)$"), full:match("%.(c%w+)$") or ""
    local input = controller:get_MergedVirtualInput()
    local yOn, bOn = input:getKey(KEY_Y):get_On(), input:getKey(KEY_B):get_On()
    local pad = pad_buttons()
    br.hunter, br.controller, br.name, br.actionAddr = hunter, controller, name, action and action:get_address()
    br.stepped = true
    local fresh = short ~= br.short
    if fresh then
        br.prevShort, br.short = br.short, short
        br.afterGuard = br.prevShort == "cGuardReaction_Tech" or br.afterGuard and br.prevShort == "cAttackToWalk"
        if LANDED[short or ""] then br.landed = nil end
        if OFFCHARGE[short or ""] then if not OFFCHARGE[br.prevShort or ""] then br.offHeld, br.offSeconds, br.offOut, br.offQuick = 0, 0, nil, br.offNext end end
        br.offNext = nil
    end
    br.drawn = hunter:get_IsWeaponOn() == true
    do local ok, err = pcall(snd.prepare, hunter); if not ok then snd.fail(err) end end
    if gauge_step(hunter) then show_toggle(hunter, name, "off") end
    release_when_lost(hunter)
    local sticks, chord = (pad & BTN_STICKS) == BTN_STICKS, yOn and bOn and (pad & BTN_RB) ~= 0
    local sticksFresh, chordFresh, bFresh = sticks and not br.sticksWas, chord and not br.chordWas, bOn and not br.bWas
    br.sticksWas, br.chordWas, br.bWas = sticks, chord, bOn
    if not yOn and not bOn then br.dropAttack = nil end
    start_offset_charge(hunter, short, yOn and bOn and not chord and not br.dropAttack)
    run_moves(controller, hunter, short, name, yOn, bOn, fresh, chord, bFresh, sticksFresh, chordFresh)
    keep_sword_out(input, pad)
    if br.dropAttack then input:getKey(KEY_Y):clear(); input:getKey(KEY_B):clear() end     -- beta: the Y + B of a failed driver does nothing else
    local rb = (pad & BTN_RB) ~= 0
    guard.boost(short, rb and not br.rbWas and not yOn and not bOn)
    guard.boost_charge(short, rb and not br.rbWas and not bOn)
    start_sheathed_focus_strike(hunter, short, name, pad, rb and not br.rbWas)
    br.rbWas = rb
    guard.win_clash(short, action)
    guard.pay_clash(short, fresh)
    guard.show(hunter, short)
    guard.show_beta_version(hunter)
    starts.join_next_clip(hunter)
    gesture.step(hunter, name)
    plain_charge(hunter, short, fresh)
    shorten_boost(hunter, short, fresh)
    if OFFCHARGE[short or ""] then          -- how long the offset charge has been held; after the Boost Driver it charges faster too
        br.offHeld = br.offHeld + br.dt * (br.offQuick and QUICK or 1)
        br.offSeconds = br.offSeconds + br.dt
        if br.boosted or br.phase == "rscharge" then
            charge_tick(hunter, br.offQuick and QUICK - 1 or 0, 2.1)
            if br.offSeconds >= CHARGE.limit.offset and not br.offOut then br.offOut = true; request_action(hunter, IDX.PARRYSLASH, "offset charge limit") end
        end
    end
    if br.quick and not name:find("^cAttackToWalk") then br.quick = nil end
    if short == "cTackle" then br.perfectTackle = action:get_field("_IsJusted") elseif short ~= "cSpiritCharge" then br.perfectTackle = nil end
    present(hunter)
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
local STEP_REQUESTS = {}
for _, name in ipairs({ "CHARGE", "STORNGCHARGE", "SPIRITCHARGE", "PARRYCHARGE", "IDLETOPARRYCHARGE", "SIDESLASH", "STRONGSIDESLASH" }) do if IDX[name] then STEP_REQUESTS[IDX[name]] = true end end
for _, sig in ipairs(REQUESTS) do
    hook("app.HunterCharacter", sig, function(args)
        local early = br.phase == "entry" and not gate_open() or br.phase == "landed" and br.frame < (br.join.out or math.huge)     -- the charge may not be let go yet
        local remembered, stepping = not br.phase and br.buf and br.buf ~= "toggle", not br.phase and br.quick
        if own or not (early or remembered or stepping or br.lock and DRIVER[br.phase or ""]) then return end
        local skip = false
        pcall(function()
            local h = sdk.to_managed_object(args[2])
            if not h or not h:get_IsMaster() or (sdk.to_int64(args[3]) & 0xffffffff) ~= LAYER_BASE then return end
            if sdk.get_native_field(args[4], action_id_t, "_Category") ~= 2 then return end
            local i = sdk.get_native_field(args[4], action_id_t, "_Index")
            if early then skip = i == IDX.SPIRITVERTICALSLASH or i == IDX.SPIRITVERTICALSLASH2 or i == IDX.STRONGVERTICALSLASH; return end
            if stepping and not remembered then skip = STEP_REQUESTS[i] and ways.step_is_open(h) or false; return end
            if br.phase == "d2" and br.frame >= F.driverAny and IDX.PENETRATESLASH and i == IDX.PENETRATESLASH then return end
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
            local a = sdk.to_managed_object(t)
            local ch = a:call("get_Chara"); if not ch or ch:get_address() ~= br.hunter:get_address() then return end       -- other hunters have this action too
            local n = a:get_type_definition():get_full_name():match("%.(c%w+)$")
            if TCS[n] then charge_step(br.controller, br.hunter, n, true) end
        end) end
        return r
    end)
    local function stance_too_early(short)
        if OFFCHARGE[short] then return br.offHeld < CHARGE.offset[4] - STANCE_BEFORE_TOP end
        return GAME_CHARGE[short] and br.clock and br.clock.held < br.clock.times[4] - STANCE_BEFORE_TOP
    end
    local early
    hook("app.Wp00Action.cChargeBase", "checkSetJustMotion", function(args)
        early = br.boosted and stance_too_early(br.short or "") and sdk.to_int64(args[2]) == br.actionAddr
        if early then return sdk.PreHookResult.SKIP_ORIGINAL end
    end, function(r)
        if early then early = nil; return sdk.to_ptr(0) end
        if (br.phase == "entry" or br.phase == "loop") and br.hunter and br.show then pcall(charge_step, br.controller, br.hunter, "cSpiritCharge", true) end
        return r
    end)
end

-- the Boost Driver shows in the same frame its action begins
do
    local this
    hook("app.Wp00Action.cSideSlash", "doEnter", function(args) this = args[2] end, function(r)
        local t = this; this = nil
        if t and DRIVER[br.phase or ""] and br.hunter and br.show then pcall(function()
            local a = sdk.to_managed_object(t)
            if a:get_type_definition():get_full_name() ~= "app.Wp00Action.cSideSlash" then return end
            local ch = a:call("get_Chara"); if not ch or ch:get_address() ~= br.hunter:get_address() then return end
            local layer, obj = layer_of(br.hunter); if not layer then return end
            if br.started then keep(layer, 0) else driver_begin(layer, obj) end
        end) end
        return r
    end)
    -- The game can put its own animation back on near the end, here and in the Follow-up Cross Slash. Taken back before the skeleton moves, so it never shows.
    re.on_pre_application_entry("UpdateMotion", function()
        local stepped = br.stepped; br.stepped = nil
        if not stepped or br.phase ~= "follow" and not (br.started and DRIVER[br.phase or ""]) then return end
        local ok, err = pcall(function()
            local action = br.hunter:call("get_BaseActionController"):call("get_CurrentAction")
            -- compared by name: the game can start the same move again, which is a new action
            local same = action and action:get_type_definition():get_full_name() == "app.Wp00Action." .. br.short
            local layer = same and layer_of(br.hunter)
            if layer then keep(layer, 0) end
        end)
        if not ok then logf("ERROR in the animation of %s: %s", br.phase, tostring(err)); finish(br.hunter, "animation error") end
    end)
end

-- level 4 has its own aura: the game's level 3 one makes room for it (the game asks for it again on every frame it should be seen)
hook("app.cHunterWp00Handling", "callChargeEffect", function(args)
    if br.aura and not fx.err and sdk.to_int64(args[2]) == br.aura then br.auraHeld = (br.auraHeld or 0) + 1; return sdk.PreHookResult.SKIP_ORIGINAL end
end, pass)

---------------------------------------------------------------- hits: gauge gain and the beta's damage
do
    local enemy_t = sdk.typeof("app.EnemyCharacter")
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
            if br.hitErr or not cfg.enabled then return end
            local ok, err = pcall(fn, ...); if not ok then br.hitErr = tostring(err); logf("ERROR in hit handling, switched off: %s", br.hitErr) end
        end
    end
    -- the beta's motion value of a hit of one of the ported moves (nil = not one of them)
    local function beta_value(mv)
        local p, f, i = br.phase, br.frame or 0, math.max(0, math.min(4, br.level or 0)) + 1
        if mv == V.woundHit then return nil end
        if not p and br.plainLevel == 4 and mv > V.smallHit then return V.charged[br.short or ""] end
        if p == "d1" or p == "mid" then return V.d1 elseif p == "d2" then return V.d2
        elseif p == "slash" then return mv <= V.smallHit and V.slashSmall or V.slash[i]        -- this game's data: 10 for the small hits, 209 / 154 for the slash
        elseif p == "offset" then return mv <= 60 and V.offsetWeak[i] or V.offset[i]   -- this game's data: 36-58 for the late hits, 74-154 for the swing
        elseif p == "return" then return V.ret[i]
        elseif p == "wide" then return V.wide[i]
        elseif p == "follow" then return V.follow[f < 38 and 1 or f < 75 and 2 or 3][i] end   -- beta: hits at 22-31, 44-53, 95-97
    end
    local function hits_small_monster(hit)
        local owner = hit:call("getActualDamageOwner")
        local enemy = owner and owner:call("getComponent(System.Type)", enemy_t)
        local context = enemy and enemy:get_field("_Context")
        return context ~= nil and context:call("get_Em"):call("get_IsZako")
    end
    -- the hit's motion value is only readable before the game multiplies it with the weapon's attack, so it is noted first
    local values, order, copies = {}, {}, {}
    local function note(key, rec)
        rec.id = #order > 0 and order[#order].id + 1 or 1; rec.key = key; values[key] = rec; order[#order + 1] = rec
        if #order > 64 then local old = table.remove(order, 1); if values[old.key] == old then values[old.key] = nil end end
    end
    local before = guarded(function(h, i)
        local hit, atk = my_hit(h, i); if not hit then return end
        local old = copies[atk:get_address()]
        if old and old.copy:get_address() == atk:get_address() then                  -- the same hit again: start from the game's own data
            hit:set_field("<AttackData>k__BackingField", old.source); atk = old.source
        end
        local mv = atk:get_field("_Attack") or 0
        local ours = mv > 0 and beta_value(mv) or nil
        -- ordinary great sword hits are worth 1.2 times as much in the beta, focus strikes the same
        local worth = ours or mv * ((br.short or ""):find("^cPenetrateSlash") and 1 or G.raise)
        note(hit:get_address(), { mv = mv, ours = ours, worth = worth, boosted = br.boosted, phase = br.phase, level = br.level,
            offset = ours and mv > V.smallHit and V.parry[br.phase] and V.parry[br.phase][math.max(0, math.min(4, br.level or 0)) + 1] or nil })
    end)
    local copyOrder = {}
    local after = guarded(function(h, i)
        local hit, atk = my_hit(h, i); local rec = hit and values[hit:get_address()]; if not rec or rec.mv <= 0 then return end
        local k = rec.boosted and G.attack or 1
        if rec.ours then k = k * rec.ours / G.raise / rec.mv end
        if math.abs(k - 1) < 0.0001 and not rec.offset then return end
        local a = atk:get_field("_Attack"); if type(a) ~= "number" or a <= 0 then return end
        local c = atk:call("MemberwiseClone()"):add_ref()
        c:set_field("_Attack", a * k)
        if rec.offset then c:set_field("_ParryDamage", rec.offset + 0.0) end
        local v = c:get_field("_FixAttack"); if type(v) == "number" and v > 0 then c:set_field("_FixAttack", v * k) end
        local d = hit:get_field("<DamageAttackData>k__BackingField")
        hit:set_field("<AttackData>k__BackingField", c)
        if d and d:get_address() == atk:get_address() then hit:set_field("<DamageAttackData>k__BackingField", c) end
        local ad = c:get_address(); copies[ad] = { copy = c, source = atk:add_ref() }; copyOrder[#copyOrder + 1] = ad
        if #copyOrder > 64 then copies[table.remove(copyOrder, 1)] = nil end
        logf("hit value %.0f (%s, level %d, worth %.0f): attack %.1f -> %.1f", rec.mv, tostring(rec.phase), rec.level or 0, rec.worth, a, a * k)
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
            if LANDED[br.short or ""] then br.landed = true end
            local small = hits_small_monster(hit)
            local gain = rec.worth * (rec.boosted and G.hitBoosted or G.hit) * (small and G.smallMonster or 1)
            br.gauge = math.min(G.max, br.gauge + gain)
            logf("hit: worth %.0f, gauge +%.1f = %.0f, phase %s, our frame %.0f%s", rec.worth, gain, br.gauge, tostring(br.phase), br.frame or 0, small and ", small monster" or "")
        end), pass)
    end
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
            earn(G.woundGauge, G.woundTime)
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

---------------------------------------------------------------- action guide: drawn by the game from this mod's rows in the guide data files
-- The game asks one function to convert the current move's guide id (other weapons use it for their modes).
-- Here it gets the id of the running boosted move. The numbers are those of build_guide_boost.py.
local guideErr
do
local GUIDE = { d1 = 96000001, mid = 96000001, d2 = 96000001, wait = 96000002, entry = 96000002, loop = 96000002, rswait = 96000003, rscharge = 96000003,
    offset = 96000004, ["return"] = 96000005, follow = 96000006, slash = 96000008, offsethit = 96000009 }
local GUIDE_OFFSET_CHARGE, GUIDE_OFFSET_ATTACK = 96000007, 96000009
local GUIDE_TEXT = "3366d22b-ef78-5b0b-b4e7-7716cda58d1d"       -- the boosted Guard, only there when this version's files are loaded
-- The game's own moves that show boosted follow-ups while the boost is on. The boosted copy of a move has the next number,
-- those of the Surge moveset lie further away.
local BOOSTED_COPY, SURGE_COPY, SURGE_FIRST, SURGE_LAST = 1, 10000, 95000000, 95999999
local BOOSTED_COPIES = {
    -2072799872, -1811259392, -1804493312, -1769468672, -1673173760, -1634469120, -1298833664, -1048909184, -696962624,
    -646299520, -421454208, -232448736, -101683424, 3721, 6220, 8457, 9436, 22640, 95000217, 95000219, 95000221, 95001000, 95001002, 95001003, 95001005,
    95001022, 95001023, 95001024, 95001026, 95001030, 95001031, 95001033, 95001034, 95001036, 95001039, 95001042, 95001046,
    95001048, 146633456, 190453744, 218188736, 225253952, 276684864, 506494304, 559772672, 874860928, 965163840, 1078484480,
    1081794688, 1248748160, 1329235968, 1405301888, 1449509120, 1516761216, 1652940800, 1696071296 }
local BOOSTED_COPY_OF = {}
for _, id in ipairs(BOOSTED_COPIES) do
    BOOSTED_COPY_OF[id] = id + (id >= SURGE_FIRST and id <= SURGE_LAST and SURGE_COPY or BOOSTED_COPY)
end
local function guide_id(current)
    local action = br.short
    if GUIDE[br.phase] then return GUIDE[br.phase] end
    if not br.boosted then return nil end
    if OFFCHARGE[action] then return GUIDE_OFFSET_CHARGE end
    if action == "cParrySlashHitL" or action == "cCloseMove" then return GUIDE_OFFSET_ATTACK end
    -- with the Surge moveset on, the boosted copy is that of the Surge id
    return BOOSTED_COPY_OF[GS_SURGE_GUIDE and GS_SURGE_GUIDE(current) or current]
end
local function guide_files_loaded()
    local guid = sdk.find_type_definition("System.Guid"):get_method("Parse(System.String)"):call(nil, GUIDE_TEXT)
    local text = sdk.find_type_definition("via.gui.message"):get_method("get(System.Guid)"):call(nil, guid)
    return type(text) == "string" and text ~= ""
end
local function guide_fail(err) guideErr = tostring(err); logf("ERROR in the action guide, switched off: %s", guideErr) end
local function guide_convert(getter)
    local object = sdk.to_managed_object(getter)
    local id = guide_id(object:get_field("ActionGuideID")); if not id then return end
    object:set_field("ActionGuideID", id)
end
local function guide_install()
    local ok, loaded = pcall(guide_files_loaded)
    if not ok then return guide_fail(loaded) end
    if not loaded then return guide_fail("its data files are not loaded, restart the game") end
    logf("action guide: data files loaded")
    local getter
    hook("app.GUIActionGuideParamGetter", "getConvertPLActionGuideID", function(args) getter = args[2] end, function(retval)
        if guideErr or not (cfg.enabled and br.show) then return retval end
        local fine, err = pcall(guide_convert, getter); if not fine then guide_fail(err) end
        return retval
    end)
end
-- Installed once the great sword is out. Either this hook or the Surge mod's can run first.
local guideIn = false
re.on_pre_application_entry("UpdateBehavior", function()
    if guideIn or not br.show then return end
    guideIn = true; guide_install()
end)
end


---------------------------------------------------------------- online: the beta animations on other players' hunters
-- The game only tells other players which action runs. This plays the clip that the other copy of the mod named (online.send).
do
    local CARRIER_WAIT = 0.5            -- seconds in which the game may still start the action that belongs to the clip
    local GREAT_SWORD = 0
    -- clips that lead into an animation of the game, as on the own hunter
    local after_hit = starts.after_wide_hit
    local LEADS_TO = { [M.wideHit] = { at = LEN[M.wideHit] - 2, bank = ATTACK_BANK, id = GAME_LANDED_OFFSET, frame = after_hit.frame,
        blend = after_hit.blend, mode = after_hit.mode } }
    for _, entry in ipairs({ LANDED.cVerticalSlash, LANDED.cStrongVerticalSlash, AFTER.stroke, AFTER.guard }) do
        LEADS_TO[entry.id] = { at = entry.join, bank = LOOP_BANK, id = entry.loop, frame = 1, blend = entry.joinBlend, mode = entry.joinMode }
    end
    for clip, join in pairs(SWING_JOIN) do
        LEADS_TO[clip] = { at = LEN[clip] - 2, bank = ATTACK_BANK, id = GAME_STRONG_WIDE, frame = join.frame, blend = join.blend, mode = "CrossFade" }
    end
    for _, clip in ipairs({ M.walkDrawn, M.walkSheathed, M.walkStop }) do
        LEADS_TO[clip] = { at = WALK[clip].done, bank = LOOP_BANK, id = OFFSET_LOOP, frame = 1, blend = BLEND }
    end
    -- The game has two actions for each of these moves and can change between them while one clip plays.
    local FIRST_OF_PAIR = {}
    for _, pair in ipairs({ { "SPIRITVERTICALSLASH", "SPIRITVERTICALSLASH2" }, { "PARRYSLASH", "PARRYSLASHFORWARD" }, { "PARRYCHARGE", "IDLETOPARRYCHARGE" } }) do
        local first, second = IDX[pair[1]], IDX[pair[2]]
        if first and second then FIRST_OF_PAIR[second] = first end
    end
    local function move_of(index) return FIRST_OF_PAIR[index] or index end
    local LOOPS = { [M.loop] = true, [M.rs2] = true }
    local others = {}                   -- by address of the hunter

    local function runs_carrier(other)
        local id = other.hunter:call("get_BaseActionController"):call("get_CurrentActionID")
        return sdk.get_native_field(id, action_id_t, "_Category") == other.category and move_of(sdk.get_native_field(id, action_id_t, "_Index")) == other.move
    end
    local function forget(address, layer)
        if others[address].quick and layer then layer:call("set_Speed", 1.0) end
        others[address] = nil
    end
    local function play_clip(other, layer, frame, blend)
        play(layer, BANK, other.clip, frame, blend)
        layer:call("set_Speed", other.quick and QUICK_SPEED or 1.0)
        other.frame = frame
    end

    local function step_other(address, other)
        if other.hunter:call("get_WeaponType") ~= GREAT_SWORD then return forget(address) end
        local layer = layer_of(other.hunter)
        if not layer then       -- the animations are found one frame after they were added to a hunter
            if os.clock() - other.since > CARRIER_WAIT then forget(address) end
            return
        end
        if not runs_carrier(other) then
            if other.started or os.clock() - other.since > CARRIER_WAIT then forget(address, layer) end
            return
        end
        if not other.started then other.started = true; return play_clip(other, layer, other.frame, BLEND) end

        if layer:call("get_MotionBankID") == BANK and layer:call("get_MotionID") == other.clip then
            other.frame = layer:call("get_Frame")
            local lead = LEADS_TO[other.clip]
            if lead and other.frame >= lead.at then
                play(layer, lead.bank, lead.id, lead.frame, lead.blend, lead.mode); forget(address, layer)
            end
        elseif other.frame >= LEN[other.clip] - 2 and not LOOPS[other.clip] then forget(address, layer)
        else play_clip(other, layer, math.min(other.frame + 1, LEN[other.clip] - 1), 0) end
    end

    -- before the game moves the skeletons, so that its own animation never shows for a frame
    re.on_pre_application_entry("UpdateMotion", function()
        for address, other in pairs(others) do
            local ok, err = pcall(step_other, address, other)
            if not ok then others[address] = nil; logf("ERROR online, clip %d dropped: %s", other.clip, tostring(err)) end
        end
    end)

    -- Both mods can have a clip on the same hunter. The newer one wins, or they would replace each other on every frame.
    local function give_way(network)
        local hunter = network:call("get_Character"); local address = hunter and hunter:get_address()
        if others[address] then forget(address, layer_of(hunter)) end
    end
    local function receive(network, packet, value)
        local clip, frame, quick = online.unpack(value)
        if not LEN[clip] then logf("online: unknown clip %d", clip); return end
        local hunter = network:call("get_Character"); if not hunter then return end
        others[hunter:get_address()] = { hunter = hunter:add_ref(), clip = clip, frame = frame, quick = quick, since = os.clock(),
            category = packet:get_field("ActionCategory"), move = move_of(packet:get_field("ActionIndex")) }
        logf("online: clip %d from frame %d on another hunter", clip, frame)
    end
    hook("app.cReplicaHunterNetwork", "receivePacket_ActionInternalSync", function(args)
        local ours = false
        local ok, err = pcall(function()
            local network, packet = sdk.to_managed_object(args[2]), sdk.to_managed_object(args[3])
            local value = packet:get_field("MarkedValue") & 0xFFFFFFFF       -- the mark uses the top bit, so it must not count as a sign
            ours = online.is_ours(value)
            if ours then if cfg.enabled then receive(network, packet, value) end elseif online.is_surge(value) then give_way(network) end
        end)
        if not ok then logf("ERROR online, message not read: %s", tostring(err)) end
        if ours then return sdk.PreHookResult.SKIP_ORIGINAL end      -- the value means nothing to the game
    end, pass)
end

---------------------------------------------------------------- main
local merging, lastErr
sdk.hook(sdk.find_type_definition("app.cPlayerCommandController"):get_method("mergeAndUpdateInput"), function(args)
    merging = sdk.to_managed_object(args[2])
end, function(retval) GS_BRACER_STEP(); return retval end)
function GS_BRACER_STEP()               -- once per input update, whoever calls first
    local controller = merging; if not controller then return end
    merging = nil
    local began = os.clock(); br.known = {}
    local ok, err = pcall(function()
        local hunter = controller and controller:get_Character()
        if not hunter or not hunter:get_IsMaster() or not hunter:get_IsUserControl() then return end
        step(controller, hunter)
    end)
    if not ok then
        if tostring(err) ~= lastErr then lastErr = tostring(err); logf("ERROR %s", lastErr) end
        br.phase, br.lock, br.id, br.buf, br.speed = nil, nil, nil, nil, nil; busy(false)
    end
    br.known = nil; watch(os.clock() - began, br.phase or br.name)
end

---------------------------------------------------------------- boost gauge: the beta's own screen element (ui025000.gui), drawn by the game
-- The script only creates the element and fills in its parameters. Position, animations and looks come from the file.
do
    local ASSET = "GUI/ui020000/ui025000/ui025000.gui"
    local KEYS_PANEL = "RootWindow/PNL_All/PNL_Scale/PNL_Pat00/PNL_Guide/PNL_Guide01/PNL_Guide01_LChange/PNL_GuideButtons02"
    local LOAD_FRAMES = 120             -- an element made before the file is in memory never fills, a new one does
    local FLASH_SECONDS = 1.0           -- the longest one-time animation of the file has 60 frames

    local SHARPNESS_GAUGE = enum("app.GUIID.ID", "UI020015", -1)
    local ACTION_GUIDE = enum("app.GUIID.ID", "UI020014", -1)
    -- the moments in which the game hides its whole display
    local HIDDEN_BY = {}
    for _, name in ipairs({ "INTERACTIVE_EVENT", "PHOTO_MODE", "PHOTO_MODE_UI_OFF", "PL_WARP_EVENT", "CUTSCENE", "PAUSE_UI_OFF", "LIVE_VIEWING_UI_OFF" }) do
        HIDDEN_BY[#HIDDEN_BY + 1] = enum("app.GUIDefApp.FORCE_INVISIBLE_TYPE", name, -1)
    end
    local WEAPON_DISPLAY = enum("app.GUIHudDef.TYPE", "WEAPON", 4)
    local DISPLAY_OFF = enum("app.GUIHudDef.DISPLAY", "HIDDEN", 3)
    local CONTROLLER = enum("ace.GUIDef.INPUT_DEVICE", "PAD", 0)
    local PRESSED = enum("app.ActionGuideInputType.TYPE", "ON", 1)
    local BOOST_KEYS = {
        { panel = "PNL_ref_Key_S00", pad = enum("app.PlayerKey.PAD", "DASH", 9), mouse = enum("app.PlayerKey.MKB", "DASH", 26) },
        { panel = "PNL_ref_Key_S01", pad = KEY_Y, mouse = enum("app.PlayerKey.MKB", "ATTACK_00", 12) },
        { panel = "PNL_ref_Key_S02", pad = KEY_B, mouse = enum("app.PlayerKey.MKB", "ATTACK_01", 13) } }

    local element, asset

    local function remove_element()
        if element and element.object:call("get_Valid") then element.object:call("destroy", element.object) end
        element = nil
    end
    local function fail(err)
        hud.err = tostring(err); logf("ERROR in the boost gauge, switched off: %s", hud.err)
        pcall(remove_element)
    end

    local function load_asset()
        local resource = assert(sdk.create_resource("via.gui.GUIResource", ASSET), "missing " .. ASSET):add_ref()
        return assert(resource:create_holder("via.gui.GUIResourceHolder"), "no holder for " .. ASSET):add_ref()
    end
    -- same draw layer as the sharpness gauge, or it would lie above menus
    local function create_element(sharpness)
        asset = asset or load_asset()
        local object = assert(sdk.call_native_func(nil, sdk.find_type_definition("via.GameObject"), "create(System.String)", "GUI025000"), "no object"):add_ref()
        local gui = assert(object:call("createComponent(System.Type)", sdk.typeof("via.gui.GUI")), "no interface component"):add_ref()
        local model = sharpness:get_field("_GUI")
        gui:call("set_Segment", model:call("get_Segment"))
        gui:call("set_RenderOutputID", model:call("get_RenderOutputID"))
        gui:call("set_GUICameraTargetID", model:call("get_GUICameraTargetID"))
        gui:call("set_Enabled", true); gui:call("set_PlaySpeed", 1.0)
        gui:call("set_Asset", asset)
        element = { object = object, gui = gui, parameters = {}, written = {}, flashes = {}, waited = 0 }
    end

    local function write(name, setter, value)
        if element.written[name] == value then return end
        local parameter = element.parameters[name]
        if not parameter then
            parameter = assert(element.gui:call("findParameterVariable(System.String)", name), "no parameter " .. name):add_ref()
            element.parameters[name] = parameter
        end
        parameter:call(setter, value); element.written[name] = value
    end
    local function write_number(name, value) write(name, "set_ValueFloat", value + 0.0) end
    local function write_state(name, value) write(name, "set_ValueState", value) end

    -- A one-time animation starts when its state changes, so the state has to go back before the next one.
    function hud.flash(name, state)
        if not (element and element.window) then return end
        local ok, err = pcall(write_state, name, state); if not ok then return fail(err) end
        element.flashes[name] = os.clock() + FLASH_SECONDS
    end
    local function end_flashes()
        for name, finish in pairs(element.flashes) do
            if os.clock() >= finish then write_state(name, "DEFAULT"); element.flashes[name] = nil end
        end
    end

    local function find_part(path)
        return assert(element.view:call("getObject(System.String)", path), "no " .. path):add_ref()
    end
    local function find_parts()
        element.view = assert(element.gui:call("get_View"), "no view"):add_ref()
        element.window = find_part("RootWindow")
        element.window:call("set_PlayState", "DISABLE")
        logf("boost gauge ready after %d frames", element.waited)
    end

    -- The action guide's own button prompt, the same class the beta's gauge uses. It puts the icon for an action on any panel,
    -- with the player's controller type and key settings.
    local function guide_prompt(manager)
        local guide = manager:call("getGUI", ACTION_GUIDE)
        local rows = guide and guide:get_field("_ActionGuidePanel")
        local row = rows and rows:get_element(0)
        return row and row:call("get__Icon")
    end
    local function show_keys(manager)
        local device = manager:call("get_LastInputDevice")
        if device == element.device then return end
        local prompt = guide_prompt(manager); if not prompt then return end     -- the action guide is not there yet
        element.device = device
        for _, key in ipairs(BOOST_KEYS) do
            local known = prompt:call("setPLButtonIconTex", find_part(KEYS_PANEL .. "/" .. key.panel), key.pad, key.mouse, PRESSED, PRESSED)
            logf("gauge button %s: action %d, device %s, icon set %s", key.panel, key.pad, tostring(device), tostring(known))
        end
    end

    -- TOCHARGE, TOACTIVE and TOBOOST play once and go on to the lasting state by themselves
    local function show_mode(manager)
        local offered = can_pay() and manager:call("get_LastInputDevice") == CONTROLLER       -- the boost has no keys on a keyboard
        local mode = br.boosted and "TOBOOST" or can_pay() and "TOACTIVE" or "TOCHARGE"
        write_state("State_GaugeMode", mode)
        write_state("State_Guide01", offered and "FADE_IN" or "FADE_OUT")
        write_state("State_All", "FOCUS")
    end
    -- The two small extra bars of the file belong to a skill of the beta that this game does not have.
    local function show_time()
        write_number("Gauge_Timer", br.boosted and math.ceil(br.timer / br.limit * 200) / 2 or 0)
        write("Num_AddTimer", "set_ValueUnsignedInt", 0)
    end
    local function show_gauge(manager)
        write_number("Gauge_Max", G.max); write_number("Gauge_Threshold", G.cost)
        write_number("Gauge_Current", math.floor(br.gauge))
        show_mode(manager); show_time(); end_flashes()
    end

    -- Shown as long as the weapon is out. The sharpness gauge is no guide for this, it fades out by itself.
    local function display_hidden(manager)
        for _, reason in ipairs(HIDDEN_BY) do
            if manager:call("checkForceInvisibleFlag", reason) then return true end
        end
        -- the player can hide the weapon gauges in the options
        if manager:call("get_HudDisplayManager"):call("getHudDisplay", WEAPON_DISPLAY) == DISPLAY_OFF then return true end
        return sdk.get_managed_singleton("app.PlayerManager"):get_field("_IsCurrentFramePause")
    end
    local function show_window(shown)
        if element.shown == shown then return end
        element.shown = shown; element.window:call("set_PlayState", shown and "FADE_IN" or "FADE_OUT")
    end

    local function update()
        if element and not element.object:call("get_Valid") then element = nil end
        local wanted = cfg.enabled and br.show and br.seen and os.clock() - br.seen < 0.25
        if not wanted then if element and element.window then show_window(false) end return end
        local manager = sdk.get_managed_singleton("app.GUIManager")
        local sharpness = manager and manager:call("getGUI", SHARPNESS_GAUGE); if not sharpness then return end
        if not element then return create_element(sharpness) end
        if not element.window then
            element.waited = element.waited + 1
            if element.gui:call("get_Ready") and element.gui:call("get_View") then return find_parts() end
            if element.waited >= LOAD_FRAMES then
                logf("boost gauge not loaded after %d frames, making a new one", LOAD_FRAMES)
                remove_element()
            end
            return
        end
        show_gauge(manager); show_window(br.drawn and not display_hidden(manager))
        if hud.keysErr then return end
        local ok, err = pcall(show_keys, manager)     -- wrong button icons are no reason to lose the gauge
        if not ok then hud.keysErr = tostring(err); logf("ERROR in the gauge's button icons: %s", hud.keysErr) end
    end
    re.on_pre_application_entry("LateUpdateBehavior", function()
        if hud.err then return end
        local ok, err = pcall(update); if not ok then fail(err) end
    end)
    re.on_script_reset(function() pcall(remove_element) end)
end

re.on_draw_ui(function()
    if not imgui.tree_node("Great Sword Boost " .. VERSION) then return end
    local changed = false
    local function checkbox(key, label)
        local clicked, value = imgui.checkbox(label, cfg[key])
        if clicked then cfg[key] = value; changed = true end
    end
    checkbox("enabled", "Enabled")
    if imgui.tree_node("Testing") then
        checkbox("free_gauge", "Moves cost no gauge")
        checkbox("short_boost", "The boost ends after one charged attack")
        checkbox("online", "Online: show my moves to players who also have this mod")
        checkbox("log", "Write a log file")
        imgui.text(string.format("State: %s   gauge %.0f   boost %.1f s", tostring(br.status), br.gauge, br.timer))
        local errors = { lastErr or "", br.hitErr or "", guideErr or "", hud.err or "", hud.keysErr or "", online.err or "",
            snd.err or "", snd.movesErr or "", fx.err or "", fx.movesErr or "", gesture.err or "" }
        for _, err in ipairs(errors) do if err ~= "" then imgui.text("error: " .. err) end end
        imgui.tree_pop()
    end
    if changed then json.dump_file(CONFIG, cfg) end
    imgui.tree_pop()
end)
-- effects and looping sounds never outlive the great sword: loading screens, cutscenes, quitting, script reset
re.on_pre_application_entry("LateUpdateBehavior", function()
    if br.show and br.seen and os.clock() - br.seen > 1.0 then
        logf("hunter not controlled for 1 s: effects and sounds stopped"); pcall(present_off); br.show = false
    end
end)
re.on_script_reset(function() pcall(present_off); pcall(snd.reset); busy(false) end)
