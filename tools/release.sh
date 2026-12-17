# one command for a finished build: script, tests, package, Fluffy folder, game, repo copies. Stops at the first failure.
set -e
export PYTHONIOENCODING=utf-8
python out/bracer/join.py
for t in dry dry_both; do r=$(python out/bracer/$t.py | tail -1); echo "$t: $r"; [ "$r" = "FAILS 0" ]; done
python build_pkg.py >/dev/null; python build_snd.py >/dev/null
# every own file the script names must be in the package
for f in $(grep -oE '"gs_bracr/(motion|sound)/[a-z0-9_]+\.(motbank|user)"' out/bracer/gs_bracer.lua | tr -d '"'); do ls out/pkg/natives/STM/$f.* >/dev/null; done
M="$(python paths.py MODS | tr -d '\r')Great Sword Boost"; rm -rf "$M/natives" "$M/reframework"; cp -r out/pkg/. "$M/"; diff -r out/pkg "$M"
R=$(python paths.py REPO | tr -d '\r'); mkdir -p "$R/builds/bracer/$1"; rm -rf "$R/builds/bracer/$1"/*; cp -r out/pkg/. "$R/builds/bracer/$1/"
cp out/bracer/gs_bracer.lua out/bracer/{part_a.lua,guide_part.lua,gauge_part.lua,online_part.lua,menu_part.lua,join.py,dry.py,dry.lua,dry_both.py,dry_both.lua,port15.txt,build_port15.sh} *.sh conv_pfb.py pfbx.py usr.py ver_pfb.py build_pkg.py build_snd.py build_guide_boost.py build_icon.py guide_beta.py fix_boost_glow.py install.py paths.py paths.json requirements.txt pk.py tdb.py mct.py "$R/bracer/"; mkdir -p "$R/guiport"; cp src/guiport/{Program.cs,guiport.csproj} "$R/guiport/"
python install.py
