using System;
using System.Collections.Generic;
using System.Linq;
using UnityEngine;
using TMPro;
namespace PilgrimForge;

internal static class BoxMenu
{
    static HeroBagMod bag;
    static GameObject button,panel;
    static Widgets ui;
    static bool logged;
    internal static bool IsVisible => bag!=null && bag.gameObject.activeInHierarchy &&
        bag.filterBtn!=null && bag.filterBtn.gameObject.activeInHierarchy && Game.uiMgr?.getTopLayer()==null;
    internal static void Close() { Widgets.Erase(panel);panel=null; }
    internal static void Sync()
    {
        var page=Game.gameScene?.heroPageCell;
        var current=page?.heroBagMod;
        if(current==null || !current.gameObject.activeInHierarchy || current.filterBtn==null ||
           !current.filterBtn.gameObject.activeInHierarchy || (current.putInBtn!=null && current.putInBtn.gameObject.activeInHierarchy) ||
           Game.uiMgr?.getTopLayer()!=null || page.IsDetailOrTalentPageOpen())
        {
            Close();Widgets.Erase(button);button=null;bag=null;return;
        }
        if(button!=null && current.Pointer==bag?.Pointer) return;
        Close();Widgets.Erase(button);bag=current;
        var donor=bag.filterBtn.gameObject;
        ui=new Widgets(donor.GetComponentInChildren<TextMeshProUGUI>(true),donor);
        button=ui.ActionButton(bag.transform,"开箱入库",-2,-240,142,48,26,Widgets.Cream,()=>Show(0));
        if(!logged)
        {
            logged=true;
            var items=Boxes();
            Entry.LogLine($"背包开箱入口已就绪 · {items.Length} 组装备箱 · 空位 {Inventory.Slots(Inventory.Season.lordData.lordBagData.fieldList).Count(x=>x.itemData==null)}");
        }
    }
    static ItemData[] Boxes()
    {
        var lord=Inventory.Season.lordData;
        return Inventory.Slots(lord.lordWalletData?.fieldList).Concat(Inventory.Slots(lord.lordBagData.fieldList))
            .Select(f=>f.itemData).Where(item=>Unpack.IsBox(item) && !item.saveItemData.isLock && item.saveItemData.count>0)
            .GroupBy(Inventory.Key).Select(group=>group.First())
            .OrderByDescending(item=>item.saveItemData.level).ThenBy(item=>item.saveItemData.id).ToArray();
    }
    static RectTransform Root()=>Game.gameScene.heroPageCell.GetComponent<RectTransform>();
    static void Show(int index)
    {
        if(!IsVisible) return;
        Close();
        var boxes=Boxes();
        const int rows=7;
        int pages=Math.Max(1,(boxes.Length+rows-1)/rows);
        int page=Math.Clamp(index,0,pages-1);
        int free=Inventory.Slots(Inventory.Season.lordData.lordBagData.fieldList).Count(f=>f.itemData==null);
        int available=Inventory.Pages(Inventory.Store?.storeBaseData).Sum(p=>Inventory.Slots(p.Fields).Count(f=>f.itemData==null));
        var bg=Widgets.Node(Root(),"BoxList",0,0,6400,4200);
        panel=bg.gameObject;
        panel.AddComponent<UnityEngine.UI.Image>().color=new Color(0,0,0,.74f);
        var edge=Widgets.Node(bg,"Frame",0,0,1168,932);
        edge.gameObject.AddComponent<UnityEngine.UI.Image>().color=new Color(.54f,.39f,.21f,1);
        var board=Widgets.Node(edge,"Board",0,0,1158,922);
        board.gameObject.AddComponent<UnityEngine.UI.Image>().color=new Color(.108f,.083f,.079f,1);
        ui.Text(board,"开箱入库",39,Widgets.Gold,0,402,400,66);
        ui.ActionButton(board,"关闭",478,401,140,58,30,Widgets.Cream,Close);
        string status=BoxWatch.HookReady?(BoxWatch.Enabled?"右键入库 · 开":"右键入库 · 关"):"仅支持本面板";
        Action toggle=null;
        if(BoxWatch.HookReady) toggle=()=>{BoxWatch.Enabled=!BoxWatch.Enabled;BoxWatch.Reset();Show(page);};
        ui.ActionButton(board,status,-401,401,268,58,28,BoxWatch.Enabled?Widgets.Green:Widgets.Cream,toggle);
        bool ready=free>0 && available>0;
        string tip=free<1?"请先腾出一个背包空格":available<1?"普通仓库未解锁或已满":"沿用游戏过滤，仅入库本次保留的装备";
        ui.Text(board,$"背包空格 {free}   ·   普通仓库空格 {available}   ·   {tip}",26,ready?Widgets.Cream:Widgets.Red,0,321,1100,48);
        if(boxes.Length==0) ui.Text(board,"没有可用的装备箱",32,Widgets.Cream,0,0,700,80);
        for(int row=0;row<rows && row+page*rows<boxes.Length;row++)
        {
            var item=boxes[page*rows+row];
            int count=item.saveItemData.count;
            int y=236-row*85;
            ui.Text(board,$"{item.itemToolData.tToolData.name}  Lv.{item.saveItemData.level}  × {count}",32,Widgets.Cream,-302,y,472,68);
            void Choice(int number,string label,int x)
            {
                if(number>count) return;
                Action click=null;
                if(ready) click=()=>{
                    if(!IsVisible || panel==null) return;
                    if(!Boxes().Any(b=>b.Pointer==item.Pointer && b.saveItemData.count>=number))
                    {Show(page);Session.Tip("数量已改变，请重新选择");return;}
                    var job=new Unpack(item,number,()=>IsVisible);
                    Close(); Session.Start(job,ui,Root());
                };
                ui.ActionButton(board,label,x,y,135,60,30,ready?Widgets.Cream:Color.gray,click);
            }
            Choice(1,"开 1",18);
            Choice(10,"开 10",169);
            Choice(100,"开 100",320);
            if(count!=1 && count!=10 && count!=100) Choice(count,"整组",471);
        }
        if(page>0) ui.ActionButton(board,"上一页",-240,-376,176,64,30,Widgets.Cream,()=>Show(page-1));
        ui.Text(board,$"{page+1} / {pages}",30,Widgets.Gold,0,-376,200,64);
        if(page+1<pages) ui.ActionButton(board,"下一页",240,-376,176,64,30,Widgets.Cream,()=>Show(page+1));
    }
}
