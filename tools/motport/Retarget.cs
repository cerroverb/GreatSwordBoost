using System.Numerics;
using ReeLib;
using ReeLib.Mot;

public class Rig {
    public List<MotBone> bones; public Dictionary<string,int> idx=new(); public int[] parent; public int[] order;
    public Vector3[] refT, refWT; public Quaternion[] refQ, refWQ;
    public Rig(List<MotBone> b){ bones=b; int n=b.Count; parent=new int[n]; refT=new Vector3[n]; refQ=new Quaternion[n]; refWT=new Vector3[n]; refWQ=new Quaternion[n];
        for(int i=0;i<n;i++){ idx[b[i].boneName]=i; refT[i]=b[i].translation; refQ[i]=Quaternion.Normalize(b[i].quaternion);} 
        for(int i=0;i<n;i++) parent[i]=b[i].Parent==null?-1:b.IndexOf(b[i].Parent);
        var ord=new List<int>(); var done=new bool[n]; void go(int i){ if(done[i]) return; if(parent[i]>=0) go(parent[i]); done[i]=true; ord.Add(i);} for(int i=0;i<n;i++) go(i); order=ord.ToArray();
        World(refT,refQ,refWT,refWQ); }
    public void World(Vector3[] lt,Quaternion[] lq,Vector3[] wt,Quaternion[] wq){ foreach(int i in order){ int p=parent[i]; if(p<0){wt[i]=lt[i];wq[i]=lq[i];} else { wq[i]=Quaternion.Normalize(wq[p]*lq[i]); wt[i]=wt[p]+Vector3.Transform(lt[i],wq[p]); } } }
    public int I(string n)=>idx.TryGetValue(n,out var i)?i:-1;
}

public static class RT {
    // dst bone -> (srcA, srcB, blend)   blend=0 => only A
    public static readonly Dictionary<string,(string a,string b,float t)> Map=new(){
        {"root",("Root",null,0)},{"COG",("Cog",null,0)},{"Hip",("Waist_00",null,0)},
        {"Spine_0",("Spine_00",null,0)},{"Spine_1",("Spine_00","Spine_01",0.5f)},{"Spine_2",("Spine_01",null,0)},
        {"Neck_0",("Neck_00",null,0)},{"Neck_1",("Neck_00","Head_00",0.5f)},{"Head",("Head_00",null,0)},
        {"L_Shoulder",("L_Arm_00",null,0)},{"L_UpperArm",("L_Arm_01",null,0)},{"L_Forearm",("L_Arm_02",null,0)},{"L_Hand",("L_Arm_03",null,0)},
        {"R_Shoulder",("R_Arm_00",null,0)},{"R_UpperArm",("R_Arm_01",null,0)},{"R_Forearm",("R_Arm_02",null,0)},{"R_Hand",("R_Arm_03",null,0)},
        {"L_Wep",("L_Weapon_00",null,0)},{"L_Wep_Sub",("L_Weapon_00",null,0)},{"R_Wep",("R_Weapon_00",null,0)},{"R_Wep_Sub",("R_Weapon_00",null,0)},
        {"L_Thigh",("L_Leg_00",null,0)},{"L_Knee",("L_Leg_00","L_Leg_01",0.5f)},{"L_Shin",("L_Leg_01",null,0)},{"L_Foot",("L_Leg_02",null,0)},{"L_Instep",("L_Leg_02",null,0)},{"L_Toe",("L_Leg_03",null,0)},
        {"R_Thigh",("R_Leg_00",null,0)},{"R_Knee",("R_Leg_00","R_Leg_01",0.5f)},{"R_Shin",("R_Leg_01",null,0)},{"R_Foot",("R_Leg_02",null,0)},{"R_Instep",("R_Leg_02",null,0)},{"R_Toe",("R_Leg_03",null,0)},
    };
    static readonly (string ik,string target)[] IK={("R_Leg_IK","R_Toe"),("L_Leg_IK","L_Toe"),("R_Hand_IK","R_Hand"),("L_Hand_IK","L_Hand")};
    static readonly (string wep,string hand,string swep,string shand)[] WEP={("L_Wep","L_Hand","L_Weapon_00","L_Arm_03"),("L_Wep_Sub","L_Hand","L_Weapon_00","L_Arm_03"),("R_Wep","R_Hand","R_Weapon_00","R_Arm_03"),("R_Wep_Sub","R_Hand","R_Weapon_00","R_Arm_03")};

    public static (Vector3[][] lt,Quaternion[][] lq,Vector3[][] wt,Quaternion[][] wq) Run(MotFile S,Rig rs,Rig rd,MotFile donor,bool delta,int frames,Func<int,float> map=null){
        int ns=rs.bones.Count, nd=rd.bones.Count; var side=P.SwordSide(S);
        var LT=new Vector3[frames][]; var LQ=new Quaternion[frames][]; var WTs=new Vector3[frames][]; var WQs=new Quaternion[frames][];
        var slt=new Vector3[ns]; var slq=new Quaternion[ns]; var swt=new Vector3[ns]; var swq=new Quaternion[ns];
        float donorLast=donor.Header.frameCount-1; float cogScale=Environment.GetEnvironmentVariable("COGS")!=null?float.Parse(Environment.GetEnvironmentVariable("COGS")):rd.refT[rd.I("COG")].Y/rs.refT[rs.I("Cog")].Y; bool lw=Environment.GetEnvironmentVariable("LWEP")=="R";
        var dl=new Vector3[nd]; var dq=new Quaternion[nd]; Vector3 rootOff=default;
        for(int f=0;f<frames;f++){
            float sf=map==null?f:map(f);
            if(f==0 && map!=null){ P.LocalPose(S,rs.bones,0,slt,slq); var r0=slt[rs.I("Root")]; P.LocalPose(S,rs.bones,sf,slt,slq); rootOff=slt[rs.I("Root")]-r0; rootOff.Y=0; }
            P.LocalPose(S,rs.bones,sf,slt,slq); slt[rs.I("Root")]-=rootOff; rs.World(slt,slq,swt,swq);
            Quaternion gripRq=default; Vector3 gripRt=default, gripLt=default; Quaternion gripLq=default; bool grips=false;
            if(side!=null && Environment.GetEnvironmentVariable("NOSIDE")==null){ int RW=rs.I("R_Weapon_00"), LW=rs.I("L_Weapon_00"); float w=Math.Clamp(side(sf),0f,1f);
                var sq=Quaternion.Normalize(Quaternion.Slerp(swq[RW],swq[LW],w)); var st=Vector3.Lerp(swt[RW],swt[LW],w);
                // where each hand would have to be to hold the sword at its own grip
                gripRq=Quaternion.Normalize(sq*Quaternion.Inverse(slq[RW])); gripRt=st-Vector3.Transform(slt[RW],gripRq);
                gripLq=Quaternion.Normalize(sq*Quaternion.Inverse(slq[LW])); gripLt=st-Vector3.Transform(slt[LW],gripLq); grips=true;
                swq[RW]=sq; swt[RW]=st; swq[LW]=sq; swt[LW]=st; }
            P.LocalPose(donor,rd.bones,MathF.Min(f,donorLast),dl,dq);   // donor pose for unmapped bones (fingers etc.)
            var lt=new Vector3[nd]; var lq=new Quaternion[nd]; var wt=new Vector3[nd]; var wq=new Quaternion[nd];
            Quaternion Des(int di,string sn){ int j=rs.I(sn); return delta? Quaternion.Normalize(swq[j]*Quaternion.Inverse(rs.refWQ[j])*rd.refWQ[di]) : swq[j]; }
            foreach(int i in rd.order){ var name=rd.bones[i].boneName; int p=rd.parent[i];
                lt[i]=rd.refT[i]; lq[i]=dq[i];
                bool isFinger=name.Contains("Thumb")||name.Contains("IndexF")||name.Contains("MiddleF")||name.Contains("RingF")||name.Contains("PinkyF")||name.Contains("Palm");
                if(!isFinger && !Map.ContainsKey(name)) lq[i]=rd.refQ[i];
                if(Map.TryGetValue(name,out var m) && rs.I(m.a)>=0){
                    var q=Des(i,m.a); if(m.b!=null) q=Quaternion.Normalize(Quaternion.Slerp(q,Des(i,m.b),m.t));
                    lq[i]= p<0? q : Quaternion.Normalize(Quaternion.Inverse(wq[p])*q);
                }
                if(name=="root") lt[i]=slt[rs.I("Root")];
                if(name=="COG") lt[i]=slt[rs.I("Cog")]*cogScale;
                foreach(var w in WEP) if(w.wep==name){ var pos=wt[rd.I(w.hand)]+(swt[rs.I(w.swep)]-swt[rs.I(w.shand)]); lt[i]=Vector3.Transform(pos-wt[p],Quaternion.Inverse(wq[p])); }
                if(p<0){wt[i]=lt[i];wq[i]=lq[i];} else { wq[i]=Quaternion.Normalize(wq[p]*lq[i]); wt[i]=wt[p]+Vector3.Transform(lt[i],wq[p]); }
            }
            if(lw) foreach(var nm in new[]{"L_Wep","L_Wep_Sub"}){ int i=rd.I(nm), t=rd.I("R_Wep"); int p=rd.parent[i]; lt[i]=Vector3.Transform(wt[t]-wt[p],Quaternion.Inverse(wq[p])); lq[i]=Quaternion.Normalize(Quaternion.Inverse(wq[p])*wq[t]); wt[i]=wt[t]; wq[i]=wq[t]; }
            foreach(var k in IK){ int i=rd.I(k.ik), t=rd.I(k.target); if(i<0||t<0) continue; int p=rd.parent[i];
                lt[i]=Vector3.Transform(wt[t]-wt[p],Quaternion.Inverse(wq[p])); lq[i]=Quaternion.Normalize(Quaternion.Inverse(wq[p])*wq[t]); wt[i]=wt[t]; wq[i]=wq[t]; }
            if(grips && Environment.GetEnvironmentVariable("NOGRIPIK")==null) foreach(var g in new[]{("R_Hand_IK","R_Hand","R_Arm_03",gripRq,gripRt),("L_Hand_IK","L_Hand","L_Arm_03",gripLq,gripLt)}){
                int i=rd.I(g.Item1), h=rd.I(g.Item2), sh=rs.I(g.Item3); if(i<0||h<0||sh<0) continue; int p=rd.parent[i];
                var q=Quaternion.Normalize(g.Item4*Quaternion.Inverse(rs.refWQ[sh])*rd.refWQ[h]); var pos=wt[h]+(g.Item5-swt[sh]);
                lt[i]=Vector3.Transform(pos-wt[p],Quaternion.Inverse(wq[p])); lq[i]=Quaternion.Normalize(Quaternion.Inverse(wq[p])*q); wt[i]=pos; wq[i]=q; }
            LT[f]=lt; LQ[f]=lq; WTs[f]=wt; WQs[f]=wq;
        }
        return (LT,LQ,WTs,WQs);
    }

    public static List<string> Flips=new();
    public static void Apply(MotFile donor,Rig rd,Vector3[][] LT,Quaternion[][] LQ,int frames){
        var fi=Enumerable.Range(0,frames).ToArray();
        foreach(var c in donor.BoneClips){ int i=rd.bones.FindIndex(b=>b.boneHash==c.ClipHeader.boneHash); if(i<0) continue;
            if(c.HasRotation){ var t=new Track(MotVersion.MHWILDS,TrackValueType.Quaternion); t.frameIndexes=(int[])fi.Clone(); t.rotations=new Quaternion[frames];
                int flips=0; for(int f=0;f<frames;f++){ var q=Quaternion.Normalize(LQ[f][i]); bool neg=q.W<0;
                    if(Environment.GetEnvironmentVariable("QFULL")!=null){ if(f>0){ neg=Quaternion.Dot(q,t.rotations[f-1])<0; if(neg!=(q.W<0)) flips++; } }
                    if(neg) q=new Quaternion(-q.X,-q.Y,-q.Z,-q.W); t.rotations[f]=q; }
                if(flips>0) Flips.Add(rd.bones[i].boneName+":"+flips);
                t.RotationCompressionType=Environment.GetEnvironmentVariable("QFULL")!=null?QuaternionDecompression.LoadQuaternionsFull:QuaternionDecompression.LoadQuaternions3Component; t.frameRate=60; t.maxFrame=frames-1; c.Rotation=t; }
            if(c.HasTranslation){ var t=new Track(MotVersion.MHWILDS,TrackValueType.Vector3); t.frameIndexes=(int[])fi.Clone(); t.translations=new Vector3[frames];
                for(int f=0;f<frames;f++) t.translations[f]=LT[f][i];
                t.TranslationCompressionType=Vector3Decompression.LoadVector3sFull; t.frameRate=60; t.maxFrame=frames-1; c.Translation=t; }
            if(c.HasScale && c.Scale.translations!=null && c.Scale.translations.Length>1){ var v=c.Scale.translations[0]; var t=new Track(MotVersion.MHWILDS,TrackValueType.Vector3); t.frameIndexes=new[]{0,frames-1}; t.translations=new[]{v,v}; t.TranslationCompressionType=Vector3Decompression.LoadVector3sFull; t.frameRate=60; t.maxFrame=frames-1; c.Scale=t; }
        }
        donor.Header.frameCount=frames; donor.Header.endFrame=frames-1;
    }
}
