import os, sys, lupa.lua54 as L
D = os.path.dirname(os.path.abspath(__file__)).replace('\\', '/') + '/'
verbose = '-v' in sys.argv
fails = 0
WORK = os.path.abspath(D + '../..').replace('\\', '/') + '/'; sys.path.insert(0, WORK)
BANK_DUMP, SOUND_FOLDER = WORK + 'out/side/all_v15.txt', WORK + 'out/pkg/natives/STM/gs_bracr/sound/'       # motport rawclip of the bank, build_snd.py


def sound_lists():
    """trigger -> events, read from the list files that are shipped"""
    import struct; from usr import User; from pfbx import jload
    types = jload(WORK + 'dl/rszw_fixed/rszmhwilds.json'); number = lambda v: struct.unpack('<I', v)[0]; text = []
    for name in ('gs_bracr_wp_triggers', 'gs_bracr_br_triggers'):
        f = User(open(SOUND_FOLDER + name + '.user.3', 'rb').read(), types); events = {}
        for i in range(1, len(f.inst) - 1):
            if number(f.get(i, '_EventId')) != 0xffffffff: events.setdefault(number(f.get(i, '_TriggerId')), []).append(number(f.get(i, '_EventId')))
        text.append('["gs_bracr/sound/%s.user"] = { %s }' % (name, ', '.join('[%d] = { %s }' % (t, ', '.join(map(str, e))) for t, e in events.items())))
    return 'SOUND_LISTS = { %s }' % ', '.join(text)


def sound_tracks():
    """clip -> sound tracks that name a trigger of our lists, read from the bank that is shipped"""
    import re
    ours = {int(x) for x in re.findall(r'\[(\d+)\] = ', LISTS)}; clips = {}
    slots = {x[1]: int(x[2]) for x in re.findall(r'"?(wpEX00_00|)(_\w+?)=[^>\s]*>_(\d+)!', open(D + 'build_port15.sh', encoding='utf-8').read())}
    for clip in open(BANK_DUMP, encoding='utf-8', errors='replace').read().split('MOT gs_bracer')[1:]:
        once, loop = [], None
        for kind, trigger, keys in re.findall(r'snd_mot_track\.(\w+) .*\n +TriggerId U32 <[^>]*> \d+=(\d+)/.*\n +Trigger Bool <[^>]*> (.*)', clip):
            if int(trigger) not in ours: continue
            if 'Loop' in kind: loop = int(trigger)
            else: once += [(int(trigger), int(k.split('=')[0])) for k in keys.split()]
        if once or loop: clips[slots[clip.split()[0]]] = (once, loop)
    return clips


LISTS = sound_lists(); TRACKS = sound_tracks()
TRACKS_LUA = 'SOUND_TRACKS = { %s }' % ', '.join('[%d] = { once = { %s }, loop = %s }' % (c, ', '.join('{ %d, %d }' % t for t in once), loop or 'nil') for c, (once, loop) in TRACKS.items())


SCRIPT = open(D + 'gs_bracer.lua', encoding='utf-8').read()
assert SCRIPT.count('start = 200,') == 1


def new(gauge=600):         # most tests need more than the one boost a hunt begins with
    r = L.LuaRuntime(unpack_returned_tuples=True); r.execute(LISTS); r.execute(TRACKS_LUA); r.execute(open(D + 'dry.lua', encoding='utf-8').read())
    r.execute(SCRIPT.replace('start = 200,', 'start = %d,' % gauge)); r.execute('TICK(60)'); return r


def show(r, title, code, want=()):
    """want: list of (kind, text) that must occur in order"""
    global fails
    r.execute('CLEAR()')
    try: r.execute(code)
    except Exception as e: print('!!', title, 'EXCEPTION', e); fails += 1; return
    calls = [(c[1], str(c[2])) for c in r.globals().CALLS.values()]; log = list(r.globals().LOG.values())
    bad = [l for l in log if 'ERROR' in l or 'not found' in l or 'refused' in l or 'skipped' in l or 'failed' in l or 'not settable' in l or 'not reachable' in l]
    i = 0; miss = []
    for k, t in want:
        j = next((n for n in range(i, len(calls)) if calls[n][0] == k and t in calls[n][1]), None)
        if j is None: miss.append((k, t))
        else: i = j + 1
    ok = not bad and not miss; fails += not ok
    print('ok ' if ok else 'BAD', title, '' if ok else (bad[:4], 'missing', miss))
    if verbose or not ok:
        for l in log: print('     log ', l)
        last = None; n = 0
        for c in calls + [None]:
            key = c and (c[0], c[1].split(' f')[0] if c[0] == 'effect' and '550' in c[1] else c[1])
            if key == last: n += 1; continue
            if last: print('     ', last, 'x%d' % n if n > 1 else '')
            last = key; n = 1
    return calls, log


CH = 'W.pad=1024 W.y=true W.b=true TICK(1) W.pad=0 W.y=false W.b=false '
IDLE = 'W.pad=0 W.y=false W.b=false W.stick=nil SET_ACTION("app.PlayerCommonAction.cIdle") TICK(30) '
r = new()
show(r, 'Boost Driver straight, both hits, Destruction level 4, quick', CH + 'TICK(34) H1=HIT(100) W.y=true TICK(90) H2=HIT(91) TICK(35) TICK(180) W.y=false TICK(3) TICK(70) H3=HIT(209) TICK(120)' + IDLE,
     [('action', 'cSideSlash'), ('sound', '19a77cd8'), ('effect', 'gauntlet_000'), ('motion', '300@0'), ('sound', '4bcd0980'), ('sound', '2660c0ef'),
      ('action', 'cSpiritCharge'), ('motion', '304@0'), ('sound', '2660c0ef'), ('motion', '305@0'), ('sound', '685641f5'), ('motion', '308@0'), ('action', 'cSpiritVerticalSlash'), ('loop', 'off'), ('motion', '309@0'),
      ('sound', 'a7c839b3'), ('sound', '4fd776d4'), ('sound', '240c8c4a'), ('sound', 'f4a0010b')])
g = r.globals(); print('    damage d1 %.2f (want %.2f) d2 %.2f (want %.2f) destruction %.2f (want %.2f)' % (g.H1, 60 / 1.2 * 1.05, g.H2, 190 / 1.2 * 1.05, g.H3, 445 / 1.2 * 1.05))
for yaw, m in ((1.6, '302@0'), (-1.6, '301@0'), (0.5, '300@0')):
    r = new(); show(r, 'Boost Driver aimed %.1f' % yaw, 'W.yaw=0 ' + CH + 'TICK(30) W.stick=%f TICK(150) Y=W.yaw' % yaw, [('motion', '300@0')] + ([('motion', m), ('motion', '300@112')] if abs(yaw) > 1 else []))
    print('    final heading %.2f want %.2f' % (r.globals().Y, yaw if abs(yaw) > 1 else 0))
r = new(); r.execute(CH + 'TICK(30) W.lost=true TICK(5) LOCKED=GS_BRACER_BUSY TICK(10) FREED=GS_BRACER_BUSY W.lost=false TICK(60)')
print('lost animations: busy, then free:', r.globals().LOCKED, r.globals().FREED); fails += not (r.globals().LOCKED is True and not r.globals().FREED)
show(r, 'the move works again afterwards', IDLE + CH + 'TICK(60)', [('action', 'cSideSlash'), ('motion', '300@0')])
r = new(); show(r, 'Boost Driver start turn', 'W.stick=2.0 ' + CH + 'TICK(25) Y=W.yaw'); print('    heading %.2f want 2.0' % r.globals().Y)
r = new(); show(r, 'Boost Driver then B = Leaping Wide Slash', CH + 'TICK(140) W.b=true TICK(2) W.b=false TICK(100)', [('action', 'cSpiritSideSlash'), ('motion', '318@0'), ('motion', '329@33')])
r = new(); show(r, 'Boost Driver then offset charge (quick) level 4 -> offset -> miss -> Return Stroke lvl 3 -> landed -> follow-up',
     CH + 'TICK(158) W.y=true W.b=true TICK(100) W.y=false W.b=false GAME_REQUEST(6) TICK(24) A=HIT(154) TICK(20) W.y=true W.b=true TICK(185) W.y=false W.b=false GAME_REQUEST(6) TICK(12) B=HIT(154) '
     'SET_ACTION("app.Wp00Action.cParrySlashHitL") TICK(40) SET_ACTION("app.Wp00Action.cCloseMove") TICK(10) SET_ACTION("app.Wp00Action.cCloseSlash") TICK(26) C=HIT(44) TICK(22) D=HIT(49) TICK(50) E=HIT(164) W.y=true TICK(90) W.y=false TICK(120)',
     [('action', 'cIdleToParryCharge'), ('sound', '73f007b9'), ('motion', '310@0'), ('sound', '2660c0ef'), ('action', 'cParryCharge'), ('motion', '314@0'), ('motion', '315@0'), ('motion', '316@0'), ('motion', '311@0'), ('motion', '313@0'), ('motion', '312@0'),
      ('sound', '240c8c4a'), ('action', 'cSpiritCharge'), ('motion', '317@0'), ('motion', '305@0'), ('action', 'cSpiritVerticalSlash'), ('motion', '309@0')])
g = r.globals(); print('    damage offset %.1f (4: %.1f) return %.1f (3: %.1f) follow %.1f %.1f %.1f (%.1f %.1f %.1f)' % (g.A, 226 / 1.2 * 1.05, g.B, 185 / 1.2 * 1.05, g.C, g.D, g.E, 50 / 1.2 * 1.05, 72 / 1.2 * 1.05, 213 / 1.2 * 1.05))
S = 'W.pad=0x3000 TICK(1) W.pad=0 '
DESTRUCTION = CH + 'TICK(158) W.y=true TICK(260) W.y=false TICK(70) '
LANDED_OFFSET = [('motion', '309@0'), ('action', 'cParrySlashHitL'), ('motion', '323@0')]
r = new(); show(r, 'Destruction lands its offset', DESTRUCTION + 'HANDLING.__f.parry=3 TICK(20) N=0 for _, c in ipairs(CALLS) do if c[1] == "action" and c[2] == "cParrySlashHitL" then N = N + 1 end end SET_ACTION("app.Wp00Action.cCloseMove") HANDLING.__f.parry=0 TICK(10) SET_ACTION("app.Wp00Action.cCloseSlash") TICK(26)', LANDED_OFFSET + [('motion', '312@0')])
for what, found, want in (('asked once', r.eval('N'), 1), ('target kept', r.eval('HANDLING.__f.keepsTarget'), True)):
    fails += found != want; print('   ', what, found)
r = new(); show(r, 'Destruction without an offset plays on', DESTRUCTION + 'HANDLING.__f.parry=1 TICK(60) M0=W.motion'); fails += r.eval('M0') != 309
r = new(); show(r, 'boost on standing, then it runs out', S + 'TICK(1700)', [('upper', '337@0'), ('sound', '9beb3ebb'), ('sound', '19a77cd8'), ('effect', 'gauntlet_000'), ('sound', 'efc541e0'), ('sound', '174ec55d'), ('upper', '338@0'), ('finish', 'gauntlet_000')])
r = new(); show(r, 'boosted charge let go early = Destruction level 1, release waits for frame 123', S + 'TICK(140) W.y=true SET_ACTION("app.Wp00Action.cSpiritCharge") TICK(60) W.y=false X=GAME_REQUEST(2) TICK(80) TICK(75) H=HIT(209)', [('motion', '304@0'), ('action', 'cSpiritVerticalSlash'), ('motion', '309@0')])
print('    blocked early:', r.globals().X is False, 'damage %.1f (level 2: %.1f)' % (r.globals().H, 260 / 1.2 * 1.05))
r = new(); show(r, 'boosted charge after a landed Strong Charged Slash', S + 'TICK(140) SET_ACTION("app.Wp00Action.cStrongVerticalSlash") TICK(40) HIT(100) TICK(10) W.y=true SET_ACTION("app.Wp00Action.cSpiritCharge") TICK(180) W.y=false TICK(30)', [('motion', '317@1'), ('motion', '305@0'), ('motion', '308@0'), ('motion', '309@0')])
r = new(); show(r, 'boosted offset below level 1 stays normal; native timer held', S + 'TICK(140) SET_ACTION("app.Wp00Action.cParryCharge") W.y=true W.b=true TICK(20) SET_ACTION("app.Wp00Action.cParrySlash") W.y=false W.b=false TICK(40) M0=W.motion SET_ACTION("app.Wp00Action.cSpiritCharge") W.y=true TICK(400) T=HANDLING.__f._ChargeTimer'); print('    animation', r.globals().M0, '(999 = the game\'s own) native timer %.2f' % r.globals()['T'])
r = new(); show(r, 'unboosted moves untouched', 'SET_ACTION("app.Wp00Action.cSpiritCharge") W.y=true TICK(400) T=HANDLING.__f._ChargeTimer SET_ACTION("app.Wp00Action.cSpiritVerticalSlash") TICK(60) M0=W.motion H=HIT(209)'); print('    animation', r.globals().M0, 'native timer %.2f' % r.globals()['T'], 'damage', r.globals().H)
r = new(); show(r, 'weapon swap in the middle', CH + 'TICK(60) W.weapon=1 TICK(10) L0=W.live W.weapon=0 ' + IDLE + CH + 'TICK(60)', [('unload', 'wp_v1'), ('load', 'wp_v1'), ('action', 'cSideSlash')]); print('    effects left after swap', r.globals().L0)
r = new(); show(r, 'pause, dodge out, time runs out', CH + 'TICK(60) W.paused=true TICK(120) W.paused=false SET_ACTION("app.PlayerCommonAction.cDodgeLeft") TICK(1500)', [('sound', 'efc541e0')]); print('    effects left', r.globals().W.live)
r = new(); show(r, 'loading screen (no steps for 2 s)', CH + 'TICK(60) CLOCK=CLOCK+2 LATE() L0=W.live TICK(60)', [('kill', 'gauntlet')]); print('    effects left', r.globals().L0)
r = new(); show(r, 'gauge: three Boost Drivers then empty', 'for i=1,4 do ' + CH + 'TICK(170) ' + IDLE + ' end', [('action', 'cSideSlash')] * 3)
r = new(); show(r, 'effect files still loading', 'W.loading=true ' + CH + 'TICK(40) W.loading=false TICK(40)', [('effect', 'gauntlet_000')])
r = new(); show(r, 'script reset and menu', CH + 'TICK(60) UI() RESET() L0=W.live', [('unload', 'br_v1')]); print('    effects left', r.globals().L0)

GAME_AURA = 'local function g() return HOOKS["app.cHunterWp00Handling.callChargeEffect"].pre({ [2] = HANDLING:get_address() }) == 1 end '
r = new(); show(r, 'boost flame on the left forearm, gone with the great sword; nothing else of the bracer scripted', S + 'TICK(140) W.weapon=1 TICK(5) L1=W.live W.weapon=0 TICK(60) for _, c in ipairs(CALLS) do if c[1] == "effect" then if not c[2]:find("gauntlet_000") then X = c[2] end end end', [('effect', 'gauntlet_000')])
g = r.globals(); print('    other', g.X, 'effects left', g.L1); fails += (g.X, g.L1) != (None, 0)
r = new(); show(r, 'level 4 glow: only at level 4, ends with the hit, the game\'s glow waits', GAME_AURA + S + 'TICK(140) W.y=true SET_ACTION("app.Wp00Action.cSpiritCharge") TICK(170) G3=g() TICK(40) G4=g() TICK(60) W.y=false TICK(60) GS=g() TICK(140) GE=g()',
     [('effect', 'it00_500'), ('motion', '309@0'), ('finish', 'it00_500')]); g = r.globals(); print('    game glow held: level 3 %s, level 4 %s, slash %s, after %s' % (g.G3, g.G4, g.GS, g.GE)); fails += (g.G3, g.G4, g.GS, g.GE) != (False, True, True, False)
r = new(); show(r, 'not boosted: no glow of ours', GAME_AURA + 'SET_ACTION("app.Wp00Action.cSpiritCharge") W.y=true TICK(300) X=g() SET_ACTION("app.Wp00Action.cParryCharge") TICK(300) Y=g()'); g = r.globals(); fails += (g.X, g.Y) != (False, False)
r = new(); show(r, 'action guide: boosted rows only while boosted, boosted charge is Destruction only', 'G0=GUIDE_ID(965163840) ' + S + 'TICK(140) G1=GUIDE_ID(965163840) W.y=true SET_ACTION("app.Wp00Action.cSpiritCharge") TICK(60) G2=GUIDE_ID(-1156222080) TICK(150) W.y=false TICK(60) G3=GUIDE_ID(2095506176)' + IDLE + CH + 'TICK(30) G5=GUIDE_ID(225253952) ' + IDLE + 'G6=GUIDE_ID(12345)')
g = r.globals(); v = (g.G0, g.G1, g.G2, g.G3, g.G5, g.G6); print('   ', v); fails += v != (965163840, 965163841, 96000002, 96000008, 96000001, 12345)


def screen(r, name): return r.eval('SCREEN.values.' + name)


def expect(title, got, want):
    global fails
    print('ok ' if got == want else 'BAD', title, '' if got == want else (got, 'want', want)); fails += got != want


WIDE = 'SET_ACTION("app.Wp00Action.cTackle") TICK(40) SET_ACTION("app.Wp00Action.cSpiritSideSlash") W.motion=218 TICK(3) '
r = new(); show(r, 'Leaping Wide Slash, not boosted, lands its offset', WIDE + 'BUSY=GS_BRACER_BUSY TICK(50) HANDLING.__f.parry=3 TICK(3) HANDLING.__f.parry=0 TICK(100)',
    [('motion', '329@'), ('action', 'cParrySlashHitL'), ('motion', '330@0'), ('motion', '482@100')]); expect('  the Surge mod is not held back', r.eval('BUSY'), None); expect('  the monster is kept for the next action', r.eval('HANDLING.__f.keepsTarget'), True)
r = new(); show(r, 'Leaping Wide Slash without an offset plays on', WIDE + 'TICK(150)', [('motion', '329@')]); expect('  no landed offset', r.eval('W.motion'), 329)
r.execute('TICK(80) M1=#CALLS TICK(60)'); expect('  nothing more after its end', r.eval('#CALLS - M1'), 0)
for level, mv, want, offset in ((0, 93, 112, 50), (1, 111, 134, 75), (3, 167, 200, 125), (3, 154, 200, 125)):
    r = new(); r.execute('W.chargeLevel=%d ' % level + WIDE + 'TICK(45) H=HIT(%d)' % mv); expect('  damage at charge level %d, offset %d' % (level, offset), [round(r.eval('H') * 1.2), r.eval('OFFSET_DAMAGE')], [want, offset])
r = new(); r.execute('SET_ACTION("app.Wp00Action.cStrongVerticalSlash") TICK(5) H=HIT(93)'); expect('  other attacks keep their offset damage', r.eval('OFFSET_DAMAGE'), None)
r = new(); expect('gauge: full, not boosted', [screen(r, n) for n in ('Gauge_Current', 'Gauge_Max', 'Gauge_Threshold', 'State_GaugeMode', 'State_Guide01', 'State_All', 'Num_AddTimer')] + [r.eval('SCREEN.window'), r.eval('SCREEN.made')],
    [600, 600, 200, 'TOACTIVE', 'FADE_IN', 'FOCUS', 0, 'FADE_IN', 1])
r.execute('SCREEN.history={} TICK(60)'); expect('gauge: nothing written while nothing changes', r.eval('#SCREEN.history'), 0)
expect('gauge: buttons RB + Y + B', [r.eval('SCREEN.icons.PNL_ref_Key_S0%d' % i) for i in range(3)], [9, 0, 1])
r.execute('SCREEN.device=2 TICK(2)'); expect('gauge: no button prompt on a keyboard', screen(r, 'State_Guide01'), 'FADE_OUT')
r.execute('SCREEN.device=0 TICK(2)'); expect('gauge: prompt back with the controller', screen(r, 'State_Guide01'), 'FADE_IN')
show(r, 'gauge: boost', CH + 'TICK(30)'); expect('gauge: boosted', [screen(r, n) for n in ('Gauge_Current', 'State_GaugeMode', 'State_Consume', 'Gauge_Timer')], [400, 'TOBOOST', 'CONSUME', 100])
show(r, 'gauge: wound', 'HIT(100) SCAR() TICK(2)'); expect('gauge: wound time', [screen(r, n) for n in ('State_TimerHeal', 'State_GaugeHeal', 'Num_AddTimer', 'Gauge_Timer')], ['HEAL', 'HEAL', 0, 100])
r.execute('TICK(80)'); expect('gauge: one-time animations can start again', [screen(r, n) for n in ('State_Consume', 'State_TimerHeal')], ['DEFAULT', 'DEFAULT'])
r.execute('SCREEN.hiddenBy=10 TICK(2)'); expect('gauge: hidden in a cutscene', r.eval('SCREEN.window'), 'FADE_OUT')
r.execute('SCREEN.hiddenBy=nil TICK(2)'); expect('gauge: back after it', r.eval('SCREEN.window'), 'FADE_IN')
r.execute('SCREEN.display=3 TICK(2)'); expect('gauge: hidden by the game\'s option', r.eval('SCREEN.window'), 'FADE_OUT')
r.execute('SCREEN.display=nil TICK(2)'); expect('gauge: shown again', r.eval('SCREEN.window'), 'FADE_IN')
r.execute('W.weapon=1 TICK(3)'); expect('gauge: hidden with another weapon', r.eval('SCREEN.window'), 'FADE_OUT')
r.execute('W.weapon=0 TICK(5) KILL_GAUGE() TICK(5)'); expect('gauge: made again after an area change', [r.eval('SCREEN.made'), r.eval('SCREEN.live'), r.eval('SCREEN.window')], [2, 1, 'FADE_IN'])
r.execute('RESET()'); expect('gauge: gone after a script reset', r.eval('SCREEN.live'), 0)
r = new(); r.execute('KILL_GAUGE() SCREEN.ready=false TICK(300) SCREEN.ready=true TICK(130)'); expect('gauge: made again when the file was not in memory yet', [r.eval('SCREEN.live'), r.eval('SCREEN.window')], [1, 'FADE_IN'])
r = new(); r.execute('SCREEN.badKeys=true SCREEN.device=2 TICK(5) ' + CH + 'TICK(30)'); expect('gauge: stays when the button icons fail', [screen(r, 'State_GaugeMode'), r.eval('SCREEN.live')], ['TOBOOST', 1])
r = new(); r.execute('SCREEN.noGuide=true SCREEN.icons={} SCREEN.device=2 TICK(5)'); expect('gauge: no icons without the action guide', r.eval('SCREEN.icons.PNL_ref_Key_S00'), None); r.execute('SCREEN.noGuide=false TICK(2)'); expect('gauge: icons once the action guide is there', r.eval('SCREEN.icons.PNL_ref_Key_S00'), 209)
r = new(); show(r, 'first boosted move of a session has its animation', 'CLEAR() ' + CH + 'TICK(3)', [('motion', '300@0')])
expect('bank attached before any move', r.eval('W.attached'), True)

# the beta's faster charge after a landed hit, and its fourth level on the plain charges
SLASH, STRONG = 'SET_ACTION("app.Wp00Action.cVerticalSlash") TICK(20) ', 'SET_ACTION("app.Wp00Action.cStrongVerticalSlash") TICK(20) '
SC, TC = 'W.y=true SET_ACTION("app.Wp00Action.cStrongCharge") ', 'W.y=true SET_ACTION("app.Wp00Action.cSpiritCharge") '
TIMER = 'HANDLING.__f._ChargeTimer '
def timer_reaches(code, per_level=(0.80, 1.56, 2.30)):
    """seconds after the charge began at which the game's clock passes its own levels"""
    r = new(); r.execute(code); t, out = 0, []
    while len(out) < len(per_level) and t < 400:
        r.execute('TICK(1)'); t += 1
        if r.eval(TIMER) >= per_level[len(out)]: out.append(t / 60)
    return out
def near(title, got, want, by=0.04):
    global fails
    ok = len(got) == len(want) and all(abs(a - b) <= by for a, b in zip(got, want)); fails += not ok
    print('ok ' if ok else 'BAD', title, [round(x, 2) for x in got], '' if ok else ('want', want))
near('landed Charged Slash: next charge as fast as in the beta', timer_reaches(SLASH + 'HIT(97) TICK(20) ' + SC), [0.80, 1.32, 1.85])
near('landed Strong Charged Slash: next charge as fast as in the beta', timer_reaches(STRONG + 'HIT(97) TICK(20) ' + TC), [0.80, 1.32, 1.85])
near('missed Charged Slash: normal charge', timer_reaches(SLASH + 'TICK(20) ' + SC), [0.80, 1.56, 2.30])
near('boosted, landed Strong Charged Slash: flashes at the beta times', timer_reaches(S + 'TICK(140) ' + STRONG + 'HIT(97) TICK(20) ' + TC), [1.25, 1.77, 2.29])
r = new(); show(r, 'landed Charged Slash: own animation, then the game\'s charge loop', SLASH + 'HIT(97) TICK(20) ' + SC + 'TICK(70) M0=W.motion', [('motion', '321@1'), ('motion', '12@1')]); expect('  loop running', r.eval('M0'), 12)
r = new(); show(r, 'landed Strong Charged Slash: own animation', STRONG + 'HIT(97) TICK(20) ' + TC + 'TICK(70)', [('motion', '322@1'), ('motion', '14@1')])
r = new(); show(r, 'let go during the animation: release waits for its end', SLASH + 'HIT(97) TICK(20) ' + SC + 'TICK(10) W.y=false X=GAME_REQUEST(9) TICK(60)', [('motion', '321@1'), ('motion', '12@1'), ('action', 'cStrongVerticalSlash')]); expect('  early release held', r.eval('X'), False)
r = new(); r.execute('GS_SURGE_RAGE=true ' + STRONG + 'HIT(97) TICK(20) CLEAR() ' + TC + 'TICK(70) M0=W.motion'); expect('Rage Slash on: charge left to the surge mod', r.eval('M0'), 999)
for name, charge, slash, value in (('Charged Slash', 'cCharge', 'cVerticalSlash', 253), ('Strong Charged Slash', 'cStrongCharge', 'cStrongVerticalSlash', 270)):
    begin = 'TICK(140) W.y=true SET_ACTION("app.Wp00Action.%s") ' % charge
    r = new(); show(r, 'boosted %s: level 4 glow ends with the swing' % name, S + begin + 'TICK(200) A4=HANDLING.__f._ChargeTimer W.y=false SET_ACTION("app.Wp00Action.%s") TICK(20) H=HIT(176) TICK(60)' % slash, [('effect', 'it00_500'), ('finish', 'it00_500')])
    near('  damage', [r.eval('H')], [value / 1.2 * 1.05], 0.1); near('  no overcharge', [r.eval('A4')], [2.4])
    r = new(); r.execute(begin + 'TICK(200) SET_ACTION("app.Wp00Action.%s") TICK(20) H=HIT(176)' % slash); near('not boosted: %s unchanged' % name, [r.eval('H')], [176])
# charges out of the Return Stroke, blended as in the beta's connection table
RETURNED = S + 'TICK(140) SET_ACTION("app.Wp00Action.cParryCharge") W.y=true W.b=true TICK(150) SET_ACTION("app.Wp00Action.cParrySlash") W.y=false W.b=false TICK(24) W.y=true W.b=true TICK(150) W.y=false W.b=false GAME_REQUEST(6) TICK(60) CLEAR() '
r = new(); show(r, 'Return Stroke then Y: Strong Charge flows in', RETURNED + 'W.y=true SET_ACTION("app.Wp00Action.cCharge") TICK(90) M0=W.motion A0=W.action',
     [('action', 'cStrongCharge'), ('motion', '328@0'), ('blend', '328 10 mode 1 curve 0'), ('motion', '12@1'), ('blend', '12 10 mode 1 curve 0')])
expect('  charge loop running', [r.eval('M0'), r.eval('A0')], [12, 'app.Wp00Action.cStrongCharge'])
r = new(); show(r, 'Return Stroke then Y let go early: swing after the animation', RETURNED + 'W.y=true SET_ACTION("app.Wp00Action.cCharge") TICK(20) W.y=false TICK(80)', [('motion', '328@0'), ('motion', '12@1'), ('action', 'cStrongVerticalSlash')])
r = new(); show(r, 'Return Stroke then a boosted True Charge', RETURNED + 'W.y=true SET_ACTION("app.Wp00Action.cSpiritCharge") TICK(130)', [('motion', '327@0'), ('blend', '327 10 mode 1 curve 0'), ('motion', '305@0')])
# online: the numbers of this hunter, played on another player's hunter
def plays(r): return list(r.eval('OTHER.plays').values())
r = new(); r.execute(CH + 'TICK(60)'); expect('online off: nothing is sent', r.eval('#SENT'), 0)
L_ON = open(D + 'gs_bracer.lua', encoding='utf-8').read().replace('online = false }', 'online = true }', 1)
def new_online():
    r = L.LuaRuntime(unpack_returned_tuples=True); r.execute(LISTS); r.execute(TRACKS_LUA); r.execute(open(D + 'dry.lua', encoding='utf-8').read()); r.execute(L_ON); r.execute('TICK(60) SENT = {}'); return r
r = new_online(); r.execute(CH + 'TICK(170) ' + IDLE)
sent = list(r.eval('SENT').values()); expect('online: Boost Driver is one number', [hex(v) for v in sent], ['0xb5012d00'])
r = new_online(); r.execute(S + 'TICK(140)'); expect('online: boost on in the stance is not sent, the idle action reads the number', [r.eval('W.motion') is not None, r.eval('#SENT')], [True, 0])
r = new_online(); r.execute('OTHER_ACTION("cSideSlash") H=RECEIVE(0xb5012d00) OTHER_TICK(50)'); expect('online: clip shows on the other hunter, the game never sees the number', [plays(r), r.eval('H')], [['9511:300@0/10'], True])
r.execute('OTHER_ACTION("cIdle") OTHER_TICK(3)'); expect('  the next action of the game stays', r.eval('OTHER.motion'), 999)
r = new_online(); r.execute('RECEIVE(0xb5012d00) OTHER_TICK(5) B4=#OTHER.plays OTHER_ACTION("cSideSlash") OTHER_TICK(5)'); expect('online: number before the action', [r.eval('B4'), r.eval('OTHER.motion')], [0, 300])
r = new_online(); r.execute('RECEIVE(0xb5012d00) OTHER_TICK(40) OTHER_ACTION("cSideSlash") OTHER_TICK(5)'); expect('online: a number that came too early is dropped', plays(r), [])
r = new_online(); r.execute('OTHER_ACTION("cSideSlash") RECEIVE(0xb5012d00) OTHER_TICK(60) OTHER_ACTION("cDodge") OTHER_TICK(5)'); expect('online: a dodge is not covered', r.eval('OTHER.motion'), 999)
r = new_online(); r.execute('OTHER_ACTION("cStrongCharge") RECEIVE(0xb5014900, "cStrongCharge") OTHER_TICK(75)'); expect('online: Strong Charge after the Return Stroke goes on into its loop', plays(r), ['9511:328@0/10', '21:12@1/10'])
r = new_online(); r.execute('OTHER_ACTION("cSideSlash") H=RECEIVE(0x5e012d00) I=RECEIVE(7) RECEIVE(0xb502ff00) RECEIVE(0xb501ff00) OTHER_TICK(5)'); expect('online: other numbers are left alone', [r.eval('H'), r.eval('I'), plays(r)], [False, False, []])
r = new_online(); r.execute('OTHER_ACTION("cSideSlash") RECEIVE(0xb5012d00) OTHER.gone = true OTHER_TICK(5) OTHER.gone = false OTHER_TICK(5)'); expect('online: the other player leaves', plays(r), [])
r = new_online(); r.execute('OTHER_ACTION("cSideSlash") OTHER.weapon = 3 RECEIVE(0xb5012d00) OTHER_TICK(5)'); expect('online: only on a great sword', plays(r), [])
r = new_online(); r.execute('MASTER_PLAYER = nil ' + CH + 'TICK(60) M0=W.motion'); expect('online: a sending error does not stop the move', r.eval('M0'), 300)
r = new_online(); r.execute('OTHER_ACTION("cSideSlash") H=RECEIVE(0xb5012d00 - 2^32 | 0) OTHER_TICK(3)'); expect('online: the number also works when it arrives as a negative one', [r.eval('H'), r.eval('OTHER.motion')], [True, 300])
r = new_online(); r.execute('OTHER_ACTION("cSideSlash") RECEIVE(0xb5012d01) OTHER_TICK(20) H=RECEIVE(0x5e010a00) OTHER.bank, OTHER.motion = 9400, 210 OTHER_TICK(20)'); expect('online: a surge clip on the same hunter takes over', [r.eval('H'), r.eval('OTHER.motion'), r.eval('OTHER.speed')], [False, 210, 1])
r.execute('OTHER_ACTION("cSpiritCharge") RECEIVE(0xb5013100, "cSpiritCharge") OTHER_TICK(5)'); expect('  and a boost clip after it is shown again', r.eval('OTHER.motion'), 304)
r = new_online(); r.execute('RECEIVE(0x5e010a00) OTHER_TICK(3)'); expect('online: a surge number alone does nothing', plays(r), [])
# ---- v39: faults of the first test with two players
def number(clip, frame=0): return hex(0xb5 << 24 | 1 << 16 | (clip - 255) << 8 | frame // 2 << 1)
def other(title, action, clip, code, want):
    r = new_online(); r.execute('OTHER_ACTION("%s") RECEIVE(%s, "%s") ' % (action, number(clip), action) + code); expect(title, plays(r), want)


NEXT = 'OTHER.index = INDEX_OF("%s") OTHER.bank, OTHER.motion, OTHER.frame = 20, 999, 0 OTHER_TICK(10)'
other('online: Destruction goes on in the second action of the slash', 'cSpiritVerticalSlash', 309, 'OTHER_TICK(63) ' + NEXT % 'cSpiritVerticalSlash2', ['9511:309@0/10', '9511:309@62/0'])
other('online: the Return Stroke charge in the other charge action', 'cParryCharge', 314, 'OTHER_TICK(20) ' + NEXT % 'cIdleToParryCharge', ['9511:314@0/10', '9511:314@19/0'])
other('online: another move still ends it', 'cSpiritVerticalSlash', 309, 'OTHER_TICK(20) ' + NEXT % 'cSideSlash', ['9511:309@0/10'])
other('online: Strong Wide Slash joins the game\'s', 'cStrongSideSlash', 342, 'OTHER_TICK(60)', ['9511:342@0/10', '20:216@40/10'])
other('online: the same after a perfect guard', 'cStrongSideSlash', 346, 'OTHER_TICK(60)', ['9511:346@0/10', '20:216@36/6'])
other('online: walking offset charge joins the game\'s loop', 'cIdleToParryCharge', 331, 'OTHER_TICK(130)', ['9511:331@0/10', '21:18@1/10'])
other('online: the same after stopping', 'cIdleToParryCharge', 333, 'OTHER_TICK(50)', ['9511:333@0/10', '21:18@1/10'])
# ---- v18: the beta's windows in the game's own moves, starts from sheathed, the walking offset charge
def moves(title, code, has=(), hasnot=()):
    """has / hasnot: texts that must / must not be among the actions and animations of this run"""
    global fails
    r = new(); out = show(r, title, code)
    if not out: return r
    seen = ['%s %s' % c for c in out[0] if c[0] in ('action', 'motion')]
    wrong = [w for w in has if not any(w in x for x in seen)] + ['not ' + w for w in hasnot if any(w in x for x in seen)]
    if wrong: fails += 1; print('BAD', title, wrong, seen)
    return r


CLIP = 'SET_ACTION("app.Wp00Action.%s") W.motion=%d W.frame=%d TICK(1) '
CHARGE_START = 'SET_ACTION("app.Wp00Action.cIdleToParryCharge") '
YB, UP = 'W.y=true W.b=true ', 'W.y=false W.b=false '
moves('Rising Slash f50: too early for the Boosted Leaping Slash', CLIP % ('cUpSlash', 215, 50) + CH + 'TICK(80)', hasnot=['cSideSlash'])
r = moves('Rising Slash f90: remembered, starts at f103', CLIP % ('cUpSlash', 215, 90) + CH + 'TICK(8) EARLY=W.action GAME_REQUEST(1) TICK(2) HELD=W.action TICK(6)', ['action cSideSlash', 'motion 300@0'], ['cSpiritCharge'])
if 'cUpSlash' not in r.globals().EARLY or 'cUpSlash' not in r.globals().HELD: fails += 1; print('BAD remembered press', r.globals().EARLY, r.globals().HELD)
moves('Rising Slash f110: at once', CLIP % ('cUpSlash', 215, 110) + CH + 'TICK(2)', ['action cSideSlash'])
moves('a remembered press is dropped by a dodge', CLIP % ('cUpSlash', 215, 90) + CH + 'SET_ACTION("app.Wp00Action.cDodgeFront") W.motion=999 TICK(60)', hasnot=['cSideSlash'])
moves('RB + Y + B from sheathed', 'W.drawn=false ' + 'W.pad=1024 W.y=true W.b=true TICK(1) SET_ACTION("app.Wp00Action.cWpOn") TICK(3)', ['action cSideSlash', 'motion 300@0'])
moves('RB + Y + B from sheathed, no draw: nothing', 'W.drawn=false ' + CH + 'TICK(30)', hasnot=['cSideSlash'])
for clip, at, name in ((216, 85, 'cStrongSideSlash'), (219, 46, 'cStrike'), (220, 16, 'cKick')):
    moves('offset charge out of %s' % name, CLIP % (name, clip, at) + YB + 'TICK(40)', ['action cParryCharge'])
moves('Strong Wide Slash f60: too early for the offset charge', CLIP % ('cStrongSideSlash', 216, 60) + YB + 'TICK(1) ' + UP + 'TICK(60)', hasnot=['ParryCharge'])
SHEATHED = 'W.drawn=false W.stick=0.5 SET_ACTION("app.PlayerCommonAction.cMove") TICK(5) ' + YB + 'TICK(1) SET_ACTION("app.Wp00Action.cWpMoveOn") TICK(3) '
r = moves('offset charge from sheathed, walking to the end', SHEATHED + 'TICK(60) WALKING=W.motion TICK(70) AFTER=W.bank*1000+W.motion', ['action cIdleToParryCharge', 'motion 332@0'], ['333@0'])
if (r.globals().WALKING, r.globals().AFTER) != (332, 21018): fails += 1; print('BAD walk', r.globals().WALKING, r.globals().AFTER)
r = moves('offset charge from sheathed, stick let go', SHEATHED + 'TICK(40) W.stick=nil TICK(3) STOPPING=W.motion TICK(40) AFTER=W.bank*1000+W.motion', ['motion 332@0', 'motion 333@0'])
if (r.globals().STOPPING, r.globals().AFTER) != (333, 21018): fails += 1; print('BAD stop', r.globals().STOPPING, r.globals().AFTER)
moves('offset charge from sheathed while standing', 'W.drawn=false ' + YB + 'TICK(1) SET_ACTION("app.Wp00Action.cWpOn") TICK(4)', ['action cIdleToParryCharge'], ['motion 332'])
moves('with the Surge moveset on, Y + B from sheathed stays with Surge', 'GS_SURGE_MOVES=true ' + SHEATHED + 'TICK(20)', hasnot=['ParryCharge'])
moves('offset charge while running with the weapon out', 'W.stick=0.5 SET_ACTION("app.Wp00Action.cMove") TICK(5) ' + CHARGE_START + 'TICK(5)', ['motion 331@0'])
moves('offset charge after stopping stays on the spot', 'W.stick=0.5 SET_ACTION("app.Wp00Action.cMoveStop") TICK(5) ' + CHARGE_START + 'TICK(5)', hasnot=['motion 33'])
# ---- v19: the boosted guard, the boost motions on the upper body
def upper(title, code, want):
    """want: what must have happened on the upper body layers, in order. The beta shows no dust on the hand, so neither may the mod"""
    global fails
    r = new(); out = show(r, title, code)
    if not out: return r
    got = [t for k, t in out[0] if k == 'upper']; seen = [t for k, t in out[0] if k == 'flash']
    if got != want or seen: fails += 1; print('BAD', title, got, seen)
    return r


def check(title, got, want):
    global fails
    if got != want: fails += 1; print('BAD', title, got, want)


GUARD = 'SET_ACTION("app.Wp00Action.cGuard") W.motion=120 '
BOOSTED = S + 'TICK(140) '
LAST_SECOND = S + 'TICK(1440) '            # about a second before the boost runs out
BASE = 'W.bank*1000+W.motion'
r = moves('boosted guard held', BOOSTED + GUARD + 'TICK(30) A=W.motion TICK(40) B=W.motion W.bank, W.motion, W.frame=20, 121, 0 TICK(20) C=W.motion F=W.frame TICK(400) D=W.motion', ['motion 334@3', 'motion 335@0'])
check('guard clips', [r.eval(x) for x in 'ABCD'], [334, 335, 335, 335]); check('the loop goes on where it was', r.eval('F') > 30, True)
moves('guard without the boost stays the game\'s own', GUARD + 'TICK(60)', hasnot=['motion 33'])
r = moves('the boost ends during a guard', LAST_SECOND + GUARD + 'TICK(30) B=W.motion TICK(60) A=' + BASE, ['motion 334@3', 'motion 120@0']); check('back to the game\'s guard', r.eval('A'), 20120)
r = moves('Boosted Leaping Slash out of a boosted guard', BOOSTED + GUARD + 'TICK(30) ' + CH + 'TICK(5)', ['action cSideSlash', 'motion 300@0'])
MOVING = 'W.stick=0.5 SET_ACTION("app.Wp00Action.cMove") TICK(5) '
r = upper('boost on while walking', MOVING + S + 'TICK(58) RATE=UPPER[16].rate BASE=W.motion TICK(60) GONE=UPPER[16].rate TICK(30) LEFT=UPPER[16].rate', ['337@0', 'on', 'off'])
check('walking keeps its own clip', [r.eval(x) for x in ('BASE', 'RATE', 'GONE', 'LEFT')], [999, 1.0, 0.0, 1.0])
upper('the boost runs out while walking', MOVING + S + 'TICK(1700)', ['337@0', 'on', 'off', '338@0', 'on', 'off'])
upper('a second press while boosted starts a new boost', BOOSTED + S + 'TICK(140)', ['337@0', 'on', 'off', '337@0', 'on', 'off'])
r = new(); show(r, 'a second press while boosted lights the arm again', BOOSTED + S + 'TICK(140)', [('effect', 'gauntlet_000'), ('finish', 'gauntlet_000'), ('effect', 'gauntlet_000')]); check('one flame at a time', r.globals().W.live, 1)
r = new(); show(r, 'the Boosted Leaping Slash keeps a burning flame', BOOSTED + CH + 'TICK(60)'); check('started once', r.globals().W.effects, 1)
upper('a second press too soon does nothing', S + 'TICK(60) ' + S + 'TICK(100)', ['337@0', 'on', 'off'])
upper('nothing happens in the first 0.3 s', S + 'TICK(15)', [])
r = upper('the new boost has its full time', S + 'TICK(1300) ' + S + 'TICK(1300) X=GS_BRACER_BOOST', ['337@0', 'on', 'off', '337@0', 'on', 'off']); check('still boosted', r.eval('X'), True)
r = upper('boost on standing, then walking off', S + 'TICK(40) ' + MOVING + 'BASE=W.motion ON=UPPER[16].on TICK(100)', ['337@0', 'on', 'off'])
check('arms go on while the legs walk', [r.eval('BASE'), r.eval('ON')], [999, True])
upper('a guard ends the motion at once', MOVING + S + 'TICK(38) ' + GUARD + 'TICK(2)', ['337@0', 'on', 'off'])
upper('sheathed on, then it runs out', 'W.drawn=false ' + S + 'TICK(1720)', ['340@0', 'on', 'off', '341@0', 'on', 'off'])
for action in ('cRun', 'cWalk', 'cDash'):
    r = upper('sheathed on, then ' + action, 'W.drawn=false ' + S + 'TICK(38) SET_ACTION("app.PlayerCommonAction.%s") TICK(10) ON=UPPER[16].on RATE=UPPER[16].rate TICK(80) GONE=UPPER[16].rate TICK(60)' % action, ['340@0', 'on', 'off'])
    check('  goes on at first, then gives way', [r.eval(x) for x in ('ON', 'RATE', 'GONE')], [True, 1.0, 0.0])
r = new(); out = show(r, 'the glow fades out when the boost ends, also when running off', 'W.drawn=false ' + S + 'TICK(1485) SET_ACTION("app.PlayerCommonAction.cRun") TICK(200)')
check('  ended, not removed', [k for k, t in out[0] if k in ('finish', 'kill')], ['finish'])
for action in ('cRun', 'cWalk', 'cDash', 'cWalkStop', 'cDashStop', 'cLandMoving2'):
    r = upper('sheathed L3 + R3 during ' + action, 'W.drawn=false SET_ACTION("app.PlayerCommonAction.%s") TICK(10) ' % action + S + 'TICK(60) X=GS_BRACER_BOOST TICK(140)', ['340@0', 'on', 'off']); check('  boosted', r.eval('X'), True)
upper('drawing the sword ends the sheathed motion', 'W.drawn=false ' + S + 'TICK(38) W.drawn=true SET_ACTION("app.Wp00Action.cWpOn") TICK(2)', ['340@0', 'on', 'off'])
EMPTY = 'for _ = 1, 3 do ' + S + 'TICK(140) end TICK(1600) CLEAR() '
upper('not enough gauge, standing', EMPTY + S + 'TICK(150)', ['339@0', 'on', 'off'])
upper('Wide Slash f60: only the state changes', CLIP % ('cSideSlash', 214, 60) + S + 'TICK(60)', [])
upper('Wide Slash f90: with the motion', CLIP % ('cSideSlash', 214, 90) + S + 'TICK(78) SET_ACTION("app.Wp00Action.cIdle") TICK(60)', ['337@0', 'on', 'off'])
r = upper('no free layer: the boost still works', 'for n = 13, 17 do UPPER[n].on = true end ' + MOVING + S + 'TICK(60) X=GS_BRACER_BOOST', []); check('boosted', r.eval('X'), True)

# ---- v27: faults measured in game
KEYS = 'K=function() local n = 0 for _, c in pairs(CLEARED or {}) do n = n + c end return n end '
r = new(); show(r, 'RB + Y + B in one frame keeps the sword out', KEYS + 'W.pad=1024 W.y=true W.b=true TICK(1) AT_ONCE=K() TICK(10) HELD=K() W.pad=0 W.y=false W.b=false TICK(5) LET_GO=K()')
check('the sheathe keys are cleared from the first frame until RB is let go', [r.eval('AT_ONCE'), r.eval('HELD'), r.eval('LET_GO')], [3, 24, 24])
r = new(); show(r, 'DASH is cleared for two frames only', 'W.pad=1024 W.y=true W.b=true TICK(1) A=CLEARED[9] TICK(1) B=CLEARED[9] TICK(20) C=CLEARED[9]'); check('two frames of DASH', [r.eval(x) for x in 'ABC'], [1, 2, 2])
r = new(); show(r, 'L3 + R3 walking keeps the sword out', MOVING + 'W.pad=0x3000 TICK(1) N=CLEARED and CLEARED[9] W.pad=0'); check('DASH cleared while walking', r.eval('N'), 1)
r = new(); show(r, 'L3 + R3 sheathed clears nothing', 'W.drawn=false W.pad=0x3000 TICK(3) W.pad=0'); check('keys untouched', r.eval('CLEARED'), None)
upper('RB + Y + B without gauge, standing', EMPTY + 'CLEARED=nil ' + CH + 'N=CLEARED[9] TICK(20)', ['339@0', 'on'])
r = new(); out = show(r, 'without gauge, Y + B held on after RB', EMPTY + 'CLEARED=nil W.pad=1024 W.y=true W.b=true TICK(3) W.pad=0 TICK(20) N=CLEARED[0] W.y=false W.b=false TICK(5) M=CLEARED[0]')
r2 = new(); show(r2, 'without gauge, RB held on', EMPTY + 'CLEARED=nil W.pad=1024 W.y=true W.b=true TICK(1) W.y=false W.b=false TICK(60) N=CLEARED[9] W.pad=0 TICK(10) M=CLEARED[9]')
check('DASH stays away until RB is let go', [r2.eval('N'), r2.eval('M')], [61, 61])
check('Y + B do nothing until let go', [r.eval('N'), r.eval('M'), [c for c in out[0] if c[0] == 'action' and 'SideSlash' not in c[1]]], [23, 23, []])
r = new(); out = show(r, 'RB + Y + B without gauge, walking', EMPTY + MOVING + 'CLEARED=nil ' + CH + 'N=CLEARED[9] TICK(20)'); check('failed boost on the arms', [r.eval('N'), [t for k, t in out[0] if k == 'upper'][:2]], [1, ['339@0', 'on']])
r = new(); out = show(r, 'RB first without gauge: the sheathing is taken back', EMPTY + 'SET_ACTION("app.Wp00Action.cWpMoveOff") TICK(3) ' + CH + 'SET_ACTION("app.Wp00Action.cMove") TICK(3)')
check('the game is asked to walk on, then the failed boost', [any(k == 'action' and t.startswith('draw') for k, t in out[0]), [t for k, t in out[0] if k == 'upper'][:1]], [True, ['339@0']])
r = new(); out = show(r, 'sword already away: nothing', EMPTY + 'W.drawn=false SET_ACTION("app.Wp00Action.cWpOff") TICK(3) ' + CH + 'TICK(20)'); check('no request, no motion', [c for c in out[0] if c[0] in ('action', 'upper')], [])
r = new(); show(r, 'RB alone leaves the sheathe keys alone', KEYS + 'W.pad=1024 TICK(10) W.pad=0 TICK(5) N=K()'); check('keys untouched', r.eval('N'), 0)
r = new(); show(r, 'L3 + R3 standing keeps the sword out', KEYS + 'W.pad=0x3000 TICK(1) N=K() W.pad=0 TICK(5) M=K()'); check('cleared once', [r.eval('N'), r.eval('M')], [3, 4])
SWAP = 'table.insert(ENTRY, 1, function() if SWAP then SWAP=nil %s end end) '
r = new(); show(r, 'the game puts 214 on late in the driver', SWAP % 'W.bank, W.motion, W.frame = 20, 214, 0' + CH + 'TICK(250) BEFORE=W.frame SWAP=true TICK(1) B, M, F=W.bank, W.motion, W.frame')
check('taken back in the same frame', [r.eval(x) for x in 'BM'], [9511, 300]); check('it goes on from there', 0 <= r.eval('F - BEFORE') <= 1, True)
r = new(); out = show(r, 'the sheathing wins over the driver', KEYS + 'W.pad=1024 W.y=true W.b=true TICK(1) PENDING=nil SET_ACTION("app.Wp00Action.cWpOff") TICK(3) M=W.motion')
check('asked again once', [sum(c == ('action', 'cSideSlash') for c in out[0]), r.eval('M')], [2, 300])
r = new(); out = show(r, 'the sheathing wins twice', 'W.pad=1024 W.y=true W.b=true TICK(1) for _ = 1, 12 do PENDING=nil SET_ACTION("app.Wp00Action.cWpOff") TICK(1) end'); check('not asked forever', sum(c == ('action', 'cSideSlash') for c in out[0]), 2)
r = new(); show(r, 'the game puts 483 on in the follow-up', SWAP % 'W.bank, W.motion, W.frame = 20, 483, 0 RUNNING = nil' + BOOSTED + 'SET_ACTION("app.Wp00Action.cCloseSlash") TICK(87) P=W.motion SWAP=true TICK(1) M=W.motion'); check('taken back in the same frame', [r.eval('P'), r.eval('M')], [312, 312])
r = new(); show(r, 'a dodge in that moment', SWAP % 'SET_ACTION("app.Wp00Action.cDodgeFront")' + CH + 'TICK(250) SWAP=true TICK(1) M=W.motion'); check('the dodge is not covered', r.eval('M'), 999)
# ---- v38: the animations start their own sounds, from the files that are shipped
def heard(title, code, want):
    out = show(new(), title, code); check(title, [t.split(' m')[0] for k, t in out[0] if k == 'sound'], want)


heard('boost off: one trigger, both of its sounds', CH + 'TICK(2) CLEAR() TICK(1) W.weapon=3 TICK(1)', ['efc541e0 f3', '174ec55d f3'])
heard('charge after a perfect tackle: slash sound at the beta\'s frame', 'TICK(1) W.bank, W.motion, W.frame = 9511, 343, 0 TICK(120)', ['2660c0ef f25', 'a7c839b3 f95'])
r = new(); check('both lists are in the container', [r.eval('#W.lists'), r.eval('#W.banks')], [2, 2])
# ---- v27: the sounds the beta has and this game lacks
def listed(title, clip, name, start, ticks, want, before=''):
    r = new(); show(r, title, before + CLIP % (name, clip, start) + 'TICK(%d) HEARD=table.concat(LISTED or {}, " ")' % ticks)
    check(title, r.eval('HEARD'), want)


for boosted in ('', BOOSTED):
    listed('level 3 release sounds', 248, 'cChargeSlash', 100, 250, '1722898954@157 weapon 4223591458@268', boosted)
    listed('level 3 release joined late', 248, 'cChargeSlash', 200, 150, 'weapon 4223591458@268', boosted)
listed('sound of 480', 480, 'cUpSlash', 0, 100, 'weapon 370309340@27')
listed('sound of 482', 482, 'cUpSlash', 0, 80, 'weapon 370309340@20')
listed('a move without a missing sound', 215, 'cUpSlash', 0, 100, '')
for title, code, clip in (('standing', '', 339), ('walking', MOVING, 339)):
    r = new(); out = show(r, 'not enough gauge sound, ' + title, EMPTY + code + S + 'TICK(140)')
    check('one failed boost sound, ' + title, sum(k == 'sound' and t.startswith('ffecdbb4') for k, t in out[0]), 1)
r = moves('an error there never stops a move', 'UPPER[16].object.__m.get_BlendMode = function() error("gone") end ' + CH + 'TICK(10)', ['motion 300@0'])
# ---- v20: RB during a guard, the boosted Power Clash
RB = 'W.pad=1024 TICK(1) W.pad=0 '
r = moves('RB during a guard turns the boost on', GUARD + 'TICK(10) ' + RB + 'TICK(40) X=GS_BRACER_BOOST', ['motion 334@3']); check('boosted', r.eval('X'), True)
r = moves('RB late in a guard raises the sword anew', GUARD.replace('=120', '=121') + 'TICK(10) ' + RB + 'TICK(4) X=GS_BRACER_BOOST', ['motion 334@3']); check('boosted at once', r.eval('X'), True)
r = new(); show(r, 'RB without a guard does nothing', 'SET_ACTION("app.Wp00Action.cIdle") TICK(5) ' + RB + 'TICK(40) X=GS_BRACER_BOOST'); check('not boosted', r.eval('X'), None)
r = new(); out = show(r, 'RB, then Y + B during a guard: the driver is paid once', GUARD + 'TICK(10) W.pad=1024 TICK(2) W.y=true W.b=true TICK(1) W.pad=0 W.y=false W.b=false TICK(30)', [('action', 'cSideSlash')])
check('gauge after it', [l for l in out[1] if 'Boosted Leaping Slash (gauge 4' in l] != [], True)
CLASH = 'SET_ACTION("app.Wp00Action.cGuardReaction_Block") CLASH = { _Phase = 1, _MashingValue = 1.0, _MashingFinishThreshold = 30.0 } TICK(5) X=CLASH._MashingValue'
r = new(); show(r, 'boosted Power Clash', BOOSTED + CLASH); check('mashing is full', r.eval('X'), 30.0)
r = new(); show(r, 'boosted Power Clash, opening', BOOSTED + CLASH.replace('_Phase = 1', '_Phase = 0')); check('the opening runs to its end', r.eval('X'), 1.0)
r = new(); show(r, 'Power Clash without the boost', CLASH); check('mashing is left alone', r.eval('X'), 1.0)
r = new(); show(r, 'RB during a Power Clash', 'SET_ACTION("app.Wp00Action.cGuardReaction_Block") CLASH = { _Phase = 1, _MashingValue = 1.0, _MashingFinishThreshold = 30.0 } TICK(5) ' + RB + 'TICK(40) X=CLASH._MashingValue'); check('boost on, then won', r.eval('X'), 30.0)
# ---- v21: perfect tackle, the game's own charge starts, charge limits, B after the Return Stroke, walking charge let go early
PERFECT = BOOSTED + 'W.y=true CLASH = { _IsJusted = %s } SET_ACTION("app.Wp00Action.cTackle") TICK(40) CLASH = {} SET_ACTION("app.Wp00Action.cSpiritCharge") TICK(45) W.y=false TICK(20)'
moves('Destruction after a perfect tackle, let go at once', PERFECT % 'true', ['motion 343@0', 'motion 309@0'])
moves('Destruction after a plain tackle waits for its own start', PERFECT % 'false', ['motion 324@0'], ['motion 343', 'motion 309'])
for game, ours in ((326, 304), (327, 324), (328, 325), (339, 326), (340, 344)):
    moves('the game starts its True Charge with %d' % game, BOOSTED + 'W.y=true ' + CLIP % ('cSpiritCharge', game, 1) + 'TICK(10)', ['motion %d@0' % ours])
COUNT = ' N=0 for _, c in ipairs(CALLS) do if c[1] == "action" and c[2] == "%s" then N = N + 1 end end'
r = moves('Destruction charge held for too long lets go', BOOSTED + 'W.y=true SET_ACTION("app.Wp00Action.cSpiritCharge") TICK(300) M0=W.motion TICK(60)', ['motion 304@0', 'motion 309@0']); check('still charging after 5 s', r.eval('M0'), 308)
r = new(); r.execute(BOOSTED + 'W.y=true SET_ACTION("app.Wp00Action.cStrongCharge") TICK(230)' + COUNT % 'cStrongVerticalSlash' + ' A=N TICK(30)' + COUNT % 'cStrongVerticalSlash'); check('boosted Strong Charge lets go after 4 s', [r.eval('A'), r.eval('N')], [0, 1])
r = new(); r.execute(BOOSTED + 'W.y=true W.b=true SET_ACTION("app.Wp00Action.cParryCharge") TICK(170)' + COUNT % 'cParrySlash' + ' A=N TICK(30)' + COUNT % 'cParrySlash'); check('boosted offset charge lets go after 3 s', [r.eval('A'), r.eval('N')], [0, 1])
r = new(); r.execute('W.y=true SET_ACTION("app.Wp00Action.cStrongCharge") TICK(400)' + COUNT % 'cStrongVerticalSlash'); check('without the boost the game decides', r.eval('N'), 0)
RETURN = BOOSTED + 'W.y=true W.b=true SET_ACTION("app.Wp00Action.cParryCharge") TICK(60) SET_ACTION("app.Wp00Action.cParrySlash") W.y=false W.b=false TICK(70) W.y=true W.b=true TICK(60) W.y=false W.b=false SET_ACTION("app.Wp00Action.cParrySlash") TICK(60) '
r = new_online(); r.execute(RETURN + 'SET_ACTION("app.Wp00Action.cSideSlash") TICK(30)'); expect('online: the Strong Wide Slash is sent', any((v >> 8 & 0xFF) + 255 == 342 for v in r.eval('SENT').values()), True)
BOOSTED_OFFSET = BOOSTED + 'W.y=true W.b=true SET_ACTION("app.Wp00Action.cParryCharge") TICK(60) SET_ACTION("app.Wp00Action.cParrySlash") W.y=false W.b=false TICK(90) '
WIDE_SLASH = 'SET_ACTION("app.Wp00Action.cSideSlash") W.motion=214 '
moves('B after the boosted Offset Rising Slash goes through the link animation', BOOSTED_OFFSET + WIDE_SLASH + 'TICK(60)', ['motion 310@0', 'motion 313@0', 'motion 214@44'])
moves('  a dodge out of the link ends it', BOOSTED_OFFSET + WIDE_SLASH + 'TICK(10) SET_ACTION("app.Wp00Action.cDodgeFront") TICK(60)', ['motion 313@0'], ['motion 214@44'])
moves('  with the Surge moveset it is left alone', BOOSTED_OFFSET + 'GS_SURGE_MOVES=true SET_ACTION("app.Wp00Action.cSideSlash") W.bank, W.motion = 9500, 214 TICK(60)', hasnot=['motion 313', 'motion 214@44'])
moves('the boosted Offset Rising Slash lands: the closing animation starts where the beta starts it', BOOSTED_OFFSET + 'SET_ACTION("app.Wp00Action.cParrySlashHitL") W.motion=482 TICK(3)', ['motion 482@3'])
moves('offset charge after the Follow-up Cross Slash begins with the standing start', BOOSTED + 'SET_ACTION("app.Wp00Action.cCloseSlash") TICK(120) ' + YB + 'TICK(40)', ['motion 312@0', 'action cIdleToParryCharge'], ['action cParryCharge'])
moves('B after the Return Stroke', RETURN + 'SET_ACTION("app.Wp00Action.cSideSlash") TICK(60)', ['motion 311@0', 'action cStrongSideSlash', 'motion 342@0', 'motion 216@40'])
moves('B after the Return Stroke stays with the Surge moveset', RETURN + 'GS_SURGE_MOVES=true SET_ACTION("app.Wp00Action.cSideSlash") TICK(60)', ['motion 311@0'], ['motion 342', 'action cStrongSideSlash'])
WALKING = 'W.stick=0.5 SET_ACTION("app.Wp00Action.cMove") TICK(5) W.y=true W.b=true SET_ACTION("app.Wp00Action.cIdleToParryCharge") TICK(20) '
moves('walking offset charge let go early', WALKING + 'SET_ACTION("app.Wp00Action.cUpSlash") TICK(5)', ['motion 331@0', 'motion 215@30'])
moves('walking offset charge stopped, then let go', WALKING + 'W.stick=nil TICK(10) SET_ACTION("app.Wp00Action.cUpSlash") TICK(5)', ['motion 333@0', 'motion 215@25'])
# ---- v22: perfect guard, offset charge from more moves, won Power Clash, beta versions, bracer effects in the game's own moves
PERFECT_GUARD = 'SET_ACTION("app.Wp00Action.cGuardReaction_Tech") W.motion=129 TICK(40) '
r = moves('perfect guard, then Y', PERFECT_GUARD + 'A=W.motion W.y=true SET_ACTION("app.Wp00Action.cCharge") TICK(120) B=' + BASE, ['motion 347@', 'action cStrongCharge', 'motion 345@0']); check('beta guard clip, then the charge loop', [r.eval('A'), r.eval('B')], [347, 21012])
moves('perfect guard, then Y, let go early', PERFECT_GUARD + 'W.y=true SET_ACTION("app.Wp00Action.cCharge") TICK(20) W.y=false TICK(80)', ['motion 345@0', 'action cStrongVerticalSlash'], ['motion 12@'])
moves('perfect guard, then B', PERFECT_GUARD + 'SET_ACTION("app.Wp00Action.cSideSlash") TICK(80)', ['action cStrongSideSlash', 'motion 346@0', 'motion 216@36'])
moves('perfect guard, a step, then B', PERFECT_GUARD + 'SET_ACTION("app.Wp00Action.cAttackToWalk") TICK(10) SET_ACTION("app.Wp00Action.cSideSlash") TICK(80)', ['motion 346@0'])
moves('perfect guard, a roll, then Y', PERFECT_GUARD + 'SET_ACTION("app.Wp00Action.cDodgeFront") TICK(10) W.y=true SET_ACTION("app.Wp00Action.cCharge") TICK(20)', hasnot=['motion 345', 'cStrongCharge'])
for button, action in (('Y', 'cCharge'), ('B', 'cSideSlash')):
    moves('perfect guard, then %s, stays with the Surge moveset' % button, 'GS_SURGE_MOVES=true ' + PERFECT_GUARD + 'SET_ACTION("app.Wp00Action.%s") TICK(80)' % action, hasnot=['motion 34', 'action'])
moves('offset charge out of the Leaping Wide Slash', CLIP % ('cSpiritSideSlash', 218, 92) + YB + 'TICK(40)', ['action cParryCharge'])
for game, at, ours in ((131, 2, 348), (137, 10, 350), (373, 2, 352), (660, 2, 354)):
    r = moves('the beta version of %d' % game, 'SET_ACTION("app.Wp00Action.cBlockFinish") W.motion=%d W.frame=%d TICK(4) A=W.motion TICK(50)' % (game, at), ['motion %d@' % ours]); check('only after the hit', r.eval('A'), game if game == 137 else ours)
    moves('the Surge moveset keeps %d' % game, 'GS_SURGE_MOVES=true SET_ACTION("app.Wp00Action.cBlockFinish") W.motion=%d TICK(60)' % game, hasnot=['motion 35', 'motion 348'])
WON = 'SET_ACTION("app.Wp00Action.cBlockFinish") W.motion=137 TICK(3)'
r = new(); out = show(r, 'Power Clash won', 'TICK(3) ' + WON); check('it pays gauge', [l for l in out[1] if 'Power Clash won: gauge' in l] != [], True)
def effects(title, code, want):
    """want: the bracer effects of the list that started and ended, in order"""
    r = new(); out = show(r, title, code)
    if out: check(title, [t for k, t in out[0] if k == 'bracer'], want)
    return r


CHARGE_LOOP = 'SET_ACTION("app.Wp00Action.cStrongCharge") W.bank, W.motion = 21, 12 TICK(30) '
effects('boosted charge: one flame with its option, gone after the charge', BOOSTED + 'W.y=true ' + CHARGE_LOOP + 'W.y=false ' + IDLE, ['1 on 12@1', 'option', '1 off'])
effects('charge without the boost: the bracer flashes once, no flame', 'W.y=true ' + CHARGE_LOOP, ['3 on 12@1'])
WANT_TIMED = ['3 on 12@1', '21 on 12@78', '3 off', '1 on 12@78', 'option']
effects('a boost pressed while it flashes: blast and flame', 'W.y=true ' + CHARGE_LOOP + S + 'TICK(60)', WANT_TIMED)
r = effects('RB while it flashes: blast and flame at once', 'W.y=true ' + CHARGE_LOOP + RB + 'TICK(3)', ['3 on 12@1', '21 on 12@32', '3 off', '1 on 12@32', 'option'])
r = new(); show(r, 'RB in a boosted charge', BOOSTED + 'TICK(100) W.y=true ' + CHARGE_LOOP + 'G0=HANDLING.__f._ChargeTimer ' + RB + 'TICK(60) G1=HANDLING.__f._ChargeTimer'); check('no faster charge', round(r.eval('G1-G0') * 60), 61)
r = new(); show(r, 'RB while it flashes', 'W.y=true ' + CHARGE_LOOP + RB + 'TICK(3) G0=HANDLING.__f._ChargeTimer TICK(30) G1=HANDLING.__f._ChargeTimer'); check('the rest of the charge is faster', round(r.eval('G1-G0') * 60 * 0.57), 30)
effects('the charge let go without a boost: the flash ends', 'W.y=true ' + CHARGE_LOOP + 'W.y=false ' + IDLE + 'TICK(30)', ['3 on 12@1', '3 off'])
effects('the boost ends during a charge', LAST_SECOND + 'W.y=true ' + CHARGE_LOOP + 'TICK(90)', ['1 on 12@1', 'option', '1 off'])
for charge, slash, clip, want in (('cCharge', 'cVerticalSlash', 213, ['13-5 on 213@30', '19 on 213@35', '13-5 off@41']), ('cStrongCharge', 'cStrongVerticalSlash', 237, ['13-5 on 237@35', '20 on 237@42', '13-5 off@51'])):
    for ticks, bursts in ((200, want), (150, [])):
        effects('boosted %s at charge level %d' % (slash, 4 if bursts else 3), BOOSTED + 'W.y=true SET_ACTION("app.Wp00Action.%s") TICK(%d) W.y=false ' % (charge, ticks) + CLIP % (slash, clip, 20) + 'TICK(40)', bursts)
effects('boosted guard: one flame, also through a perfect guard', BOOSTED + GUARD + 'TICK(30) SET_ACTION("app.Wp00Action.cGuardReaction_Tech") TICK(10) ' + GUARD + 'TICK(10) ' + IDLE, ['1 on 334@3', 'guard', '1 off'])
HEARD = 'X=0 for _, event in ipairs(W.sounds) do for _, list in pairs(SOUND_LISTS) do for _, e in ipairs(list[%d] or {}) do if e == event then X=X+1 end end end end'
effects('boosted Power Clash out of a guard: the flame goes on until the win is over', BOOSTED + GUARD + 'TICK(20) CLASH = { _Phase = 0, _MashingValue = 1.0, _MashingFinishThreshold = 30.0 } SET_ACTION("app.Wp00Action.cGuardReaction_Block") W.motion=132 TICK(30) SET_ACTION("app.Wp00Action.cBlockFinish") W.motion=137 TICK(50)', ['1 on 334@3', 'guard', '1 off', '22 on 137@33'])
GUARD_SOUND, HUM_STOP = 4216259119, 1201306593
r = new(); show(r, 'boosted guard, its sound', BOOSTED + 'TICK(60) W.sounds={} ' + GUARD + 'TICK(30) ' + HEARD % GUARD_SOUND); check('once', r.eval('X'), 1)
r = new(); show(r, 'boosted guard, its end', BOOSTED + 'TICK(60) ' + GUARD + 'TICK(30) W.sounds={} ' + IDLE + 'TICK(5) ' + HEARD % HUM_STOP); check('the sound stops', r.eval('X'), 1)
r = new(); show(r, 'guard without the boost, no sound', GUARD + 'TICK(30) ' + HEARD % GUARD_SOUND); check('silent', r.eval('X'), 0)
effects('guard without the boost: no flame', GUARD + 'TICK(30)', [])
effects('the same without the boost: no blast', CLIP % ('cStrongVerticalSlash', 237, 20) + 'TICK(40)', [])
effects('the sword put away: the flame ends', BOOSTED + 'W.y=true ' + CHARGE_LOOP + 'W.weapon=3 TICK(30)', ['1 on 12@1', 'option', '1 off'])
AIM = 'W.drawn=false W.pad=512 TICK(5) W.pad=512|1024 TICK(1) '
DRAWN = 'W.pad=512 W.drawn=true SET_ACTION("app.Wp00Action.cWpOn") TICK(3)'
moves('LT + RB from sheathed: draw, then Focus Strike', AIM + DRAWN, ['action draw 0', 'action cPenetrateSlashHigh'])
moves('LT + RB from sheathed in camp: nothing', 'W.camp=true ' + AIM + DRAWN, hasnot=['action'])
moves('LT + RB with the sword out stays the game\'s own', 'W.pad=512 TICK(5) W.pad=512|1024 TICK(5)', hasnot=['action'])
r = new(); r.execute(CH + 'TICK(158) W.y=true TICK(260) W.y=false TICK(70) A=HIT(209) B=HIT(45) C=HIT(10)'); near('late hit on a wound after Destruction keeps its own value', [r.eval('B')], [45 * 1.05], 0.1); near('  the small hit', [r.eval('C')], [15 / 1.2 * 1.05], 0.1)
STANCE = 'HOOKS["app.Wp00Action.cChargeBase.checkSetJustMotion"].pre({ [2] = ADDRESS() })'
for name, begin, hold in (('boosted', BOOSTED, (1.5, 2.60)), ('not boosted', '', ())):
    r = new(); r.execute('function ADDRESS() return RUNNING_ADDRESS end HELD={} ' + begin + 'W.y=true SET_ACTION("app.Wp00Action.cStrongCharge") for i = 1, 180 do TICK(1) RUNNING_ADDRESS = HUNTER:get_BaseActionController():get_CurrentAction():get_address() if %s == 1 then HELD[#HELD + 1] = i end end' % STANCE)
    held = list(r.eval('HELD').values()); check('full charge stance, %s: held back until 0.36 s before level 4' % name, (bool(held), 159 <= (held or [161])[-1] <= 163), (bool(hold), True))
BURSTING = 'W.y=true SET_ACTION("app.Wp00Action.cStrongCharge") TICK(200) W.y=false ' + CLIP % ('cStrongVerticalSlash', 237, 20) + 'TICK(18) CLEAR() '
for title, code in (('a dodge', 'SET_ACTION("app.PlayerCommonAction.cDodgeRight") TICK(3)'), ('a Surge slash', 'SET_ACTION("app.Wp00Action.cSideSlash") W.bank, W.motion = 9500, 213 TICK(3)'),
        ('another weapon', 'W.weapon=3 TICK(3)'), ('the end of the boost', 'CLOCK=CLOCK+60 TICK(400)'), ('the sword put away', 'W.drawn=false ' + IDLE)):
    r = new(); r.execute(BOOSTED + BURSTING + code); check('the burst on the blade ends with %s' % title, len([c for c in r.eval('CALLS').values() if c[2].startswith('13-5 off')]), 1)
MENU = 'SEEN_LABELS, SAVED = {}, nil imgui.tree_node = function(label) return label ~= "Testing" or %s end json.dump_file = function(_, saved) SAVED = saved end ' \
    'imgui.checkbox = function(label, on) SEEN_LABELS[#SEEN_LABELS + 1] = label return label == "Write a log file", not on end UI()'
TESTING = ['Moves cost no gauge', 'The boost ends after one charged attack', 'Online: show my moves to players who also have this mod', 'Write a log file']
for title, opened, want in (('closed', 'false', ['Enabled']), ('open', 'true', ['Enabled'] + TESTING)):
    r = new(); r.execute(MENU % opened); check('menu, Testing %s' % title, list(r.eval('SEEN_LABELS').values()), want)
check('  a click is saved, nothing else is', sorted(r.eval('SAVED').items()), [('enabled', True), ('free_gauge', False), ('log', False), ('online', False), ('short_boost', False)])
# what follows our animations, and the step out of the Boosted Leaping Slash
STEP_ON = 'SET_ACTION("app.Wp00Action.cAttackToWalk") W.motion=341 '
moves('walking off after Destruction', DESTRUCTION + 'TICK(110) ' + STEP_ON + 'TICK(3)', ['motion 341@20'])
for frames, start in ((80, 10), (90, 20), (110, 41)):
    moves('Destruction landed its offset after frame %d' % frames, CH + 'TICK(158) W.y=true TICK(260) W.y=false TICK(5) W.frame=%d TICK(1) HANDLING.__f.parry=3 TICK(3)' % (frames - 1), ['motion 323@%d' % start])
for title, before, at, after, want in (('a step out of the Strong Wide Slash, early', 216, 120, 344, '344@20 344 30 2 0'), ('in the middle', 216, 150, 344, '344@45 344 30 2 0'), ('late', 216, 170, 344, '344@65 344 30 2 1'),
        ('out of another move', 214, 100, 344, '344@10 344 20 2 0'), ('345 out of the Offset Slash that landed', 480, 90, 345, '345@14 345 20 2 1'), ('327 out of the same', 480, 90, 327, '327@10 327 12 1 0'), ('327 otherwise', 214, 90, 327, None)):
    r = new(); out = show(r, title, 'SET_ACTION("app.Wp00Action.cSideSlash") W.motion=%d W.frame=%d TICK(2) SET_ACTION("app.Wp00Action.cAttackToWalk") W.motion=%d TICK(2)' % (before, at, after))
    got = [v for k, v in out[0] if k in ('motion', 'blend')]; check('  ' + title, ' '.join(got).replace('mode ', '').replace('curve ', ''), want or '')
check('a step after a Surge slash is left alone', [v for k, v in show(new(), 'Surge', 'SET_ACTION("app.Wp00Action.cSideSlash") W.bank, W.motion=9500, 213 TICK(2) SET_ACTION("app.Wp00Action.cAttackToWalk") W.motion=344 TICK(2)')[0] if k == 'motion'], [])
r = new(); out = show(r, 'True Charge out of a step', BOOSTED + 'SET_ACTION("app.Wp00Action.cAttackToWalk") W.motion, W.frame = 344, 30 TICK(2) W.y=true SET_ACTION("app.Wp00Action.cSpiritCharge") W.motion=328 TICK(115)')
check('  its blends', [v for k, v in out[0] if k == 'blend' and v[:3] in ('325', '305')], ['325 15 mode 2 curve 1', '305 5 mode 1 curve 1'])
moves('walking offset charge let go without the boost: the Offset Rising Slash joins late', WALKING + 'SET_ACTION("app.Wp00Action.cParrySlash") W.motion=476 TICK(3)', ['motion 331@0', 'motion 476@10'])
GUARD_ENDS = 'SET_ACTION("app.Wp00Action.cGuardEnd") W.motion=122 TICK(3)'
moves('a guard that RB boosted has its own end', GUARD + 'TICK(30) ' + RB + 'TICK(20) ' + GUARD_ENDS, ['motion 334@3', 'motion 363@0'])
moves('a guard begun while boosted ends as usual', BOOSTED + GUARD + 'TICK(30) ' + GUARD_ENDS, ['motion 334@3'], ['motion 363'])
moves('walking off from the Boosted Leaping Slash', CH + 'TICK(175) ' + STEP_ON + 'TICK(3)', hasnot=['motion 341@'])
OUT = CH + 'TICK(175) ' + STEP_ON + 'TICK(10) '
moves('step, then B: Leaping Wide Slash', OUT + 'W.b=true TICK(2) W.b=false TICK(60)', ['action cSpiritSideSlash', 'motion 318@8', 'motion 329@33'])
moves('step, then Y: quick Destruction charge', OUT + 'W.y=true TICK(3) W.y=false TICK(10)', ['action cSpiritCharge', 'motion 304@0'])
r = moves('step, then Y + B: quick offset charge', OUT + YB + 'TICK(3) ' + UP + 'TICK(3)', ['action cIdleToParryCharge'])
moves('step, the game\'s own plain charge is dropped', OUT + 'GAME_REQUEST(14) TICK(2)', hasnot=['cCharge'])
moves('Destruction landed its offset: the closing step joins late', DESTRUCTION + 'HANDLING.__f.parry=3 TICK(60) SET_ACTION("app.Wp00Action.cCloseMove") W.bank, W.motion, W.frame = 9511, 323, 120 TICK(3) W.bank, W.motion, W.frame = 20, 482, 0 TICK(3)', ['motion 323@0', 'motion 482@95'])
WIDE_ASKED = CH + 'TICK(140) W.b=true ASKED=function() local n = 0 for _, c in ipairs(CALLS) do if c[1] == "action" and c[2] == "cSpiritSideSlash" then n = n + 1 end end return n end while ASKED() == 0 do TICK(1) end W.b=false '
for step in ('cAttackToWalk', 'cMove'):
    r = moves('Boost Driver, B loses to %s: asked once more' % step, WIDE_ASKED + 'PENDING="app.Wp00Action.%s" TICK(100)' % step, ['motion 329@33']); check('  requests', r.eval('ASKED()'), 2)
r = moves('  a second loss ends it', WIDE_ASKED + 'PENDING="app.Wp00Action.cMove" TICK(1) PENDING="app.Wp00Action.cMove" TICK(60)', hasnot=['motion 329']); check('  requests', r.eval('ASKED()'), 2)
moves('step, too late', OUT + 'TICK(60) W.b=true GAME_REQUEST(14) TICK(5)', ['action cCharge'], ['cSpiritSideSlash'])
moves('step, the Focus Strike passes', OUT + 'GAME_REQUEST(7) TICK(2)', ['action cPenetrateSlash'])
moves('step with the Surge moveset on', 'GS_SURGE_MOVES=true ' + OUT + 'W.b=true GAME_REQUEST(14) TICK(5)', ['action cCharge'], ['cSpiritSideSlash'])
# switching the boost during the game's own moves
ON = 'X=GS_BRACER_BOOST'
for title, before, clip, want in (('on early in an attack', '', ('cSideSlash', 214, 20), True), ('a press in an attack never ends the boost', BOOSTED, ('cSideSlash', 214, 20), True),
        ('nor late in an attack', BOOSTED, ('cSideSlash', 214, 90), True), ('on too early while getting up', '', ('cDownFaceDownToMove', 166, 20), None),
        ('on while getting up, remembered', '', ('cDownFaceDownToMove', 166, 55), True)):
    r = new(); show(r, title, before + CLIP % clip + S + 'TICK(70) ' + ON); check(title, r.eval('X'), want)
r = moves('a remembered switch does not hold back the next move', CLIP % ('cGuardReaction_Tech', 129, 2) + S + 'GAME_REQUEST(14) TICK(2)', ['action cCharge'])
SURGE_SLASH = 'GS_SURGE_SWITCH_FROM={ [216] = 95, [304] = math.huge } SET_ACTION("app.Wp00Action.cSideSlash") W.bank, W.motion, W.frame = 9500, %d, %d TICK(1) '
for title, before, clip, want in (('a press late in a Surge slash never ends the boost', BOOSTED, (216, 100), True), ('on early in a Surge slash', '', (216, 40), True), ('nor in a Surge link', BOOSTED, (304, 40), True)):
    r = new(); show(r, title, before + SURGE_SLASH % clip + S + 'TICK(70) ' + ON); check(title, r.eval('X'), want)
r = new(); out = show(r, 'a late frame is noted', 'CLOCK=CLOCK+0.2 TICK(5)'); check('once', len([l for l in out[1] if 'late frame' in l]), 1)

# findings of the last review
r = new(200); expect('a hunt begins with one boost', 200 <= screen(r, 'Gauge_Current') < 210, True)
r = new(0); r.execute('for i = 1, 10 do HIT(100) end TICK(2)'); large = screen(r, 'Gauge_Current')
r = new(0); r.execute('W.smallMonster=true for i = 1, 10 do HIT(100) end TICK(2)'); small = screen(r, 'Gauge_Current')
expect('a small monster pays a tenth', large - small, 54)
r = new(); r.execute(S + 'TICK(140) for i = 1, 3 do HIT(10) SCAR() TICK(70) end')
expect('three wounds make the boost longer', list(r.eval('SCREEN.history').values()).count('State_TimerHeal=HEAL'), 3)
r.execute('SCREEN.history={} HIT(10) SCAR() TICK(2)')
expect('the fourth wound makes the boost no longer', 'State_TimerHeal=HEAL' in list(r.eval('SCREEN.history').values()), False)
expect('  but still pays gauge', 'State_GaugeHeal=HEAL' in list(r.eval('SCREEN.history').values()), True)
FOREIGN = ' do local h, a = HOOKS["app.Wp00Action.cChargeAttackBase.doEnter"], { __tn = "app.Wp00Action.cSpiritVerticalSlash" } function a:get_type_definition() return { get_full_name = function() return self.__tn end } end function a:call() return %s end h.pre({ [2] = a }) h.post(0) end '
CHARGING = S + 'TICK(140) W.y=true SET_ACTION("app.Wp00Action.cSpiritCharge") TICK(60) '
r = new(); r.execute(CHARGING + FOREIGN % '{ get_address = function() return 1 end }'); expect('another hunter\'s slash leaves the charge alone', r.eval('W.motion'), 304)
r = new(); r.execute(CHARGING + FOREIGN % 'HUNTER'); expect('  the own one starts Destruction', r.eval('W.motion'), 309)
r = new(); r.execute(STRONG + 'HIT(97) TICK(20) ' + TC + 'TICK(5) ' + S + 'for i = 1, 60 do TICK(1) if W.motion == 304 then break end end F=W.frame')
expect('boost early in the charge after a landed slash: goes on at the charged moment', [r.eval('W.motion'), r.eval('F') > 20], [304, True])
r = new(); r.execute('W.y=true SET_ACTION("app.Wp00Action.cSpiritCharge") W.bank, W.motion = 21, 14 TICK(40) ' + S + 'for i = 1, 60 do TICK(1) if W.bank == 9511 then break end end TICK(5) F=W.frame X=GAME_REQUEST(2)')
expect('boost in the charge loop: can be let go before frame 123', [r.eval('F') < 123, r.eval('X')], [True, True])
for p, code, want in (('Destruction level 4', DESTRUCTION + 'HIT(209)', 150), ('its small hits', DESTRUCTION + 'HIT(10)', None), ('the late hit on a wound', DESTRUCTION + 'HIT(45)', None)):
    r = new(); r.execute(code); expect('offset power: ' + p, r.eval('OFFSET_DAMAGE'), want)
print('FAILS', fails)
