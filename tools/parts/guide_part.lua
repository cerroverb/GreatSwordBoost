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

