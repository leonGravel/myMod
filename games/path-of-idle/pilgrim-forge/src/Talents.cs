using System;
using System.Collections.Generic;
using System.Linq;
using Il2CppInterop.Runtime.InteropTypes.Arrays;

namespace PilgrimForge;

internal sealed class Talents
{
    readonly BuildsLayer view;
    readonly HeroData actor;
    readonly HeroTalentData tree;
    readonly List<int> order=new();
    readonly Dictionary<int,TalentData> nodes=new();
    readonly List<int> use=new();
    readonly bool reset;
    readonly int price,unavailable,available;
    readonly int[] adds;
    internal readonly string Stamp,Preview;
    internal bool PaidReset=>reset;

    internal Talents(BuildsLayer b)
    {
        view=b;
        actor=b.heroData??Inventory.Season.lordData.nowHeroData;
        var rec=b.lordBuildsData;
        var current=rec.GetNowBuildsData();
        if(actor==null || actor.Pointer!=Inventory.Season.lordData.nowHeroData?.Pointer ||
           current==null || current.jobId!=actor.saveHeroData.jobId)
            throw new InvalidOperationException("请先选择与流派对应的角色");
        tree=actor.heroTalentData;
        var edit=UnityEngine.Object.FindObjectOfType<HeroTalentMod>();
        if(edit!=null && edit.IsChangeMode) throw new InvalidOperationException("请先完成或取消手动天赋调整");
        void Include(Il2CppSystem.Collections.Generic.List<ShowTalentData> list)
        {
            for(int n=0;n<(list?.Count??0);n++)
            {
                int id=list[n]?.tTalentData?.id??0;
                if(id>0 && !order.Contains(id)) order.Add(id);
            }
        }
        Include(rec.skillList); Include(rec.masteryList);
        var entries=new Il2CppReferenceArray<TalentData>(tree.talentDic.Count);
        tree.talentDic.Values.CopyTo(entries,0);
        foreach(var t in entries)
            if(t?.saveTalentData!=null && !t.isRuneWords) nodes[t.saveTalentData.id]=t;
        int refundable=0;
        foreach(var kv in nodes)
        {
            int spent=Math.Max(0,kv.Value.saveTalentData.level-tree.GetTalentMinSaveLevel(kv.Value));
            refundable+=spent;
            if(spent>0 && !order.Contains(kv.Key)) reset=true;
        }
        foreach(int id in order)
        {
            if(!nodes.TryGetValue(id,out var t) || t.IsLock() || t.GetTalentLevelCap()<=0) unavailable++;
            else use.Add(id);
        }
        if(use.Count==0) throw new InvalidOperationException("该角色没有可用的推荐天赋，未重置");
        price=reset?tree.GetResetTalentPrice():0;
        if(price<0) throw new InvalidOperationException("无法核实重置价格");
        available=actor.saveHeroData.talentRemainPoint+(reset?refundable:0);
        if(available<=0) throw new InvalidOperationException("天赋点不足，未做更改");
        int[] start=use.Select(id=>reset?tree.GetTalentMinSaveLevel(nodes[id]):nodes[id].saveTalentData.level).ToArray();
        int[] caps=use.Select(id=>nodes[id].GetTalentLevelCap()).ToArray();
        adds=Rules.Distribute(available,start,caps);
        if(adds.Sum()==0) throw new InvalidOperationException("可用的推荐天赋已满，未做更改");
        int shortfall=start.Where((v,i)=>v+adds[i]==0).Count();
        string names=string.Join("、",use.Select((id,i)=>adds[i]>0?$"{nodes[id].tTalentData.name} +{adds[i]}":null).Where(x=>x!=null));
        Stamp=$"{actor.Pointer}/{current.id}/{available}/{price}/{reset}/"+string.Join(",",use.Zip(adds,(id,n)=>$"{id}:{n}"))+
            "/"+string.Join(",",nodes.OrderBy(x=>x.Key).Select(x=>$"{x.Key}={x.Value.saveTalentData.level}"));
        Preview=$"{current.name}  ·  {actor.saveHeroData.name}\n"+
            (reset?$"将重置当前天赋，消耗 {price} 血液（持有 {Inventory.Season.townData.GetRes(EResType.blood)}）":"保留当前加点，无需重置")+
            $"\n预计分配 {adds.Sum()} 点，技能优先，每轮各加 1 点\n{names}\n"+
            (unavailable>0?$"未解锁或未获得 {unavailable} 项，跳过。":"")+
            (shortfall>0?$"点数不足，{shortfall} 项无法分配。":"");
    }

    internal void Apply(string expected)
    {
        if(expected!=Stamp || !Session.Top(view)) throw new InvalidOperationException("角色或方案已改变，请重新确认");
        if(reset)
        {
            if(Inventory.Season.townData.GetRes(EResType.blood)<price)
                throw new InvalidOperationException("血液不足，未重置");
            int before=actor.saveHeroData.talentRemainPoint;
            int rc=tree.ResetTalentPoint();
            if(actor.saveHeroData.talentRemainPoint<=before)
                throw new InvalidOperationException($"重置未生效，已停止（{rc}）");
        }
        int total=0;
        int[] done=new int[use.Count];
        // Re-resolve after reset. Never synthesize nodes or modify save fields.
        var fresh=new Il2CppReferenceArray<TalentData>(tree.talentDic.Count);
        tree.talentDic.Values.CopyTo(fresh,0);
        nodes.Clear();
        foreach(var t in fresh) if(t?.saveTalentData!=null && !t.isRuneWords) nodes[t.saveTalentData.id]=t;
        for(int pass=0;pass<adds.Sum() && actor.saveHeroData.talentRemainPoint>0;pass++)
        {
            int previous=total;
            for(int k=0;k<use.Count && actor.saveHeroData.talentRemainPoint>0;k++)
            {
                if(done[k]>=adds[k] || !nodes.TryGetValue(use[k],out var node) || node.IsLock()) continue;
                int old=node.saveTalentData.level;
                if(old>=node.GetTalentLevelCap()) continue;
                tree.AddTalentPoint(node,1);
                if(node.saveTalentData.level>old) {done[k]++; total++;}
            }
            if(previous==total) break;
        }
        Session.Tip($"已分配 {total}/{adds.Sum()} 点，剩余 {actor.saveHeroData.talentRemainPoint} 点"+
            (total<adds.Sum()?"，部分天赋受游戏条件限制":""));
    }
}
