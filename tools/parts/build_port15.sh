# Boost Bracer bank v15, straight port: the beta's wpEX00_00 animations with the beta's own event tracks on the retail skeleton.
# Run from the work folder root. E = beta wpEX list relabelled as .992, B = beta wp00_00 likewise, W = retail wp00_00.
# add=  properties the retail action behind the move needs (donor frame > beta frame); edit= level filters (see port.txt / NOTES)
X=src/motport/bin/Release/net8.0/motport.exe
E=out/beta/ex_as992.motlist.992
W=out/wilds/natives/stm/motion/player/weapon/wp00/wp00_00/wp00_00.motlist.992
B=out/beta/beta_as992.motlist.992
OUT=out/bracer/gs_bracr_v15.motlist.992
P=_BOOST_ACTION2_PARRY_ATTACK
export CLIPNAMES=names_all.txt
PORT=out/bracer/port15.txt BASE="$B" EXTRA=out/beta/gesture_as992.motlist.992 SAMERIG=1 NAMEPFX=gs_bracer $X bank "$E" "$W" "$OUT" gs_bracr_v15 \
 "_040=_214>_300!;drop=_ActionTrg1,_ActionFlag3" "_045=_302>_301!" "_044=_302>_302!" \
 "_080=_326>_304!;add=HunterBasic._ActionFlag3@100>145" "_078=_302>_305!" "_076_Loop=_302>_308!" \
 "_075=_248>_309!;add=HunterBasic._ActionPhase@70>63,351>326;add=HunterBasic._ActionTrg1@172>131;edit=set4007:0/0/0/0,set4054:0/0/0/0,set4098:x,set4099:x,set4100:x,set4101:x,set4102:x,set4103:x,set4104:x,set4105:x,cam7:x,cam24:0/0/0/0,fx10-13:0/32/0/0" \
 "_050=_476>_310!;drop=_ActionTrg3" "_056=_476>_311!;drop=_ActionTrg3" \
 "_053=_483>_312!;add=HunterBasic._ActionPhase@33>87,248>318;drop=_ActionFlag1;edit=set4060:x,set4111:x,set4115:x,set4119:x" \
 "_013=_482>_313!" "_087=_482>_323!" "_081=_302>_324!;drop=_ActionFlag1" "_082=_302>_325!;drop=_ActionFlag1" "_083=_302>_326!;drop=_ActionFlag1" "_086=_302>_327!" "_015=_302>_328!" "wp00_00_218=_218>_329!" "_017=_482>_330!" \
 "_054=_474>_314!;ren=$P>_PARRY_SLASH;add=Wp00Cancel._PARRY_SLASH_FORWARD@30>27,44>37;add=HunterBasic._ActionFlag3@44>44" \
 "_055_Loop=_475_Loop>_315!;ren=$P>_PARRY_SLASH;add=Wp00Cancel._PARRY_SLASH_FORWARD@0>0;add=HunterBasic._ActionFlag1@0>0" \
 "_057=_487>_316!;ren=$P>_PARRY_SLASH;add=Wp00Cancel._PARRY_SLASH_FORWARD@0>0;add=HunterBasic._ActionFlag1@0>0" \
 "_085=_302>_317!;drop=_ActionFlag1,_ActionPhase" "_020=_302>_321!;drop=_ActionFlag1,_ActionPhase" "_021=_302>_322!;drop=_ActionFlag1,_ActionPhase" "_016=_218>_318!" \
 "_000=_474>_331!;ren=_MOVE_PARRY_SLASH>_PARRY_SLASH;drop=_ActionFlag1,_ActionPhase;add=Wp00Cancel._PARRY_SLASH_FORWARD@30>50,44>198" "_003=_474>_332!;ren=_MOVE_PARRY_SLASH>_PARRY_SLASH;drop=_ActionFlag1,_ActionPhase;add=Wp00Cancel._PARRY_SLASH_FORWARD@30>30,44>122" "_004=_474>_333!;ren=_MOVE_PARRY_SLASH>_PARRY_SLASH;drop=_ActionFlag1,_ActionPhase;add=Wp00Cancel._PARRY_SLASH_FORWARD@30>0,44>82" \
 "_030=_000_Loop>_319!;drop=_ActionTrg1,_ActionPhase" "_032=_000_Loop>_320!;drop=_ActionTrg1,_ActionPhase" \
 "_060=_120>_334!" "_062=_122>_363!" "_061_Loop=_121_Loop>_335!" "_034=_000_Loop>_336!;drop=_ActionPhase" \
 "_030=_000_Loop>_337!;upper" "_032=_000_Loop>_338!;upper" "_034=_000_Loop>_339!;upper" "plcEX_Gesture_013=_000_Loop>_340!;upper" "plcEX_Gesture_007=_000_Loop>_341!;upper" \
 "_014=_216>_342!" "_077=_302>_343!;drop=_ActionFlag1" "_084=_302>_344!;drop=_ActionFlag1" \
 "_010=_302>_345!" "_011=_216>_346!" "wp00_00_129=_129>_347!" "wp00_00_131=_131>_348!" "wp00_00_137=_137>_350!" "wp00_00_373=_373>_352!" "wp00_00_660=_660>_354!"
# Boost Driver's ground effect: list entry 301 (= 300 with the beta's size for this move) instead of 300; it is the first of the two names in the file
python - "$OUT" <<'P'
import sys
p=sys.argv[1]; b=open(p,'rb').read(); x='2-300'.encode('utf-16le')+b'\0\0'; assert b.count(x)==2,b.count(x); i=b.index(x); open(p,'wb').write(b[:i]+'2-301'.encode('utf-16le')+b[i+10:])
P
