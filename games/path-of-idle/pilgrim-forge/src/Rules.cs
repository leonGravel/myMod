using System;
using System.Collections.Generic;
using System.Linq;

namespace PilgrimForge;

// Pure policy. An item occurrence may satisfy at most one recommendation.
internal record Need(int Id, int Part, int Word);
internal record Piece(long Identity, int Id, int Part, int Word, int Place, int Quality, int Level, int Forge, bool CanUse);
internal static class Rules
{
    internal static bool Matches(Need n, Piece p) => n.Id>0 && p.Id==n.Id && p.Part==n.Part &&
        (n.Word==0 || n.Word==p.Word);
    internal static Piece[] Assign(IReadOnlyList<Need> needs, IEnumerable<Piece> pieces)
    {
        var remaining=pieces.OrderByDescending(p=>p.Place==0).ThenByDescending(p=>p.CanUse)
            .ThenByDescending(p=>p.Quality).ThenByDescending(p=>p.Level).ThenByDescending(p=>p.Forge)
            .ThenBy(p=>p.Place).ToList();
        var result=new Piece[needs.Count];
        foreach(int n in Enumerable.Range(0,needs.Count).OrderByDescending(k=>needs[k].Word!=0))
        {
            var found=remaining.FirstOrDefault(p=>Matches(needs[n],p));
            if(found==null) continue;
            result[n]=found;
            remaining.RemoveAll(p=>p.Identity==found.Identity);
        }
        return result;
    }
    // One point to each target before subsequent rounds, never allocate to other nodes.
    internal static int[] Distribute(int points,int[] current,int[] caps)
    {
        int[] plan=new int[caps.Length];
        while(points>0)
        {
            int best=-1;
            for(int i=0;i<caps.Length;i++)
                if(current[i]+plan[i]<caps[i] && (best<0 || current[i]+plan[i]<current[best]+plan[best])) best=i;
            if(best<0) break;
            plan[best]++; points--;
        }
        return plan;
    }
    internal static bool CanOpen(int left,int stack,int bag,int storage,bool active,bool locked)
        => left>0 && stack>0 && bag>0 && storage>0 && active && !locked;
    internal static bool Fresh(long id,HashSet<long> previous,HashSet<long> rewards)
        => id!=0 && !previous.Contains(id) && rewards.Contains(id);
}
