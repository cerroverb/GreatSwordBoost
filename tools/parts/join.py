# part_a.lua (new core) + the unchanged action guide / display part of the draft -> gs_bracer.lua
import os, sys
D = os.path.dirname(os.path.abspath(__file__)) + '/'
draft = D + 'gs_bracer_draft.lua'
if not os.path.exists(draft): open(draft, 'wb').write(open(D + 'gs_bracer.lua', 'rb').read())
b = open(draft, encoding='utf-8').read().split('\n')[485:]
assert b[0].startswith('-- a wound destroyed by us'), b[0]
b = '\n'.join(b)


def sub(a, c, n=1):
    global b
    assert b.count(a) == n, (b.count(a), a); b = b.replace(a, c)


sub('(not p or (OUT[p] or 0) > 0)', '(not p or p == "toggle" or DRIVER_WINDOW[p])')
sub('br.phase, br.lock = nil, nil; busy(false)', 'br.phase, br.lock, br.id, br.buf, br.speed = nil, nil, nil, nil, nil; busy(false)')
sub('            br.gauge = math.min(G.max, br.gauge + G.woundGauge)\n            if br.boosted then br.timer = br.timer + G.woundTime end\n', '            earn(G.woundGauge, G.woundTime)\n')
k, l = b.index('local hudErr\n'), b.index('re.on_draw_ui(')
b = b[:k] + open(D + 'gauge_part.lua', encoding='utf-8').read() + '\n' + b[l:]
sub('''end, function(retval)
    local controller = merging; merging = nil
    local ok, err = pcall(function()''', '''end, function(retval) GS_BRACER_STEP(); return retval end)
function GS_BRACER_STEP()               -- once per input update, whoever calls first
    local controller = merging; if not controller then return end
    merging = nil
    local began = os.clock(); br.known = {}
    local ok, err = pcall(function()''')
sub('''br.speed = nil, nil, nil, nil, nil; busy(false)
    end
    return retval
end)''', '''br.speed = nil, nil, nil, nil, nil; busy(false)
    end
    br.known = nil; watch(os.clock() - began, br.phase or br.name)
end''')
i, j = b.index('---------------------------------------------------------------- live action guide'), b.index('---------------------------------------------------------------- main')
b = b[:i] + open(D + 'guide_part.lua', encoding='utf-8').read() + open(D + 'online_part.lua', encoding='utf-8').read() + '\n' + b[j:]
b = b[:b.index('re.on_draw_ui(')] + open(D + 'menu_part.lua', encoding='utf-8').read() + '''-- effects and looping sounds never outlive the great sword: loading screens, cutscenes, quitting, script reset
re.on_pre_application_entry("LateUpdateBehavior", function()
    if br.show and br.seen and os.clock() - br.seen > 1.0 then
        logf("hunter not controlled for 1 s: effects and sounds stopped"); pcall(present_off); br.show = false
    end
end)
re.on_script_reset(function() pcall(present_off); pcall(snd.reset); busy(false) end)
'''
open(D + 'gs_bracer.lua', 'w', encoding='utf-8', newline='\n').write(open(D + 'part_a.lua', encoding='utf-8').read().rstrip('\n') + '\n' + b)
print('ok', len(open(D + 'gs_bracer.lua').read().split('\n')), 'lines')
