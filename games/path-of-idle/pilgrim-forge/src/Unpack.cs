using System;
using System.Collections.Generic;
using System.Linq;
namespace PilgrimForge;

internal sealed class Unpack
{
    readonly UseEquipBoxLayer view;
    readonly Func<bool> visible;
    readonly LordData owner;
    readonly ItemData box;
    readonly int requested;
    int opened,stored,sold;
    readonly Dictionary<long,ItemData> pending=new();
    HashSet<long> before;
    float until;
    bool finished;
    internal static bool Direct {get;private set;}
    internal static bool IsBox(ItemData item)=>item?.itemToolData?.tToolData?.type==(int)EToolType.equipBox;

    internal Unpack(UseEquipBoxLayer layer)
        :this(layer.box,Math.Min(layer.GetMaxUseCount(),layer.useCount),
              ()=>Session.Top(layer) && !layer.isOpening)
    {
        view=layer;
    }
    internal Unpack(ItemData item,int quantity,Func<bool> active)
    {
        visible=active;
        owner=Inventory.Season.lordData;
        box=item;
        if(!IsBox(box) || box.saveItemData.isLock || quantity<1 || quantity>box.saveItemData.count)
            throw new InvalidOperationException("请选择未锁定的装备箱和有效数量");
        requested=quantity;
    }
    internal string Progress=>$"已开 {opened}/{requested}，入库 {stored}，过滤 {sold}";
    bool Exists()
    {
        if(view!=null) return view.IsBoxInInventory(owner.lordBagData);
        return Inventory.Slots(owner.lordWalletData?.fieldList).Concat(Inventory.Slots(owner.lordBagData.fieldList))
            .Any(f=>f.itemData?.Pointer==box.Pointer);
    }
    internal static bool Space(StoreBaseData store,out int page,out ItemFieldData dst)
    {
        foreach(var p in Inventory.Pages(store))
        {
            var f=Inventory.Slots(p.Fields).FirstOrDefault(s=>s.itemData==null);
            if(f!=null){page=p.Page;dst=f;return true;}
        }
        page=-1;dst=null;return false;
    }
    internal static bool Deposit(ItemFieldData slot,long key,out string why)
    {
        why="普通仓库已满或未解锁";
        var store=Inventory.Store?.storeBaseData;
        if(!Space(store,out var page,out var dst)) return false;
        why="游戏未允许转存";
        var item=slot.itemData;
        if(Inventory.Key(item)!=key || item.saveItemData.type!=EItemType.equip || item.saveItemData.isLock) return false;
        int id=item.saveItemData.id,level=item.saveItemData.level;
        if(!Inventory.Transfer(store,page,slot,dst,key)) return false;
        Entry.LogLine($"入库核验成功 · 装备 {id} Lv.{level} · 仓库索引 {page} 格 {Inventory.Slots(store.storeDic[page]).ToList().FindIndex(x=>Inventory.Key(x.itemData)==key)+1} · 背包已移出，目标格已核对");
        why=null;return true;
    }
    internal bool Tick()
    {
        if(finished) return true;
        if(!visible() || owner.Pointer!=Inventory.Season?.lordData?.Pointer ||
            (view!=null && view.box?.Pointer!=box.Pointer)) return End("操作已中止");
        if(pending.Count>0) return Resolve();
        if(!Exists()) return End("箱子已用完或被移走");
        var bag=owner.lordBagData;
        var slots=Inventory.Slots(bag.fieldList).ToList();
        int free=slots.Count(f=>f.itemData==null),count=box.saveItemData.count;
        bool empty=Space(Inventory.Store?.storeBaseData,out _,out _);
        if(!Rules.CanOpen(requested-opened,count,free,empty?1:0,true,box.saveItemData.isLock))
            return End(!empty?"普通仓库已满或未解锁":free==0?"请在背包腾出一格":"箱子已锁定或不足");
        before=slots.Select(f=>Inventory.Key(f.itemData)).Where(k=>k!=0).ToHashSet();
        Direct=true;
        try {
            var loot=bag.UseToolCount(box,1,false,true);
            for(int j=0;j<(loot?.Count??0);j++)
                if(loot[j]?.saveItemData?.type==EItemType.equip) pending[Inventory.Key(loot[j])]=loot[j];
        } finally {Direct=false;}
        bool exists=Exists();
        int left=exists?box.saveItemData.count:0;
        if(opened==0) Entry.LogLine($"指定开箱 · 数量 {count} -> {left}，返回装备 {pending.Count}");
        if(left!=count-1) return End("未能核实扣箱数量，请检查背包");
        opened++;
        if(pending.Count==0) return End("未识别到可入库装备，请检查背包");
        until=UnityEngine.Time.realtimeSinceStartup+1.5f;
        return Resolve();
    }
    bool Resolve()
    {
        var slots=Inventory.Slots(owner.lordBagData.fieldList).ToArray();
        var ids=pending.Keys.ToHashSet();
        foreach(var f in slots)
        {
            long key=Inventory.Key(f.itemData);
            if(!Rules.Fresh(key,before,ids)) continue;
            if(!Deposit(f,key,out string reason)) return End(reason+"，请检查背包");
            pending.Remove(key); stored++;
        }
        foreach(var pair in pending.ToArray())
        {
            var item=pair.Value;
            bool flagged=item.isAutoSell;
            if(!flagged && UnityEngine.Time.realtimeSinceStartup<until) continue;
            bool filtered=flagged || !owner.ShouldKeepEquip(item);
            bool newGear=slots.Any(f=>f.itemData?.saveItemData?.type==EItemType.equip && !before.Contains(Inventory.Key(f.itemData)));
            if(sold==0 || !filtered || newGear)
                Entry.LogLine($"奖励 {item.saveItemData.id} Lv.{item.saveItemData.level} · 自动出售标记 {flagged} · 过滤 {filtered} · 背包有未核对新装备 {newGear}");
            if(!filtered || newGear || before.Contains(pair.Key)) return End("奖励去向未核实，已停止");
            pending.Remove(pair.Key);sold++;
        }
        if(pending.Count>0) return false;
        if(opened>=requested || !Exists()) return End("开箱完成");
        return false;
    }
    internal bool End(string reason)
    {
        finished=true;
        if(view!=null && Session.Top(view) && !view.isOpening && owner.Pointer==Inventory.Season?.lordData?.Pointer)
        {
            if(opened>=requested || !Exists()) Game.uiMgr.closeLayer(view);
            else view.RefreshCount(false);
        }
        Session.Tip(reason+" · "+Progress);
        return true;
    }
}
