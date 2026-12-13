using System;
using System.Linq;
using System.Collections.Generic;
using BepInEx;
using BepInEx.Unity.IL2CPP;
using BepInEx.Logging;
using UnityEngine;
using TMPro;

[assembly: System.Reflection.AssemblyVersion("1.2.0.0")]
[assembly: System.Reflection.AssemblyFileVersion("1.2.0.0")]
namespace PilgrimForge;

[BepInPlugin("io.pilgrimforge.poi","Pilgrim Forge","1.2.0")]
public sealed class Entry : BasePlugin
{
    static ManualLogSource logger;
    public override void Load()
    {
        logger=Log;
        AddComponent<ForgeLoop>();
        try {BoxWatch.Init();} catch(Exception e){Error(e);}
        LogLine("Ready | native BuildsLayer + UseEquipBoxLayer");
    }
    internal static void LogLine(string text)=>logger?.LogInfo(text);
    internal static void Error(Exception e)=>logger?.LogError(e);
}

public sealed class ForgeLoop : MonoBehaviour
{
    public ForgeLoop(IntPtr p):base(p) {}
    void Update()=>Session.Poll();
}

internal static class Session
{
    static BaseLayer focus;
    static readonly List<GameObject> buttons=new();
    static GameObject modal;
    static TextMeshProUGUI progress;
    static Unpack unpack;
    static float next;
    static string signature;
    static bool handling;
    internal static bool Top(BaseLayer layer)=>layer!=null && layer.gameObject.activeInHierarchy &&
        Game.uiMgr?.getTopLayer()?.Pointer==layer.Pointer;
    internal static void Tip(string msg)
    {
        Entry.LogLine(msg);
        Game.uiMgr?.ShowTip(msg);
    }
    internal static void Guard(Action operation)
    {
        if(handling || (!Top(focus) && !BoxMenu.IsVisible)) return;
        handling=true;
        try {operation();}
        catch(Exception ex) {Entry.Error(ex); Tip(ex is InvalidOperationException?ex.Message:"操作已停止，请检查游戏状态和日志");}
        finally {handling=false;next=0;}
    }
    static void Dismiss()
    {
        Widgets.Erase(modal); modal=null; progress=null;
    }
    static void Clear()
    {
        foreach(var go in buttons) Widgets.Erase(go);
        buttons.Clear(); signature=null;
    }
    static void Stop()
    {
        var job=unpack;unpack=null;Dismiss();
        job?.End("已停止");
    }
    internal static void Poll()
    {
        float now=Time.realtimeSinceStartup;
        BoxWatch.Pump();
        if(now<next) return;
        next=now+.2f;
        try {
            if(unpack!=null)
            {
                if(unpack.Tick()) {unpack=null;Dismiss();Clear();}
                else {
                    if(progress!=null) progress.text=unpack.Progress+"\n装备逐件存入普通仓库，空间不足时停止";
                    next=now+.045f;
                }
                return;
            }
            BoxMenu.Sync();
            var top=Game.uiMgr?.getTopLayer();
            if(!ReferenceEquals(focus,null) && (focus==null || top==null || top.Pointer!=focus.Pointer || !focus.gameObject.activeInHierarchy))
            {Dismiss();Clear();focus=null;}
            if(top==null || !top.gameObject.activeInHierarchy) return;
            var build=top.TryCast<BuildsLayer>();
            var box=top.TryCast<UseEquipBoxLayer>();
            if(build==null && box==null) return;
            focus=top;
            if(modal!=null) return;
            if(build!=null && build.equipCellList!=null && build.lordBuildsData?.GetNowBuildsData()!=null)
            {
                DrawBuild(build);
                next=now+.55f;
            }
            else if(box!=null) DrawBox(box);
        } catch(Exception e) {
            Entry.Error(e);
            if(unpack!=null) {unpack=null;try {Tip("开箱已中止，请检查背包");}catch{}}
            Dismiss();Clear();focus=null;next=now+3f;
        }
    }

    static void DrawBuild(BuildsLayer b)
    {
        var snapshot=new Outfit(b);
        var key=b.lordBuildsData.GetNowBuildsData().id+"|"+b.heroData?.Pointer+"|"+
            string.Join(";",snapshot.Cells.Select((cell,k)=>$"{cell.Pointer}/{snapshot.Needs[k]}/{snapshot.Picks[k]}"));
        if(key==signature && buttons.All(btn=>btn!=null)) return;
        Clear();
        var ui=new Widgets(b.nameText,b.applyBuildBt);
        void Wear(int k)
        {
            if(!Top(b) || modal!=null) return;
            var latest=new Outfit(b);
            if(b.lordBuildsData.GetNowBuildsData().id.ToString()!=key.Split('|')[0] ||
                (k>=0 && (k>=latest.Needs.Count || latest.Needs[k]!=snapshot.Needs[k] ||
                latest.Picks[k]?.Identity!=snapshot.Picks[k]?.Identity)))
            {Tip("推荐或装备已变化，请重新选择");Clear();return;}
            Tip(latest.Wear(k));Clear();
        }
        for(int k=0;k<snapshot.Cells.Count;k++)
        {
            int index=k;
            var p=snapshot.Picks[k];
            string text=p?.Place switch {0=>"已穿戴",1=>"背包·换上",2=>"仓库·换上",3=>"珍藏·换上",_=>"未拥有"};
            Color tint=p==null?Widgets.Red:p.Place==0?Widgets.Gold:Widgets.Green;
            var cell=snapshot.Cells[k];
            buttons.Add(ui.ActionButton(cell.transform,text,0,-39,109,33,21,tint,p!=null && p.Place!=0 ? ()=>Wear(index):null,true));
        }
        buttons.Add(ui.ActionButton(b.equipRoot.transform.parent,"穿戴整套",477,64,212,50,28,Widgets.Cream,()=>Wear(-1)));
        buttons.Add(ui.ActionButton(b.masteryRoot.transform.parent,"应用推荐天赋",457,64,252,50,28,Widgets.Cream,()=>{
            if(modal!=null || !Top(b)) return;
            var plan=new Talents(b);
            modal=ui.Modal(b.GetComponent<RectTransform>(),"应用推荐天赋",plan.Preview,plan.PaidReset?"确认重置并加点":"确认加点",
                ()=>{Dismiss();new Talents(b).Apply(plan.Stamp);},Dismiss);
        }));
        signature=key;
        Entry.LogLine($"Build {b.lordBuildsData.GetNowBuildsData().id}: {snapshot.Cells.Count} cells, {snapshot.Picks.Count(p=>p!=null)} matched");
    }

    internal static void Start(Unpack job,Widgets ui,RectTransform root)
    {
        if(unpack!=null || modal!=null) return;
        modal=ui.Modal(root,"开箱并入库",job.Progress+"\n仅存入本次获得的装备",null,null,Stop);
        var labels=modal.GetComponentsInChildren<TextMeshProUGUI>(true);
        if(labels.Length>1) progress=labels[1];
        unpack=job;
    }

    static void DrawBox(UseEquipBoxLayer b)
    {
        if(b.box?.itemToolData?.tToolData?.type!=(int)EToolType.equipBox || b.isOpening || b.useButton==null || !b.useButton.activeInHierarchy) {Clear();return;}
        if(signature=="box" && buttons.Count>0 && buttons[0]!=null) return;
        Clear();
        var donor=b.useButton;
        var ui=new Widgets(b.titleText,donor);
        var parent=donor.transform.parent;
        // Center of the existing footer remains the normal Use button.
        buttons.Add(ui.ActionButton(parent,"开箱并入库",224,-203,222,76,30,Widgets.Gold,()=>{
            if(modal!=null || unpack!=null || b.isOpening || !Top(b)) return;
            var job=new Unpack(b);
            Start(job,ui,b.GetComponent<RectTransform>());
        }));
        signature="box";
        Entry.LogLine("Equipment box action ready");
    }
}
