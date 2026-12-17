# Stage the package: the beta's files that this game does not have, plus the merged effect list. Run from the work folder.
import os,shutil,struct,glob
from pk import get
R='out/pkg/'; N=R+'natives/STM/'
shutil.rmtree(R,ignore_errors=True)
def put(p,b): os.makedirs(os.path.dirname(N+p),exist_ok=True); open(N+p,'wb').write(b); print(p,len(b))
def rd(p): return open(p,'rb').read()
new=lambda p: (_ for _ in ()).throw(AssertionError('this game already has '+p)) if get('retail','natives/stm/'+p.lower()) else p
W='Art/VFX/EffectEditor/Weapon/it00/'; E='.efx.5571972'
# played by the animations themselves through the weapon's effect list
put('Art/VFX/EffectProvider/Weapon/it00/epvr_it00.pfb.18',rd('out/vfx/epvr_it00_new.pfb.18'))
for n in('510','520','530','540','550','551'): put(new(W+'11_it00_%s%s'%(n,E)),rd('out/vfx/beta/11_it00_%s.efx'%n))
put(new('Art/VFX/EffectEditor/Player/pl_cm/pl_ground/11_pl_thump_002'+E),rd('out/vfx/beta/11_pl_thump_002.efx'))
for n in('001','002','010'): put(new('Art/VFX/EffectEditor/Player/pl_cm/pl_gauntlet/11_pl_gauntlet_%s%s'%(n,E)),rd('out/vfx/beta/11_pl_gauntlet_%s.efx'%n))
# played by the script: the flame while the boost is on, the level 4 outline
put('gs_bracr/vfx/11_it00_500'+E,rd('out/vfx/beta/11_it00_500.efx'))
put('gs_bracr/vfx/11_pl_gauntlet_000'+E,rd('out/vfx/11_pl_gauntlet_000_arm.efx'))        # fix_boost_glow.py
m='Art/VFX/Mesh/Common/PrimitiveMaterial/solidexp/11_solidexp_hahen_00_E.mdf2.45'; b=get('beta','natives/stm/'+m.lower()); r=get('retail','natives/stm/art/vfx/mesh/common/primitivematerial/solidexp/11_solidexp_hahen_00.mdf2.45'); assert b[:8]==r[:8],(b[:8],r[:8]); put(m,b)
B='GameDesign/Player/ActionData/'
for p in('Wp00/Camera/AttachParam/Wp00CameraAttachParam.user.3','Wp00/Camera/Shake/Wp00_CSk.user.3','Common/PadVibration/PlCommon_PadVibration.user.3'): put(B+p,get('beta',('natives/stm/'+B+p).lower()))
# action guide: the Surge mod's files with this mod's rows added (build_guide_boost.py), usable with and without that mod
for p in('Common/Player/ActionGuide/ActionGuideData_Wp00.user.3','Common/Player/ActionGuide/ActionGuideData_Wp00Name.user.3','Text/Excel_Action/ActionGuideDataNameText_Wp00.msg.23'): put('GameDesign/'+p,rd('out/guide/'+p))
# the Boost icon in those names (build_icon.py)
for p in glob.glob('out/icon/pkg/**/*.*',recursive=True):
    if os.path.isfile(p): put(p.replace('\\','/')[len('out/icon/pkg/'):],rd(p))
# boost gauge: the beta's screen element converted by guiport, and the beta's textures and material for it
put(new('GUI/ui020000/ui025000/ui025000.gui.850041'),rd('out/ui/own/ui025000.gui.850041'))
for p in glob.glob('out/ui/new/natives/STM/**/*.*',recursive=True):
    if os.path.isfile(p): put(new(p.replace('\\','/')[len('out/ui/new/natives/STM/'):]),rd(p))
for n in('list.992','bank.4'): put('gs_bracr/motion/gs_bracr_v15.mot'+n,rd('out/bracer/gs_bracr_v15.mot'+n))
os.makedirs(R+'reframework/autorun',exist_ok=True); shutil.copy('out/bracer/gs_bracer.lua',R+'reframework/autorun/gs_bracer.lua')
open(R+'modinfo.ini','w',encoding='utf-8',newline='\r\n').write('''[Mod Info]
name=Great Sword Boost
version=1.0
description=Adds boosted moves, a fourth charge level and the boost gauge to the great sword. L3 + R3 = boost on, or a new full boost while one runs. RB + Y + B = Boosted Leaping Slash. Boosted: Offset Rising Slash, its follow-up, Offset Return Stroke, True Charged Slash: Destruction. Replaces "Boost Bracer Moves" (do not install both). Works with Surge Slash Combo v101 or later, or without it. Replaces nine game data files (great sword effect list, camera attach, camera shake, controller vibration, three action guide files, two icon font files) with versions that keep all original entries; the action guide files also hold every entry of Surge Slash Combo, so if Fluffy asks, let this mod win. Single player. Controller only. Requires REFramework. Restart the game after installing.
author=cerroverb
category=Gameplay
''')
