STARTS = {}     -- every animation start with its blend
-- simulated game for gs_bracer.lua: enough of the engine to walk every move path and catch script errors
LOG, CALLS, CLOCK = {}, {}, 100.0
local real_open = io.open
io.open = function(p, m) return { write = function(_, s) LOG[#LOG + 1] = s:gsub("\n$", "") end, flush = function() end, close = function() end } end
os.clock = function() return CLOCK end
json = { load_file = function() return { log = true } end, dump_file = function() end }
local addr = 1000
local function rec(k, v) CALLS[#CALLS + 1] = { k, v } end
local function obj(tn, fields, methods)
    addr = addr + 16
    local o = { __tn = tn, __f = fields or {}, __m = methods or {}, __a = addr }
    local api = {}
    function api:get_address() return self.__a end
    function api:add_ref() return self end
    function api:get_field(n) return self.__f[n] end
    function api:set_field(n, v) if v == nil then error("set_field nil " .. n) end self.__f[n] = v end
    function api:get_type_definition() local t = self.__tn; return { get_full_name = function() return t end, is_a = function(_, x) return x == t end } end
    function api:call(sig, ...)
        local n = sig:match("^([%w_%.]+)"); local m = self.__m[sig] or self.__m[n]
        if m then return m(self, ...) end
        if n == ".ctor" then return end
        if n == "MemberwiseClone" then local c = obj(self.__tn, {}, self.__m); for k, v in pairs(self.__f) do c.__f[k] = v end return c end
        error("no method " .. sig .. " on " .. self.__tn)
    end
    return setmetatable(o, { __index = function(t, k) if api[k] then return api[k] end local m = rawget(t, "__m")[k]; if m then return m end return rawget(t, "__f")[k] end })
end
local function list(items) return obj("list", {}, { get_Count = function() return #items end, get_Length = function() return #items end,
    get_Item = function(_, i) return items[i + 1] end, get_element = function(_, i) return items[i + 1] end, Add = function(_, v) items[#items + 1] = v end }) end
NAMES = { "SIDE_SLASH", "SPIRIT_CHARGE", "SPIRIT_VERTICAL_SLASH", "SPIRIT_VERTICAL_SLASH2", "SPIRIT_SIDE_SLASH", "PARRY_CHARGE", "PARRY_SLASH", "PENETRATE_SLASH", "IDLE_TO_PARRY_CHARGE", "STRONG_VERTICAL_SLASH", "PARRY_SLASH_HIT_L", "STORNG_CHARGE", "STRONG_SIDE_SLASH", "PENETRATE_SLASH_HIGH", "CHARGE"}
CLASS = { "cSideSlash", "cSpiritCharge", "cSpiritVerticalSlash", "cSpiritVerticalSlash2", "cSpiritSideSlash", "cParryCharge", "cParrySlash", "cPenetrateSlash", "cIdleToParryCharge", "cStrongVerticalSlash", "cParrySlashHitL", "cStrongCharge", "cStrongSideSlash", "cPenetrateSlashHigh", "cCharge"}
-- world
USERDATA = {}
W = { action = "app.PlayerCommonAction.cIdle", bank = 20, motion = 0, frame = 0, speed = 1.0, yaw = 0, pad = 0, y = false, b = false, stick = nil, weapon = 0, drawn = true,
    charge = 0, banks = {}, lists = {}, effects = 0, live = 0, sounds = {}, turned = {}, paused = false }
local layer = obj("layer", {}, { get_MotionBankID = function() return W.bank end, get_MotionID = function() return W.motion end, get_Frame = function() return W.frame end,
    set_Speed = function(_, v) W.speed = v end, get_Speed = function() return W.speed or 1.0 end, changeMotion = function(_, b, id, f, i, mode, curve) STARTS[#STARTS + 1] = { bank = b, blend = i }; W.mode, W.curve = mode, curve; W.bank, W.motion, W.frame = b, id, f; W.blend = string.format("%s %.0f mode %s curve %s", id, i, tostring(W.mode), tostring(W.curve)); rec("motion", id .. "@" .. string.format("%.0f", f)); rec("blend", W.blend) end })
-- the spare upper body layers: 17 is taken by the game, 16 is the first free one
UPPER = {}
for n = 1, 17 do
    local u = { on = n == 17, bank = 0, motion = 0, frame = 0, rate = 1.0 }; UPPER[n] = u
    u.object = obj("layer", {}, { get_MotionBankID = function() return u.bank end, get_MotionID = function() return u.motion end, get_Frame = function() return u.frame end,
        get_Enabled = function() return u.on end, set_Enabled = function(_, v) u.on = v; rec("upper", v and "on" or "off") end, get_BlendMode = function() return 0 end, get_JointMaskID = function() return 0 end,
        get_BlendRate = function() return u.rate end, set_BlendRate = function(_, v) assert(math.type(v) == "float"); u.rate = v end, set_Speed = function() end,
        changeMotion = function(_, b, id, f) u.bank, u.motion, u.frame = b, id, f; rec("upper", id .. "@0") end })
end
local motion = obj("motion", {}, { findMotionBank = function() return W.attached and not W.lost and {} or nil end, getDynamicMotionBankCount = function() return 3 end, setDynamicMotionBankCount = function() end,
    setDynamicMotionBank = function() end, setupMotionBank = function() W.attached = true end, getLayerCount = function() return 18 end,
    getLayer = function(_, n) if n == 0 then return layer end return UPPER[n].object end })
local axis = {}
local function joints(have) return obj("transform", {}, { get_AxisZ = function() return { x = math.sin(W.yaw), y = 0, z = math.cos(W.yaw) } end,
    getJointByName = function(_, n) return have[n] and {} or nil end }) end
-- SOUND_LISTS (trigger -> events, from the mod's list files) and SOUND_TRACKS (clip -> sound tracks, from the mod's bank) come from dry.py
SOUND_LISTS, SOUND_TRACKS = SOUND_LISTS or {}, SOUND_TRACKS or {}
local function play_trigger(id)
    for _, file in ipairs(W.lists) do
        for _, event in ipairs(SOUND_LISTS[file] and SOUND_LISTS[file][id] or {}) do rec("sound", string.format("%08x f%.0f m%d", event, W.frame, W.motion)); W.sounds[#W.sounds + 1] = event; HEARD_ANY = true end
        if SOUND_LISTS[file] and SOUND_LISTS[file][id] then return end
    end
    LISTED = LISTED or {}; LISTED[#LISTED + 1] = string.format("%d@%.0f", id, W.frame)
end
local track_clip, track_frame, loop_sound
function PLAY_TRACKS()
    if W.bank ~= 9511 then track_clip = nil end
    local tracks = W.bank == 9511 and SOUND_TRACKS[W.motion] or {}
    if track_clip ~= W.motion or W.frame < track_frame then track_frame = W.frame - W.speed end
    for _, t in ipairs(tracks.once or {}) do if t[2] > track_frame and t[2] <= W.frame then play_trigger(t[1]) end end
    if tracks.loop ~= loop_sound then
        if loop_sound then rec("loop", loop_sound .. " off") end
        loop_sound = tracks.loop; if loop_sound then play_trigger(loop_sound); rec("loop", loop_sound .. " on") end
    end
    track_clip, track_frame = W.bank == 9511 and W.motion or nil, W.frame
end
local box = obj("soundlib.SoundContainer", {}, {
    get_AllTriggerInfoListData = function() local r = {}; for i, path in ipairs(W.lists) do r[i] = USERDATA[path] end return list(r) end,
    get_BankResourceList = function() return list(W.banks) end,
    requestDynamicLoad = function(_, d) rec("load", d.__path)
        if d.__f._TriggerInfoList then W.lists[#W.lists + 1] = d.__path else W.banks[#W.banks + 1] = d.__f._BankList:get_element(0) end end,
    requestDynamicUnload = function(_, d) rec("unload", d.__path)
        local loaded, entry = W.banks, d.__f._BankList and d.__f._BankList:get_element(0)
        if not entry then loaded, entry = W.lists, d.__path end
        for i = #loaded, 1, -1 do if loaded[i] == entry then table.remove(loaded, i) end end end,
    trigger = function(_, id) assert(math.type(id) == "integer"); play_trigger(id) end })
local weapon_box = obj("soundlib.SoundContainer", {}, { trigger = function(_, id) LISTED = LISTED or {}; LISTED[#LISTED + 1] = string.format("weapon %d@%.0f", id, W.frame); return 1 end })
box.__m.getRegisteredContainerById = function(_, id) return id == 3080540548 and weapon_box or nil end
local body = obj("go", {}, { get_Transform = function() return joints({ L_ForearmTwist_HJ_02 = true }) end, getComponent = function(_, t) return t == "soundlib.SoundContainer" and box or motion end })
local blade = obj("go", {}, { get_Transform = function() return joints({ root = true, VFX_Attack = true }) end })
W.slinger = true
Quaternion = { new = function(w, x, y, z) return { w = w, x = x, y = y, z = z } end }
local serial = 0
local provider = obj("provider", {}, { requestEffect = function(_, l, pos, q, go, joint)
    serial = serial + 1; W.effects = W.effects + 1; W.live = W.live + 1
    local e = l:get_element(0).__f
    rec("effect", string.format("%s m%d f%.0f joint=%s scale=%.1f", tostring(l:get_element(0).__res), W.motion, W.frame, tostring(joint), e.Scale.x))
    local c; c = obj("container", { SerialNo = serial, IsReadyResource = true }, { finishAll = function() rec("finish", c.__name); W.live = W.live - 1 end, killAll = function() rec("kill", c.__name); W.live = W.live - 1 end })
    c.__name = l:get_element(0).__res; return c end })
local handling = obj("handling", { _ChargeTimer = 0.0, parry = 0 }, {
    get_ChargeLevel = function() return W.chargeLevel or 0 end, get_ParryState = function(self) return self.__f.parry end, set_IsParryInfoContinue = function(self, v) self.__f.keepsTarget = v end })
HANDLING = handling
local function set_action(n) W.action = n; W.bank, W.motion, W.frame = 20, 999, 0; handling.__f._ChargeTimer = 0.0 end
SET_ACTION = set_action
local hooks = {}
local function request(self, _, id) -- goes through the script's own hook like in the game
    local i = id.__f._Index; local h = hooks["app.HunterCharacter.changeActionRequestWithDamageCheck(app.AppActionDef.LAYER, ace.ACTION_ID, System.Boolean)"]
    if h and h.pre({ [2] = self, [3] = 0, [4] = id }) == 1 then h.post(1); return false end
    if h then h.post(1) end
    if id.__f._Category == 1 then rec("action", "draw " .. i); return true end
    rec("action", CLASS[i + 1]); PENDING = "app.Wp00Action." .. CLASS[i + 1]; return true
end
GAME_REQUEST = function(i) local id = obj("ace.ACTION_ID", { _Category = 2, _Index = i }); return request(HUNTER, 0, id) end
HUNTER = obj("app.HunterCharacter", { _HunterEffect = obj("he", { _OEM2 = obj("oem", { StandardProvider = provider }, { getExternalDataContainerIndexFromId = function(_, id) assert(id == 0); return 0 end, requestEffect = function(_, id, _, _, owner, joint)
    assert(id.list == 0, "effect without the list's number")
    local code = ({ [2] = "11_pl_gauntlet_000", [4] = "11_it00_500" })[id.number]
    if code then
        if W.loading then return nil end
        serial = serial + 1; W.effects = W.effects + 1; W.live = W.live + 1; rec("effect", string.format("%s m%d f%.0f", code, W.motion, W.frame))
        local ended; local function leave() if not ended then W.live = W.live - 1 end ended = true end
        return obj("container", { SerialNo = serial }, { finishAll = function() rec("finish", code); leave() end, killAll = function() rec("kill", code); leave() end })
    end
    if id.section == 13 then
        assert(joint == "VFX_Attack" and owner == blade, "level 4 effect at the wrong place"); rec("bracer", string.format("13-%d on %d@%.0f", id.number, W.motion, W.frame))
        serial = serial + 1
        local function ended() rec("bracer", string.format("13-%d off@%.0f", id.number, W.frame)) end
        return obj("container", { SerialNo = serial }, { finishAll = ended, killAll = ended })
    end
    local arm = "L_ForearmTwist_HJ_02"
    assert(joint == (({ [1] = arm, [2] = arm, [3] = arm, [4] = "Spine_2", [21] = arm })[id.number] or "root"), "effect at the wrong joint")
    assert(owner == (joint == "root" and blade or body), "effect on the wrong object")
    serial = serial + 1; assert(id.section == 14); rec("bracer", string.format("%d on %d@%.0f", id.number, W.motion, W.frame))
    local row = obj("container", { SerialNo = serial }, { finishAll = function() rec("bracer", id.number .. " off") end, killAll = function() rec("bracer", id.number .. " gone") end,
        setExternParameter = function(_, name, v) assert((name == "OptionA" or name == "IsGuard") and v == true); rec("bracer", name == "IsGuard" and "guard" or "option") end })
    return row end }) }) }, {
    get_GameObject = function() return body end, get_WeaponType = function() return W.weapon end, get_IsWeaponOn = function() return W.drawn end, get_IsMaster = function() return true end, get_IsUserControl = function() return true end,
    get_BaseActionController = function() return obj("bac", {}, { get_CurrentAction = function() if not RUNNING or RUNNING.__tn ~= W.action or RUNNING_CLASH ~= CLASH then RUNNING, RUNNING_CLASH = obj(W.action, CLASH), CLASH end return RUNNING end }) end,
    get_Weapon = function() return obj("weapon", {}, { get_GameObject = function() return blade end }) end, get_ActionMotionSpeed = function() return 1.0 end, get_WeaponHandling = function() return handling end, get_IsInBaseCamp = function() return W.camp or false end, get_IsInLifeArea = function() return false end, isDisabledWpAction = function() return false end,
    changeActionRequestWithDamageCheck = request, changeActionRequest = request,
    turnDirection_MotionSequence = function(_, v) W.yaw = math.atan(v.x, v.z); W.turned[#W.turned + 1] = math.deg(W.yaw) end, disableActionTurnDirection = function() rec("turn", "end") end })
local controller = obj("controller", {}, { get_Character = function() return HUNTER end, get_MergedVirtualInput = function() return obj("in", {}, { getKey = function(_, k)
    return obj("key", {}, { get_On = function() if k == 0 then return W.y end return W.b end, clear = function() CLEARED = CLEARED or {}; CLEARED[k] = (CLEARED[k] or 0) + 1 end }) end }) end })
setmetatable(controller, { __index = (function(old) return function(t, k) if k == "get_field" then return function(_, n) return W.stick and { x = math.sin(W.stick), y = 0, z = math.cos(W.stick) } or nil end end return old(t, k) end end)(getmetatable(controller).__index) })
Vector3f = { new = function(x, y, z) return { x = x, y = y, z = z } end }
ValueType = { new = function(t) return obj(type(t) == "table" and t.n or "vt") end }
thread = { get_hook_storage = function() STORE = STORE or {}; return STORE end }
local consts = { ["ace"] = 0 }
local function tdef(n)
    return { n = n, get_field = function(_, f)
            if n == "app.cEmModuleScar.cScarParts.STATE" then return { get_data = function() return f == "RAW" and 1 or 2 end } end
            local v = ({ ATTACK_00 = 0, ATTACK_01 = 1, FrontFade = 1, CrossFade = 2, Linear = 0, Smooth = 1, RTrigTop = 1024, LTrigBottom = 512, WpOn = 0, BASE = 0, UI020014 = 14, UI020015 = 15, DASH = 9, ON = 1, CUTSCENE = 10, START = 0 })[f]; return { get_data = function() return v end } end,
        get_fields = function() local r = {}; for i, k in ipairs(NAMES) do r[i] = { is_static = function() return true end, get_name = function() return k end, get_data = function() return i - 1 end } end return r end,
        get_method = function(_, m) return { n = n .. "." .. m, call = function(_, _, _, id) rec("stop", id) end } end }
end
sdk = { typeof = function(n) return n end, find_type_definition = tdef, get_native_singleton = function() return 1 end, get_managed_singleton = function(n) return n == "app.GUIManager" and GUI_MANAGER or obj("pm", { _IsCurrentFramePause = W.paused }, { getMasterPlayer = function() return MASTER_PLAYER end }) end,
    call_native_func = function(_, _, n) if n == "create(System.String)" then return new_gauge() end return { get_Button = function() return W.pad end } end,
    create_resource = function(t, p) local o = obj(t, {}, {}); o.__p = p; rawset(o, "create_holder", function() local h = obj("holder"); rawset(h, "__p", p); return h end); return o end,
    create_instance = function(n)
        if n:find("List`1") then local l = list({}); return l end
        local o = obj(n, {}, { get_Valid = function() return not W.loading end, setResourcesCount = function() end, set_MotionBank = function() end })
        if n == "via.effect.script.EffectID" then o.__m[".ctor"] = function(_, list, section, number) rawset(o, "list", list); rawset(o, "section", section); rawset(o, "number", number) end end
        o.__m.setResources = function(_, _, h) rawset(o, "__res", h.__p:match("11_[%w_]+")) end
        return o end,
    create_userdata = function(t, p) local d
        if t == "soundlib.SoundTriggerInfoListData" then d = obj(t, { _TriggerInfoList = list({ obj("soundlib.SoundTriggerInfo") }) })
        else d = obj(t, { _BankList = list({ obj("bank", {}, { get_ResourcePath = function() return "Sound/Wwise/" .. p:match("(gs_bracr_%w+_v1)") .. ".sbnk" end }) }) }) end
        rawset(d, "__path", p); USERDATA[p] = d; return d end,
    hook = function(m, pre, post) hooks[m.n] = { pre = pre, post = post } end, to_managed_object = function(x) return x end, to_int64 = function(x) return x end, to_ptr = function(x) return x end,
    get_native_field = function(o, _, n) return o.__f[n] end, PreHookResult = { SKIP_ORIGINAL = 1 } }
re = { on_frame = function(f) FRAME = f end, on_draw_ui = function(f) UI = f end, on_pre_application_entry = function(n, f) ENTRY = ENTRY or {}; ENTRY[#ENTRY + 1] = f; LATE = function() for _, x in ipairs(ENTRY) do x() end end end, on_script_reset = function(f) local earlier = RESET; RESET = function() if earlier then earlier() end f() end end }
imgui = setmetatable({ get_display_size = function() return { x = 1920, y = 1080 } end, tree_node = function() return true end }, { __index = function() return function(_, v) return false, v end end })
draw = { filled_rect = function() end }
HOOKS = hooks
-- the interface: one element with parameters, and the sharpness gauge it follows
SCREEN = { made = 0, live = 0, values = {}, history = {}, icons = {}, window = "", device = 0, ready = true }
local FLOATS = { Gauge_Max = 1, Gauge_Threshold = 1, Gauge_Current = 1, Gauge_Timer = 1, Gauge_AddTimer0 = 1, Gauge_AddTimer1 = 1 }
local STATES = { State_GaugeMode = "TOCHARGE TOACTIVE TOBOOST", State_Guide01 = "FADE_IN FADE_OUT", State_All = "FOCUS UNFOCUS", State_Consume = "CONSUME DEFAULT", State_GaugeHeal = "HEAL DEFAULT", State_TimerHeal = "HEAL DEFAULT" }
local function parameter(name)
    local function keep(v) assert(v ~= nil); SCREEN.values[name] = v; SCREEN.history[#SCREEN.history + 1] = name .. "=" .. tostring(v) end
    return obj("parameter", {}, { set_ValueFloat = function(_, v) assert(FLOATS[name] and math.type(v) == "float", name); keep(v) end,
        set_ValueUnsignedInt = function(_, v) assert(name == "Num_AddTimer" and math.type(v) == "integer", name); keep(v) end,
        set_ValueState = function(_, v) assert(STATES[name] and STATES[name]:find(v, 1, true), name .. " " .. v); keep(v) end })
end
local function screen_object(path)
    if path == "RootWindow" then return obj("window", {}, { set_PlayState = function(_, v) SCREEN.window = v end }) end
    local prompt = "RootWindow/PNL_All/PNL_Scale/PNL_Pat00/PNL_Guide/PNL_Guide01/PNL_Guide01_LChange/"
    local known = { PNL_ref_Key_S00 = 1, PNL_ref_Key_S01 = 1, PNL_ref_Key_S02 = 1 }
    local key = path:match("^" .. prompt .. "PNL_GuideButtons02/([%w_]+)$")
    assert(known[key], path)
    local panel = obj("panel"); rawset(panel, "__key", key); return panel
end
local prompt = obj("app.cGUITripleGuideIcon", {}, {
    setPLButtonIconTex = function(_, panel, pad, mouse, how, how2)
        assert(mouse and how == 1 and how2 == 1); if SCREEN.badKeys then error("icons") end
        SCREEN.icons[panel.__key] = SCREEN.device * 100 + pad; return true end })
local guide = obj("app.GUI020014", { _ActionGuidePanel = list({ obj("row", {}, { get__Icon = function() return prompt end }) }) })
function new_gauge()
    local alive, go = true, nil
    SCREEN.made, SCREEN.live = SCREEN.made + 1, SCREEN.live + 1
    local view = obj("view", {}, { getObject = function(_, p) return screen_object(p) end })
    local gui = obj("gui", {}, { set_Segment = function(_, v) assert(v == 12) end, set_RenderOutputID = function(_, v) assert(v == 1) end, set_Enabled = function(_, v) assert(v) end, set_PlaySpeed = function(_, v) assert(v == 1) end, set_GUICameraTargetID = function(_, v) assert(v == 0) end,
        set_Asset = function(_, h) assert(h.__p:find("ui025000%.gui$")) end, get_Ready = function() return SCREEN.ready end, get_View = function() return view end, findParameterVariable = function(_, n) return parameter(n) end })
    go = obj("go", {}, { createComponent = function(_, t) assert(t == "via.gui.GUI"); return gui end, get_Valid = function() return alive end, destroy = function(_, x) assert(x == go and alive); alive = false; SCREEN.live = SCREEN.live - 1 end })
    KILL_GAUGE = function() alive = false; SCREEN.live = SCREEN.live - 1 end
    return go
end
local sharp = obj("app.GUI020015", { _GUI = obj("gui", {}, { get_Segment = function() return 12 end, get_RenderOutputID = function() return 1 end, get_GUICameraTargetID = function() return 0 end }) })
GUI_MANAGER = obj("app.GUIManager", {}, { getGUI = function(_, id) if id == 14 then return not SCREEN.noGuide and guide or nil end assert(id == 15); return sharp end, checkForceInvisibleFlag = function(_, reason) return reason == SCREEN.hiddenBy end, get_LastInputDevice = function() return SCREEN.device end,
    get_HudDisplayManager = function() return obj("hud", {}, { getHudDisplay = function(_, part) assert(part == 4); return SCREEN.display or 1 end }) end, convertFuncToIconUVSequence = function() return 1 end,
    createIconSettingFromPlayerFunc = function(_, pad, mouse) assert(pad and mouse); return pad end, convertFuncToIconUVPattern = function(_, device, setting) return device * 100 + setting end })
local LENS = { [300] = 299, [301] = 45, [302] = 45, [304] = 146, [305] = 74, [308] = 113, [309] = 326, [310] = 241, [311] = 234, [312] = 358, [313] = 100, [314] = 47, [315] = 100, [316] = 61, [317] = 89, [318] = 47, [319] = 110, [320] = 120, [999] = 200, [248] = 340, [218] = 210, [329] = 210, [330] = 88, [482] = 144 }
function TICK(n)
    for _ = 1, n or 1 do
        CLOCK = CLOCK + 1 / 60
        if PENDING then set_action(PENDING); PENDING = nil end
        for _, u in pairs(UPPER) do if u.on and not W.paused then u.frame = u.frame + 1 end end
        if not W.paused then W.frame = math.min(W.frame + W.speed, (LENS[W.motion] or 200)); PLAY_TRACKS(); if W.action:find("Charge") then handling.__f._ChargeTimer = handling.__f._ChargeTimer + 1 / 60 end end
        local h = hooks["app.cPlayerCommandController.mergeAndUpdateInput"]; h.pre({ [2] = controller }); h.post(0); LATE()
    end
end
function HIT(mv)
    local atk = obj("app.cAttackParamPl", { _Attack = mv, _FixAttack = 0, _WeaponType = 0, _IsSensor = false })
    local hit = obj("app.HitInfo", { ["<DamageData>k__BackingField"] = obj("app.cDamageParamEm"), ["<AttackData>k__BackingField"] = atk, ["<DamageAttackData>k__BackingField"] = atk }, {
        getActualDamageOwner = function() return obj("go", {}, { getComponent = function() return obj("app.EnemyCharacter", { _Context = obj("holder", {}, { get_Em = function() return obj("em", {}, { get_IsZako = function() return W.smallMonster or false end }) end }) }) end }) end })
    local a = hooks["app.HunterCharacter.makeActualAttackParam(app.HitInfo, System.Boolean)"]; STORE = nil
    a.pre({ [2] = HUNTER, [3] = hit }); atk.__f._Attack = mv * 10; a.post(0)
    hooks["app.HunterCharacter.evHit_AttackPostProcess(app.HitInfo)"].pre({ [2] = HUNTER, [3] = hit })
    OFFSET_DAMAGE = hit:get_field("<AttackData>k__BackingField"):get_field("_ParryDamage")
    return hit:get_field("<AttackData>k__BackingField"):get_field("_Attack") / 10
end
function CLEAR() LOG, CALLS = {}, {} end

do local old = sdk.find_type_definition
    sdk.find_type_definition = function(n)
        if n == "via.gui.message" then return { get_method = function() return { call = function(_, _, g) return W.noGuide and "" or "Boost Driver" end } end } end
        if n == "via.gui.message" and W.noGuide then return nil end
        if n == "System.Guid" then return { get_method = function() return { call = function(_, _, g) assert(#g == 36); return g end } end } end
        return old(n) end end
-- the guide id the game would look up for the move that is running (both mods' conversions applied)
function GUIDE_ID(vanilla) local o = { __f = { ActionGuideID = vanilla } }; function o:get_field(f) return self.__f[f] end; function o:set_field(f, v) self.__f[f] = v end
    local h = HOOKS["app.GUIActionGuideParamGetter.getConvertPLActionGuideID"]; h.pre({ [2] = o }); h.post(0); return o.__f.ActionGuideID end
function SCAR() local part = { _State = 1 }; function part:get_field(f) return self[f] end
    local h = HOOKS["app.cEmModuleScar.cScarParts.changeState(app.cEmModuleScar.cScarParts.STATE, app.TARGET_ACCESS_KEY, System.Boolean)"]; h.pre({ [2] = part, [3] = 2 }); part._State = 2; h.post(0) end

-- a second game: another player's hunter, which gets the numbers that this one sends
SENT = {}
MASTER_PLAYER = obj("info", {}, { get_Character = function() return HUNTER end, get_Entity = function() return obj("entity", {}, { get_MasterControllerEntity = function() return obj("master", {}, {
    get_Network = function() return obj("network", {}, { sendPacket_ActionInternalSync = function(_, base, value) assert(base == true and math.type(value) == "integer" and value >= 0 and value < 2 ^ 32); SENT[#SENT + 1] = value end }) end }) end }) end })
OTHER = { bank = 20, motion = 999, frame = 0, speed = 1, weapon = 0, index = -1, attached = false, plays = {} }
local other_layer = obj("layer", {}, { get_MotionBankID = function() return OTHER.bank end, get_MotionID = function() return OTHER.motion end, get_Frame = function() return OTHER.frame end,
    set_Speed = function(_, v) OTHER.speed = v end, changeMotion = function(_, b, id, f, blend) OTHER.bank, OTHER.motion, OTHER.frame = b, id, f; OTHER.plays[#OTHER.plays + 1] = string.format("%d:%d@%.0f/%.0f", b, id, f, blend) end })
local other_motion = obj("motion", {}, { findMotionBank = function() return OTHER.attached and CLOCK > OTHER.attached and {} or nil end, getDynamicMotionBankCount = function() return 0 end, setDynamicMotionBankCount = function() end,
    setDynamicMotionBank = function() end, setupMotionBank = function() OTHER.attached = OTHER.attached or CLOCK end, getLayer = function() return other_layer end })
local other_body = obj("go", {}, { getComponent = function() if OTHER.gone then error("destroyed") end return other_motion end })
local other_hunter = obj("app.HunterCharacter", {}, { get_GameObject = function() return other_body end, get_WeaponType = function() return OTHER.weapon end, get_IsMaster = function() return false end,
    get_BaseActionController = function() return obj("bac", {}, { get_CurrentActionID = function() return obj("ace.ACTION_ID", { _Category = 2, _Index = OTHER.index }) end }) end })
local function index_of(name) for i, n in ipairs(CLASS) do if n == name then return i - 1 end end return -1 end
INDEX_OF = index_of
function RECEIVE(value, action) -- true when the game never sees the number
    return hooks["app.cReplicaHunterNetwork.receivePacket_ActionInternalSync"].pre({ [2] = obj("replica", {}, { get_Character = function() return other_hunter end }), [3] = obj("packet", { MarkedValue = value, ActionCategory = 2, ActionIndex = index_of(action or "cSideSlash") }) }) == 1
end
function OTHER_ACTION(name) OTHER.index = index_of(name); OTHER.bank, OTHER.motion, OTHER.frame = 20, 999, 0 end
function OTHER_TICK(n) for _ = 1, n do OTHER.frame = OTHER.frame + OTHER.speed; TICK(1) end end
