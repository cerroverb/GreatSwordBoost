-- on top of dry.lua: several hooks per method, real key objects, action begin hooks, so both mods can run together
for _ = 1, 7 do NAMES[#NAMES], CLASS[#CLASS] = nil, nil end      -- added again below, the tests count on this order
for _, n in ipairs({ { "UP_SLASH", "cUpSlash" }, { "IDLE_TO_CHARGE", "cIdleToCharge" }, { "STORNG_CHARGE", "cStrongCharge" }, { "IDLE_TO_PARRY_CHARGE", "cIdleToParryCharge" }, { "STRONG_VERTICAL_SLASH", "cStrongVerticalSlash" }, { "PARRY_SLASH_HIT_L", "cParrySlashHitL" }, { "STRONG_SIDE_SLASH", "cStrongSideSlash" } }) do NAMES[#NAMES + 1] = n[1]; CLASS[#CLASS + 1] = n[2] end
local chain = {}
sdk.hook = function(m, pre, post)
    local n = m.n:gsub("^app%.HunterCharacter%.changeActionRequest%b()", "%0"); local c = chain[n]
    if not c then c = {}; chain[n] = c
        HOOKS[n] = { pre = function(a) local s; for _, h in ipairs(c) do if h[1] and h[1](a) == 1 then s = 1 end end return s end,
            post = function(r) for _, h in ipairs(c) do if h[2] then local x = h[2](r); if x ~= nil then r = x end end end return r end } end
    table.insert(c, HOOKS_REVERSED and 1 or #c + 1, { pre, post })
end
KEYS = { [0] = { on = false, trig = false, was = false }, [1] = { on = false, trig = false, was = false } }
SEEN = { [0] = 0, [1] = 0 }
local kobj = {}
for k = 0, 1 do local s = KEYS[k]; kobj[k] = { get_On = function() return s.on end, get_OnTrigger = function() return s.trig end, clear = function() s.on, s.trig = false, false end,
    set_On = function(_, v) s.on = v end, set_OnTrigger = function(_, v) s.trig = v end } end
BOTH_INPUT = { getKey = function(_, k) return kobj[k] or { clear = function() end } end }
CTRL = { get_Character = function() return HUNTER end, get_MergedVirtualInput = function() return BOTH_INPUT end,
    get_field = function() return W.stick and { x = math.sin(W.stick), y = 0, z = math.cos(W.stick) } or nil end }
imgui.load_font = function() return 1 end; draw.text = function() end
local CHARA = setmetatable({}, { __index = function(_, k) return function(_, ...) if k == "get_type_definition" then return { get_full_name = function() return W.action end } elseif k == "call" then return HUNTER end end end })
local function enter(n)        -- as in the game: the scripts see the old animation first, then the new action puts its own on
    local h = HOOKS[n .. ".doEnter"]; local offset = W.bank == 20 and (W.motion == 476 or W.motion == 477)
    if h then h.pre({ [2] = CHARA }) end
    SET_ACTION(n); W.bank, W.motion = 20, offset and n == "app.Wp00Action.cSideSlash" and 313 or 214
    if h then h.post(0) end
end
function TICK(n)
    for _ = 1, n or 1 do
        CLOCK = CLOCK + 1 / 60
        for _, u in pairs(UPPER) do if u.on and not W.paused then u.frame = u.frame + 1 end end
        if not W.paused then W.frame = W.frame + W.speed; if W.action:find("Charge") then HANDLING.__f._ChargeTimer = HANDLING.__f._ChargeTimer + 1 / 60 end end
        for k = 0, 1 do local s = KEYS[k]; local now = k == 0 and W.y or k == 1 and W.b; s.on = now; s.trig = now and not s.was; s.was = now end
        local h = HOOKS["app.cPlayerCommandController.mergeAndUpdateInput"]; h.pre({ [2] = CTRL }); h.post(0)
        for k = 0, 1 do if KEYS[k].trig then SEEN[k] = SEEN[k] + 1 end end
        if PENDING then local p = PENDING; PENDING = nil; enter(p) end
        SHOWN = W.bank .. ":" .. W.motion                                        -- what the player sees this frame
        TRACE[#TRACE + 1] = SHOWN; LATE()
    end
end
TRACE = {}
local base = HOOKS
GAME_ASK = function(i) local id = { __f = { _Category = 2, _Index = i } }
    local n = "app.HunterCharacter.changeActionRequestWithDamageCheck(app.AppActionDef.LAYER, ace.ACTION_ID, System.Boolean)"
    local skip = HOOKS[n].pre({ [2] = HUNTER, [3] = 0, [4] = id, [5] = 0 }) == 1; HOOKS[n].post(1)
    if not skip then PENDING = "app.Wp00Action." .. CLASS[i + 1]; end return skip end
HUNTER.__m.changeActionRequestWithDamageCheck = function(self, _, id)
    local n = "app.HunterCharacter.changeActionRequestWithDamageCheck(app.AppActionDef.LAYER, ace.ACTION_ID, System.Boolean)"
    local i = id.__f._Index; if HOOKS[n].pre({ [2] = self, [3] = 0, [4] = id, [5] = 0 }) == 1 then HOOKS[n].post(1); return false end
    HOOKS[n].post(1); CALLS[#CALLS + 1] = { "action", CLASS[i + 1] }; PENDING = "app.Wp00Action." .. CLASS[i + 1]; return true end
