using ReeLib.Clip;
using System.Numerics;
using System.Text.Json;
using ReeLib;
using ReeLib.Mot;
using ReeLib.Motlist;
using ReeLib.Bhvt;

public static class P {

    // Converts Rise motion S onto Wilds donor W in place. mapSpec = "d:s,d:s" (donor frame -> source frame) or null; native = play 1x and move donor keys.
    public static string Convert(MotFile S,Rig rs,Rig rd,MotFile W,string mapSpec,bool native,int dodge,int walkAt=0,bool nohit=false,int hitset=-1,int hitoff=0,string fx=null,string snd=null,double aim=-1,string aimkeys=null,string fxid=null,string sndid=null,float speed=1f){
        int sfr=(int)S.Header.frameCount; int old=(int)W.Header.frameCount; int frames=mapSpec!=null?old:sfr; Func<float,float> mapf=null; Func<int,float> map=null;
        if(mapSpec!=null){ var pts=mapSpec.Split(',').Select(x=>x.Split(':')).Select(x=>(d:float.Parse(x[0]),s:float.Parse(x[1]))).ToList();
            mapf=f=>{ float r; if(f>=pts[^1].d) r=pts[^1].s+(f-pts[^1].d); else if(f<=pts[0].d) r=pts[0].s; else { int k=0; while(pts[k+1].d<f) k++; r=pts[k].s+(pts[k+1].s-pts[k].s)*(f-pts[k].d)/(pts[k+1].d-pts[k].d); } return MathF.Min(r,sfr-1); };
            map=f=>mapf(f); }
        int ns=0, nk=0, nd=0, nw=0;
        Func<float,float> g=null;
        if(native && mapf!=null){ float s0=mapf(0); frames=(int)((sfr-(int)s0)/speed); map=f=>MathF.Min(s0+f*speed,sfr-1); int fr2=frames; g=f=>MathF.Round(MathF.Max(0,MathF.Min((mapf(f)-s0)/speed,fr2-1))); }
        else if(mapSpec==null){ int fr2=frames; g=f=>MathF.Min(f,fr2-1); }   // links: clamp donor keys into the new length
        if(g!=null){
            var seenT=new HashSet<object>(); void doTrack(ClipTrack t){ if(!seenT.Add(t)) return; t.startFrame=g(t.startFrame); t.endFrame=g(t.endFrame); foreach(var ct in t.ChildTracks) doTrack(ct); }
            foreach(var c in W.Clips){ var e=c.ClipEntry; foreach(var t in e.Tracks) doTrack(t); var seenK=new HashSet<object>();
                foreach(var pr in e.Properties){ pr.Info.startFrame=g(pr.Info.startFrame); pr.Info.endFrame=g(pr.Info.endFrame);
                    foreach(var lst in new[]{pr.Keys,pr.ExtraKeys}) if(lst!=null) foreach(var k in lst) if(seenK.Add(k)){ k.frame=g(k.frame); nk++; } }
                e.FrameCount=g(e.FrameCount); } }
        int nh=0; if(nohit){ void off(ClipTrack t){ if(t.Name.Contains("AttackCollision")) foreach(var pr in t.Properties) if(pr.Info.FunctionName=="_On" && pr.Keys!=null) foreach(var k in pr.Keys) if(k is BoolKey q){ q.uknByte=(byte)(q.uknByte&0xFE); nh++; } foreach(var ct in t.ChildTracks) off(ct); } foreach(var cl in W.Clips) foreach(var t in cl.ClipEntry.Tracks) off(t); }
        if(hitset>=0){ int ti=0; var seenT=new HashSet<ClipTrack>(); void fix(ClipTrack t){ if(t.Name.Contains("AttackCollision") && seenT.Add(t)){ foreach(var pr in t.Properties) if(pr.Keys!=null) foreach(var k in pr.Keys){
                    if(ti>0 && pr.Info.FunctionName=="_On" && k is BoolKey b){ b.uknByte=(byte)(b.uknByte&0xFE); nh++; }
                    if(ti==0 && pr.Info.FunctionName=="_RequestSetID" && k is NoHermiteKey q && q.Value is uint){ q.Value=(uint)hitset; nh++; }
                    if(ti==0 && pr.Info.FunctionName=="_HitIDGroup" && k is NoHermiteKey g && g.Value is string){ g.Value="NONE"; nh++; } }
                ti++; } foreach(var ct in t.ChildTracks) fix(ct); } foreach(var cl in W.Clips) foreach(var t in cl.ClipEntry.Tracks) fix(t); }
        if(hitoff>0){ int ti=0; void off(ClipTrack t){ if(t.Name.Contains("AttackCollision")){ if(ti<hitoff) foreach(var pr in t.Properties) if(pr.Keys!=null && pr.Info.FunctionName=="_On") foreach(var k in pr.Keys) if(k is BoolKey b){ b.uknByte=(byte)(b.uknByte&0xFE); nh++; }
                ti++; } foreach(var ct in t.ChildTracks) off(ct); } foreach(var cl in W.Clips) foreach(var t in cl.ClipEntry.Tracks) off(t); }
        if(fxid!=null||sndid!=null){
            // swap one of the donor's effect / sound ids for another of the game's ids: fxid=OLD>NEW,...  sndid=OLD>NEW,...
            var fm=(fxid??"").Split(',',StringSplitOptions.RemoveEmptyEntries).Select(x=>x.Split('>')).ToDictionary(x=>x[0],x=>x[1]);
            var sm=(sndid??"").Split(',',StringSplitOptions.RemoveEmptyEntries).Select(x=>x.Split('>')).ToDictionary(x=>x[0],x=>uint.Parse(x[1]));
            var seenI=new HashSet<ClipTrack>(); int ren=0;
            void rn(ClipTrack t){ if(seenI.Add(t)) foreach(var pr in t.Properties){ if(pr.Keys==null) continue;
                    if(pr.Info.FunctionName=="EffectId") foreach(var k in pr.Keys) if(k is NoHermiteKey q && q.Value is string es && fm.TryGetValue(es,out var ne)){ q.Value=ne; ren++; }
                    if(pr.Info.FunctionName=="TriggerId") foreach(var k in pr.Keys) if(k is NoHermiteKey q2 && q2.Value is uint u && sm.TryGetValue(u.ToString(),out var nu)){ q2.Value=nu; ren++; } }
                foreach(var ct in t.ChildTracks) rn(ct); }
            foreach(var cl in W.Clips) foreach(var t in cl.ClipEntry.Tracks) rn(t);
            nh+=ren*1000000; }
        if(fx!=null||snd!=null){
            // retime the donor's own terrain effects / sounds: fx=EffectId@a-b,...  snd=TriggerId@f,...
            var fxm=(fx??"").Split(',',StringSplitOptions.RemoveEmptyEntries).Select(x=>x.Split('@')).ToDictionary(x=>x[0],x=>(float.Parse(x[1].Split('-')[0]),float.Parse(x[1].Split('-')[1])));
            var sdm=(snd??"").Split(',',StringSplitOptions.RemoveEmptyEntries).Select(x=>x.Split('@')).ToDictionary(x=>x[0],x=>float.Parse(x[1]));
            int moved=0;
            void re(ClipTrack t){
                var idp=t.Properties.FirstOrDefault(pr=>pr.Info.FunctionName=="EffectId"&&pr.Keys!=null&&pr.Keys.Count>0);
                if(idp!=null && idp.Keys[0] is NoHermiteKey ek && ek.Value is string es && fxm.TryGetValue(es,out var win)){
                    float o0=idp.Info.startFrame,o1=idp.Info.endFrame; if(!(o0==win.Item1&&o1==win.Item2)){
                    foreach(var pr in t.Properties){ float p0=pr.Info.startFrame,p1=pr.Info.endFrame;
                        float map(float f)=> o1>o0 ? win.Item1+(f-o0)*(win.Item2-win.Item1)/(o1-o0) : win.Item1;
                        if(pr.Keys!=null) foreach(var k in pr.Keys) k.frame=(float)Math.Round(Math.Clamp(map(k.frame),win.Item1,win.Item2));
                        pr.Info.startFrame=(float)Math.Round(Math.Clamp(map(p0),win.Item1,win.Item2)); pr.Info.endFrame=(float)Math.Round(Math.Clamp(map(p1),win.Item1,win.Item2)); }
                    moved++; } }
                var tp=t.Properties.FirstOrDefault(pr=>pr.Info.FunctionName=="TriggerId"&&pr.Keys!=null&&pr.Keys.Count>0);
                if(tp!=null && tp.Keys[0] is NoHermiteKey tk && sdm.TryGetValue(tk.Value?.ToString()??"",out var sf)){
                    foreach(var pr in t.Properties) if(pr.Info.FunctionName=="Trigger"){ float len=pr.Info.endFrame-pr.Info.startFrame; if(pr.Info.startFrame!=sf){ pr.Info.startFrame=sf; pr.Info.endFrame=sf+len; if(pr.Keys!=null) foreach(var k in pr.Keys) k.frame=sf; moved++; } } }
                foreach(var ct in t.ChildTracks) re(ct); }
            foreach(var cl in W.Clips) foreach(var t in cl.ClipEntry.Tracks) re(t);
            nh+=moved*1000;
        }
        if(aim>=0){ void am(ClipTrack t){ foreach(var pr in t.Properties) if(pr.Info.FunctionName=="_AimTurnRate"&&pr.Keys!=null) foreach(var k in pr.Keys) if(k.frame==0 && k is NoHermiteKey q && q.Value is double){ q.Value=aim; nh++; } foreach(var ct in t.ChildTracks) am(ct); } foreach(var cl in W.Clips) foreach(var t in cl.ClipEntry.Tracks) am(t); }
        if(aimkeys!=null){ var want=aimkeys.Split(',').Select(x=>x.Split(':')).Select(x=>(float.Parse(x[0]),double.Parse(x[1]))).ToList(); int done=0;
            var mc=typeof(object).GetMethod("MemberwiseClone",System.Reflection.BindingFlags.Instance|System.Reflection.BindingFlags.NonPublic);
            void ak(ClipTrack t){ foreach(var pr in t.Properties) if(pr.Info.FunctionName=="_AimTurnRate"&&pr.Keys!=null&&pr.Keys.Count>0&&pr.Keys[0] is NoHermiteKey){
                    var proto=pr.Keys[0]; while(pr.Keys.Count>want.Count) pr.Keys.RemoveAt(pr.Keys.Count-1); while(pr.Keys.Count<want.Count) pr.Keys.Add((dynamic)mc.Invoke(proto,null));
                    for(int i=0;i<want.Count;i++){ pr.Keys[i].frame=want[i].Item1; ((NoHermiteKey)pr.Keys[i]).Value=want[i].Item2; }
                    pr.Info.startFrame=Math.Min(pr.Info.startFrame,want[0].Item1); done++; }
                foreach(var ct in t.ChildTracks) ak(ct); }
            foreach(var cl in W.Clips) foreach(var t in cl.ClipEntry.Tracks) ak(t); nh+=done*100000; }
        RT.Flips.Clear();
        if(Environment.GetEnvironmentVariable("SAMERIG")=="1"){   // source already uses the target skeleton: copy local poses bone by bone (by name), no retarget
            int nS=rs.bones.Count, nD=rd.bones.Count; var slt=new Vector3[nS]; var slq=new Quaternion[nS]; var LT=new Vector3[frames][]; var LQ=new Quaternion[frames][];
            for(int f=0;f<frames;f++){ float sf=map!=null?map(f):f; LocalPose(S,rs.bones,sf,slt,slq); LT[f]=new Vector3[nD]; LQ[f]=new Quaternion[nD];
                for(int i=0;i<nD;i++){ if(rs.idx.TryGetValue(rd.bones[i].boneName,out int j)){ LT[f][i]=slt[j]; LQ[f][i]=slq[j]; } else { LT[f][i]=rd.refT[i]; LQ[f][i]=rd.refQ[i]; } } }
            RT.Apply(W,rd,LT,LQ,frames);
        } else { var r=RT.Run(S,rs,rd,W,true,frames,map); RT.Apply(W,rd,r.lt,r.lq,frames); } string flipMsg=string.Join(" ",RT.Flips.Where(x=>x.Contains("Wep")||x.Contains("Arm")||x.Contains("Hand")).Take(8))+" total "+RT.Flips.Count;
        foreach(var c in W.Clips) foreach(var pr in c.ClipEntry.Properties){
            if(pr.Info.FunctionName=="_Scale" && pr.Keys!=null) foreach(var k in pr.Keys) if(k is NoHermiteKey q1 && q1.Value is double){ q1.Value=1.0; ns++; } else if(k is NoHermiteKey q2 && q2.Value is float){ q2.Value=1f; ns++; }
            if(walkAt>0 && (pr.Info.FunctionName=="_ATTACK_TO_WALK"||pr.Info.FunctionName=="_Move") && pr.Keys!=null && pr.Keys.Count>0){ float d=MathF.Min(walkAt,pr.Info.endFrame); pr.Info.startFrame=d; foreach(var k in pr.Keys) if(k.frame<d) k.frame=d; nw++; }
            if(dodge>0 && (pr.Info.FunctionName=="_Dodge"||pr.Info.FunctionName=="_PreDodge") && pr.Keys!=null && pr.Keys.Count>0){ float d=pr.Info.FunctionName=="_Dodge"?dodge:Math.Max(0,dodge-12); d=MathF.Min(d,pr.Info.endFrame); pr.Info.startFrame=d; pr.Keys[0].frame=d; for(int i=1;i<pr.Keys.Count;i++) if(pr.Keys[i].frame<d) pr.Keys[i].frame=d; nd++; } }
        return $"{S.Header.motName} ({sfr}f) -> {W.Header.motName} ({old}f -> {frames}f) {(native?"native":mapSpec!=null?"warped":"plain")} keys {nk} speed {ns} dodge {nd} walk {nw} hitkeys-off {nh} flips[{flipMsg}]";
    }
    // Rise: 3rd _IkBlendRate track = 1 while the sword is carried by the LEFT hand bone (right hand is IK'd onto it), 0 while carried by the right.
    public static Func<float,float> SwordSide(MotFile S){
        var tracks=new List<List<(float f,float v)>>();
        foreach(var c in S.Clips) foreach(var pr in c.ClipEntry.Properties) if(pr.Info.FunctionName=="_IkBlendRate" && pr.Keys!=null){
            var l=new List<(float,float)>(); foreach(var k in pr.Keys) if(k is NoHermiteKey q){ float v=q.Value is double d?(float)d:q.Value is float fl?fl:0f; l.Add((k.frame,v)); } tracks.Add(l); }
        if(tracks.Count<3 || tracks[2].Count==0) return null; var t=tracks[2].OrderBy(x=>x.f).ToList();
        return f=>{ if(f<=t[0].f) return t[0].v; if(f>=t[^1].f) return t[^1].v; int i=0; while(t[i+1].f<f) i++; float span=t[i+1].f-t[i].f; return span<=0?t[i+1].v:t[i].v+(t[i+1].v-t[i].v)*(f-t[i].f)/span; };
    }
    // Straight port: the source motion's own event tracks (clip version 95) in the target's clip format (85), frame for frame.
    // allow = "track<TAB>property" names the target game uses; sets = hit set ids; dropFx / dropSnd = ids the target does not have;
    // ren = property renames; adds = "Track.prop@donorFrame>frame,..." properties taken over from the donor D
    // newfx: effect tracks for events whose own track type the target game does not have (the beta's bracer effects), written as the game's ordinary
    // VFXRangeTrack. The form (properties, key kinds) is copied from an existing "EffectId only" range track of the same source list.
    static T Copy<T>(T o) where T:class => (T)typeof(object).GetMethod("MemberwiseClone",System.Reflection.BindingFlags.Instance|System.Reflection.BindingFlags.NonPublic).Invoke(o,null);
    static ClipTrack fxForm; static TracksData fxData;
    static void AddFx(MotFile S,string spec){ var c=S.Clips.Single(x=>x.category==2); var E=c.ClipEntry;
        foreach(var one in spec.Split(',')){ var q=one.Split('@'); var ab=q[1].Split('-').Select(float.Parse).ToArray(); int L=(int)(ab[1]-ab[0])+1;
            var t=Copy(fxForm); var pl=t.GetType().GetProperty("Properties"); var ps=new List<Property>();
            foreach(var p0 in fxForm.Properties){ var p=Copy(p0); var info=Copy(p0.Info); typeof(Property).GetField("<Info>k__BackingField",System.Reflection.BindingFlags.Instance|System.Reflection.BindingFlags.NonPublic).SetValue(p,info);
                info.startFrame=ab[0]; info.endFrame=ab[1]; var k=Copy(p0.Keys.Single()); k.frame=ab[0];
                if(k is BoolKey b){ int raw=(L<<2)|((int)b.flags&3); b.flags=(KeyBase.KeyFlags)(raw&255); b.value=(short)(raw>>8); }
                else if(k is NoHermiteKey n){ int raw=(L<<1)|((int)n.flags&1); n.flags=(KeyBase.KeyFlags)(raw&255); n.unknown=(uint)(raw>>8); if(info.FunctionName=="EffectId") n.Value=q[0]; }
                p.Keys=new List<KeyBase>{k}; ps.Add(p); }
            foreach(var f in t.GetType().GetFields(System.Reflection.BindingFlags.Instance|System.Reflection.BindingFlags.NonPublic|System.Reflection.BindingFlags.Public)) if(f.FieldType==typeof(List<Property>)) f.SetValue(t,ps); else if(f.FieldType==typeof(List<ClipTrack>)) f.SetValue(t,new List<ClipTrack>());
            if(!ReferenceEquals(t.Properties,ps)) throw new Exception("track copy"); E.FrameCount=Math.Max(E.FrameCount,ab[1]); E.Tracks.Add(t); c.TrackData.Insert(Math.Min(E.Tracks.Count-2,c.TrackData.Count),Copy(fxData)); } }
    // newsnd: the same for sounds that the beta starts from those effects, written as the game's ordinary SoundTriggerTracksApp: trigger@frame,...
    static ClipTrack sndForm; static TracksData sndData;
    static bool IsSndForm(ClipTrack t)=> t.Name.EndsWith(".SoundTriggerTracksApp") && t.Properties.Count==2 && t.Properties.All(p=>p.Keys?.Count>0)
        && t.Properties.Single(p=>p.Info.FunctionName=="TriggerId").Keys.Count==2 && t.Properties.Single(p=>p.Info.FunctionName=="Trigger").Keys.Count==1;
    static void FindSndForm(string motlist){
        foreach(var c in Load(motlist).MotFiles.OfType<MotFile>().SelectMany(m=>m.Clips).Where(c=>c.category==1)){
            int ix=c.ClipEntry.Tracks.FindIndex(t=>t.Name.EndsWith(".SoundTriggerTracksApp")&&IsSndForm(t)); if(ix<1||ix-1>=c.TrackData.Count) continue;
            sndForm=c.ClipEntry.Tracks[ix]; sndData=c.TrackData[ix-1]; return; }
        throw new Exception("no sound track to copy the form from"); }
    static void AddSnd(MotFile S,string spec){ const System.Reflection.BindingFlags Any=System.Reflection.BindingFlags.Instance|System.Reflection.BindingFlags.NonPublic|System.Reflection.BindingFlags.Public;
        var c=S.Clips.Single(x=>x.category==1); var E=c.ClipEntry;
        foreach(var one in spec.Split(',')){ var q=one.Split('@'); uint trigger=uint.Parse(q[0]); float at=float.Parse(q[1]); E.FrameCount=Math.Max(E.FrameCount,at);
            var t=Copy(sndForm); var ps=new List<Property>();
            foreach(var p0 in sndForm.Properties){ var p=Copy(p0); var info=Copy(p0.Info); typeof(Property).GetField("<Info>k__BackingField",Any).SetValue(p,info); var keys=p0.Keys.Select(Copy).ToList();
                if(info.FunctionName=="Trigger"){ info.startFrame=info.endFrame=at; keys[0].frame=at; }
                else { info.startFrame=0; info.endFrame=E.FrameCount; keys[0].frame=0; keys[1].frame=E.FrameCount; foreach(var k in keys.Cast<NoHermiteKey>()) k.Value=trigger; }
                p.Keys=keys; ps.Add(p); }
            foreach(var f in t.GetType().GetFields(Any)) if(f.FieldType==typeof(List<Property>)) f.SetValue(t,ps); else if(f.FieldType==typeof(List<ClipTrack>)) f.SetValue(t,new List<ClipTrack>());
            if(!ReferenceEquals(t.Properties,ps)) throw new Exception("track copy"); E.Tracks.Add(t); c.TrackData.Insert(Math.Min(E.Tracks.Count-2,c.TrackData.Count),Copy(sndData)); } }
    static string PortClips(MotFile S,MotFile D,HashSet<string> allow,Dictionary<uint,uint> sets,HashSet<string> dropFx,HashSet<uint> dropSnd,List<(string a,string b)> ren,List<string> adds,HashSet<string> dropProp,List<string> edits){
        var log=new List<string>(); int kept=0, fixedLen=0; const ClipVersion V=ClipVersion.MHWilds; var old=D.Clips.ToList();
        static int Len(KeyBase k)=> k switch{ BoolKey b=>(((int)b.flags)|((ushort)b.value<<8))>>2, NoHermiteKey q=>(((int)q.flags)|((int)q.unknown<<8))>>1, _=>1 };
        static IEnumerable<Property> Flat(IEnumerable<Property> l){ foreach(var p in l){ yield return p; if(p.ChildProperties!=null) foreach(var c in Flat(p.ChildProperties)) yield return c; } }
        D.Clips.Clear(); var ed=edits.Select(x=>x.Split(':')).ToDictionary(x=>x[0],x=>x[1]); var edUsed=new HashSet<string>();
        foreach(var c in S.Clips){ var E=c.ClipEntry; if(E.Tracks.Count==0){ D.Clips.Add(c); continue; } var root=E.Tracks[0]; var src=E.Tracks.Skip(1).ToList(); var td=c.TrackData.ToList(); var ntr=new List<ClipTrack>(); var ntd=new List<TracksData>(); var remap=new Dictionary<int,int>();
            for(int i=0;i<src.Count;i++){ var t=src[i]; string why=null; string sn=t.Name.Split('.')[^1];
                var fx=t.Properties.FirstOrDefault(x=>x.Info.FunctionName=="EffectId"); if(fx!=null && fx.Keys.OfType<NoHermiteKey>().All(k=>k.Value is string es && dropFx.Contains(es))) why="effect "+((NoHermiteKey)fx.Keys[0]).Value;
                else if(fx!=null) foreach(var k in fx.Keys.OfType<NoHermiteKey>()) if(k.Value is string es2 && dropFx.Contains(es2)) throw new Exception("mixed effect track "+es2);
                var sd=t.Properties.FirstOrDefault(x=>x.Info.FunctionName=="TriggerId"); if(sd!=null && sd.Keys.OfType<NoHermiteKey>().All(k=>k.Value is uint u && dropSnd.Contains(u))) why="sound "+((NoHermiteKey)sd.Keys[0]).Value;
                // edit "key:x" leaves a track out, "key:filter0/filter1/invalid0/invalid1" changes its level filter; key = set<hit set> | cam<filter0> | fx<effect>
                var rq=t.Properties.FirstOrDefault(x=>x.Info.FunctionName=="_RequestSetID"); string ek=rq!=null?"set"+((NoHermiteKey)rq.Keys[0]).Value : fx!=null?"fx"+((NoHermiteKey)fx.Keys[0]).Value : t.Name.EndsWith(".PlayerCamera")&&i<td.Count?"cam"+td[i].filter0 : null;
                if(ek!=null && ed.TryGetValue(ek,out var ev)){ edUsed.Add(ek); if(ev=="x") why="edit "+ek; else { var y=ev.Split('/').Select(uint.Parse).ToArray(); td[i].filter0=y[0]; td[i].filter1=y[1]; td[i].invalidFilter0=y[2]; td[i].invalidFilter1=y[3]; log.Add("~"+ek+"="+ev); } }
                if(why==null && !allow.Any(a=>a.StartsWith(t.Name+"\t"))) why="track";
                if(why!=null){ log.Add($"-{sn}:{why}@{(fx??sd)?.Info.startFrame}"); continue; }
                foreach(var pr in t.Properties) foreach(var (a,b) in ren) if(pr.Info.FunctionName==a){ if(b.Contains('+')){ } else { pr.Info.FunctionName=b; pr.Info.wildsNameHash=ReeLib.Common.MurMur3HashUtils.GetAsciiHash(b); log.Add($"{a}->{b}"); } }
                t.Properties.RemoveAll(pr=>{ bool no=dropProp.Contains(pr.Info.FunctionName)||!allow.Contains(t.Name+"\t"+pr.Info.FunctionName); if(no) log.Add($"-{sn}.{pr.Info.FunctionName}"); return no; });
                if(t.Properties.Count==0){ log.Add("-"+sn+":empty"); continue; }
                // key lengths: compact keys do not store them; every key of a ranged track carries the length of the range it starts in
                var lead=t.Properties.FirstOrDefault(x=>x.Info.FunctionName=="_IsInRange")??t.Properties.FirstOrDefault(x=>x.Info.FunctionName=="EffectId")??t.Properties.FirstOrDefault(x=>x.Info.FunctionName=="ExID"); var ll=new Dictionary<float,int>(); if(lead!=null) foreach(var k in lead.Keys) ll[k.frame]=Len(k);
                foreach(var pr in Flat(t.Properties)){ pr.Info.Version=V; pr.Info.flags=0; if(pr.ExtraKeys!=null&&pr.ExtraKeys.Count>0) throw new Exception("extra keys");
                    if(pr.Keys!=null) foreach(var k in pr.Keys){ k.Version=V; if(k is NormalKey) continue; if(k is NoHermiteKey q){ bool compact=pr.Info.DataType is PropertyType.F64 or PropertyType.S32 or PropertyType.U32; if(compact){ int L=1; if(lead!=null&&lead!=pr&&(lead.Info.FunctionName=="_IsInRange"||pr.Info.FunctionName=="DataContainerId")&&ll.TryGetValue(k.frame,out var x)) L=x; else if((int)q.flags>4||q.unknown!=0) L=Len(q); if(L!=Len(q)) fixedLen++; int raw=L*2; q.flags=(KeyBase.KeyFlags)(raw&255); q.unknown=(uint)(raw>>8); } } }
                    if(pr.Info.FunctionName=="_RequestSetID") foreach(var k in pr.Keys.OfType<NoHermiteKey>()){ uint o=(uint)k.Value; if(!sets.TryGetValue(o,out var n)) throw new Exception("no hit set for "+o); k.Value=n; } }
                t.Version=V; remap[i]=ntr.Count; ntr.Add(t); ntd.Add(i<td.Count?td[i]:new TracksData()); kept++; }
            foreach(var x in ntd) x.Version=V;
            root.Version=V; root.ChildTracks.Clear(); root.ChildTracks.AddRange(ntr); E.Tracks.Clear(); E.Tracks.Add(root); E.Tracks.AddRange(ntr); c.TrackData.Clear(); c.TrackData.AddRange(ntd);
            foreach(var l in new[]{E.ExtraPropertyData.Props1,E.ExtraPropertyData.Props2}){ l.RemoveAll(x=>!remap.ContainsKey(x.flags)); foreach(var x in l) x.flags=(short)remap[x.flags]; }
            E.ExtraPropertyData.Version=V; E.Version=V; D.Clips.Add(c); }
        // donor properties the carrier action of the target game needs
        foreach(var ad in adds){ var h=ad.Split('@'); var tn=h[0].Split('.'); var dt=old.SelectMany(c=>c.ClipEntry.Tracks).First(t=>t.Name.EndsWith("."+tn[0])&&t.Properties.Any(p=>p.Info.FunctionName==tn[1])); var pr=dt.Properties.First(p=>p.Info.FunctionName==tn[1]);
            var mc=D.Clips.First(c=>c.category==0).ClipEntry; var tt=mc.Tracks.FirstOrDefault(t=>t.Name==dt.Name)??throw new Exception("no track for "+ad); if(tt.Properties.Any(p=>p.Info.FunctionName==tn[1])) throw new Exception("already there "+ad);
            var fm=h[1].Split(',').Select(x=>x.Split('>').Select(float.Parse).ToArray()).ToDictionary(x=>x[0],x=>x[1]); foreach(var k in pr.Keys){ if(!fm.TryGetValue(k.frame,out var nf)) throw new Exception("unmapped donor key "+k.frame+" "+ad); k.frame=nf; }
            pr.Info.startFrame=pr.Keys[0].frame; pr.Info.endFrame=Math.Max(pr.Keys[^1].frame,fm.Values.Max()); tt.Properties.Add(pr); log.Add("+"+ad); }
        if(edUsed.Count!=ed.Count) throw new Exception("edit matched nothing: "+string.Join(" ",ed.Keys.Except(edUsed)));
        return $"tracks {kept} lengths {fixedLen} | "+string.Join(" ",log); }
    // joints a motion on an upper body layer must leave to the game
    static readonly HashSet<string> LowerBody=new(new[]{"root","COG","Ground_Angle","Camera","Hip","R_Eye","L_Eye"}.Concat(new[]{"Thigh","Knee","Shin","Foot","Instep","Toe","Leg_IK"}.SelectMany(j=>new[]{"L_"+j,"R_"+j})));
    static MotlistFile Load(string p){ var f=new MotlistFile(new FileHandler(p)); f.Read(); return f; }

    public static Vector3 SampleV(Track t,float f){ var k=t.frameIndexes; var v=t.translations; if(k==null||k.Length==0||v.Length==1) return v[0];
        int i=Array.BinarySearch(k,(int)MathF.Floor(f)); if(i<0) i=~i-1; if(i<0) return v[0]; if(i>=k.Length-1) return v[k.Length-1];
        float a=(f-k[i])/(k[i+1]-k[i]); return Vector3.Lerp(v[i],v[i+1],a); }
    public static Quaternion SampleQ(Track t,float f){ var k=t.frameIndexes; var v=t.rotations; if(k==null||k.Length==0||v.Length==1) return v[0];
        int i=Array.BinarySearch(k,(int)MathF.Floor(f)); if(i<0) i=~i-1; if(i<0) return v[0]; if(i>=k.Length-1) return v[k.Length-1];
        float a=(f-k[i])/(k[i+1]-k[i]); return Quaternion.Normalize(Quaternion.Slerp(v[i],v[i+1],a)); }
    // local pose for all bones at frame f
    public static void LocalPose(MotFile m,List<MotBone> bones,float f,Vector3[] lt,Quaternion[] lq){
        var byHash=new Dictionary<uint,BoneMotionClip>(); foreach(var c in m.BoneClips) byHash[c.ClipHeader.boneHash]=c;
        for(int i=0;i<bones.Count;i++){ var b=bones[i]; lt[i]=b.translation; lq[i]=b.quaternion;
            if(byHash.TryGetValue(b.boneHash,out var c)){ if(c.HasTranslation&&c.Translation.translations!=null) lt[i]=SampleV(c.Translation,f); if(c.HasRotation&&c.Rotation.rotations!=null) lq[i]=SampleQ(c.Rotation,f);} } }
    public static void World(List<MotBone> bones,Vector3[] lt,Quaternion[] lq,Vector3[] wt,Quaternion[] wq){
        var idx=new Dictionary<MotBone,int>(); for(int i=0;i<bones.Count;i++) idx[bones[i]]=i;
        var done=new bool[bones.Count];
        void go(int i){ if(done[i]) return; var b=bones[i]; if(b.Parent==null||!idx.ContainsKey(b.Parent)){ wt[i]=lt[i]; wq[i]=lq[i]; } else { int p=idx[b.Parent]; go(p); wq[i]=Quaternion.Normalize(wq[p]*lq[i]); wt[i]=wt[p]+Vector3.Transform(lt[i],wq[p]); } done[i]=true; }
        for(int i=0;i<bones.Count;i++) go(i); }
    static void Main(string[] a){
        if(a[0]=="dump"){
            var ml=Load(a[1]);
            Console.WriteLine($"{ml.Name} mots={ml.MotFiles.Count} motions={ml.Motions.Count}");
            var first=ml.MotFiles.OfType<MotFile>().First();
            var bones=first.Bones.Select(b=>new{ i=b.Index, n=b.boneName, p=b.Parent?.boneName, t=new[]{b.translation.X,b.translation.Y,b.translation.Z}, q=new[]{b.quaternion.X,b.quaternion.Y,b.quaternion.Z,b.quaternion.W}, h=b.boneHash}).ToList();
            var mots=ml.MotFiles.OfType<MotFile>().Select(m=>new{ n=m.Header.motName, frames=m.Header.frameCount, clips=m.BoneClips.Count, beh=m.Clips.Count, end=m.EndClips.Count, props=m.MotPropertyTracks.Count,
                bones=m.BoneClips.Select(c=>(c.ClipHeader.boneName??("#"+c.ClipHeader.boneHash))+":"+(c.HasTranslation?"T"+c.Translation.keyCount:"")+(c.HasRotation?"R"+c.Rotation.keyCount:"")+(c.HasScale?"S":"")).ToList()}).ToList();
            File.WriteAllText(a[2], JsonSerializer.Serialize(new{bones,mots}, new JsonSerializerOptions{WriteIndented=false}));
            Console.WriteLine($"bones={bones.Count} first={first.Header.motName} v={first.Header.version}");

        } else if(a[0]=="pose"){   // pose <motlist> <out.json> <step> name1 name2...
            var ml=Load(a[1]); var first=ml.MotFiles.OfType<MotFile>().First(); var bones=first.Bones; int step=int.Parse(a[3]);
            var res=new Dictionary<string,object>(); res["bones"]=bones.Select(b=>b.boneName).ToList(); res["parents"]=bones.Select(b=>b.Parent==null?-1:bones.IndexOf(b.Parent)).ToList();
            var motsOut=new Dictionary<string,object>();
            foreach(var nm in a.Skip(4)){ var m=ml.MotFiles.OfType<MotFile>().FirstOrDefault(x=>x.Header.motName.Contains(nm)); if(m==null){Console.WriteLine("missing "+nm);continue;}
                int n=bones.Count; var lt=new Vector3[n]; var lq=new Quaternion[n]; var wt=new Vector3[n]; var wq=new Quaternion[n]; var frames=new List<float[]>();
                for(float f=0;f<=m.Header.frameCount-1;f+=step){ LocalPose(m,bones,f,lt,lq); World(bones,lt,lq,wt,wq); var arr=new float[n*3]; for(int i=0;i<n;i++){arr[i*3]=wt[i].X;arr[i*3+1]=wt[i].Y;arr[i*3+2]=wt[i].Z;} frames.Add(arr);}
                motsOut[m.Header.motName]=frames; }
            res["mots"]=motsOut; File.WriteAllText(a[2],JsonSerializer.Serialize(res));

        } else if(a[0]=="rcol"){ Console.OutputEncoding=System.Text.Encoding.UTF8;
            var opt=new RszFileOption(a[2].Contains("rise")?GameName.mhrise:GameName.mhwilds, RszParser.GetInstance(a[2]));
            var f=new RcolFile(opt,new FileHandler(a[1])); f.Read();
            var want=a.Skip(3).Select(uint.Parse).ToHashSet();
            string DumpI(RszInstance inst,int depth=0){ if(inst==null) return "null"; var sb=new System.Text.StringBuilder(); sb.Append(inst.RszClass.name+"{");
                for(int i=0;i<inst.Fields.Length&&i<inst.Values.Length;i++){ var v=inst.Values[i]; string vs; if(v is RszInstance ri) vs=depth<2?DumpI(ri,depth+1):"..."; else if(v is System.Collections.IList l) vs="["+string.Join(",",l.Cast<object>().Take(8).Select(o=>o is RszInstance r2?(depth<2?DumpI(r2,depth+1):"..."):o?.ToString()))+"]"; else vs=v?.ToString();
                    sb.Append(inst.Fields[i].name+"="+vs+"; "); } sb.Append("}"); return sb.ToString(); }
            Console.WriteLine($"groups={f.Groups.Count} sets={f.RequestSets.Count}");
            foreach(var rs in f.RequestSets){ if(want.Count>0 && !want.Contains(rs.Info.ID)) continue;
                Console.WriteLine($"SET {rs.Info.ID} name={rs.Info.Name} key={rs.Info.KeyName} group={rs.Info.GroupIndex} groupName={rs.Group?.Info.Name} shapes={rs.Group?.Shapes.Count}");
                if(want.Count==0) continue;
                if(rs.Instance!=null) Console.WriteLine("   setdata: "+DumpI(rs.Instance));
                if(rs.Group!=null) foreach(var sh in rs.Group.Shapes) Console.WriteLine($"   shape {sh.Info.Name} type={sh.Info.shapeType} joint={sh.Info.primaryJointNameStr}/{sh.Info.secondaryJointNameStr} layer={sh.Info.LayerIndex} attr={sh.Info.Attribute} skip={sh.Info.SkipIdBits:x} ignore={sh.Info.IgnoreTagBits:x} geo={sh.shape}");
                foreach(var ud in rs.ShapeUserdata) Console.WriteLine("   shapedata: "+DumpI(ud)); }
        } else if(a[0]=="rcolraw"){ Console.OutputEncoding=System.Text.Encoding.UTF8;   // rcolraw <file.rcol.28> <rsz.json> [setId...]  (reads the data block and the request-set table only)
            var opt=new RszFileOption(GameName.mhwilds, RszParser.GetInstance(a[2]));
            var raw=File.ReadAllBytes(a[1]); int nSets=BitConverter.ToInt32(raw,16); long dataOff=BitConverter.ToInt64(raw,0x38), setOff=BitConverter.ToInt64(raw,0x40);
            var fh=new FileHandler(a[1]); var rsz=new RSZFile(opt, fh.WithOffset(dataOff)); rsz.Read();
            var want=a.Skip(3).Select(uint.Parse).ToHashSet();
            string DumpI(RszInstance inst,int depth=0){ if(inst==null) return "null"; var sb=new System.Text.StringBuilder(); sb.Append(inst.RszClass.name+"{");
                for(int i=0;i<inst.Fields.Length&&i<inst.Values.Length;i++){ var v=inst.Values[i]; string vs; if(v is RszInstance ri) vs=depth<2?DumpI(ri,depth+1):"..."; else if(v is System.Collections.IList l) vs="["+string.Join(",",l.Cast<object>().Take(8))+"]"; else vs=v?.ToString()??"null";
                    sb.Append(inst.Fields[i].name+"="+vs+"; "); } sb.Append("}"); return sb.ToString(); }
            string WS(long o){ if(o<=0||o>=raw.Length) return ""; int e=(int)o; while(e+1<raw.Length && (raw[e]!=0||raw[e+1]!=0)) e+=2; return System.Text.Encoding.Unicode.GetString(raw,(int)o,e-(int)o); }
            Console.WriteLine($"sets={nSets} objects={rsz.ObjectList.Count}");
            for(int i=0;i<nSets;i++){ int o=(int)setOff+i*48; uint id=BitConverter.ToUInt32(raw,o); int grp=BitConverter.ToInt32(raw,o+4), ui=BitConverter.ToInt32(raw,o+8), gs=BitConverter.ToInt32(raw,o+12);
                if(want.Count>0 && !want.Contains(id)) continue;
                Console.WriteLine($"SET {id} name={WS(BitConverter.ToInt64(raw,o+24))} key={WS(BitConverter.ToInt64(raw,o+32))} group={grp} ud={ui} gud={gs}");
                if(ui>=0 && ui<rsz.ObjectList.Count) Console.WriteLine("   setdata: "+DumpI(rsz.ObjectList[ui])); }
        } else if(a[0]=="rcoladd"){   // rcoladd <in.rcol.28> <rsz.json> <out> [NEWID=SRCID:field=value,field=value ...]   clones a request set under a new id with changed values
            var opt=new RszFileOption(GameName.mhwilds, RszParser.GetInstance(a[2]));
            var f=new RcolFile(opt,new FileHandler(a[1])); f.Read();
            foreach(var spec in a.Skip(4)){ var h=spec.Split(':'); var ids=h[0].Split('='); uint nid=uint.Parse(ids[0]), sid=uint.Parse(ids[1]);
                if(f.RequestSets.Any(r=>r.Info.ID==nid)) throw new Exception("id in use "+nid);
                var src=f.RequestSets.First(r=>r.Info.ID==sid); var c=src.Clone(); f.RequestSets.Add(c); c.Info.ID=nid; c.Info.requestSetIndex=f.RequestSets.Count-1;
                var inst=c.Instance; var done=new List<string>();
                if(h.Length>1) foreach(var kv in h[1].Split(',',StringSplitOptions.RemoveEmptyEntries)){ var p2=kv.Split('=');
                    if(p2[0].Contains('.')){ var nn=p2[0].Split('.'); int f0=Array.FindIndex(inst.Fields,x=>x.name==nn[0]); if(f0<0) throw new Exception("no field "+nn[0]);
                        var sub=(RszInstance)((RszInstance)inst.Values[f0]).Clone(); int f1=Array.FindIndex(sub.Fields,x=>x.name==nn[1]); if(f1<0) throw new Exception("no field "+p2[0]);
                        var o2=sub.Values[f1]; sub.Values[f1]=o2 is float?(object)float.Parse(p2[1],System.Globalization.CultureInfo.InvariantCulture):o2 is int?(object)int.Parse(p2[1]):o2 is uint?(object)uint.Parse(p2[1]):throw new Exception("type "+o2?.GetType());
                        inst.Values[f0]=sub; done.Add($"{p2[0]} {o2}->{sub.Values[f1]}"); continue; }
                    int fi=Array.FindIndex(inst.Fields,x=>x.name==p2[0]); if(fi<0) throw new Exception("no field "+p2[0]);
                    var old=inst.Values[fi]; if(old is float) inst.Values[fi]=float.Parse(p2[1],System.Globalization.CultureInfo.InvariantCulture); else if(old is int) inst.Values[fi]=int.Parse(p2[1]); else if(old is bool) inst.Values[fi]=p2[1]=="1"; else throw new Exception("type "+old?.GetType());
                    done.Add($"{p2[0]} {old}->{inst.Values[fi]}"); }
                Console.WriteLine($"set {nid} from {sid}: "+string.Join(", ",done)); }
            f.WriteTo(a[3]); Console.WriteLine("written "+new FileInfo(a[3]).Length);
        } else if(a[0]=="fsm"){   // fsm <motfsm2> <rsz.json> <game> <out.txt>
            var game=Enum.Parse<GameName>(a[3]); var opt=new RszFileOption(game, RszParser.GetInstance(a[2]));
            var f=new Motfsm2File(opt,new FileHandler(a[1])); f.Read();
            using var w=new StreamWriter(a[4]);
            string Dump(RszInstance inst,int depth=0){ if(inst==null) return "null"; var sb=new System.Text.StringBuilder(); sb.Append(inst.RszClass.name+"{");
                for(int i=0;i<inst.Fields.Length&&i<inst.Values.Length;i++){ var v=inst.Values[i]; string vs; if(v is RszInstance ri) vs=depth<2?Dump(ri,depth+1):"..."; else if(v is System.Collections.IList l){ vs="["+string.Join(",",l.Cast<object>().Take(12).Select(x=>x is RszInstance r2?(depth<2?Dump(r2,depth+1):"..."):x?.ToString()))+"]"; } else vs=v?.ToString(); sb.Append(inst.Fields[i].name+"="+vs+"; "); }
                sb.Append("}"); return sb.ToString(); }
            foreach(var n in f.BhvtFile.GetAllNodes()){ w.WriteLine("NODE "+n.FullName);
                foreach(var act in n.Actions.Actions){ if(act.Instance!=null) w.WriteLine("   ACT "+Dump(act.Instance)); } }
            Console.WriteLine("nodes written");

        } else if(a[0]=="fsmt"){   // fsmt <motfsm2> <rsz.json> <game> <out.txt> : nodes with ids, actions, child conditions and state transitions (condition, target, exit/start/blend frames)
            var game=Enum.Parse<GameName>(a[3]); var opt=new RszFileOption(game, RszParser.GetInstance(a[2]));
            var f=new Motfsm2File(opt,new FileHandler(a[1])); f.Read();
            using var w=new StreamWriter(a[4]);
            string Dump(RszInstance inst,int depth=0){ if(inst==null) return "null"; var sb=new System.Text.StringBuilder(); sb.Append(inst.RszClass.name+"{");
                for(int i=0;i<inst.Fields.Length&&i<inst.Values.Length;i++){ var v=inst.Values[i]; string vs; if(v is RszInstance ri) vs=depth<3?Dump(ri,depth+1):"..."; else if(v is System.Collections.IList l){ vs="["+string.Join(",",l.Cast<object>().Take(16).Select(x=>x is RszInstance r2?(depth<3?Dump(r2,depth+1):"..."):x?.ToString()))+"]"; } else vs=v?.ToString(); sb.Append(inst.Fields[i].name+"="+vs+"; "); }
                sb.Append("}"); return sb.ToString(); }
            string TD(ReeLib.Motfsm2.TransitionData t)=> t==null?"-":$"exit={t.exitFrame} start={t.startFrame} blend={t.interpolationFrame} end={t.EndType} data=0x{t.data:X}";
            foreach(var n in f.BhvtFile.GetAllNodes()){ w.WriteLine($"NODE {n.ID.ID} | {n.FullName} | prio={n.Priority}");
                if(n.SelectorCallerCondition!=null) w.WriteLine("   SELCOND "+Dump(n.SelectorCallerCondition));
                foreach(var act in n.Actions.Actions){ if(act.Instance!=null) w.WriteLine("   ACT "+Dump(act.Instance)); }
                foreach(var c in n.Children.Children){ w.WriteLine($"   CHILD {c.ChildNode?.ID.ID} {c.ChildNode?.Name} IF {(c.Condition==null?"-":Dump(c.Condition))}"); }
                foreach(var st in n.States.States){ w.WriteLine($"   STATE -> {st.TargetNode?.ID.ID} {st.TargetNode?.FullName} | {TD(st.TransitionData)} | ex={st.stateEx} | IF {(st.Condition==null?"-":Dump(st.Condition))}");
                    foreach(var ev in st.TransitionEvents) w.WriteLine("      EV "+Dump(ev)); }
                foreach(var st in n.AllStates.AllStates){ w.WriteLine($"   ALLSTATE -> {st.TargetNode?.ID.ID} {st.TargetNode?.FullName} | {TD(st.TransitionData)} | attr={st.transitionAttributes} | IF {(st.Condition==null?"-":Dump(st.Condition))}"); }
                foreach(var tr in n.Transitions.Transitions){ w.WriteLine($"   TRANS from {tr.StartNode?.ID.ID} {tr.StartNode?.FullName} | IF {(tr.Condition==null?"-":Dump(tr.Condition))}"); }
            }
            Console.WriteLine("nodes written");
        } else if(a[0]=="validate"){   // validate <rise.motlist> <wilds.motlist> <riseSuffix> <wildsSuffix>
            var rl=Load(a[1]); var wl=Load(a[2]); var rs=new Rig(rl.MotFiles.OfType<MotFile>().First().Bones); var rd=new Rig(wl.MotFiles.OfType<MotFile>().First().Bones);
            var S=rl.MotFiles.OfType<MotFile>().First(m=>m.Header.motName.EndsWith(a[3])); var W=wl.MotFiles.OfType<MotFile>().First(m=>m.Header.motName.EndsWith(a[4]));
            int frames=(int)S.Header.frameCount; int nd=rd.bones.Count;
            foreach(var delta in new[]{true,false}){
                var r=RT.Run(S,rs,rd,W,delta,frames); var err=new double[nd]; var perr=new double[nd];
                var lt=new Vector3[nd]; var lq=new Quaternion[nd]; var wt=new Vector3[nd]; var wq=new Quaternion[nd];
                for(int f=0;f<frames;f++){ LocalPose(W,rd.bones,f,lt,lq); rd.World(lt,lq,wt,wq);
                    for(int i=0;i<nd;i++){ var d=Quaternion.Normalize(Quaternion.Inverse(wq[i])*r.wq[f][i]); err[i]+=2*Math.Acos(Math.Min(1,Math.Abs(d.W)))*180/Math.PI/frames; perr[i]+=(wt[i]-r.wt[f][i]).Length()/frames; } }
                Console.WriteLine("mode "+(delta?"delta":"direct"));
                foreach(var n in new[]{"root","COG","Hip","Spine_0","Spine_1","Spine_2","Neck_0","Neck_1","Head","L_Shoulder","L_UpperArm","L_Forearm","L_Hand","R_Shoulder","R_UpperArm","R_Forearm","R_Hand","R_Wep","L_Wep","L_Thigh","L_Knee","L_Shin","L_Foot","L_Instep","L_Toe","R_Thigh","R_Knee","R_Shin","R_Foot","R_Toe","R_Leg_IK","L_Leg_IK","R_Hand_IK","L_Hand_IK"}){ int i=rd.I(n); Console.Write($"{n}:{err[i]:F1}deg/{perr[i]*100:F1}cm  "); }
                Console.WriteLine(); }
        } else if(a[0]=="build"){   // build <rise.motlist> <wilds.motlist> <out.motlist> riseSuffix=wildsSuffix ...
            var rl=Load(a[1]); var wl=Load(a[2]); var rs=new Rig(rl.MotFiles.OfType<MotFile>().First().Bones); var rd=new Rig(wl.MotFiles.OfType<MotFile>().First().Bones);
            foreach(var pair00 in a.Skip(4)){ bool native=pair00.EndsWith("!"); var pair0=pair00.TrimEnd('!'); var sp=pair0.Split('@'); var pp=sp[0].Split('='); var S=rl.MotFiles.OfType<MotFile>().First(m=>m.Header.motName.EndsWith(pp[0])); var W=wl.MotFiles.OfType<MotFile>().First(m=>m.Header.motName.EndsWith(pp[1]));
                int sfr=(int)S.Header.frameCount; int old=(int)W.Header.frameCount; int frames=sp.Length>1?old:sfr; Func<float,float> mapf=null; Func<int,float> map=null;
                if(sp.Length>1){ var pts=sp[1].Split(',').Select(x=>x.Split(':')).Select(x=>(d:float.Parse(x[0]),s:float.Parse(x[1]))).ToList();
                    mapf=f=>{ float r; if(f>=pts[^1].d) r=pts[^1].s+(f-pts[^1].d); else if(f<=pts[0].d) r=pts[0].s; else { int k=0; while(pts[k+1].d<f) k++; r=pts[k].s+(pts[k+1].s-pts[k].s)*(f-pts[k].d)/(pts[k+1].d-pts[k].d); } return MathF.Min(r,sfr-1); };
                    map=f=>mapf(f); }
                int ns=0, nk=0;
                if(native && mapf!=null){   // play the source at 1x from s0; move the donor's clip keys onto the source timeline
                    float s0=mapf(0); frames=sfr-(int)s0; map=f=>MathF.Min(s0+f,sfr-1);
                    Func<float,float> g=f=>MathF.Round(MathF.Max(0,MathF.Min(mapf(f)-s0,frames-1)));
                    var seenT=new HashSet<object>(); void doTrack(ClipTrack t){ if(!seenT.Add(t)) return; t.startFrame=g(t.startFrame); t.endFrame=g(t.endFrame); foreach(var ct in t.ChildTracks) doTrack(ct); }
                    foreach(var c in W.Clips){ var e=c.ClipEntry; foreach(var t in e.Tracks) doTrack(t);
                        var seenK=new HashSet<object>();
                        foreach(var pr in e.Properties){ pr.Info.startFrame=g(pr.Info.startFrame); pr.Info.endFrame=g(pr.Info.endFrame);
                            foreach(var lst in new[]{pr.Keys,pr.ExtraKeys}) if(lst!=null) foreach(var k in lst) if(seenK.Add(k)){ k.frame=g(k.frame); nk++; } }
                        e.FrameCount=g(e.FrameCount); } }
                var r=RT.Run(S,rs,rd,W,true,frames,map); RT.Apply(W,rd,r.lt,r.lq,frames);
                foreach(var c in W.Clips) foreach(var pr in c.ClipEntry.Properties) if(pr.Info.FunctionName=="_Scale" && pr.Keys!=null) foreach(var k in pr.Keys) if(k is NoHermiteKey q1 && q1.Value is double){ q1.Value=1.0; ns++; } else if(k is NoHermiteKey q2 && q2.Value is float){ q2.Value=1f; ns++; }
                Console.WriteLine($"{S.Header.motName} ({sfr}f) -> {W.Header.motName} ({old}f -> {frames}f) {(native?"native-speed, keys moved "+nk:"warped")}, speed keys reset {ns}"); }
            wl.WriteTo(a[3]); Console.WriteLine("written "+new FileInfo(a[3]).Length);

        } else if(a[0]=="match"){   // match <rise.motlist> <wilds.motlist>
            var rl=Load(a[1]); var wl=Load(a[2]); var rs=new Rig(rl.MotFiles.OfType<MotFile>().First().Bones); var rd=new Rig(wl.MotFiles.OfType<MotFile>().First().Bones);
            var chk=new[]{"Hip","Spine_2","R_UpperArm","R_Forearm","L_UpperArm","L_Thigh","R_Thigh","Head"}.Select(n=>rd.I(n)).ToArray(); int nd=rd.bones.Count;
            var lt=new Vector3[nd]; var lq=new Quaternion[nd]; var wt=new Vector3[nd]; var wq=new Quaternion[nd];
            foreach(var S in rl.MotFiles.OfType<MotFile>()){ int frames=(int)S.Header.frameCount; if(frames<8) continue; string best=null; double be=1e9;
                foreach(var W in wl.MotFiles.OfType<MotFile>().Where(w=>Math.Abs((int)w.Header.frameCount-frames)<=1)){
                    int fr=Math.Min(frames,(int)W.Header.frameCount); var r=RT.Run(S,rs,rd,W,true,fr); double e=0; int step=Math.Max(1,fr/12); int cnt=0;
                    for(int f=0;f<fr;f+=step){ LocalPose(W,rd.bones,f,lt,lq); rd.World(lt,lq,wt,wq); foreach(int i in chk){ var d=Quaternion.Normalize(Quaternion.Inverse(wq[i])*r.wq[f][i]); e+=2*Math.Acos(Math.Min(1,Math.Abs(d.W)))*180/Math.PI; cnt++; } }
                    e/=cnt; if(e<be){be=e;best=W.Header.motName;} }
                if(best!=null && be<12) Console.WriteLine($"{S.Header.motName.Replace("plw_GreatSword_100_","")}={best.Replace("wp00_00_","")}({frames}f,{be:F1})"); }

        } else if(a[0]=="clips"){   // clips <motlist> suffix...
            var ml=Load(a[1]);
            foreach(var suf in a.Skip(2)){ var M=ml.MotFiles.OfType<MotFile>().First(m=>m.Header.motName.EndsWith(suf)); Console.WriteLine($"=== {M.Header.motName} frames={M.Header.frameCount} clips={M.Clips.Count}");
                foreach(var c in M.Clips){ var e=c.ClipEntry; Console.WriteLine($" CLIP frames={e.FrameCount} tracks={e.Tracks.Count} props={e.Properties.Count}");
                    foreach(var t in e.Tracks) Console.WriteLine("  TRACK "+t.Name);
                    foreach(var pr in e.Properties){ var ks=pr.Keys==null?"":string.Join(" ",pr.Keys.Take(12).Select(k=>k.frame+(k is NoHermiteKey nk?"="+nk.Value:""))); if(pr.Info.startFrame!=0||pr.Info.endFrame!=e.FrameCount||ks.Length>0) Console.WriteLine($"   {pr.Info.FunctionName} [{pr.Info.startFrame}-{pr.Info.endFrame}] {pr.Info.DataType} {ks}"); } } }

        } else if(a[0]=="speed"){   // speed <motlist> <weaponBone> suffix...
            var ml=Load(a[1]); var rg=new Rig(ml.MotFiles.OfType<MotFile>().First().Bones); int wb=rg.I(a[2]); int n=rg.bones.Count;
            foreach(var suf in a.Skip(3)){ var M=ml.MotFiles.OfType<MotFile>().First(m=>m.Header.motName.EndsWith(suf)); int fr=(int)M.Header.frameCount;
                var lt=new Vector3[n]; var lq=new Quaternion[n]; var wt=new Vector3[n]; var wq=new Quaternion[n]; Quaternion prev=default; var sb=new System.Text.StringBuilder(); var ab=new System.Text.StringBuilder();
                for(int f=0;f<fr;f++){ LocalPose(M,rg.bones,f,lt,lq); rg.World(lt,lq,wt,wq); if(f>0){ var d=Quaternion.Normalize(Quaternion.Inverse(prev)*wq[wb]); double ang=2*Math.Acos(Math.Min(1,Math.Abs(d.W)))*180/Math.PI; sb.Append(((int)ang)+" "); } prev=wq[wb]; if(Environment.GetEnvironmentVariable("AX")!=null && f%4==0){ var ax=Vector3.Transform(Vector3.UnitX,wq[wb]); ab.Append($"{f}:{(int)(ax.Y*9)} "); } }
                Console.WriteLine($"{M.Header.motName} {fr}f: {(ab.Length>0?ab.ToString():sb.ToString())}"); }

        } else if(a[0]=="tpose"){   // tpose <wilds.motlist> <out>  : every animation becomes a static, obviously wrong pose (reload test)
            var wl=Load(a[1]); var rd=new Rig(wl.MotFiles.OfType<MotFile>().First().Bones); int n=0;
            foreach(var M in wl.MotFiles.OfType<MotFile>()){ int frames=Math.Max(2,(int)M.Header.frameCount);
                foreach(var c in M.BoneClips){ int i=rd.bones.FindIndex(b=>b.boneHash==c.ClipHeader.boneHash); if(i<0) continue; var nm=rd.bones[i].boneName;
                    if(c.HasRotation){ var q=Quaternion.Identity; var t=new Track(MotVersion.MHWILDS,TrackValueType.Quaternion); t.frameIndexes=new[]{0,frames-1}; t.rotations=new[]{q,q}; t.RotationCompressionType=QuaternionDecompression.LoadQuaternions3Component; t.frameRate=60; t.maxFrame=frames-1; c.Rotation=t; }
                    if(c.HasTranslation && nm!="root"){ var v=rd.refT[i]; var t=new Track(MotVersion.MHWILDS,TrackValueType.Vector3); t.frameIndexes=new[]{0,frames-1}; t.translations=new[]{v,v}; t.TranslationCompressionType=Vector3Decompression.LoadVector3sFull; t.frameRate=60; t.maxFrame=frames-1; c.Translation=t; } }
                n++; }
            wl.WriteTo(a[2]); Console.WriteLine($"flattened {n} motions, written "+new FileInfo(a[2]).Length);

        } else if(a[0]=="bank"){   // bank <rise.motlist> <wilds.motlist> <out.motlist> <listName> spec...   spec = src=donor>slot[@map][!][;dodge=N]
            bool same=Environment.GetEnvironmentVariable("SAMERIG")=="1"; string port=Environment.GetEnvironmentVariable("PORT"); HashSet<string> allow=null, dfx=null; HashSet<uint> dsn=null; var newfx=new Dictionary<string,string>(); var newsnd=new Dictionary<string,string>(); var sets=new Dictionary<uint,uint>();
            if(port!=null){ foreach(var l in File.ReadAllLines(port)){ var q=l.Split(' ',StringSplitOptions.RemoveEmptyEntries); if(q.Length==0||q[0].StartsWith("//")) continue; if(q[0]=="allow"){ allow??=new(); foreach(var z in File.ReadAllLines(q[1])){ var y=z.Split('\t'); if(y.Length>1) allow.Add(y[0].Replace("Root/","")+"\t"+y[1]); } } else if(q[0]=="nofx") dfx=q.Skip(1).ToHashSet(); else if(q[0]=="nosnd") dsn=q.Skip(1).Select(uint.Parse).ToHashSet(); else if(q[0]=="newfx") newfx[q[1]]=q[2]; else if(q[0]=="newsnd") newsnd[q[1]]=q[2]; else if(q[0]=="sets") foreach(var y in q.Skip(1)){ var w=y.Split(':'); sets[uint.Parse(w[0])]=uint.Parse(w[1]); } } }
            if(same&&port==null) Environment.SetEnvironmentVariable("SKIPCLIP","1"); var rl=Load(a[1]); if(same) Environment.SetEnvironmentVariable("SKIPCLIP",null); var wl=Load(a[2]); var rs=new Rig(rl.MotFiles.OfType<MotFile>().First().Bones); var rd=new Rig(wl.MotFiles.OfType<MotFile>().First().Bones); string pfx=Environment.GetEnvironmentVariable("NAMEPFX")??"gs_surge";
            // BASE = a second source list: a source name that starts with wp00_ is taken from there
            // EXTRA = a third one, for names that start with plcEX_ (the motions all weapons share)
            (MotlistFile list,Rig rig) Source(string variable){ string path=Environment.GetEnvironmentVariable(variable); if(path==null) return default; var l=Load(path); return (l,new Rig(l.MotFiles.OfType<MotFile>().First().Bones)); }
            var baseSource=Source("BASE"); var extraSource=Source("EXTRA");
            var ported=new HashSet<string>(); foreach(var spec0 in a.Skip(5)){ var semi=spec0.Split(';'); int dodge=0, walk=0; bool nohit=false; string fxid=null, sndid=null; string aimkeys=null; var ren=new List<(string,string)>(); var adds=new List<string>(); var dprop=new HashSet<string>(); var edits=new List<string>(); double aim=-1; string fx=null, snd=null; int hitoff=0; int hitset=-1; float speed=1f; foreach(var o in semi.Skip(1)){ if(o.StartsWith("speed=")) speed=float.Parse(o[6..],System.Globalization.CultureInfo.InvariantCulture); if(o=="nohit") nohit=true; if(o.StartsWith("ren=")){ var y=o[4..].Split('>'); ren.Add((y[0],y[1])); } if(o.StartsWith("add=")) adds.Add(o[4..]); if(o.StartsWith("edit=")) edits.AddRange(o[5..].Split(',')); if(o.StartsWith("drop=")) foreach(var y in o[5..].Split(',')) dprop.Add(y); if(o.StartsWith("hitset=")) hitset=int.Parse(o[7..]); if(o.StartsWith("hitoff=")) hitoff=int.Parse(o[7..]); if(o.StartsWith("fx=")) fx=o[3..]; if(o.StartsWith("snd=")) snd=o[4..]; if(o.StartsWith("aim=")) aim=double.Parse(o[4..]); if(o.StartsWith("aimkeys=")) aimkeys=o[8..]; if(o.StartsWith("fxid=")) fxid=o[5..]; if(o.StartsWith("sndid=")) sndid=o[6..]; if(o.StartsWith("dodge=")) dodge=int.Parse(o[6..]); if(o.StartsWith("walk=")) walk=int.Parse(o[5..]); }
                bool native=semi[0].EndsWith("!"); var body=semi[0].TrimEnd('!'); var sp=body.Split('@'); var pp=sp[0].Split('='); var ds=pp[1].Split('>');
                bool upper=semi.Contains("upper"); var from=pp[0].StartsWith("wp00_")&&baseSource.list!=null?baseSource:pp[0].StartsWith("plcEX_")?extraSource:(list:rl,rig:rs); var S=from.list.MotFiles.OfType<MotFile>().First(m=>m.Header.motName.EndsWith(pp[0]));
                var fresh=Load(a[2]); var D=fresh.MotFiles.OfType<MotFile>().First(m=>m.Header.motName.EndsWith(ds[0]));
                var msg=Convert(S,from.rig,rd,D,sp.Length>1?sp[1]:null,native,dodge,walk,nohit,hitset,hitoff,fx,snd,aim,aimkeys,fxid,sndid,speed);
                if(upper){ D.Clips.Clear(); msg+=" | upper body only, joints left out: "+D.BoneClips.RemoveAll(c=>LowerBody.Contains(rd.bones.First(b=>b.boneHash==c.ClipHeader.boneHash).boneName)); }
                else if(port!=null){ if(!ported.Add(pp[0])) throw new Exception("a source clip can only be ported once: "+pp[0]); var fr2=Load(a[2]).MotFiles.OfType<MotFile>().First(m=>m.Header.motName.EndsWith(ds[0])); D.Clips.Clear(); foreach(var c in fr2.Clips) D.Clips.Add(c); if(newfx.Remove(pp[0],out var nfx)){ if(fxForm==null){ foreach(var c in Load(a[1]).MotFiles.OfType<MotFile>().SelectMany(m=>m.Clips).Where(c=>c.category==2)){ int ix=c.ClipEntry.Tracks.FindIndex(t=>t.Name.EndsWith(".VFXRangeTrack")&&t.Properties.Count==3&&t.Properties.All(p=>p.Keys?.Count==1)&&t.Properties.Select(p=>p.Info.FunctionName).OrderBy(x=>x).SequenceEqual(new[]{"ActorMotion","DataContainerId","EffectId"})); if(ix<1||ix-1>=c.TrackData.Count) continue; fxForm=c.ClipEntry.Tracks[ix]; fxData=c.TrackData[ix-1]; break; } if(fxForm==null) throw new Exception("no range track to copy the form from"); } AddFx(S,nfx); msg+=" | newfx "+nfx; } if(newsnd.Remove(pp[0],out var nsn)){ if(sndForm==null) FindSndForm(a[1]); AddSnd(S,nsn); msg+=" | newsnd "+nsn; } msg+=" | "+PortClips(S,D,allow,sets,dfx,dsn,ren,adds,dprop,edits); }
                var slotOld=wl.MotFiles.OfType<MotFile>().First(m=>m.Header.motName.EndsWith(ds[1])); int li=wl.MotFiles.IndexOf(slotOld);
                D.Header.motName=pfx+pp[0]+(wl.MotFiles.OfType<MotFile>().Any(m=>m.Header.motName==pfx+pp[0])?"b":""); wl.MotFiles[li]=D; int ni=0; string num=""; foreach(var mi in wl.Motions) if(ReferenceEquals(mi.MotFile,slotOld)){ mi.MotFile=D; ni++; num+=mi.motNumber+","; }
                Console.WriteLine($"slot {ds[1]} (motNumber {num}, index entries {ni}): {msg}"); }
            wl.Name=a[4]; wl.WriteTo(a[3]); Console.WriteLine("written "+new FileInfo(a[3]).Length);
        } else if(a[0]=="cmp"){   // cmp <rise> <built> <srcSuffix> <dstSuffix> src:dst ...   world-rotation drift between source bone and built bone, every 8 frames
            var rl=Load(a[1]); var bl=Load(a[2]); var rs=new Rig(rl.MotFiles.OfType<MotFile>().First().Bones); var rd=new Rig(bl.MotFiles.OfType<MotFile>().First().Bones);
            var S=rl.MotFiles.OfType<MotFile>().First(m=>m.Header.motName.EndsWith(a[3])); var D=bl.MotFiles.OfType<MotFile>().First(m=>m.Header.motName.EndsWith(a[4]));
            int ns=rs.bones.Count, nd=rd.bones.Count, fr=(int)Math.Min(S.Header.frameCount,D.Header.frameCount);
            var slt=new Vector3[ns]; var slq=new Quaternion[ns]; var swt=new Vector3[ns]; var swq=new Quaternion[ns]; var dlt=new Vector3[nd]; var dlq=new Quaternion[nd]; var dwt=new Vector3[nd]; var dwq=new Quaternion[nd];
            foreach(var pair in a.Skip(5)){ var pp=pair.Split(':'); int si=rs.I(pp[0]), di=rd.I(pp[1]); Quaternion r0=default; var sb=new System.Text.StringBuilder();
                for(int f=0;f<fr;f+=4){ LocalPose(S,rs.bones,f,slt,slq); rs.World(slt,slq,swt,swq); LocalPose(D,rd.bones,f,dlt,dlq); rd.World(dlt,dlq,dwt,dwq);
                    var rel=Quaternion.Normalize(Quaternion.Inverse(swq[si])*dwq[di]); if(f==0) r0=rel; var d=Quaternion.Normalize(Quaternion.Inverse(r0)*rel); sb.Append((int)(2*Math.Acos(Math.Min(1,Math.Abs(d.W)))*180/Math.PI)+" "); }
                Console.WriteLine($"{pair}: {sb}"); }
        } else if(a[0]=="qcross"){   // count neighbouring rotation keys that sit in opposite hemispheres (dot<0)
            var l=Load(a[1]); int tracks=0, crossT=0, cross=0; var ex=new List<string>(); var rg=new Rig(l.MotFiles.OfType<MotFile>().First().Bones);
            foreach(var m in l.MotFiles.OfType<MotFile>()){ if(a.Length>2 && !a.Skip(2).Any(x=>m.Header.motName.EndsWith(x))) continue;
              foreach(var c in m.BoneClips) if(c.HasRotation && c.Rotation?.rotations!=null && c.Rotation.rotations.Length>1){ tracks++; int n=0; var r=c.Rotation.rotations;
                for(int i=1;i<r.Length;i++) if(Quaternion.Dot(r[i],r[i-1])<0) n++;
                if(n>0){ crossT++; cross+=n; if(ex.Count<12){ int bi=rg.bones.FindIndex(b=>b.boneHash==c.ClipHeader.boneHash); ex.Add(m.Header.motName+"/"+(bi<0?"?":rg.bones[bi].boneName)+":"+n+":"+c.Rotation.RotationCompressionType); } } } }
            Console.WriteLine($"tracks {tracks} with crossings {crossT} total crossings {cross}"); Console.WriteLine(string.Join(" ",ex));
        } else if(a[0]=="seam"){   // seam <motlist> <bone> A@fa:B@fb ...  angle between bone's root-relative rotation (and distance) at A frame fa and B frame fb
            var l=Load(a[1]); var rg=new Rig(l.MotFiles.OfType<MotFile>().First().Bones); int n=rg.bones.Count; var bn=a[2].Split(','); int bi=rg.I(bn[0]); int bi2=rg.I(bn[^1]); bool second=false; int ri=rg.I("root")>=0?rg.I("root"):rg.I("Root");
            (Quaternion q,Vector3 t) At(string spec){ var pp=spec.Split('@'); var M=l.MotFiles.OfType<MotFile>().First(m=>m.Header.motName.EndsWith(pp[0])); float f=pp[1]=="end"?M.Header.frameCount-1:float.Parse(pp[1]);
                var lt=new Vector3[n]; var lq=new Quaternion[n]; var wt=new Vector3[n]; var wq=new Quaternion[n]; LocalPose(M,rg.bones,f,lt,lq); rg.World(lt,lq,wt,wq);
                var ir=Quaternion.Inverse(wq[ri]); int b=second?bi2:bi; return (Quaternion.Normalize(ir*wq[b]), Vector3.Transform(wt[b]-wt[ri],ir)); }
            foreach(var pair in a.Skip(3)){ var pp=pair.Split(':'); second=false; var A=At(pp[0]); second=true; var B=At(pp[1]); var d=Quaternion.Normalize(Quaternion.Inverse(A.q)*B.q);
                Console.WriteLine($"{pair}: {(int)(2*Math.Acos(Math.Min(1,Math.Abs(d.W)))*180/Math.PI)} deg, {(A.t-B.t).Length()*100:F0} cm"); }
        } else if(a[0]=="tip"){   // tip <motlist> <bone> <mot> : per frame, lowest height (cm, relative to root) reached by the bone origin and by points 1.6 m along each of its axes
            var l=Load(a[1]); var rg=new Rig(l.MotFiles.OfType<MotFile>().First().Bones); int n=rg.bones.Count; int bi=rg.I(a[2]); int ri=rg.I("root")>=0?rg.I("root"):rg.I("Root");
            var M=l.MotFiles.OfType<MotFile>().First(m=>m.Header.motName.EndsWith(a[3])); var lt=new Vector3[n]; var lq=new Quaternion[n]; var wt=new Vector3[n]; var wq=new Quaternion[n];
            var axes=new[]{Vector3.UnitX,-Vector3.UnitX,Vector3.UnitY,-Vector3.UnitY,Vector3.UnitZ,-Vector3.UnitZ}; var names=new[]{"+X","-X","+Y","-Y","+Z","-Z"};
            var rows=new List<float[]>();
            for(int f=0;f<M.Header.frameCount;f++){ LocalPose(M,rg.bones,f,lt,lq); rg.World(lt,lq,wt,wq); var row=new float[7]; row[0]=(wt[bi].Y-wt[ri].Y)*100;
                for(int k=0;k<6;k++) row[k+1]=((wt[bi]+Vector3.Transform(axes[k]*1.6f,wq[bi])).Y-wt[ri].Y)*100; rows.Add(row); }
            Console.WriteLine($"{M.Header.motName} {rows.Count}f origin: "+string.Join(" ",rows.Select(r=>((int)r[0]).ToString())));
            for(int k=0;k<6;k++) Console.WriteLine($"  tip {names[k]}: min {(int)rows.Min(r=>r[k+1])} max {(int)rows.Max(r=>r[k+1])} : "+string.Join(" ",rows.Select(r=>((int)r[k+1]).ToString())));
        } else if(a[0]=="tracks"){
            var ml=Load(a[1]); var M=ml.MotFiles.OfType<MotFile>().First(m=>m.Header.motName.EndsWith(a[2]));
            void show(ClipTrack t,string ind){ Console.WriteLine($"{ind}{t.Name} [{t.startFrame}-{t.endFrame}] props={t.Properties.Count} childs={t.ChildTracks.Count}"); foreach(var pr in t.Properties){ var ks=pr.Keys==null?"nokeys":string.Join(" ",pr.Keys.Take(6).Select(k=>k.frame+"="+(k is NoHermiteKey nk?nk.Value+"("+nk.Value?.GetType().Name+")":(k is BoolKey bk?"b"+bk.value+"/"+bk.uknByte+"/"+bk.flags:k.GetType().Name)))); if(a.Length<4||pr.Info.FunctionName.Contains(a[3])) Console.WriteLine($"{ind}   {pr.Info.FunctionName} <{pr.Info.startFrame}-{pr.Info.endFrame}> {ks}"); } foreach(var ct in t.ChildTracks) show(ct,ind+"  "); }
            foreach(var c in M.Clips) foreach(var t in c.ClipEntry.Tracks) if(a.Length<5||t.Name.Contains(a[4])) show(t," ");
        } else if(a[0]=="rszdump"){   // rszdump <file.pfb|user> <rsz.json> <out.txt> : every object with its fields, read from the first RSZ block(s)
            Console.OutputEncoding=System.Text.Encoding.UTF8; var opt=new RszFileOption(GameName.mhwilds, RszParser.GetInstance(a[2])); var raw=File.ReadAllBytes(a[1]); using var w=new StreamWriter(a[3]); int blocks=0;
            for(int o=0;o+4<raw.Length;o++) if(raw[o]=='R'&&raw[o+1]=='S'&&raw[o+2]=='Z'&&raw[o+3]==0){ blocks++; w.WriteLine("BLOCK "+o); var rsz=new RSZFile(opt,new FileHandler(a[1]).WithOffset(o)); try{ rsz.Read(); }catch(Exception e){ w.WriteLine("  read error "+e.Message); }
                for(int i=0;i<rsz.InstanceList.Count;i++){ var r=rsz.InstanceList[i]; if(r?.RszClass==null) continue; w.Write($"#{i} {r.RszClass.name}"); for(int k=0;k<r.Fields.Length&&k<r.Values.Length;k++){ var v=r.Values[k]; string vs=v is RszInstance ri?"#"+rsz.InstanceList.IndexOf(ri):v is System.Collections.IList l?"["+string.Join(",",l.Cast<object>().Select(x=>x is RszInstance q?"#"+rsz.InstanceList.IndexOf(q):x?.ToString()))+"]":v?.ToString(); w.Write(" | "+r.Fields[k].name+"="+vs); } w.WriteLine(); } }
            Console.WriteLine("blocks "+blocks);
        } else if(a[0]=="props"){   // props <out.txt> <motlist>... : every event track, property, type and value kind used
            var d=new SortedDictionary<string,(int n,HashSet<string> v)>(StringComparer.Ordinal);
            foreach(var f in a.Skip(2)){ MotlistFile ml; try{ ml=Load(f);}catch(Exception e){ Console.WriteLine("skip "+f+" "+e.Message); continue; }
                foreach(var M in ml.MotFiles.OfType<MotFile>()) foreach(var c in M.Clips) foreach(var t in c.ClipEntry.Tracks){ void go(ClipTrack t,string path){ foreach(var pr in t.Properties) pgo(pr,path+t.Name); foreach(var ct in t.ChildTracks) go(ct,path+t.Name+"/"); }
                    void pgo(Property pr,string path){ string key=path+"\t"+pr.Info.FunctionName+"\t"+pr.Info.DataType+"\t"+(pr.Keys==null||pr.Keys.Count==0?"-":pr.Keys[0].GetType().Name); if(!d.TryGetValue(key,out var e)) d[key]=e=(0,new()); d[key]=(e.n+1,e.v);
                        if(pr.Keys!=null) foreach(var k in pr.Keys) if(e.v.Count<40) e.v.Add(k is NoHermiteKey q?(q.Value+""):""); if(pr.ChildProperties!=null) foreach(var cp in pr.ChildProperties) pgo(cp,path+"."+pr.Info.FunctionName); }
                    go(t,""); } }
            File.WriteAllLines(a[1],d.Select(x=>x.Key+"\t"+x.Value.n+"\t"+string.Join(" | ",x.Value.v))); Console.WriteLine(d.Count);
        } else if(a[0]=="rawinfo"){   // rawinfo <out.txt> <motlist>... : raw property/key header bits per property (format comparison between clip versions)
            var d=new SortedDictionary<string,HashSet<string>>(StringComparer.Ordinal); void put(string k,string v){ if(!d.TryGetValue(k,out var e)) d[k]=e=new(); if(e.Count<60) e.Add(v); }
            foreach(var f in a.Skip(2)){ var ml=Load(f); foreach(var M in ml.MotFiles.OfType<MotFile>()) foreach(var c in M.Clips){ var E=c.ClipEntry;
                put("CLIP","info="+E.ClipInfoList.Count+" sp="+E.SpeedPointData.Count+" bz="+E.Bezier3DData.Count+" x1="+E.ExtraPropertyData.Props1.Count+" x2="+E.ExtraPropertyData.Props2.Count+" tracks0="+(E.Tracks.Count>0?E.Tracks[0].Name:"-")+" u="+E.Header.uknCount3*0);
                foreach(var i in E.ClipInfoList) put("CLIPINFO",i.ToString());
                foreach(var t in E.Tracks){ put("TRACK","s="+t.startFrame+" e="+t.endFrame+" h1ok="+(t.nameHash1==ReeLib.Common.MurMur3HashUtils.GetAsciiHash(t.Name)));
                    foreach(var pr in t.Properties) go(pr,""); }
                void go(Property pr,string pa){ var I=pr.Info; string n=I.DataType+"|"+pa+I.FunctionName; int kt=I.KeyType; put("P "+n,$"fl={I.flags:x2} ukb={I.uknByte} sp={I.speedPointNum} arr={I.arrayIndex} kt={kt} xk={I.ExtraKeyCount} hA={(I.wildsNameHash==ReeLib.Common.MurMur3HashUtils.GetAsciiHash(I.FunctionName)?"ascii":I.wildsNameHash==0?"0":"other")}");
                    foreach(var lst in new[]{pr.Keys,pr.ExtraKeys}) if(lst!=null) foreach(var k in lst){ string v=k switch{ BoolKey b=>$"Bool u={b.uknByte} fl={(int)b.flags} v={b.value}", NormalKey q=>$"Norm i={q.interpolation} fl={(int)q.flags} u={q.unknown} r={q.rate}", NoHermiteKey q=>$"NoH i={q.interpolation} fl={(int)q.flags} u={q.unknown}", ActionKey q=>$"Act {q.value}", _=>k.GetType().Name}; put("K "+n,(lst==pr.ExtraKeys?"X ":"")+v); }
                    if(pr.ChildProperties!=null) foreach(var cp in pr.ChildProperties) go(cp,pa+I.FunctionName+"."); } } }
            File.WriteAllLines(a[1],d.Select(x=>x.Key+"\t"+string.Join(" ; ",x.Value.OrderBy(z=>z,StringComparer.Ordinal)))); Console.WriteLine(d.Count);
        } else if(a[0]=="rawclip"){   // rawclip <motlist> <suffix> <out.txt> : complete raw clip (track filters, extra data, key lengths)
            var ml=Load(a[1]); using var w=new StreamWriter(a[3]); foreach(var M in ml.MotFiles.OfType<MotFile>().Where(m=>a[2]=="*"||m.Header.motName.EndsWith(a[2]))){ w.WriteLine($"MOT {M.Header.motName} f={M.Header.frameCount} bones={M.BoneClips.Count} end={M.EndClips.Count} mp={M.MotPropertyTracks.Count} "+string.Join(" ",typeof(MotHeader).GetFields().Select(x=>x.Name+"="+x.GetValue(M.Header))));
              foreach(var c in M.Clips){ var E=c.ClipEntry; w.WriteLine($"CLIP frames={E.FrameCount} cat={c.category} use={c.useFlags} ub={System.Convert.ToHexString(c.uknBytes)} td={c.TrackData.Count} tr={E.Tracks.Count}");
                foreach(var (nm,l) in new[]{("X1",E.ExtraPropertyData.Props1),("X2",E.ExtraPropertyData.Props2)}) foreach(var x in l) w.WriteLine($" {nm} {E.Properties.FirstOrDefault(q=>q.Info.nameUtf16Hash==x.propertyUTF16Hash)?.Info.FunctionName??x.propertyUTF16Hash.ToString("x8")} fl={x.flags} "+string.Join(" ",x.values.Select(v=>v.frame+":"+v.value)));
                for(int ti=0;ti<E.Tracks.Count;ti++){ var t=E.Tracks[ti]; w.WriteLine($" T{ti} {t.Name} ph={t.pragmataHash:x} {(ti>0&&ti-1<c.TrackData.Count?"td="+c.TrackData[ti-1]+" inv "+c.TrackData[ti-1].invalidFilter0+" "+c.TrackData[ti-1].invalidFilter1+" "+c.TrackData[ti-1].invalidFilter2:"")}"); foreach(var pr in t.Properties) go(pr,"   "); }
                void go(Property pr,string ind){ w.WriteLine($"{ind}{pr.Info.FunctionName} {pr.Info.DataType} <{pr.Info.startFrame}-{pr.Info.endFrame}> "+(pr.Keys==null?"":string.Join(" ",pr.Keys.Select(k=>k switch{ BoolKey b=>$"{k.frame}={(b.uknByte&1)}/{b.uknByte>>1}/len{(((int)b.flags)|(b.value<<8))>>2}", NormalKey q=>$"{k.frame}={q.Value}/{q.interpolation}/N{(int)q.flags}:{q.unknown}", NoHermiteKey q=>$"{k.frame}={q.Value}/{q.interpolation}/len{(((int)q.flags)|((int)q.unknown<<8))>>1}", _=>k.frame+"="+k })))); if(pr.ChildProperties!=null) foreach(var cp in pr.ChildProperties) go(cp,ind+"  "); } } }
        } else if(a[0]=="qstats"){
            var l=Load(a[1]); var d=new Dictionary<string,int>();
            foreach(var m in l.MotFiles.OfType<MotFile>()) foreach(var c in m.BoneClips) if(c.HasRotation && c.Rotation!=null){ var k=c.Rotation.RotationCompressionType.ToString(); d[k]=d.GetValueOrDefault(k)+1; }
            foreach(var kv in d.OrderByDescending(x=>x.Value)) Console.WriteLine($"{kv.Value} {kv.Key}");
        } else if(a[0]=="roundtrip"){
            var ml=Load(a[1]); ml.WriteTo(a[2]); 
            Console.WriteLine($"in {new FileInfo(a[1]).Length} out {new FileInfo(a[2]).Length}");
            var ml2=Load(a[2]); Console.WriteLine($"reloaded mots={ml2.MotFiles.Count}");
        }
    }
}
