#!/usr/bin/env python3
"""
BalatroBot Achievement Agent CLI & Autonomous Runner (Zero Computer Use).
Communicates with BalatroBot Achievement Edition over JSON-RPC 2.0 HTTP (default 127.0.0.1:12346).
"""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
import time
import urllib.error
import urllib.request
from pathlib import Path
from typing import Any

DEFAULT_HOST = os.environ.get("BALATROBOT_HOST", "127.0.0.1")
DEFAULT_PORT = int(os.environ.get("BALATROBOT_PORT", "12346"))

CANDIDATE_GAME_DIRS = [
    os.environ.get("BALATRO_DIR", ""),
    r"C:\Program Files (x86)\Steam\steamapps\common\Balatro",
    r"C:\Program Files\Steam\steamapps\common\Balatro",
]


def _discover_steam_balatro_dirs() -> list[str]:
    found: list[str] = []
    if os.name == "nt":
        try:
            import re
            import winreg

            with winreg.OpenKey(winreg.HKEY_CURRENT_USER, r"Software\Valve\Steam") as key:
                steam_path, _ = winreg.QueryValueEx(key, "SteamPath")
            if steam_path:
                sp = Path(steam_path)
                found.append(str(sp / "steamapps" / "common" / "Balatro"))
                vdf = sp / "steamapps" / "libraryfolders.vdf"
                if vdf.is_file():
                    text = vdf.read_text(encoding="utf-8", errors="ignore")
                    for raw_lib in re.findall(r'"path"\s+"([^"]+)"', text):
                        lib = Path(raw_lib.replace("\\\\", "\\"))
                        found.append(str(lib / "steamapps" / "common" / "Balatro"))
        except Exception:
            pass
    return found


class RpcError(RuntimeError):
    def __init__(self, code: int, name: str, message: str) -> None:
        super().__init__(f"[{name} ({code})] {message}")
        self.code = code
        self.name = name
        self.message = message


class BalatroClient:
    def __init__(self, host: str = DEFAULT_HOST, port: int = DEFAULT_PORT, timeout: float = 30.0) -> None:
        self.url = f"http://{host}:{port}/"
        self.timeout = timeout
        self._id = 0

    def call(self, method: str, params: dict[str, Any] | None = None) -> dict[str, Any]:
        self._id += 1
        payload = json.dumps(
            {"jsonrpc": "2.0", "method": method, "params": params or {}, "id": self._id}
        ).encode("utf-8")
        req = urllib.request.Request(
            self.url,
            data=payload,
            headers={"Content-Type": "application/json"},
            method="POST",
        )
        with urllib.request.urlopen(req, timeout=self.timeout) as resp:
            body = json.loads(resp.read().decode("utf-8"))
        if "error" in body and body["error"]:
            err = body["error"]
            name = (err.get("data") or {}).get("name", "RPC_ERROR")
            raise RpcError(err.get("code", -32000), name, err.get("message", "Unknown error"))
        return body.get("result", {})

    def wait_healthy(self, timeout: float = 35.0) -> bool:
        deadline = time.time() + timeout
        while time.time() < deadline:
            try:
                res = self.call("health")
                if res.get("status") == "ok":
                    return True
            except Exception:
                pass
            time.sleep(0.4)
        return False


def find_game_exe(custom_dir: str | None = None) -> Path:
    dirs = ([custom_dir] if custom_dir else []) + CANDIDATE_GAME_DIRS + _discover_steam_balatro_dirs()
    for d in dirs:
        if not d:
            continue
        exe = Path(d) / "Balatro.exe"
        if exe.is_file():
            return exe
    raise FileNotFoundError("Balatro.exe not found. Supply --game-dir or set BALATRO_DIR.")


def cmd_launch(args: argparse.Namespace) -> int:
    client = BalatroClient(args.host, args.port, timeout=3.0)
    if client.wait_healthy(timeout=1.2):
        print(f"BalatroBot already healthy at http://{args.host}:{args.port}/")
        return 0

    exe = find_game_exe(args.game_dir)
    lovely_dll = exe.parent / "winmm.dll"
    if not lovely_dll.exists() and not (exe.parent / "version.dll").exists():
        raise RuntimeError(f"Lovely DLL (winmm.dll) not found next to {exe}")

    env = os.environ.copy()
    env["BALATROBOT_HOST"] = args.host
    env["BALATROBOT_PORT"] = str(args.port)
    env["BALATROBOT_ACTIVE"] = "1"
    env["BALATROBOT_FAST"] = "0" if args.normal_speed else "1"
    env["BALATROBOT_GAMESPEED"] = str(args.gamespeed)
    env["BALATROBOT_HEADLESS"] = "1" if args.headless else "0"
    env["BALATROBOT_AUDIO"] = "1" if args.audio else "0"

    creationflags = 0
    if os.name == "nt":
        creationflags = subprocess.DETACHED_PROCESS | subprocess.CREATE_NEW_PROCESS_GROUP

    proc = subprocess.Popen(
        [str(exe)],
        cwd=str(exe.parent),
        env=env,
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        creationflags=creationflags,
    )
    print(f"Launched Balatro (PID {proc.pid}) -> waiting for JSON-RPC on {args.host}:{args.port}...")
    wait_client = BalatroClient(args.host, args.port, timeout=5.0)
    if not wait_client.wait_healthy(timeout=35.0):
        raise RuntimeError("Timed out waiting for BalatroBot health check.")
    print(f"BalatroBot is ready at http://{args.host}:{args.port}/")
    return 0


def cmd_status(args: argparse.Namespace) -> int:
    client = BalatroClient(args.host, args.port)
    ach = client.call("achievements", {"goal": args.goal})
    gs = client.call("gamestate")
    print(f"=== 档案 {ach.get('profile')} 全成就进度: {ach['earned_count']} / {ach['total_count']} ===")
    print("未达成成就:", ", ".join(ach.get("missing", [])) or "无（全成就达成！）")
    undisc = ach.get("undiscovered", {})
    print(
        f"未发现图鉴: 星球={undisc.get('planets', [])} | 礼券={undisc.get('vouchers', [])} | 小丑={undisc.get('jokers', [])}"
    )
    locked = ach.get("locked", {})
    print(
        f"未解锁项目: 小丑({len(locked.get('jokers', []))})={locked.get('jokers', [])} | 礼券={locked.get('vouchers', [])}"
    )
    ch = ach.get("challenges", {})
    print(
        f"挑战进度: {ch.get('completed_count', 0)}/{ch.get('total_count', 20)} | "
        f"商店购牌数: {ach.get('career_stats', {}).get('playing_cards_bought', 0)}/20 | "
        f"未贴金小丑: {ach.get('unstickered_jokers_count', 0)}"
    )
    plan = ach.get("recommended_plan", {})
    print(
        f"推荐下一目标: {plan.get('goal')} -> deck={plan.get('deck')} stake={plan.get('stake')} challenge={plan.get('challenge')}"
    )
    jw = ach.get("joker_weights", {})
    print(f"当前 JokerWeights (enabled={jw.get('enabled')}): {jw.get('weights', {})}")
    print(
        f"当前对局状态: state={gs.get('state')} ante={gs.get('ante_num')} round={gs.get('round_num')} "
        f"money=${gs.get('money')} deck={gs.get('deck')} stake={gs.get('stake')} deck_size={gs.get('deck_size')}"
    )
    return 0


def cmd_api(args: argparse.Namespace) -> int:
    client = BalatroClient(args.host, args.port, timeout=args.timeout)
    params = json.loads(args.params) if args.params else {}
    res = client.call(args.method, params)
    print(json.dumps(res, ensure_ascii=False, indent=2))
    return 0


def cmd_autopilot(args: argparse.Namespace) -> int:
    client = BalatroClient(args.host, args.port, timeout=45.0)
    stop_states = {s.strip().upper() for s in (args.stop_on or "").split(",") if s.strip()}

    init_ach = client.call("achievements", {"goal": args.goal})
    start_earned = set(init_ach.get("earned", []))
    active_goal = init_ach.get("recommended_plan", {}).get("goal", args.goal)

    # Sync JokerWeights preset before starting
    w_res = client.call("weights", {"preset": active_goal, "replace": True, "enabled": True})
    print(
        f"[Autopilot] 目标={active_goal} | 已达成={len(start_earned)}/31 | "
        f"已同步 JokerWeights ({len(w_res.get('weights', {}))} 张加权): {w_res.get('sync')}"
    )

    runs_finished = 0
    synced_goal = active_goal

    for step_idx in range(1, args.max_steps + 1):
        gs_before = client.call("gamestate")
        cur_state = gs_before.get("state", "UNKNOWN")

        if step_idx > 1 and cur_state in stop_states:
            print(f"[Autopilot] 到达接管点 state={cur_state} (step={step_idx - 1})，交由外部 Agent 决策。")
            print(json.dumps(gs_before, ensure_ascii=False))
            return 0

        # Re-sync JokerWeights whenever we return to MENU or switch target goal
        if cur_state == "MENU":
            ach_now = client.call("achievements", {"goal": args.goal})
            next_goal = ach_now.get("recommended_plan", {}).get("goal", active_goal)
            if next_goal != synced_goal:
                synced_goal = next_goal
                client.call("weights", {"preset": synced_goal, "replace": True, "enabled": True})
                print(f"[Autopilot] 切换目标成就 -> {synced_goal} 并热更新 JokerWeights")

        try:
            res = client.call("step", {"goal": args.goal})
        except RpcError as err:
            print(f"[Autopilot] Step 异常 ({cur_state}): {err}，尝试恢复...")
            if cur_state == "SMODS_BOOSTER_OPENED":
                res = client.call("pack", {"skip": True})
            elif cur_state == "SHOP":
                res = client.call("next_round", {})
            elif cur_state == "GAME_OVER":
                res = client.call("menu", {})
            else:
                raise

        info = res.get("step_info", {})
        new_state = res.get("state", "UNKNOWN")
        newly = info.get("newly_earned") or []

        if args.verbose or info.get("method") in ("start", "buy", "skip", "menu") or newly:
            print(
                f"[{step_idx:04d}] {cur_state} -> {info.get('method')}({json.dumps(info.get('params', {}), ensure_ascii=False)}) "
                f"=> {new_state} | Ante {res.get('ante_num', 0)} R{res.get('round_num', 0)} ${res.get('money', 0)} "
                f"deck={res.get('deck_size', 0)} | {info.get('reason', '')}"
            )

        if newly:
            print(f"🎉 [UNLOCKED ACHIEVEMENT] 新解锁成就: {newly} (总进度 {info.get('earned_count')}/31)!")
            if args.stop_on_unlock:
                return 0

        if info.get("method") == "menu" and cur_state in ("GAME_OVER", "ROUND_EVAL"):
            runs_finished += 1
            outcome = "WIN 🏆" if gs_before.get("won") else "LOSS"
            print(
                f"[Run #{runs_finished}] {outcome} | 最终底注 Ante {gs_before.get('ante_num')} "
                f"回合 {gs_before.get('round_num')} | 当前总成就: {info.get('earned_count')}/31"
            )
            if args.runs and runs_finished >= args.runs:
                print(f"[Autopilot] 已完成设定局数 ({runs_finished}/{args.runs})。")
                return 0

    print(f"[Autopilot] 已达到最大步数 {args.max_steps}。")
    return 0


def build_parser() -> argparse.ArgumentParser:
    p = argparse.ArgumentParser(description="BalatroBot Achievement Agent CLI")
    p.add_argument("--host", default=DEFAULT_HOST)
    p.add_argument("--port", type=int, default=DEFAULT_PORT)

    sub = p.add_subparsers(dest="subcmd", required=True)

    p_launch = sub.add_parser("launch", help="Launch Balatro with BalatroBot fast server")
    p_launch.add_argument("--game-dir", default=None)
    p_launch.add_argument("--headless", action="store_true")
    p_launch.add_argument("--normal-speed", action="store_true")
    p_launch.add_argument("--gamespeed", type=int, default=32)
    p_launch.add_argument("--audio", action="store_true")
    p_launch.set_defaults(func=cmd_launch)

    p_status = sub.add_parser("status", help="Show achievements, missing discoveries, and gamestate")
    p_status.add_argument("--goal", default="auto")
    p_status.set_defaults(func=cmd_status)

    p_api = sub.add_parser("api", help="Call any JSON-RPC 2.0 endpoint directly")
    p_api.add_argument("method")
    p_api.add_argument("params", nargs="?", default="{}")
    p_api.add_argument("--timeout", type=float, default=30.0)
    p_api.set_defaults(func=cmd_api)

    p_auto = sub.add_parser("autopilot", help="Run Hybrid Achievement Autopilot with JokerWeights sync")
    p_auto.add_argument("--goal", default="auto")
    p_auto.add_argument("--runs", type=int, default=0, help="Stop after N completed runs (0 = unlimited)")
    p_auto.add_argument("--max-steps", type=int, default=300)
    p_auto.add_argument("--stop-on", default="", help="Comma-separated states to pause & yield to external Agent")
    p_auto.add_argument("--stop-on-unlock", action="store_true")
    p_auto.add_argument("--verbose", action="store_true")
    p_auto.set_defaults(func=cmd_autopilot)

    return p


def main() -> int:
    parser = build_parser()
    args = parser.parse_args()
    return args.func(args)


if __name__ == "__main__":
    sys.exit(main())
