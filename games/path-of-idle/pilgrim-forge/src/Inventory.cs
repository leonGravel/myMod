using System;
using System.Collections.Generic;
using System.Linq;
using Fields = Il2CppSystem.Collections.Generic.List<ItemFieldData>;

namespace PilgrimForge;

internal static class Inventory
{
    internal static SeasonData Season => Game.dataMgr?.nowSeasonData;
    internal static HouseStoreData Store {
        get {
            var h=Season?.townData?.GetHouse(EHouseType.Store);
            return h==null || h.IsLock() ? null : h.houseStoreData;
        }
    }
    internal static IEnumerable<ItemFieldData> Slots(Fields fields)
    {
        if(fields==null) yield break;
        for(int i=0;i<fields.Count;i++) if(fields[i]!=null) yield return fields[i];
    }
    internal static IEnumerable<(int Page,Fields Fields)> Pages(StoreBaseData store)
    {
        var pages=store?.storePageList;
        var dict=store?.storeDic;
        if(dict==null) yield break;
        var seen=new HashSet<int>();
        if(dict.ContainsKey(store.nowStoreIndex) && seen.Add(store.nowStoreIndex))
            yield return (store.nowStoreIndex,dict[store.nowStoreIndex]);
        for(int j=0;j<(pages?.Count??0);j++)
        {
            var page=pages[j].storeIndex;
            if(seen.Add(page) && dict.ContainsKey(page)) yield return (page,dict[page]);
        }
        // Some saves initialize the tab models only after visiting the store.
        int count=store.GetStorePageCount();
        for(int j=0;j<=count && seen.Count<count;j++)
            if(dict.ContainsKey(j) && seen.Add(j)) yield return (j,dict[j]);
    }
    internal static long Key(ItemData item)=>item?.saveItemData?.Pointer.ToInt64()??0;
    internal static bool Move(ItemFieldData from,ItemFieldData to,long key)
    {
        if(from==null || to==null || key==0 || Key(from.itemData)!=key) return false;
        int code=ItemSys.MoveItem(from,to);
        if(code!=0) Entry.LogLine("MoveItem returned "+code);
        return Key(to.itemData)==key && Key(from.itemData)!=key;
    }
    internal static bool Transfer(StoreBaseData store,int page,ItemFieldData from,ItemFieldData to,long key)
    {
        if(store==null || to.itemData!=null) return false;
        int was=store.nowStoreIndex;
        try {
            if(was!=page) store.SelectStoreIndex(page);
            return store.nowStoreIndex==page && to.itemData==null && Move(from,to,key);
        } finally {
            if(store.nowStoreIndex!=was) store.SelectStoreIndex(was);
        }
    }
}

internal sealed class Outfit
{
    internal record Source(ItemData Item,ItemFieldData Field,int Page,EquipGroupData Group);
    internal readonly List<Need> Needs=new();
    internal readonly List<ShowEquipCell> Cells=new();
    internal readonly Piece[] Picks;
    readonly Dictionary<long,Source> sources=new();
    readonly List<Piece> pieces=new();
    readonly LordData lord;
    readonly HeroData hero;
    readonly HouseStoreData store;
    readonly List<ItemFieldData> worn;
    readonly HashSet<int> wanted=new();
    readonly BuildsLayer layer;

    internal Outfit(BuildsLayer layer)
    {
        this.layer=layer;
        lord=Inventory.Season.lordData;
        hero=layer.heroData??lord.nowHeroData;
        if(hero==null || layer.lordBuildsData.GetNowBuildsData()?.jobId!=hero.saveHeroData.jobId)
            throw new InvalidOperationException("请从对应职业的角色页面打开流派推荐");
        var cells=layer.equipCellList;
        for(int n=0;n<cells.Count;n++)
        {
            var cell=cells[n];
            var rec=cell?.showEquipData;
            if(rec==null || cell.isInPool || !cell.gameObject.activeInHierarchy) continue;
            int id=rec.tEquipData?.id??rec.id;
            int word=rec.isRuneword ? rec.tRunewordsData?.id??-1 : 0;
            Cells.Add(cell);
            Needs.Add(new Need(id,rec.tEquipPartData?.id??rec.tEquipData?.part??-1,word));
            wanted.Add(id);
        }
        worn=Inventory.Slots(hero.heroEquipData.fieldList).ToList();
        foreach(var f in worn) Add(f.itemData,0,f);
        foreach(var f in Inventory.Slots(lord.lordBagData.fieldList)) Add(f.itemData,1,f);
        store=Inventory.Store;
        foreach(var page in Inventory.Pages(store?.storeBaseData))
            foreach(var f in Inventory.Slots(page.Fields)) Add(f.itemData,2,f,page.Page);
        var treasure=store?.storeTreaData;
        if(treasure!=null && treasure.IsUnlocked())
        {
            treasure.EnsureEquipGroupDic();
            var groups=treasure.equipGroupLookupDic;
            foreach(int q in new[]{(int)EItemQualityType.legend,(int)EItemQualityType.myth,(int)EItemQualityType.sets,(int)EItemQualityType.unique})
            {
                if(!treasure.IsQualityUnlocked(q)) continue;
                foreach(int id in wanted)
                {
                    var group=groups!=null && groups.ContainsKey(q) && groups[q].ContainsKey(id)
                        ? groups[q][id] : treasure.GetEquipGroupData(id,q);
                    var list=group?.equipList;
                    for(int k=0;k<(list?.Count??0);k++) Add(list[k],3,null,0,group);
                }
            }
        }
        Picks=Rules.Assign(Needs,pieces);
    }

    void Add(ItemData item,int place,ItemFieldData field,int page=0,EquipGroupData group=null)
    {
        var save=item?.saveItemData;
        if(save==null || save.type!=EItemType.equip || !wanted.Contains(save.id)) return;
        long key=Inventory.Key(item);
        if(!sources.TryAdd(key,new Source(item,field,page,group))) return;
        int part=item.itemEquipData?.tEquipPartData?.id??item.itemEquipData?.tEquipData?.part??-1;
        pieces.Add(new Piece(key,save.id,part,save.runewordsAffixData?.runewordsId??0,place,
            save.quality,save.level,save.forgeLevel,place==0 || hero.heroEquipData.CheckEquipLevel(item)));
    }

    internal string Wear(int only)
    {
        if(!Session.Top(layer) || lord.nowHeroData?.Pointer!=hero.Pointer)
            return "请先选中该角色，再打开流派推荐";
        var keep=Picks.Where(x=>x?.Place==0).Select(x=>x.Identity).ToHashSet();
        int done=0,miss=0,skip=0,already=0;
        string reason="";
        for(int n=0;n<Picks.Length;n++)
        {
            if(only>=0 && only!=n) continue;
            if(!Session.Top(layer) || lord.nowHeroData?.Pointer!=hero.Pointer) break;
            var p=Picks[n];
            if(p==null) {miss++; continue;}
            if(p.Place==0) {already++; continue;}
            var src=sources[p.Identity];
            var targets=worn.Where(f=>f.tEquipPartData?.id==p.Part && !keep.Contains(Inventory.Key(f.itemData)))
                .OrderBy(f=>f.itemData!=null).ToArray();
            if(!p.CanUse || targets.Length==0) {skip++;reason="等级或栏位不符";continue;}
            var field=src.Field;
            if(p.Place>=2)
            {
                var bag=Inventory.Slots(lord.lordBagData.fieldList).FirstOrDefault(f=>f.itemData==null);
                if(bag==null) {skip++;reason="请留一个背包空格";continue;}
                if(p.Place==2)
                {
                    if(!Inventory.Transfer(store.storeBaseData,src.Page,field,bag,p.Identity))
                    {skip++; reason="仓库取出失败"; continue;}
                    field=bag;
                }
                else
                {
                    if(!store.storeTreaData.TryTakeEquip(src.Group,src.Item))
                    {skip++;reason="珍藏取出失败";continue;}
                    field=Inventory.Slots(lord.lordBagData.fieldList).FirstOrDefault(f=>Inventory.Key(f.itemData)==p.Identity);
                }
            }
            bool success=false;
            foreach(var target in targets)
            {
                if(field==null || Inventory.Key(field.itemData)!=p.Identity) break;
                if(Inventory.Move(field,target,p.Identity)) {success=true;break;}
            }
            if(success) {keep.Add(p.Identity);done++;}
            else {
                skip++;reason="穿戴条件不符";
                if(p.Place==2 && field!=null && Inventory.Key(field.itemData)==p.Identity && src.Field.itemData==null)
                    Inventory.Transfer(store.storeBaseData,src.Page,field,src.Field,p.Identity);
                if(p.Place>=2 && Inventory.Key(field?.itemData)==p.Identity) reason+="，装备留在背包";
            }
        }
        return $"换上 {done} 件，已穿 {already} 件，缺少 {miss} 件"+(skip>0?$"，跳过 {skip} 件（{reason}）":"");
    }
}
