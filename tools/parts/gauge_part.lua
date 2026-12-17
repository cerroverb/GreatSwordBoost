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
