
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
