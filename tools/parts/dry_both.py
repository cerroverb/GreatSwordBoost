import lupa.lua54 as L, sys, os
D=os.path.dirname(os.path.abspath(__file__)).replace('\\','/')+'/'; sys.path.insert(0,D+'../..'); import paths; SU=paths.GAME+'reframework/autorun/gs_surge_combo.lua'
rd=lambda p: open(p,encoding='utf-8').read(); fails=0
def new(order, hold=True, scroll=1, settings=''):
    r=L.LuaRuntime(unpack_returned_tuples=True); r.execute(rd(D+'dry.lua')); r.execute(rd(D+'dry_both.lua'))
    r.execute('json.load_file=function(n) if n=="gs_surge_combo.json" then return {offset_hold=%s, rage_rise_timing=true, scroll=%d} end if n=="gs_bracer.json" then return {log=true,%s} end end'%(str(hold).lower(),scroll,settings))
    boost=rd(D+'gs_bracer.lua').replace('start = 200,','start = 600,'); surge=rd(SU)
    for script in ((boost,surge) if order else (surge,boost)): r.execute(script)
    r.execute('W.drawn=true W.action="app.Wp00Action.cIdle" TICK(60) LOG={} TRACE={}'); return r
CH='W.pad=1024 W.y=true W.b=true TICK(1) W.pad=0 W.y=false W.b=false '
TAPY='W.y=true TICK(3) W.y=false '; TAPB='W.b=true TICK(3) W.b=false '; S='W.pad=0x3000 TICK(1) W.pad=0 '
def case(name, code, want, **k):
    global fails
    for order in (1,0):
        r=new(order,**k)
        try: r.execute(code)
        except Exception as e: print('!!',name,order,e); fails+=1; continue
        tr=[]; 
        for t in r.globals().TRACE.values():
            if not tr or tr[-1]!=t: tr.append(t)
        log=list(r.globals().LOG.values()); bad=[l for l in log if 'ERROR' in l]
        i=0; miss=None
        for w in want:
            neg=w.startswith('!')
            if neg:
                if w[1:] in tr: miss=w
                continue
            if w in tr[i:]: i=i+tr[i:].index(w)+1
            else: miss=w; break
        ok=not bad and not miss; fails+=not ok
        print('ok ' if ok else 'BAD', name, 'boost first' if order else 'surge first', '' if ok and '-v' not in sys.argv else (miss,bad[:3],tr))
        if not ok: print('\n'.join(log[-40:]))
IDLE='SET_ACTION("app.Wp00Action.cIdle") '
case('Y from standing: Surge on the first frame, no Wide Slash frame', TAPY+'TICK(20)', ['9500:213','!20:214'])
case('Boost Driver from standing', CH+'TICK(60)', ['9511:300','!20:214','!9500:213','!9500:215'])
case('Boost Driver in the middle of a Surge slash', TAPY+'TICK(40) '+CH+'TICK(60)', ['9500:213','9511:300','!20:214','!9500:215'])
case('Boost Driver early in a Surge slash waits for its window', TAPY+'TICK(41) '+CH+'TICK(8) TRACE[#TRACE+1]="mark" TICK(40)', ['9500:213','mark','9511:300','!9500:215'])
case('Boost Driver too early in a Surge slash is ignored', TAPY+'TICK(5) '+CH+'TICK(90)', ['9500:213','!9511:300'])
case('Surge slash after the Boost Driver', CH+'TICK(170) '+IDLE+'TICK(5) '+TAPY+'TICK(10)', ['9511:300','9500:213'])
case('no phantom slash after a split press', TAPY+'TICK(40) W.pad=1024 W.y=true TICK(1) W.b=true TICK(1) W.pad=0 W.y=false W.b=false TICK(170) TRACE={} SET_ACTION("app.Wp00Action.cAttackToWalk") TICK(40)', ['!9500:213','!9500:214','!9500:215'])
case('boost on, Y at once: Surge starts, boost animation ends', S+'TICK(30) '+TAPY+'TICK(20)', ['9500:213','!9511:319','!20:214'])
case('boost in the middle of a Surge slash keeps the slash', TAPY+'TICK(20) '+S+'TICK(40)', ['9500:213','!9511:319','!20:214'])
case('not boosted: Rage Slash', 'W.y=true SET_ACTION("app.Wp00Action.cSpiritCharge") TICK(200) W.y=false TICK(30)', ['9500:335','9500:329','!9511:304','!9511:309'])
case('boosted: Destruction, no Rage Slash frame', S+'TICK(130) W.y=true SET_ACTION("app.Wp00Action.cSpiritCharge") TRACE={} TICK(240) W.y=false TICK(60)', ['9511:304','9511:309','!9500:335','!9500:340','!9500:329'])
RAGE_CHARGE = 'W.y=true SET_ACTION("app.Wp00Action.cSpiritCharge") '
RB = 'W.pad=1024 TICK(1) W.pad=0 '
for title, press in (('boost switched on during the Rage charge', 'TICK(40) '+S), ('RB on the flash of the Rage charge', 'TICK(140) '+RB)):
    case(title+': it becomes Destruction', RAGE_CHARGE+press+'TICK(60) TRACE={} TICK(240) W.y=false TICK(40)', ['9511:309','!9500:335','!9500:340','!9500:329'])
def joins(ticks):
    global fails
    for order in (1,0):
        r=new(order); r.execute(RAGE_CHARGE+'HANDLING.__f._ChargeTimer=0 TICK(%d) '%ticks+S+' for i=1,60 do TICK(1) if GS_BRACER_BUSY then break end end for i=1,5 do if W.bank==9511 then break end TICK(1) end'); got=(r.eval('W.motion'), r.eval('W.frame')); charged=r.eval('HANDLING.__f._ChargeTimer')*60; ok=got[0]==304 and abs(got[1]-min(charged,120))<=3; fails+=not ok
        print('ok ' if ok else 'BAD', 'boosted after %d frames: the charge animation goes on at the same moment' % ticks, 'boost first' if order else 'surge first', got, round(charged))
joins(5); joins(50); joins(150)
def ends_boost(name, code, want):
    global fails
    for order in (1,0):
        r=new(order, settings='short_boost=true,free_gauge=true'); r.execute(code+' RESULT=GS_BRACER_BOOST or false'); ok=r.eval('RESULT')==want; fails+=not ok
        print('ok ' if ok else 'BAD', name, 'boost first' if order else 'surge first')
CHARGE_THEN_IDLE = RAGE_CHARGE+'TICK(40) '+S+'TICK(260) W.y=false TICK(40) '
ends_boost('short boost: still on during Destruction', CHARGE_THEN_IDLE, True)
ends_boost('short boost: over after it', CHARGE_THEN_IDLE+IDLE+'TICK(10)', False)
ends_boost('short boost: lasts until something was charged', S+'TICK(200)', True)
case('after Destruction the game asks for a Rising Slash: Surge Rising', S+'TICK(130) W.y=true SET_ACTION("app.Wp00Action.cSpiritCharge") TICK(240) W.y=false TICK(150) TRACE={} GAME_ASK(8) TICK(10)', ['9500:215','!20:214'])
case('during the Boost Driver nothing else starts', CH+'TICK(40) GAME_ASK(8) GAME_ASK(0) TICK(40)', ['9511:300','!9500:215','!9500:214'])
case('boosted, hold Y+B in Surge: offset charge, boosted Rising on release', S+'TICK(130) W.y=true W.b=true TICK(90) A=W.action TICK(20) W.y=false W.b=false GAME_ASK(6) TICK(20)', ['9500:215','9511:310'])
case('option off: Y+B held stays the Surge Rising Slash', S+'TICK(130) W.y=true W.b=true TICK(60) W.y=false W.b=false', ['9500:215','!9511:310'], hold=False)
case('after the Boost Driver, hold Y+B: boosted offset', CH+'TICK(158) W.y=true W.b=true TICK(90) W.y=false W.b=false GAME_ASK(6) TICK(20)', ['9511:300','9511:310'], hold=False)
case('after the Boost Driver, hold Y: Destruction', CH+'TICK(150) W.y=true TICK(260) W.y=false TICK(40)', ['9511:300','9511:304','9511:309','!9500:335'])
case('Wilds moveset: bracer works, Surge silent', CH+'TICK(150) W.y=true TICK(260) W.y=false TICK(40)', ['9511:300','9511:309','!9500:213','!9500:329'], scroll=2)
for order,late in ((1,0),(0,0),(1,1),(0,1)):          # late = the hook added last runs first
    r=new(order); r.execute('HOOKS_REVERSED=%s '%('true' if late else 'nil')+'A=GUIDE_ID(965163840) '+TAPY+'TICK(10) B=GUIDE_ID(225253952) '+IDLE+'TICK(60) '+S+'TICK(140) C=GUIDE_ID(965163840) '+CH+'TICK(30) D=GUIDE_ID(225253952)')
    g=r.globals(); v=(g.A,g.B,g.C,g.D); ok=v==(95003039,95000213,95011039,96000001); fails+=not ok; print('ok ' if ok else 'BAD','action guide with Surge: stance, Surge slash, boosted stance, Boost Driver',order,late,v)
def start_blend(name, code, want):
    global fails
    for order in (1,0):
        r=new(order); r.execute('STARTS={}'); r.execute(code)
        blends=[s.blend for s in r.globals().STARTS.values() if s.bank==9500]; ok=len(blends)==1 and blends[0]==want; fails+=not ok
        print('ok ' if ok else 'BAD', name, order, blends)
start_blend('Surge Rising Slash out of the offset charge: long blend', 'SET_ACTION("app.Wp00Action.cParryCharge") TICK(8) GAME_ASK(8) TICK(10)', 20)
start_blend('Surge Rising Slash after a True Charged Slash: short blend', 'SET_ACTION("app.Wp00Action.cStrongVerticalSlash") TICK(8) GAME_ASK(8) TICK(10)', 6)
HELD = 'W.y=true W.b=true TICK(40) A=W.action W.y=false W.b=false SET_ACTION("app.Wp00Action.cParrySlash") TICK(60) '
start_blend('Surge Rising Slash after an Offset Rising Slash from a held one: whole slash, long blend', HELD + 'SET_ACTION("app.Wp00Action.cParryCharge") TICK(3) LOG={} TRACE={} STARTS={} GAME_ASK(8) TICK(1) F=W.frame TICK(9)', 20)
OFFSET_AT = 'SET_ACTION("app.Wp00Action.cParrySlash") TICK(%d) LOG={} TRACE={} STARTS={} '
BOTH = 'W.y=true W.b=true TICK(4) W.y=false W.b=false '
start_blend('Y+B after an Offset Rising Slash: Surge Rising Slash', OFFSET_AT % 90 + BOTH + 'TICK(6)', 20)
start_blend('Y+B pressed early: starts when the window opens', OFFSET_AT % 64 + BOTH + 'TICK(20)', 20)
case('  and not before', OFFSET_AT % 64 + BOTH + 'TICK(4)', ['!9500:215'])
case('  and it is the Rising Slash', OFFSET_AT % 64 + 'W.y=true TICK(1) W.b=true TICK(3) W.y=false W.b=false TICK(10) GAME_ASK(0) TICK(5)', ['9500:215', '!9500:213', '!9500:214'])
case('Y+B too early or too late: nothing', OFFSET_AT % 20 + BOTH + 'TICK(30) ' + OFFSET_AT % 150 + BOTH + 'TICK(20)', ['!9500:215'])
case('Y after an Offset Rising Slash, B one frame later: Rising Slash', OFFSET_AT % 90 + 'W.y=true GAME_ASK(8) TICK(1) W.b=true TICK(3) W.y=false W.b=false TICK(5)', ['9500:215'])
case('boosted: Y+B after the offset stays the Return Stroke', S + 'TICK(130) W.y=true W.b=true TICK(90) W.y=false W.b=false GAME_ASK(6) TICK(70) TRACE={} W.y=true W.b=true TICK(10)', ['9511:314', '!9500:215'])
start_blend('Surge slash from standing: short blend', TAPY+'TICK(10)', 6)
case('Leaping Wide Slash with Surge on: its offset lands', 'SET_ACTION("app.Wp00Action.cSpiritSideSlash") W.motion=218 TICK(50) HANDLING.__f.parry=3 TICK(3) HANDLING.__f.parry=0 TICK(100)', ['9511:329','9511:330','20:482'])
print('FAILS',fails)
