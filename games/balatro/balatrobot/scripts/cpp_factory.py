"""BalatroBot Completionist++ (C++) Two-Stage Gold Sticker Factory.

Two-stage automatic strategy via BalatroBot's JSON-RPC 2.0 API + live JokerWeights:
  - Stage 1 (Normal unstickered Jokers > 0): CHECKERED Deck Gold Stake
      * High winrate Flush Photochad engine (Smiley + Photo + Chad + Blueprint + Brainstorm)
      * Negative slot expansion: skips tag_negative (switching weights to unstickered pool BEFORE skip),
        buys Negative carry jokers (freeing normal slots), and takes 1x c_ectoplasm (+1 permanent slot)
      * Parallel Legendary hunting: opens Spectral/Arcana packs and skips tag_charm/tag_ethereal;
        automatically sells a non-core slot inside packs if full when c_soul appears!
  - Stage 2 (Normal unstickered == 0, only Legendaries left): ANAGLYPH Deck Gold Stake
      * Stacks Boss Double Tags and skips tag_charm / tag_ethereal to burst-open 3-7 Mega Arcana /
        Spectral packs at once, sniping remaining Gold-Stake Legendaries via c_soul.

Usage:
  python cpp_factory.py --minutes 180
"""
import argparse
import os
import subprocess
import sys
import time
from collections import Counter
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
from agent import BalatroClient, RpcError, find_game_exe

LEGENDARIES = {"j_caino", "j_triboulet", "j_yorick", "j_chicot", "j_perkeo"}
RARE_JOKERS = {
    "j_dna", "j_vagabond", "j_baron", "j_obelisk", "j_baseball", "j_ancient",
    "j_campfire", "j_blueprint", "j_wee", "j_hit_the_road", "j_duo", "j_trio",
    "j_family", "j_order", "j_tribe", "j_stuntman", "j_invisible", "j_brainstorm",
    "j_drivers_license", "j_burnt",
}
# Vanilla Balatro enhancement_gate Jokers: CANNOT appear in shop unless >=1 card in deck has that enhancement!
ENHANCEMENT_GATES = {
    "j_lucky_cat": ("LUCKY", "c_magician"),
    "j_steel_joker": ("STEEL", "c_chariot"),
    "j_stone": ("STONE", "c_tower"),
    "j_ticket": ("GOLD", "c_devil"),
    "j_glass": ("GLASS", "c_justice"),
}
RANK_CHIPS = {"2": 2, "3": 3, "4": 4, "5": 5, "6": 6, "7": 7, "8": 8, "9": 9, "T": 10, "10": 10, "J": 10, "Q": 10, "K": 10, "A": 11}

CARRY_WEIGHTS = {
    "j_smiley": 50, "j_photograph": 50, "j_hanging_chad": 50,
    "j_blueprint": 50, "j_brainstorm": 50,
    "j_gros_michel": 20, "j_cavendish": 50,
    "j_card_sharp": 50,
}
CARRY_RANK = {
    "j_photograph": 12, "j_hanging_chad": 12,
    "j_blueprint": 11, "j_brainstorm": 11,
    "j_smiley": 10, "j_cavendish": 9, "j_card_sharp": 8,
    "j_gros_michel": 5,
}
CORE_PROTECT = {"j_photograph", "j_hanging_chad", "j_blueprint", "j_brainstorm"}


def log(msg: str) -> None:
    print(f"[{time.strftime('%H:%M:%S')}] {msg}", flush=True)


def card_mod(c):
    mod = c.get("modifier")
    return mod if isinstance(mod, dict) else {}


def card_state(c):
    st = c.get("state")
    return st if isinstance(st, dict) else {}


def is_eternal(j): return bool(card_mod(j).get("eternal"))
def is_perishable(j): return bool(card_mod(j).get("perishable"))
def is_rental(j): return bool(card_mod(j).get("rental"))
def is_debuffed(j): return bool(card_state(j).get("debuff"))
def is_negative(j): return card_mod(j).get("edition") == "NEGATIVE"
def c_rank(c): return (c.get("value") or {}).get("rank", "")
def c_suit(c): return (c.get("value") or {}).get("suit", "")


def card_play_bonus(c):
    m = card_mod(c)
    enh = m.get("enhancement", "")
    sc = RANK_CHIPS.get(c_rank(c), 0)
    if enh == "GLASS": sc += 700
    elif enh == "MULT": sc += 160
    elif enh == "LUCKY": sc += 90
    elif enh == "BONUS": sc += 70
    elif enh == "STEEL": sc -= 250
    if m.get("seal") == "BLUE": sc -= 350
    if m.get("seal") == "RED": sc += 150
    if card_state(c).get("debuff"): sc -= 500
    return sc


def pick_photochad_action(hand, discards_left, must_play_5=False, banned_types=None):
    banned = banned_types or set()
    faces = [i for i, c in enumerate(hand) if c_rank(c) in ("K", "Q", "J") and not card_state(c).get("debuff")]
    faces_by_power = sorted(faces, key=lambda i: (-card_play_bonus(hand[i]), i))
    n = len(hand)
    if not faces:
        if discards_left > 0:
            return ("discard", list(range(min(5, n))), None)
        return ("play", list(range(min(5, n))), None)

    by_suit = {}
    for i, c in enumerate(hand):
        if card_state(c).get("debuff"): continue
        s = c_suit(c)
        if s: by_suit.setdefault(s, []).append(i)

    if "Flush" not in banned:
        best_fl_suit, best_fl_face, best_fl_sc = None, None, -10**9
        for s, idxs in by_suit.items():
            s_faces = [i for i in idxs if i in faces]
            if len(idxs) >= 5 and s_faces:
                bf = max(s_faces, key=lambda i: card_play_bonus(hand[i]))
                sc = card_play_bonus(hand[bf]) + len(idxs)
                if sc > best_fl_sc:
                    best_fl_sc, best_fl_suit, best_fl_face = sc, s, bf
        if best_fl_suit is not None:
            idxs = by_suit[best_fl_suit]
            others = sorted([i for i in idxs if i != best_fl_face], key=lambda i: -card_play_bonus(hand[i]))[:4]
            chosen = sorted([best_fl_face] + others)
            if chosen[0] != best_fl_face:
                return ("rearrange_hand", [best_fl_face] + [i for i in range(n) if i != best_fl_face], None)
            return ("play", chosen, "Flush")

    best_f = faces_by_power[0]
    best_f_mod = card_mod(hand[best_f])
    if best_f_mod.get("enhancement") in ("GLASS", "MULT") or best_f_mod.get("seal") == "RED":
        same_r = [i for i in faces if c_rank(hand[i]) == c_rank(hand[best_f])]
        if len(same_r) >= 2 and "Pair" not in banned:
            ch = sorted([best_f, next(i for i in same_r if i != best_f)])
            if ch[0] != best_f:
                return ("rearrange_hand", [best_f] + [i for i in range(n) if i != best_f], None)
            if must_play_5 and n >= 5:
                extras = [i for i in range(n) if i not in ch and i > best_f] + [i for i in range(n) if i not in ch and i < best_f]
                ch = sorted(ch + extras[:3])
            return ("play", ch, "Pair")

    by_rank = {}
    for i in faces:
        by_rank.setdefault(c_rank(hand[i]), []).append(i)
    for r in ("K", "Q", "J"):
        if len(by_rank.get(r, [])) >= 3 and "Three of a Kind" not in banned:
            ch = by_rank[r][:3]
            if must_play_5 and n >= 5: ch = sorted(ch + [i for i in range(n) if i not in ch][:2])
            return ("play", ch, "Three of a Kind")
    if "Pair" not in banned:
        for r in ("K", "Q", "J"):
            if len(by_rank.get(r, [])) >= 2:
                ch = by_rank[r][:2]
                if must_play_5 and n >= 5: ch = sorted(ch + [i for i in range(n) if i not in ch][:3])
                return ("play", ch, "Pair")

    if discards_left > 0:
        best_s = None
        for s, idxs in by_suit.items():
            if any(i in faces for i in idxs) and len(idxs) >= 3:
                if best_s is None or len(idxs) > len(by_suit[best_s]): best_s = s
        if best_s:
            disc = [i for i in range(n) if i not in by_suit[best_s]]
            if disc: return ("discard", disc[:5], None)
        disc = [i for i in range(n) if i not in faces]
        if disc: return ("discard", disc[:5], None)

    if "High Card" not in banned:
        ch = [best_f]
        if must_play_5 and n >= 5: ch = sorted(ch + [i for i in range(n) if i not in ch][:4])
        return ("play", ch, "High Card")
    return None


def arrange_jokers(jokers):
    if len(jokers) < 2: return None
    jks = [c.get("center_key") or c.get("key") for c in jokers]
    if "j_photograph" not in jks: return None
    bps = [i for i, k in enumerate(jks) if k == "j_blueprint"]
    bss = [i for i, k in enumerate(jks) if k == "j_brainstorm"]
    ph = [i for i, k in enumerate(jks) if k == "j_photograph"]
    sm = [i for i, k in enumerate(jks) if k == "j_smiley"]
    # Also put Triboulet right next to Photograph if owned!
    tr = [i for i, k in enumerate(jks) if k == "j_triboulet"]
    special = set(bps + bss + ph + sm + tr)
    rest = [i for i in range(len(jks)) if i not in special]
    perm = (bps + tr + ph + sm + rest + bss) if bss else (sm + bps + tr + ph + rest)
    return perm if perm != list(range(len(jks))) else None


def use_consumables(client, gs, in_shop=False, ectoplasm_used=0, gate_tarots=None):
    gate_tarots = gate_tarots or set()
    hand = (gs.get("hand") or {}).get("cards") or []
    j_cnt = gs.get("jokers", {}).get("count", 0)
    j_lim = gs.get("jokers", {}).get("limit", 5)
    used_v = gs.get("used_vouchers")
    paint_bonus = (1 if isinstance(used_v, dict) and "v_paint_brush" in used_v else 0) + (1 if isinstance(used_v, dict) and "v_palette" in used_v else 0)

    for idx, con in enumerate(gs["consumables"]["cards"]):
        ck = con.get("center_key") or con.get("key")
        if ck == "c_soul" and j_cnt < j_lim:
            try: client.call("use", {"consumable": idx}); return "SOUL"
            except RpcError: pass
        if ck == "c_ectoplasm" and j_cnt >= 2 and ectoplasm_used < (1 + paint_bonus):
            try: client.call("use", {"consumable": idx}); return "ECTO"
            except RpcError: pass
        if con["set"] == "PLANET" or ck in ("c_hermit", "c_temperance", "c_high_priestess", "c_emperor", "c_fool"):
            try: client.call("use", {"consumable": idx}); return "USED"
            except RpcError: pass
        if not in_shop and hand and (ck in ("c_justice", "c_empress", "c_heirophant", "c_chariot", "c_magician", "c_devil", "c_tower") or ck in gate_tarots):
            if ck == "c_tower":
                # Put Stone on a non-Face low card so we never overwrite K/Q/J!
                cands = [i for i, c in enumerate(hand) if c_rank(c) not in ("K", "Q", "J") and not card_mod(c).get("enhancement")]
                if not cands: cands = [0]
                targs = [cands[-1]]
            else:
                cands = [i for i, c in enumerate(hand) if c_rank(c) in ("K", "Q", "J") and not card_mod(c).get("enhancement")]
                if not cands: cands = [i for i, c in enumerate(hand) if not card_mod(c).get("enhancement")] or [0]
                targs = cands[:2] if ck in ("c_empress", "c_heirophant", "c_magician") else [cands[0]]
            try: client.call("use", {"consumable": idx, "cards": targs}); return f"GATE:{ck}"
            except RpcError: pass
    return None


def find_sellable_for_passenger(jokers, jks, unstickered_set, can_drop_smiley=False, for_soul=False):
    """Find a non-Eternal, non-Negative joker index we can safely sell to free 1 normal slot.
    Also sells non-Negative duplicates of CORE_PROTECT if we hold >= 2 copies (e.g. Negative + normal)!"""
    counts = Counter(jks)
    cands = []
    for si, sj in enumerate(jokers):
        if is_eternal(sj) or is_negative(sj):
            continue
        sk = jks[si]
        # Never sell an unstickered Legendary!
        if sk in LEGENDARIES and sk in unstickered_set:
            continue
        # Never sell a normal unstickered passenger unless we're making room for an ultra-rare c_soul Legendary!
        if sk in unstickered_set and not for_soul:
            continue
        # Protect our last copy of Photograph / Hanging Chad (and Blueprint/Brainstorm unless duplicate & for_soul)
        if sk in ("j_photograph", "j_hanging_chad") and counts[sk] < 2:
            continue
        if sk in ("j_blueprint", "j_brainstorm") and not (for_soul and counts[sk] >= 2):
            continue
        if sk == "j_smiley" and not (can_drop_smiley or for_soul or counts[sk] >= 2):
            continue
        # Priority to sell first: already-stickered filler (0), duplicate core (1), normal passenger for Soul (2)
        prio = (2 if sk in unstickered_set else (1 if sk in CORE_PROTECT else 0), CARRY_RANK.get(sk, 0))
        cands.append((prio, si))
    cands.sort(key=lambda x: x[0])
    return cands[0][1] if cands else None


def play_cpp_run(client, unstickered_set, deck="CHECKERED"):
    normal_pool_all = [k for k in sorted(unstickered_set) if k not in LEGENDARIES]
    need_leg = bool(unstickered_set & LEGENDARIES)
    need_rare = bool(unstickered_set & RARE_JOKERS)
    legendary_only_stage = (len(normal_pool_all) == 0 and need_leg)
    endgame_sniper = (0 < len(normal_pool_all) <= 12)

    # Track enhancement_gate requirements for remaining unstickered jokers!
    unlocked_gates = set()  # enhancements already added to deck in this run (e.g. "LUCKY", "STEEL", "STONE", "GOLD")
    needed_gate_enh = {ENHANCEMENT_GATES[k][0] for k in normal_pool_all if k in ENHANCEMENT_GATES}
    tarot_to_enh = {v[1]: v[0] for v in ENHANCEMENT_GATES.values()}

    weights_mode = "CARRY"
    pending_negative_tag = False
    ectoplasm_used = 0
    client.call("weights", {"weights": CARRY_WEIGHTS, "replace": True, "enabled": True})

    def switch_to_passenger_weights(jk_set):
        nonlocal weights_mode
        pool = [k for k in normal_pool_all if k not in jk_set and k != "j_cavendish"]
        if not pool:
            return False
        step = max(1, len(pool) // 18)
        cands = pool[::step][:18]
        client.call("weights", {"weights": {k: 50 for k in cands}, "replace": True, "enabled": True})
        weights_mode = "PASSENGER"
        return True

    if client.call("gamestate")["state"] != "MENU":
        client.call("menu")
    gs = client.call("start", {"deck": deck, "stake": "GOLD"})
    rearranged_sig = None; eye_banned = set(); last_round = -1

    for _ in range(850):
        gs = client.call("gamestate")
        st = gs["state"]; ante = gs.get("ante_num", 1); rnum = gs.get("round_num", 0)
        if rnum != last_round: last_round = rnum; eye_banned = set()

        if st == "GAME_OVER":
            client.call("menu"); return 0
        if st == "ROUND_EVAL" and gs.get("won"):
            jks_win = [c.get("center_key") or c.get("key") for c in gs["jokers"]["cards"]]
            newly = [k for k in jks_win if k in unstickered_set]
            log(f"🏆 WON {deck}/GOLD! +{len(newly)} Gold Stickers: {newly} | total_jokers={len(jks_win)} {jks_win}")
            client.call("menu"); return len(newly)

        jokers = gs["jokers"]["cards"]
        jks = [c.get("center_key") or c.get("key") for c in jokers]
        jk_set = set(jks)
        j_cnt, j_lim = gs["jokers"]["count"], gs["jokers"]["limit"]
        used_v = gs.get("used_vouchers")
        paint_bonus = (1 if isinstance(used_v, dict) and "v_paint_brush" in used_v else 0) + (1 if isinstance(used_v, dict) and "v_palette" in used_v else 0)
        can_ecto = (j_cnt >= 2 and ante <= 7 and ectoplasm_used < (1 + paint_bonus))

        has_photochad = ("j_photograph" in jk_set and "j_hanging_chad" in jk_set) or ("j_triboulet" in jk_set and "j_hanging_chad" in jk_set)
        carry_strong = has_photochad and (
            "j_blueprint" in jk_set or "j_brainstorm" in jk_set or "j_triboulet" in jk_set
            or ("j_smiley" in jk_set and ("j_cavendish" in jk_set or "j_card_sharp" in jk_set))
        )
        carry_god = has_photochad and (
            sum(1 for k in jks if k in ("j_blueprint", "j_brainstorm", "j_triboulet")) >= 2
        )

        # Auto-switch to PASSENGER weights:
        # In endgame_sniper (<=12 normal left!), switch as early as Ante 4 once carry_strong is online so we get 12+ shops for Rare/Gated jokers!
        passenger_ante = 4 if endgame_sniper else 7
        if ante >= passenger_ante and carry_strong and weights_mode != "PASSENGER" and normal_pool_all:
            switch_to_passenger_weights(jk_set)
        elif ante < passenger_ante and weights_mode == "PASSENGER" and not pending_negative_tag and not carry_god:
            client.call("weights", {"weights": CARRY_WEIGHTS, "replace": True, "enabled": True})
            weights_mode = "CARRY"

        active_gate_enh = needed_gate_enh - unlocked_gates
        active_gate_tarots = {ENHANCEMENT_GATES[k][1] for k in normal_pool_all if k in ENHANCEMENT_GATES and ENHANCEMENT_GATES[k][0] in active_gate_enh}

        # BLIND_SELECT: Smart Tag Skipping for Negative, Rare, Uncommon, Ectoplasm, and Soul!
        if st == "BLIND_SELECT":
            blinds = gs.get("blinds") or {}
            cur_b = None
            for bk in ("small", "big"):
                b = blinds.get(bk) or {}
                if b.get("status") == "SELECT":
                    cur_b = b; break
            if cur_b:
                tkey = cur_b.get("tag_key", "")
                # 1. tag_negative / tag_rare / tag_uncommon: switch weights to UNSTICKERED FIRST, then skip!
                want_joker_tag = (
                    (tkey == "tag_negative" and has_photochad and ante >= 3 and normal_pool_all)
                    or (tkey == "tag_rare" and has_photochad and need_rare)
                    or (tkey == "tag_uncommon" and carry_strong and endgame_sniper and bool(unlocked_gates or len(normal_pool_all) > len(needed_gate_enh)))
                )
                if want_joker_tag:
                    switch_to_passenger_weights(jk_set)
                    pending_negative_tag = True
                    try:
                        log(f"  🌟 Skipping {tkey} at Ante {ante} (weights -> PASSENGER)!")
                        client.call("skip"); continue
                    except RpcError: pass
                # 2. tag_charm / tag_ethereal / tag_standard (for enhancement-gated cards!):
                can_take_soul = need_leg and (j_cnt < j_lim or find_sellable_for_passenger(jokers, jks, unstickered_set, for_soul=True) is not None)
                want_pack_tag = (
                    (tkey in ("tag_charm", "tag_ethereal") and legendary_only_stage and (ante >= 2 or has_photochad) and can_take_soul)
                    or (tkey == "tag_ethereal" and has_photochad and (can_ecto or can_take_soul or need_rare))
                    or (tkey in ("tag_charm", "tag_standard") and has_photochad and bool(active_gate_enh))
                    or (tkey == "tag_charm" and carry_strong and can_take_soul)
                )
                if want_pack_tag:
                    try:
                        client.call("skip"); continue
                    except RpcError: pass

        if st == "SELECTING_HAND":
            boss_info = (gs.get("blinds") or {}).get("boss") or {}
            boss_active = (boss_info.get("status") == "CURRENT")
            must_5 = (boss_active and boss_info.get("key") == "bl_psychic")
            is_eye = (boss_active and boss_info.get("key") == "bl_eye")

            if boss_active and boss_info.get("key") == "bl_final_leaf":
                non_et = [ji for ji, jc in enumerate(jokers) if not is_eternal(jc) and not (jks[ji] in LEGENDARIES and jks[ji] in unstickered_set)]
                hand_debuffed = any(card_state(h).get("debuff") for h in gs["hand"]["cards"])
                if hand_debuffed and len(non_et) >= 1 and len(jokers) >= 4:
                    non_et.sort(key=lambda ji: (1 if jks[ji] in CORE_PROTECT else 0, 1 if jks[ji] in unstickered_set else 0, CARRY_RANK.get(jks[ji], 0)))
                    client.call("sell", {"joker": non_et[0]}); continue

            sig = (st, rnum, tuple(jks))
            if sig != rearranged_sig:
                rearranged_sig = sig
                perm = arrange_jokers(jokers)
                if perm is not None:
                    client.call("rearrange", {"jokers": perm}); continue

            uc_res = use_consumables(client, gs, in_shop=False, ectoplasm_used=ectoplasm_used, gate_tarots=active_gate_tarots)
            if uc_res:
                if uc_res == "ECTO": ectoplasm_used += 1
                elif uc_res.startswith("GATE:"):
                    tk = uc_res.split(":", 1)[1]
                    if tk in tarot_to_enh and tarot_to_enh[tk] in needed_gate_enh:
                        unlocked_gates.add(tarot_to_enh[tk])
                        log(f"  🔓 Unlocked enhancement gate {tarot_to_enh[tk]} via {tk}!")
                continue

            hand = gs["hand"]["cards"]
            rnd = gs.get("round") or {}
            if has_photochad and hand:
                act = pick_photochad_action(hand, rnd.get("discards_left", 0), must_play_5=must_5, banned_types=(eye_banned if is_eye else None))
                if act:
                    try:
                        if act[0] == "rearrange_hand":
                            client.call("rearrange", {"hand": act[1]})
                        else:
                            client.call(act[0], {"cards": act[1]})
                            if act[0] == "play" and act[2] and is_eye: eye_banned.add(act[2])
                        continue
                    except RpcError: pass
            elif ante <= 2 and hand:
                by_s = {}
                for hi, hc in enumerate(hand):
                    by_s.setdefault(c_suit(hc), []).append(hi)
                fl = next((sorted(v, key=lambda i: -RANK_CHIPS.get(c_rank(hand[i]), 0))[:5] for v in by_s.values() if len(v) >= 5), None)
                if fl:
                    try: client.call("play", {"cards": sorted(fl)}); continue
                    except RpcError: pass
                if rnd.get("discards_left", 0) > 0 and by_s:
                    best_s = max(by_s.keys(), key=lambda s: (len(by_s[s]), sum(RANK_CHIPS.get(c_rank(hand[i]), 0) for i in by_s[s])))
                    disc = [i for i in range(len(hand)) if c_suit(hand[i]) != best_s][:5]
                    if disc:
                        try: client.call("discard", {"cards": disc}); continue
                        except RpcError: pass

        if st == "SHOP":
            sold_debuff = False
            for si, sj in enumerate(jokers):
                sk = jks[si]
                if not is_eternal(sj) and not is_negative(sj) and is_debuffed(sj) and not (ante >= 7 and sk in unstickered_set) and not (sk in LEGENDARIES and sk in unstickered_set):
                    try: client.call("sell", {"joker": si}); sold_debuff = True; break
                    except RpcError: pass
            if sold_debuff: continue

            uc_res = use_consumables(client, gs, in_shop=True, ectoplasm_used=ectoplasm_used, gate_tarots=active_gate_tarots)
            if uc_res:
                if uc_res == "ECTO": ectoplasm_used += 1
                continue

            avail = gs.get("money", 0) - gs.get("bankrupt_at", 0)
            c_cnt, c_lim = gs["consumables"]["count"], gs["consumables"]["limit"]
            bought = False

            # 0. UNLOCK ENHANCEMENT GATES FIRST: buy c_magician / c_chariot / c_tower / c_devil if needed!
            if active_gate_tarots and c_cnt < c_lim:
                held_cons = {x.get("center_key") or x.get("key") for x in gs["consumables"]["cards"]}
                for idx, c in enumerate(gs["shop"]["cards"]):
                    ck = c.get("center_key") or c.get("key")
                    if ck in active_gate_tarots and ck not in held_cons and c["cost"]["buy"] <= avail:
                        try:
                            client.call("buy", {"card": idx}); bought = True; break
                        except RpcError: pass
                if bought: continue

            # 1. SNAP UP NEGATIVE JOKERS (0 slot cost!):
            #    - Any Negative unstickered joker (at ANY Ante!)
            #    - Any Negative carry joker (lets us sell a non-Negative copy later for +1 passenger slot!)
            for idx, c in enumerate(gs["shop"]["cards"]):
                ck = c.get("center_key") or c.get("key")
                if c["set"] == "JOKER" and is_negative(c) and c["cost"]["buy"] <= avail:
                    want_neg = (
                        (ck in unstickered_set and ck not in jk_set)
                        or (ck in CARRY_RANK and not (is_perishable(c) and ante < 7) and (not is_rental(c) or ante >= 5))
                    )
                    if want_neg:
                        try:
                            client.call("buy", {"card": idx})
                            if c["cost"]["buy"] == 0:
                                pending_negative_tag = False
                            bought = True; break
                        except RpcError: pass
            if bought: continue

            # If we hold a duplicate non-Negative non-Eternal copy of Photograph/Chad/Smiley/Cavendish/CardSharp alongside a Negative copy,
            # sell the non-Negative duplicate in Ante 7-8 (or immediately for Cavendish/CardSharp/GrosMichel) to free a slot!
            fl_lvl = ((gs.get("hands") or {}).get("Flush") or {}).get("level", 1)
            can_drop_smiley = carry_god or (ante >= 8 and carry_strong and fl_lvl >= 4)

            # 2. Load UNSTICKERED PASSENGERS into open / replaceable normal slots (from Ante 4+ in endgame_sniper, else Ante 7+)!
            if ante >= passenger_ante and carry_strong and normal_pool_all:
                for idx, c in enumerate(gs["shop"]["cards"]):
                    ck = c.get("center_key") or c.get("key")
                    if c["set"] == "JOKER" and ck in unstickered_set and ck not in jk_set and c["cost"]["buy"] <= avail:
                        # Before Ante 7, avoid Rental passengers so economy stays healthy!
                        if ante < 7 and is_rental(c):
                            continue
                        if j_cnt < j_lim:
                            try:
                                client.call("buy", {"card": idx})
                                if c["cost"]["buy"] == 0: pending_negative_tag = False
                                bought = True; break
                            except RpcError: pass
                        else:
                            sell_i = find_sellable_for_passenger(jokers, jks, unstickered_set, can_drop_smiley=can_drop_smiley, for_soul=False)
                            if sell_i is not None:
                                try:
                                    gs2 = client.call("sell", {"joker": sell_i})
                                    if gs2["jokers"]["count"] < gs2["jokers"]["limit"]:
                                        client.call("buy", {"card": idx})
                                        if c["cost"]["buy"] == 0: pending_negative_tag = False
                                        bought = True; break
                                except RpcError: pass
                if bought: continue

            # 3. Standard carry buying
            for idx, c in enumerate(gs["shop"]["cards"]):
                ck = c.get("center_key") or c.get("key")
                cost = c["cost"]["buy"]
                if c["set"] == "JOKER" and cost <= avail and ck in CARRY_RANK:
                    if ck in jk_set and ck not in ("j_blueprint", "j_brainstorm"): continue
                    if is_perishable(c) and ante < 7 and not (ante <= 2 and ck == "j_gros_michel" and len(jokers) < 2): continue
                    if is_rental(c) and ante < 6 and (sum(1 for j in jokers if is_rental(j)) >= 1 or CARRY_RANK[ck] < 10): continue
                    if is_eternal(c) and ck not in CORE_PROTECT: continue
                    if j_cnt < j_lim:
                        try: client.call("buy", {"card": idx}); bought = True; break
                        except RpcError: pass
                    else:
                        best_s, best_r = None, 999
                        for si, sj in enumerate(jokers):
                            if is_eternal(sj) or is_negative(sj): continue
                            if jks[si] in LEGENDARIES and jks[si] in unstickered_set: continue
                            if ante >= passenger_ante and jks[si] in unstickered_set: continue
                            sr = CARRY_RANK.get(jks[si], 0)
                            if sr < CARRY_RANK[ck] and sr < best_r: best_r, best_s = sr, si
                        if best_s is not None:
                            try:
                                gs2 = client.call("sell", {"joker": best_s})
                                if gs2["jokers"]["count"] < gs2["jokers"]["limit"]:
                                    client.call("buy", {"card": idx}); bought = True; break
                            except RpcError: pass
            if bought: continue

            # 4. Vouchers (Blank + Antimatter = +1 slot, Paint Brush/Palette = safe 2nd Ectoplasm, Overstock, Clearance, Grabber, Directors Cut)
            for idx, v in enumerate(gs["vouchers"]["cards"]):
                vk = v.get("center_key") or v.get("key")
                if v["cost"]["buy"] <= avail and vk in ("v_blank", "v_antimatter", "v_paint_brush", "v_palette", "v_grabber", "v_nacho_tong", "v_clearance_sale", "v_liquidation", "v_directors_cut", "v_retcon", "v_overstock_norm", "v_overstock_plus") and avail - v["cost"]["buy"] >= 4:
                    try: client.call("buy", {"voucher": idx})
                    except Exception: time.sleep(0.15)
                    bought = True; break
            if bought: continue

            # 5. Booster Packs:
            #    - Spectral Packs: HIGH PRIORITY once Photo+Chad is online (for c_ectoplasm +1 Negative slot AND c_soul!)
            #    - Arcana Packs: Open aggressively when need_leg (c_soul!)
            #    - Buffoon Packs: Open for carry jokers or Ante 7-8 unstickered passengers!
            #    - Celestial Packs: Level up Flush (c_jupiter) so 3-slot carry easily solos Ante 8!
            can_take_soul = need_leg and (j_cnt < j_lim or find_sellable_for_passenger(jokers, jks, unstickered_set, for_soul=True) is not None)
            has_open_or_filler = (j_cnt < j_lim) or (find_sellable_for_passenger(jokers, jks, unstickered_set, can_drop_smiley=can_drop_smiley, for_soul=False) is not None)
            for idx, p in enumerate(gs["packs"]["cards"]):
                pk = p.get("center_key") or p.get("key")
                if p["cost"]["buy"] <= avail:
                    want = (
                        ("spectral" in pk and has_photochad and (can_ecto or can_take_soul or (need_rare and avail <= 10)) and avail >= 4)
                        or ("arcana" in pk and (can_take_soul or bool(active_gate_enh)) and (has_photochad or avail >= 10) and avail >= 4)
                        or ("standard" in pk and bool(active_gate_enh) and has_photochad and avail >= 6)
                        or ("buffoon" in pk and ((j_cnt < j_lim and avail >= 5) or (ante >= passenger_ante and carry_strong and has_open_or_filler and avail >= 6)))
                        or ("celestial" in pk and has_photochad and fl_lvl < 8 and avail >= 8)
                    )
                    if want:
                        try: client.call("buy", {"pack": idx}); bought = True; break
                        except Exception: time.sleep(0.15)
            if bought: continue

            # 6. Shop Planets & Tarots
            for idx, c in enumerate(gs["shop"]["cards"]):
                ck = c.get("center_key") or c.get("key")
                if c["cost"]["buy"] <= avail and c_cnt < c_lim:
                    if c["set"] == "PLANET" and ck in ("c_jupiter", "c_mercury", "c_pluto", "c_earth") and (has_photochad or avail >= 12):
                        try: client.call("buy", {"card": idx}); bought = True; break
                        except RpcError: pass
                    if ck in ("c_justice", "c_empress", "c_hermit", "c_temperance") and avail >= 10:
                        try: client.call("buy", {"card": idx}); bought = True; break
                        except RpcError: pass
            if bought: continue

            # 7. Reroll:
            #    - Cash in any pending Negative Tag!
            #    - In Ante 7-8: reroll for unstickered passengers (and refresh 18-joker slice if needed)
            #    - Before carry_strong: reroll down to $5 to lock in carry engine
            reroll_c = (gs.get("round") or {}).get("reroll_cost", 5)
            if pending_negative_tag and avail - reroll_c >= 0:
                pending_negative_tag = False
                try: client.call("reroll"); continue
                except RpcError: pass
            if ante >= passenger_ante and carry_strong and normal_pool_all and has_open_or_filler and avail - reroll_c >= (4 if ante >= 7 else 10):
                try: client.call("reroll"); continue
                except RpcError: pass
            if not carry_strong and avail - reroll_c >= 5:
                try: client.call("reroll"); continue
                except RpcError: pass

            pending_negative_tag = False
            try: client.call("next_round")
            except RpcError: pass
            continue

        if st == "SMODS_BOOSTER_OPENED":
            p_cards = (gs.get("pack") or {}).get("cards") or []
            picked = False

            # 1. HIGHEST PRIORITY: c_soul (Unstickered Gold-Stake Legendary!) & c_ectoplasm (+1 Negative slot!)
            for idx, c in enumerate(p_cards):
                ck = c.get("center_key") or c.get("key")
                if ck == "c_soul" and need_leg:
                    if j_cnt >= j_lim:
                        sell_i = find_sellable_for_passenger(jokers, jks, unstickered_set, can_drop_smiley=True, for_soul=True)
                        if sell_i is not None:
                            try:
                                log(f"  ✨ SOUL IN PACK at full slots! Selling slot {sell_i} ({jks[sell_i]}) to claim Legendary!")
                                client.call("sell", {"joker": sell_i})
                                j_cnt -= 1
                            except Exception: pass
                    if j_cnt < j_lim:
                        try:
                            log("  ✨ CLAIMING c_soul FROM PACK!")
                            client.call("pack", {"card": idx}); picked = True; break
                        except Exception: pass
                if ck == "c_ectoplasm" and can_ecto:
                    try:
                        log(f"  👻 Using c_ectoplasm from pack (+1 Negative Joker slot, ecto #{ectoplasm_used + 1})!")
                        client.call("pack", {"card": idx})
                        ectoplasm_used += 1
                        picked = True; break
                    except Exception: pass
                if ck == "c_wraith" and need_rare and carry_strong and gs.get("money", 0) <= 10:
                    if weights_mode != "PASSENGER":
                        switch_to_passenger_weights(jk_set)
                    if j_cnt >= j_lim:
                        sell_i = find_sellable_for_passenger(jokers, jks, unstickered_set, can_drop_smiley=False, for_soul=False)
                        if sell_i is not None:
                            try: client.call("sell", {"joker": sell_i}); j_cnt -= 1
                            except Exception: pass
                    if j_cnt < j_lim:
                        try:
                            log("  👻 Using c_wraith from Spectral pack to spawn weighted Rare unstickered Joker!")
                            client.call("pack", {"card": idx}); picked = True; break
                        except Exception: pass
            if picked: continue

            # 2. Buffoon Pack: pick Negative unstickered, or sell filler inside pack in Ante 7-8 for unstickered passenger!
            if all(c["set"] == "JOKER" for c in p_cards):
                # Check Negative unstickered or Negative carry first!
                for idx, c in enumerate(p_cards):
                    ck = c.get("center_key") or c.get("key")
                    if is_negative(c) and ((ck in unstickered_set and ck not in jk_set) or ck in CARRY_RANK):
                        try: client.call("pack", {"card": idx}); picked = True; break
                        except Exception: pass
                if picked: continue

                if ante >= passenger_ante and carry_strong and normal_pool_all:
                    fl_lvl = ((gs.get("hands") or {}).get("Flush") or {}).get("level", 1)
                    can_drop_smiley = carry_god or (ante >= 8 and carry_strong and fl_lvl >= 4)
                    for idx, c in enumerate(p_cards):
                        ck = c.get("center_key") or c.get("key")
                        if ck in unstickered_set and ck not in jk_set and not (ante < 7 and is_rental(c)):
                            if j_cnt >= j_lim:
                                sell_i = find_sellable_for_passenger(jokers, jks, unstickered_set, can_drop_smiley=can_drop_smiley, for_soul=False)
                                if sell_i is not None:
                                    try:
                                        client.call("sell", {"joker": sell_i})
                                        j_cnt -= 1
                                    except Exception: pass
                            if j_cnt < j_lim:
                                try: client.call("pack", {"card": idx}); picked = True; break
                                except Exception: pass
                if not picked and j_cnt < j_lim:
                    best_j, best_r = None, -1
                    for idx, c in enumerate(p_cards):
                        ck = c.get("center_key") or c.get("key")
                        if ck in CARRY_RANK and not is_perishable(c) and not is_rental(c) and CARRY_RANK[ck] > best_r:
                            best_r, best_j = CARRY_RANK[ck], idx
                    if best_j is not None:
                        try: client.call("pack", {"card": best_j}); picked = True
                        except Exception: pass
            elif any(c["set"] == "PLANET" for c in p_cards):
                for pk in ("c_jupiter", "c_mercury", "c_pluto", "c_earth"):
                    for idx, c in enumerate(p_cards):
                        if (c.get("center_key") or c.get("key")) == pk:
                            try: client.call("pack", {"card": idx}); picked = True; break
                            except Exception: pass
                    if picked: break
                if not picked and p_cards:
                    try: client.call("pack", {"card": 0}); picked = True
                    except Exception: pass
            elif any(c["set"] in ("TAROT", "SPECTRAL") for c in p_cards):
                hand = (gs.get("hand") or {}).get("cards") or []
                # 1. FIRST unlock any enhancement_gate Tarot (Magician/Chariot/Tower/Devil)!
                if hand and active_gate_tarots:
                    for idx, c in enumerate(p_cards):
                        ck = c.get("center_key") or c.get("key")
                        if ck in active_gate_tarots:
                            if ck == "c_tower":
                                cands = [hi for hi, hc in enumerate(hand) if c_rank(hc) not in ("K", "Q", "J") and not card_mod(hc).get("enhancement")] or [0]
                                targs = [cands[-1]]
                            else:
                                cands = [hi for hi, hc in enumerate(hand) if not card_mod(hc).get("enhancement")] or [0]
                                targs = cands[:2] if ck == "c_magician" else [cands[0]]
                            try:
                                client.call("pack", {"card": idx, "targets": targs})
                                unlocked_gates.add(tarot_to_enh[ck])
                                log(f"  🔓 Unlocked enhancement gate {tarot_to_enh[ck]} via pack {ck}!")
                                picked = True; break
                            except Exception: pass
                # 2. Grab free money (Hermit / Temperance) or Glass (Justice) on Face card
                if not picked:
                    for pk in ("c_hermit", "c_temperance"):
                        for idx, c in enumerate(p_cards):
                            if (c.get("center_key") or c.get("key")) == pk:
                                try: client.call("pack", {"card": idx}); picked = True; break
                                except Exception: pass
                        if picked: break
                if not picked and hand:
                    faces = [hi for hi, hc in enumerate(hand) if c_rank(hc) in ("K", "Q", "J") and not card_mod(hc).get("enhancement")]
                    if faces:
                        for pk in ("c_deja_vu", "c_justice", "c_empress"):
                            for idx, c in enumerate(p_cards):
                                if (c.get("center_key") or c.get("key")) == pk:
                                    targs = faces[:2] if pk == "c_empress" else [faces[0]]
                                    try: client.call("pack", {"card": idx, "targets": targs}); picked = True; break
                                    except Exception: pass
                            if picked: break
            else:
                # Standard Playing Card Pack: pick any card that satisfies an active enhancement gate (LUCKY / STEEL / STONE / GOLD)!
                for idx, c in enumerate(p_cards):
                    enh = card_mod(c).get("enhancement")
                    if enh in active_gate_enh:
                        try:
                            client.call("pack", {"card": idx})
                            unlocked_gates.add(enh)
                            log(f"  🔓 Unlocked enhancement gate {enh} via Standard Pack card!")
                            picked = True; break
                        except Exception: pass
            if picked: continue
            try: client.call("pack", {"skip": True}); continue
            except Exception: pass

        try: client.call("step", {"goal": "completionist_plus_plus"})
        except Exception:
            if st == "SMODS_BOOSTER_OPENED":
                try: client.call("pack", {"skip": True})
                except Exception: pass
            time.sleep(0.1)
    return 0


def launch_balatro(game_dir: str | Path | None, host: str, port: int, gamespeed: int = 32, headless: bool = True):
    exe = find_game_exe(str(game_dir) if game_dir else None)
    env = os.environ.copy()
    env.update({
        "BALATROBOT_HOST": host,
        "BALATROBOT_PORT": str(port),
        "BALATROBOT_ACTIVE": "1",
        "BALATROBOT_FAST": "1",
        "BALATROBOT_GAMESPEED": str(gamespeed),
        "BALATROBOT_HEADLESS": "1" if headless else "0",
        "BALATROBOT_AUDIO": "0",
    })
    log(f"Launching BalatroBot server from {exe} (headless={headless}, speed={gamespeed}x)...")
    return subprocess.Popen([str(exe)], cwd=str(exe.parent), env=env)


def main():
    parser = argparse.ArgumentParser(description="BalatroBot Two-Stage Completionist++ Gold Sticker Factory")
    parser.add_argument("--host", default="127.0.0.1")
    parser.add_argument("--port", type=int, default=12346)
    parser.add_argument("--deck", default="AUTO", help="AUTO (Checkered -> Anaglyph for final Legendaries), or explicit deck name")
    parser.add_argument("--minutes", type=float, default=180.0)
    parser.add_argument("--game-dir", default=os.environ.get("BALATRO_DIR", ""), help="Balatro directory (auto-detected from Steam if omitted)")
    parser.add_argument("--no-launch", action="store_true", help="Do not auto-launch Balatro.exe if server is not running")
    parser.add_argument("--visible", action="store_true", help="Show game window instead of headless mode")
    args = parser.parse_args()

    client = BalatroClient(args.host, args.port, timeout=20.0)
    proc = None

    def ensure_server():
        nonlocal proc
        if client.wait_healthy(2.0):
            return
        if args.no_launch:
            raise RuntimeError("BalatroBot server not healthy (and --no-launch was set)")
        if proc is not None and proc.poll() is None:
            proc.terminate()
            try: proc.wait(timeout=5)
            except Exception: proc.kill()
        proc = launch_balatro(args.game_dir or None, args.host, args.port, headless=(not args.visible))
        if not client.wait_healthy(35.0):
            raise RuntimeError("BalatroBot server failed to become healthy within 35s")

    ensure_server()

    t0 = time.time()
    max_s = args.minutes * 60.0
    runs = 0; total_new = 0
    last_stage = None
    try:
        while time.time() - t0 < max_s:
            try:
                ach = client.call("achievements")
                if "completionist_plus_plus" in ach["earned"]:
                    log("🏆🎉🎉 ALL 31 / 31 ACHIEVEMENTS COMPLETED!! COMPLETIONIST++ UNLOCKED!!")
                    break
                unstickered = set(ach["unstickered_jokers"])
                if not unstickered:
                    # Vanilla Balatro quirk: G.PROGRESS.joker_stickers is refreshed before check_for_unlock on the 150th sticker win,
                    # so 1 fast White Stake victory lap pops completionist_plus_plus!
                    log("All 150/150 Gold Stickers recorded! Running 1 fast White Stake victory lap to pop completionist_plus_plus...")
                    client.call("weights", {"weights": CARRY_WEIGHTS, "replace": True, "enabled": True})
                    if client.call("gamestate")["state"] != "MENU":
                        client.call("menu")
                    client.call("start", {"deck": "CHECKERED", "stake": "WHITE"})
                    for _ in range(600):
                        gs = client.call("gamestate")
                        if gs["state"] == "GAME_OVER":
                            client.call("menu"); break
                        if gs["state"] == "ROUND_EVAL" and gs.get("won"):
                            log("🏆 Victory lap won! Checking achievements...")
                            client.call("menu"); break
                        client.call("step", {"goal": "completionist_plus_plus"})
                    continue
                normal_left = len(unstickered - LEGENDARIES)
                leg_left = len(unstickered & LEGENDARIES)
                if args.deck.upper() == "AUTO":
                    chosen_deck = "CHECKERED" if normal_left > 0 else "ANAGLYPH"
                    stage_name = "STAGE 1 (CHECKERED Negative-Expansion + Parallel Soul)" if normal_left > 0 else "STAGE 2 (ANAGLYPH Double-Tag Legendary Soul Sniper)"
                    if stage_name != last_stage:
                        log(f"=== {stage_name} | Normal left: {normal_left}, Legendaries left: {leg_left} ===")
                        last_stage = stage_name
                else:
                    chosen_deck = args.deck.upper()

                runs += 1
                play_cpp_run(client, unstickered, deck=chosen_deck)
                ach2 = client.call("achievements")
                diff = len(unstickered) - ach2["unstickered_jokers_count"]
                if diff > 0:
                    total_new += diff
                    rem_u = set(ach2["unstickered_jokers"])
                    log(f"  -> Progress: {150 - len(rem_u)}/150 Gold Stickers ({len(rem_u - LEGENDARIES)} normal + {len(rem_u & LEGENDARIES)} legendary left)")
            except Exception as exc:
                log(f"Reconnecting after transient error: {exc}")
                ensure_server()
                try: client.call("menu")
                except Exception: pass

        try:
            ach = client.call("achievements")
            log(f"=== C++ FACTORY SUMMARY ({time.time()-t0:.1f}s, {runs} runs, +{total_new} Gold Stickers) ===")
            log(f"Earned: {ach['earned_count']}/31 | Missing: {ach['missing']}")
            log(f"Unstickered Jokers remaining: {ach['unstickered_jokers_count']} / 150")
        except Exception:
            pass
    finally:
        if proc is not None and proc.poll() is None:
            try: client.call("menu")
            except Exception: pass
            proc.terminate()
            try: proc.wait(timeout=5)
            except Exception: proc.kill()
            log("Stopped auto-launched Balatro process.")


if __name__ == "__main__":
    main()
