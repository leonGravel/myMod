using System;
using UnityEngine;
using UnityEngine.UI;
using UnityEngine.Events;
using TMPro;
using Il2CppInterop.Runtime;
using Object=UnityEngine.Object;

namespace PilgrimForge;

// Copy appearance only. Never clone a prefab button's serialized OnClick.
internal sealed class Widgets
{
    readonly TextMeshProUGUI sample;
    readonly Image skin;
    internal static Color Cream=new(1f,.89f,.66f,1);
    internal static Color Gold=new(1f,.79f,.29f,1);
    internal static Color Green=new(.52f,1f,.64f,1);
    internal static Color Red=new(1f,.53f,.47f,1);
    internal Widgets(TextMeshProUGUI font,GameObject donor)
    {
        sample=donor?.GetComponentInChildren<TextMeshProUGUI>(true)??font;
        skin=donor?.GetComponent<Image>();
    }
    internal static RectTransform Node(Transform parent,string name,float x,float y,float w,float h)
    {
        var go=new GameObject("PF."+name,new Il2CppSystem.Type[]{Il2CppType.Of<RectTransform>()});
        var rt=go.GetComponent<RectTransform>();
        rt.SetParent(parent,false);
        rt.anchorMin=rt.anchorMax=rt.pivot=new Vector2(.5f,.5f);
        rt.sizeDelta=new Vector2(w,h);
        rt.anchoredPosition=new Vector2(x,y);
        rt.localScale=Vector3.one;
        return rt;
    }
    internal TextMeshProUGUI Text(Transform parent,string value,float size,Color color,float x,float y,float w,float h,bool wrap=false)
    {
        var t=Node(parent,"Label",x,y,w,h).gameObject.AddComponent<TextMeshProUGUI>();
        t.font=sample.font;
        t.fontSharedMaterial=sample.fontSharedMaterial;
        t.enableWordWrapping=wrap;
        t.alignment=TextAlignmentOptions.Center;
        t.richText=false;
        t.color=color;
        t.raycastTarget=false;
        t.fontSizeMin=size*.68f;
        t.fontSizeMax=size;
        t.fontSize=size;
        t.enableAutoSizing=true;
        t.text=value;
        return t;
    }
    internal GameObject ActionButton(Transform parent,string value,float x,float y,float w,float h,float size,Color tint,Action action,bool badge=false)
    {
        var rt=Node(parent,"Button",x,y,w,h);
        var go=rt.gameObject;
        var img=go.AddComponent<Image>();
        if(!badge && skin!=null && skin.sprite!=null) {img.sprite=skin.sprite;img.type=skin.type;img.color=skin.color;}
        else img.color=new Color(.09f,.065f,.065f,.96f);
        img.raycastTarget=action!=null;
        Text(rt,value,size,tint,0,0,w-6,h-2);
        if(action!=null)
        {
            var btn=go.AddComponent<Button>();
            btn.targetGraphic=img;
            var nav=btn.navigation; nav.mode=Navigation.Mode.None; btn.navigation=nav;
            btn.onClick.AddListener((UnityAction)(Action)(()=>Session.Guard(action)));
        }
        return go;
    }
    internal GameObject Modal(RectTransform parent,string title,string body,string yes,Action confirm,Action cancel)
    {
        var cover=Node(parent,"Modal",0,0,6000,4000);
        cover.gameObject.AddComponent<Image>().color=new Color(0,0,0,.76f);
        var edge=Node(cover,"Frame",0,0,938,474);
        edge.gameObject.AddComponent<Image>().color=new Color(.62f,.47f,.29f,1);
        var board=Node(edge,"Panel",0,0,928,464);
        board.gameObject.AddComponent<Image>().color=new Color(.112f,.09f,.093f,1);
        Text(board,title,37,Gold,0,179,870,64);
        Text(board,body,29,Cream,0,17,855,244,true);
        if(confirm!=null) ActionButton(board,yes,158,-164,245,66,30,Gold,confirm);
        ActionButton(board,confirm==null?"停止开箱":"取消",confirm==null?0:-158,-164,245,66,30,Cream,cancel);
        return cover.gameObject;
    }
    internal static void Erase(GameObject go)
    {
        if(go==null) return;
        go.SetActive(false); Object.Destroy(go);
    }
}
