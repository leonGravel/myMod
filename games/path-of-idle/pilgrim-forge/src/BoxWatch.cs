using System;
using System.Collections.Generic;
using System.Linq;
using HarmonyLib;
using UnityEngine;
using Rewards=Il2CppSystem.Collections.Generic.List<ItemData>;
namespace PilgrimForge;

// Intercept only the rewards of the game's box methods, never all incoming bag items.
// Moving them from a postfix would re-enter the game's inventory update, so defer to Update.
internal static class BoxWatch
{
    static readonly Dictionary<long,(ItemData item,float until)> pending=new();
    static LordData owner;
    static int moved,filtered,unresolved;
    static float reportAfter;
    internal static bool Enabled=true;
    internal static bool HookReady;
    internal static void Init()
    {
        var harmony=new Harmony("io.pilgrimforge.poi.equipmentbox");
        void Bind(Type type,string target,string callback)
        {
            try {
                var original=AccessTools.Method(type,target);
                harmony.Patch(original,postfix:new HarmonyMethod(typeof(BoxWatch),callback));
                Entry.LogLine("Watching "+type.Name+"."+target);
                HookReady=true;
            } catch(Exception e) {Entry.Error(e);}
        }
        Bind(typeof(ItemToolData),"UseEquipBox",nameof(Generated));
        Bind(typeof(LordBagData),"UseToolCount",nameof(Granted));
        Bind(typeof(LordBagData),"UseTool",nameof(Granted));
    }
    static void Generated(Rewards __0)
    {
        try { Capture(__0); } catch(Exception e){ Entry.Error(e); }
    }
    static void Granted(ItemData __0,Rewards __result)
    {
        try { if(Unpack.IsBox(__0)) Capture(__result); } catch(Exception e){ Entry.Error(e); }
    }
    static void Capture(Rewards list)
    {
        if(list==null || Unpack.Direct || !Enabled) return;
        var current=Inventory.Season?.lordData;
        if(current==null) return;
        if(owner?.Pointer!=current.Pointer) {Reset();owner=current;}
        for(int i=0;i<list.Count;i++)
        {
            var item=list[i];
            if(item?.saveItemData?.type!=EItemType.equip) continue;
            long id=Inventory.Key(item);
            if(id!=0 && pending.TryAdd(id,(item,Time.realtimeSinceStartup+2f)))
                Entry.LogLine($"原生开箱 · 捕获装备 {item.saveItemData.id}");
        }
    }
    internal static void Reset() {pending.Clear();owner=null;moved=filtered=unresolved=0;}
    internal static void Pump()
    {
        if(pending.Count==0 && moved+filtered+unresolved==0) return;
        try {
            if(!Enabled || owner==null || owner.Pointer!=Inventory.Season?.lordData?.Pointer){Reset();return;}
            float now=Time.realtimeSinceStartup;
            if(pending.Count>0)
            {
                var bag=Inventory.Slots(owner.lordBagData.fieldList).ToArray();
                foreach(var key in pending.Keys.ToArray())
                {
                    var slot=bag.FirstOrDefault(f=>Inventory.Key(f.itemData)==key);
                    if(slot==null)
                    {
                        var reward=pending[key];
                        if(reward.item.isAutoSell || now>reward.until)
                        {
                            pending.Remove(key);
                            if(reward.item.isAutoSell || !owner.ShouldKeepEquip(reward.item)) filtered++;
                            else unresolved++;
                            reportAfter=now+.3f;
                        }
                        continue;
                    }
                    pending.Remove(key);
                    if(!Unpack.Deposit(slot,key,out string why))
                    {
                        Session.Tip($"已入库 {moved} 件，{why}。其余保留在背包");
                        Reset();return;
                    }
                    moved++;reportAfter=now+.3f;
                }
            }
            if(pending.Count==0 && moved+filtered+unresolved>0 && now>=reportAfter)
            {
                string msg=$"开箱 · 已入库 {moved} 件，过滤 {filtered} 件"+(unresolved>0?$"，未定位 {unresolved} 件":"");
                Reset();Session.Tip(msg);
            }
        } catch(Exception ex) {Reset();Entry.Error(ex);Session.Tip("自动入库停止，请检查背包");}
    }
}
