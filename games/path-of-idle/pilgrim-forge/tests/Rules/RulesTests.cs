using System;
using System.Collections.Generic;
using System.Linq;
using PilgrimForge;

class RulesTests
{
    static int assertions;
    static void Check(bool ok,string description)
    {
        if(!ok) throw new Exception(description);
        assertions++; Console.WriteLine("PASS "+description);
    }
    static void Main()
    {
        var ring=new Need(100,2,0);
        var a=new Piece(1,100,2,0,0,2,5,0,true);
        var b=new Piece(2,100,2,0,2,5,30,0,true);
        var c=b with {Identity=3,Word=16,Place=3};
        var chosen=Rules.Assign(new[]{ring,ring,ring},new[]{b,a,a});
        Check(chosen[0]==a && chosen[1]==b && chosen[2]==null,"two rings and no duplicate");
        Check(Rules.Assign(new[]{ring,ring with {Word=16}},new[]{c,b})[1]==c,"reserve exact runeword");
        Check(Rules.Assign(new[]{ring with {Word=7}},new[]{c,b})[0]==null,"wrong runeword");
        Check(Rules.Assign(new[]{ring with {Part=9}},new[]{a})[0]==null,"wrong part");
        Check(Rules.Assign(new[]{ring},new[]{b,b with {Identity=6,CanUse=false,Level=70}})[0]==b,"usable first");
        Check(Rules.Assign(new[]{ring},new[]{b,b with {Identity=6,Place=1}})[0].Identity==6,"prefer bag on tie");
        Check(Rules.Distribute(7,new[]{0,0,0},new[]{1,4,4}).SequenceEqual(new[]{1,3,3}),"respect caps");
        Check(Rules.Distribute(2,new[]{0,0,0},new[]{2,2,2}).SequenceEqual(new[]{1,1,0}),"scarce points");
        Check(Rules.Distribute(12,new[]{0,0},new[]{2,5}).Sum()==7,"extra points stay unspent");
        Check(Rules.Distribute(2,new[]{3,0},new[]{4,4}).SequenceEqual(new[]{0,2}),"keep existing levels");
        Check(Rules.CanOpen(1,1,1,1,true,false),"space available");
        Check(!Rules.CanOpen(1,1,1,0,true,false),"full storage");
        Check(!Rules.CanOpen(1,1,0,1,true,false),"full bag");
        Check(!Rules.CanOpen(1,1,1,1,false,false),"popup closed");
        Check(!Rules.CanOpen(1,1,1,1,true,true),"locked box");
        Check(!Rules.CanOpen(0,1,1,1,true,false),"stop at quantity");
        Check(!Rules.CanOpen(1,0,1,1,true,false),"empty stack");
        var old=new HashSet<long>{1,3}; var loot=new HashSet<long>{2,3};
        Check(Rules.Fresh(2,old,loot),"own reward");
        Check(!Rules.Fresh(1,old,loot)&&!Rules.Fresh(3,old,loot),"preserve existing items");
        Check(!Rules.Fresh(4,old,loot),"ignore unrelated drop");
        Console.WriteLine($"{assertions} assertions passed");
    }
}
