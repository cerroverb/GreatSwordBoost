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
