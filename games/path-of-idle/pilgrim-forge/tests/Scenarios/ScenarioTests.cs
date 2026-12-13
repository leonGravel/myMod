// Stand-ins only for testing the mod's decisions and call sequence without entering a real save.
using System;
using System.Collections.Generic;
using System.Linq;
using PilgrimForge;
using Fields = Il2CppSystem.Collections.Generic.List<ItemFieldData>;
namespace Il2CppSystem.Collections.Generic {class List<T>:System.Collections.Generic.List<T>{}}
namespace Il2CppInterop.Runtime.InteropTypes.Arrays {
 class Il2CppReferenceArray<T>:List<T>{
    public Il2CppReferenceArray(int n){}
    public static implicit operator T[](Il2CppReferenceArray<T> a) => a.ToArray();
 }
}
namespace UnityEngine { class Object { public static T FindObjectOfType<T>() where T:class => null; } }
class HeroTalentMod {public bool IsChangeMode=>false;}
class Token {static long next; public IntPtr Pointer=new IntPtr(++next);}
class Entry { public static void LogLine(string s){} public static void Error(Exception e)=>throw e; }
class ItemToolData{}
class LordBagData{}
namespace UnityEngine {static class Time {public static float realtimeSinceStartup;}}
namespace HarmonyLib {
 class Harmony {public Harmony(string id){} public void Patch(object a, HarmonyMethod postfix){}}
 class HarmonyMethod { public HarmonyMethod(Type t,string s){} }
 static class AccessTools {public static object Method(Type type,string name)=>null;}
}
class Session {public static bool active=true;public static bool Top(object o)=>active; public static void Tip(string msg)=>Console.WriteLine(msg);}
enum EHouseType {Store}
enum EToolType {equipBox}
enum EItemType {equip,tool}
enum EItemQualityType {legend,myth,sets,unique}
enum EResType {blood}
class Game {public static Manager dataMgr=new(),uiMgr=new();}
class Manager {public SeasonData nowSeasonData=new(); public void closeLayer(object o){}}
class SeasonData {public Town townData=new(); public LordData lordData=new();}
class Town {public House home=new();public House GetHouse(EHouseType type)=>home;public int blood=50;public int GetRes(EResType t)=>blood;}
class House {public bool IsLock()=>false; public HouseStoreData houseStoreData=new();}
class HouseStoreData {public StoreBaseData storeBaseData=new(); public Treasure storeTreaData=>null;}
class Treasure {
 public bool IsUnlocked()=>false;public void EnsureEquipGroupDic(){} public bool IsQualityUnlocked(int q)=>false;
 public Dictionary<int,Dictionary<int,EquipGroupData>> equipGroupLookupDic=>null;
 public EquipGroupData GetEquipGroupData(int id,int q)=>null;public bool TryTakeEquip(EquipGroupData g,ItemData i)=>false;
}
class EquipGroupData {public List<ItemData> equipList=>null;}
class Tab {public int storeIndex=>1;}
class StoreBaseData {
 public Dictionary<int,Fields> storeDic=new(){{0,new()},{1,new()}};
 public List<Tab> storePageList=new(){new Tab()}; public int nowStoreIndex=0;
 public int GetStorePageCount()=>2; public void SelectStoreIndex(int n)=>nowStoreIndex=n;
}
class ItemFieldData {public ItemData itemData; public Info tEquipPartData=new(){id=2};}
class ItemSys {
 public static ItemFieldData blocked;
 public static int MoveItem(ItemFieldData f,ItemFieldData t){
     if(t==blocked)return -1;
     (t.itemData,f.itemData)=(f.itemData,t.itemData);return 0;
 }
}
class Info:Token {
 public int id=100,level=1,jobId=1,quality=1,forgeLevel=0,runewordsId=0,part=2,count=3,type=0,talentRemainPoint=0;
 public string name="test";public bool isLock=false,isRuneword=false;
 public EItemType ItemType=EItemType.equip;
 public Info runewordsAffixData=>null;public Info tEquipPartData=>new(){id=2};public Info tEquipData=>this;
 public Info tRunewordsData=>null;public Info tToolData=>this;
}
class ItemSave:Info {public new EItemType type=>ItemType;}
class ItemData:Token {public bool isAutoSell;public ItemSave saveItemData=new();public Info itemEquipData=>saveItemData;public Info itemToolData=>saveItemData;}
class Bag {
 public Fields fieldList=new();
 public int calls;
 public bool unrelated,sell,delay;
 public ItemData delayed;
 public List<ItemData> UseToolCount(ItemData box,int n,bool show,bool notify){
    calls++;box.saveItemData.count--;
    var reward=new ItemData();
    if(sell){reward.isAutoSell=true;return new(){reward};}
    if(delay){delayed=reward;return new(){reward};}
    fieldList.First(f=>f.itemData==null).itemData=reward;
    return new(){unrelated?new ItemData():reward};
 }
}
class UseEquipBoxLayer {
 public ItemData box=new(){saveItemData=new(){ItemType=EItemType.tool}};
 public int useCount=3;public bool isOpening=>false;public int GetMaxUseCount()=>box.saveItemData.count;
 public bool IsBoxInInventory(Bag bag)=>box.saveItemData.count>0;
 public void RefreshCount(bool reset){}
}
class LordData:Token {public bool ShouldKeepEquip(ItemData i)=>!i.isAutoSell;public Bag lordWalletData=new();public Bag lordBagData=new();public HeroData nowHeroData=new();}
class HeroData:Token {
 public Info saveHeroData=new(); public Equipped heroEquipData=new();public HeroTalentData heroTalentData=new();
}
class Equipped {public Fields fieldList=new();public bool CheckEquipLevel(ItemData i)=>true;}
class ShowEquipCell {public Info showEquipData=new();public bool isInPool=>false;public ShowEquipCell gameObject=>this;public bool activeInHierarchy=>true;}
class BuildsLayer {public HeroData heroData=>Inventory.Season.lordData.nowHeroData;public Builds lordBuildsData=new();public List<ShowEquipCell> equipCellList=new();}
class Builds {
 public Info GetNowBuildsData()=>new();
 public Il2CppSystem.Collections.Generic.List<ShowTalentData> skillList=new(),masteryList=new();
}
class ShowTalentData {public Info tTalentData=new();}
class TalentData {
 public Info saveTalentData=new();public Info tTalentData=>saveTalentData;
 public bool isRuneWords=>false; public bool IsLock()=>false;public int GetTalentLevelCap()=>5;
}
class TreeMap:Dictionary<int,TalentData>{
 public new TreeMap Values=>this;
 public void CopyTo(List<TalentData> a,int n){a.AddRange(base.Values);}
}
class HeroTalentData {
 public TreeMap talentDic=new();public int resets;
 public int GetTalentMinSaveLevel(TalentData t)=>0;
 public int GetResetTalentPrice()=>15;
 public int ResetTalentPoint(){
   resets++; Inventory.Season.townData.blood-=15;
   foreach(var kv in talentDic){Inventory.Season.lordData.nowHeroData.saveHeroData.talentRemainPoint+=kv.Value.saveTalentData.level;kv.Value.saveTalentData.level=0;}
   return 0;
 }
 public void AddTalentPoint(TalentData t,int n){t.saveTalentData.level+=n;Inventory.Season.lordData.nowHeroData.saveHeroData.talentRemainPoint-=n;}
}
class Scenarios {
 static int count;
 static void Assert(bool ok,string msg){if(!ok) throw new Exception(msg);Console.WriteLine("PASS "+msg);count++;}
 static void Main(){
   var lord=Inventory.Season.lordData;var bag=lord.lordBagData;var store=Inventory.Store.storeBaseData;
   var hero=lord.nowHeroData;var build=new BuildsLayer();
   var old=new ItemData();var inBag=new ItemFieldData{itemData=old};
   bag.fieldList.Add(inBag);bag.fieldList.Add(new());
   var shelf=new ItemFieldData();store.storeDic[1].Add(shelf);
   var popup=new UseEquipBoxLayer();
   var batch=new Unpack(popup);
   Assert(!batch.Tick() && shelf.itemData!=null && inBag.itemData==old && store.nowStoreIndex==0,"store new reward and restore page");
   Assert(batch.Tick() && bag.calls==1,"full store stops before consuming another box");
   shelf.itemData=null;bag.unrelated=true;
   var mismatch=new Unpack(popup);mismatch.Tick();UnityEngine.Time.realtimeSinceStartup=2;
   Assert(mismatch.Tick() && bag.calls==2 && shelf.itemData==null,"unidentified reward left in bag");
   bag.fieldList[1].itemData=null;Session.active=false;
   Assert(new Unpack(popup).Tick() && bag.calls==2,"closing view stops job");
   Session.active=true;
   hero.heroEquipData.fieldList.Add(new());hero.heroEquipData.fieldList.Add(new());
   build.equipCellList.Add(new());build.equipCellList.Add(new());build.equipCellList.Add(new());
   var extra=new ItemData();shelf.itemData=extra;
   Console.WriteLine(new Outfit(build).Wear(-1));
   Assert(hero.heroEquipData.fieldList[0].itemData==old && hero.heroEquipData.fieldList[1].itemData==extra,"multi-slot equip bag plus warehouse");
   hero.heroEquipData.fieldList[1].itemData=null;shelf.itemData=extra;ItemSys.blocked=hero.heroEquipData.fieldList[1];
   Console.WriteLine(new Outfit(build).Wear(1));
   Assert(shelf.itemData==extra && hero.heroEquipData.fieldList[0].itemData==old,"failed gear change returned to page");
   var tree=hero.heroTalentData;
   tree.talentDic.Add(1,new(){saveTalentData=new(){id=1,level=4}});
   tree.talentDic.Add(2,new(){saveTalentData=new(){id=2,level=0}});
   build.lordBuildsData.skillList.Add(new(){tTalentData=new(){id=2}});
   var preview=new Talents(build);
   Assert(tree.resets==0 && preview.PaidReset,"preview does not reset");
   Inventory.Season.townData.blood=3;
   try {new Talents(build).Apply(preview.Stamp);} catch(InvalidOperationException){}
   Assert(tree.resets==0,"reject insufficient blood");
   Inventory.Season.townData.blood=50;hero.saveHeroData.talentRemainPoint=1;
   try {new Talents(build).Apply(preview.Stamp);}catch(InvalidOperationException){}
   Assert(tree.resets==0,"reject stale preview");
   var next=new Talents(build);next.Apply(next.Stamp);
   Assert(tree.resets==1 && tree.talentDic[2].saveTalentData.level==5 && hero.saveHeroData.talentRemainPoint==0,"reset and apply once");
   ItemSys.blocked=null;bag.unrelated=false;shelf.itemData=null;
   bag.fieldList.Clear();bag.fieldList.Add(new());bag.fieldList.Add(new());
   var oldGear=new ItemData();bag.fieldList[0].itemData=oldGear;
   var earned=new ItemData();var rewards=new Il2CppSystem.Collections.Generic.List<ItemData>{earned};
   var generated=typeof(BoxWatch).GetMethod("Generated",System.Reflection.BindingFlags.NonPublic|System.Reflection.BindingFlags.Static);
   void Track()=>generated.Invoke(null,new object[]{rewards});
   Track();Track();BoxWatch.Pump();
   Assert(shelf.itemData==null && bag.fieldList[0].itemData==oldGear,"no unrelated move while reward is pending");
   bag.fieldList[1].itemData=earned;BoxWatch.Pump();
   Assert(shelf.itemData==earned && bag.fieldList[1].itemData==null,"deferred native box deposit");
   shelf.itemData=null;bag.fieldList[1].itemData=earned;BoxWatch.Pump();
   Assert(shelf.itemData==null,"duplicate reward handled once");
   BoxWatch.Reset();BoxWatch.Enabled=false;Track();BoxWatch.Enabled=true;BoxWatch.Pump();
   Assert(shelf.itemData==null,"toggle disables native deposit");
   Track();bag.fieldList[1].itemData=null;UnityEngine.Time.realtimeSinceStartup+=3;BoxWatch.Pump();
   bag.fieldList[1].itemData=earned;BoxWatch.Pump();
   Assert(shelf.itemData==null,"expired reward discarded");
   var stack=new UseEquipBoxLayer().box;lord.lordWalletData.fieldList.Add(new(){itemData=stack});
   int calls=bag.calls;
   Assert(new Unpack(stack,1,()=>true).Tick() && bag.calls==calls,"full bag consumes no box");
   bag.fieldList[1].itemData=null;
   Assert(new Unpack(stack,1,()=>true).Tick() && bag.calls==calls+1 && stack.saveItemData.count==2 && shelf.itemData!=null && bag.fieldList[0].itemData==oldGear,"wallet one-click consumes exactly one and deposits it");
   shelf.itemData=null;bag.sell=true;var mixed=new Unpack(stack,2,()=>true);
   Assert(!mixed.Tick() && shelf.itemData==null && mixed.Progress.Contains("过滤 1"),"auto sell does not stop batch");
   bag.sell=false;bag.delay=true;
   Assert(!mixed.Tick() && bag.calls==calls+3 && shelf.itemData==null,"wait for delayed gear");
   bag.fieldList[1].itemData=bag.delayed;
   Assert(mixed.Tick() && shelf.itemData==bag.delayed && bag.calls==calls+3 && bag.fieldList[0].itemData==oldGear,"delayed transfer with no extra consumption");
   Console.WriteLine($"{count} scenario checks passed");
 }
}
