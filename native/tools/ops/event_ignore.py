#!/usr/bin/env python3
import json
import re
import sys
from pathlib import Path

RESOURCES = Path(__file__).resolve().parents[2] / "Engine/Sources/Events/Resources"

SITUATION = {"wk": 5000.0, "pay": 2000.0, "eqv": 50000.0, "k": 1.0, "co.eqc": 0.8, "co.q": 55.0, "co.mgrQ": 0.5, "co.payGap": 0.0,
             "co.books": 0.5, "co.rep": 50.0, "co.mood": 60.0, "co.cashWk": 6.0, "co.util": 0.75, "co.staffN": 4.0, "v": 5000.0}

PASSIVE_STARTS = ["decline", "no thanks", "say no", "skip", "not now", "not yet", "ignore", "do nothing", "refuse", "reject", "turn down",
                  "stay", "leave it", "let it go", "wait", "hold", "hope", "keep", "thank them", "carry on", "accept", "let it run", "let them",
                  "pass", "no", "take the hit", "run without", "put up with", "live with", "tolerate", "absorb", "sit tight", "watch"]

SERIOUS_LIBRARY = {"g_lawsuit", "c_malprac", "v_licence", "v_aml", "f_run", "f_fsa", "p_nopay", "rn_anchor", "chainbreachclaim",
                   "chainlicwarn", "chainlicreview", "l_gig", "g_latepay"}

LIABILITY_CATEGORIES = {"liab", "prof", "cyber"}

OVERRIDES = {}

CARRIED_KEYS = ["cap", "dem", "price", "cogsUp", "aware", "q", "close", "ill", "defect", "licRisk", "rep"]


def evaluate(node):
    if isinstance(node, bool):
        return 1.0 if node else 0.0
    if isinstance(node, (int, float)):
        return float(node)
    if isinstance(node, dict) and "expr" in node and len(node) == 1:
        code = re.sub(r"co\.([A-Za-z]+)", r"co_\1", node["expr"])
        env = {"max": max, "min": min, "abs": abs}
        env.update({k.replace(".", "_"): v for k, v in SITUATION.items()})
        try:
            return float(eval(code, {"__builtins__": {}}, env))
        except Exception:
            return 0.0
    return 0.0


def outlay(fx):
    if not isinstance(fx, dict):
        return 0.0
    out = max(0.0, -evaluate(fx.get("cash", 0)))
    out += abs(evaluate(fx.get("fine", 0))) + abs(evaluate(fx.get("bonus", 0)))
    tied = fx.get("tied")
    if isinstance(tied, dict):
        out += max(0.0, evaluate(tied.get("a", 0)))
    return out


def loss(fx):
    if not isinstance(fx, dict):
        return 0.0
    total = abs(evaluate(fx.get("loss", 0)))
    g = fx.get("gamble")
    if isinstance(g, dict):
        p = evaluate(g.get("p", 0.5))
        total += p * loss(g.get("ok", {})) + (1 - p) * loss(g.get("bad", {}))
    return total


def score(fx):
    if not isinstance(fx, dict):
        return 0.0
    wk = SITUATION["wk"]
    v = evaluate(fx.get("cash", 0)) - abs(evaluate(fx.get("loss", 0))) - abs(evaluate(fx.get("fine", 0)))
    v += evaluate(fx.get("rep", 0)) * wk * 0.5 + evaluate(fx.get("aware", 0)) * wk * 0.15
    for key, weight in (("dem", 0.45), ("cap", 0.5), ("price", 0.3)):
        pair = fx.get(key)
        if isinstance(pair, list) and len(pair) == 2:
            v += (pair[0] - 1) * wk * pair[1] * weight
    pair = fx.get("cogsUp")
    if isinstance(pair, list) and len(pair) == 2:
        v -= (pair[0] - 1) * wk * pair[1] * 0.5
    v -= wk * evaluate(fx.get("close", 0)) * 0.8
    v -= SITUATION["pay"] * evaluate(fx.get("raise", 0)) * 20
    if fx.get("quit"):
        v -= wk * 0.8
    if fx.get("pr"):
        v -= wk * 0.3
    g = fx.get("gamble")
    if isinstance(g, dict):
        p = evaluate(g.get("p", 0.5))
        v += p * score(g.get("ok", {})) + (1 - p) * score(g.get("bad", {}))
    return v


def passive(label):
    text = label.strip().lower()
    return any(text == w or text.startswith(w + " ") or text.startswith(w + ",") or text.startswith(w + ":") for w in PASSIVE_STARTS)


def scaled(node, factor):
    if isinstance(node, dict) and "expr" in node and len(node) == 1:
        return {"expr": "(" + node["expr"] + ") * " + format(factor, "g")}
    if isinstance(node, (int, float)) and not isinstance(node, bool):
        return round(node * factor, 4)
    return node


def sure_cost(fx):
    if not isinstance(fx, dict) or "gamble" in fx:
        return None
    return outlay(fx) + abs(evaluate(fx.get("loss", 0)))


def neglect(options, category):
    factor = 1.5 if category in LIABILITY_CATEGORIES else 1.3
    sure = [o for o in options if sure_cost(o["fx"]) is not None and sure_cost(o["fx"]) > 0]
    if category in LIABILITY_CATEGORIES and sure:
        base = min(sure, key=lambda o: sure_cost(o["fx"]))
        for key in ("loss", "cash", "fine"):
            if base["fx"].get(key) not in (None, 0):
                return {("fine" if key == "fine" else "loss"): scaled(base["fx"][key], factor), "rep": -1}
    if category in LIABILITY_CATEGORIES:
        worst = max(options, key=lambda o: loss(o["fx"]))
        bad = worst["fx"].get("gamble", {}).get("bad", {}) if isinstance(worst["fx"], dict) else {}
        fx = {key: bad[key] for key in ("loss", "fine") if bad.get(key) not in (None, 0)}
        if not fx:
            fx["loss"] = {"expr": "-max(15000, wk * 0.5)"}
        fx["rep"] = -1
        return fx
    cheapest = min(options, key=lambda o: outlay(o["fx"]) + loss(o["fx"]))
    fx = {key: cheapest["fx"][key] for key in CARRIED_KEYS if key in cheapest["fx"]}
    for key in ("rep", "aware", "q"):
        if isinstance(fx.get(key), (int, float)) and fx[key] > 0:
            del fx[key]
    cost = cheapest["fx"].get("cash")
    cost_loss = cheapest["fx"].get("loss")
    if cost is not None and evaluate(cost) < 0:
        fx["loss"] = scaled(cost, factor)
    elif cost_loss is not None:
        fx["loss"] = scaled(cost_loss, factor)
    elif "fine" in cheapest["fx"]:
        fx["fine"] = scaled(cheapest["fx"]["fine"], factor)
    elif not fx:
        fx["rep"] = -1
    return fx


def derive(entry):
    options = entry.get("opts", [])
    if not options:
        return None
    tone = entry.get("tone", "n")
    category = entry.get("cat", "none")
    free = [i for i, o in enumerate(options) if outlay(o["fx"]) == 0]
    labelled = [i for i in free if passive(options[i]["l"])]
    if labelled:
        pick = min(labelled, key=lambda i: score(options[i]["fx"]))
        return {"opt": pick, "t": "Nobody answered in time, so it was left as it was: " + options[pick]["l"] + "."}
    if tone == "good":
        if free:
            pick = min(free, key=lambda i: score(options[i]["fx"]))
            return {"opt": pick, "t": "Nobody answered in time, so only the free part happened: " + options[pick]["l"] + "."}
        return {"lapse": True, "t": "Nobody answered in time and the chance passed."}
    if category in LIABILITY_CATEGORIES:
        return {"fx": neglect(options, category), "t": "Nobody answered the claim in time, so it went against you by default and cost more."}
    if free:
        pick = min(free, key=lambda i: score(options[i]["fx"]))
        return {"opt": pick, "t": "Nobody answered in time, so it played out as: " + options[pick]["l"] + "."}
    return {"fx": neglect(options, category), "t": "Nobody answered in time, so the problem was left to get worse and cost more."}


def process_library(path):
    data = json.loads(path.read_text())
    for key, entry in data["events"].items():
        entry.pop("ign", None)
        entry.pop("serious", None)
        if not entry.get("opts"):
            continue
        ignore = OVERRIDES.get(key) or derive(entry)
        entry["ign"] = ignore
        if key in SERIOUS_LIBRARY:
            entry["serious"] = True
    path.write_text(json.dumps(data, ensure_ascii=False))


def process_pack(path):
    data = json.loads(path.read_text())
    for key, entry in data["events"].items():
        entry.pop("ign", None)
        entry.pop("serious", None)
        if not entry.get("opts"):
            continue
        entry["ign"] = OVERRIDES.get(key) or derive(entry)
        if entry.get("sev") == 3:
            entry["serious"] = True
    path.write_text(json.dumps(data, ensure_ascii=False, indent=0))


def process_decisions(path):
    data = json.loads(path.read_text())
    for key, entry in data["decisions"].items():
        entry.pop("ign", None)
        entry.pop("serious", None)
        pick = entry.get("def", 0)
        entry["ign"] = OVERRIDES.get(key) or {"opt": pick, "t": "Nobody answered in time, so nothing changed: " + entry["opts"][pick]["l"] + "."}
        if entry.get("cls") == "crisis":
            entry["serious"] = True
    path.write_text(json.dumps(data, ensure_ascii=False, indent=0))


def main():
    process_library(RESOURCES / "events.json")
    process_pack(RESOURCES / "events_pack.json")
    process_decisions(RESOURCES / "decisions.json")
    return 0


if __name__ == "__main__":
    sys.exit(main())
