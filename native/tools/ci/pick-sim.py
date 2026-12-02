# Prints "<name>\t<udid>" of an available iPhone simulator for a CI job; creates a small iPhone when the runner has none.
# Usage: pick-sim.py small|large|pro
import json
import re
import subprocess
import sys

PATTERNS = {
    "large": r"^iPhone (\d+) Pro Max$",
    "pro": r"^iPhone (\d+) Pro$",
    "small": r"^iPhone (SE \(3rd generation\)|\d+e|\d+ mini)$",
}


def simctl(*args):
    out = subprocess.run(["xcrun", "simctl", *args], check=True, capture_output=True, text=True)
    return out.stdout


def runtime_version(key):
    # "...SimRuntime.iOS-27-2" -> (27, 2)
    return tuple(int(p) for p in re.findall(r"\d+", key.split("SimRuntime.iOS-", 1)[1]))


def rank(name):
    # Higher is newer; the SE sorts after every numbered model.
    m = re.match(r"^iPhone (\d+)", name)
    return int(m.group(1)) if m else -1


def best(devices, pattern):
    found = [d for d in devices if re.match(pattern, d["name"])]
    return max(found, key=lambda d: rank(d["name"])) if found else None


def create(types, kind, runtime):
    found = [t for t in types if re.match(PATTERNS[kind], t["name"])]
    for t in sorted(found, key=lambda t: rank(t["name"]), reverse=True):
        try:
            udid = simctl("create", t["name"], t["identifier"], runtime).strip()
        except subprocess.CalledProcessError as e:
            print("could not create %s: %s" % (t["name"], (e.stderr or "").strip()), file=sys.stderr)
            continue
        print("created %s on %s" % (t["name"], runtime), file=sys.stderr)
        return {"name": t["name"], "udid": udid}
    return None


def main():
    kind = sys.argv[1] if len(sys.argv) > 1 else ""
    if kind not in PATTERNS:
        sys.exit("usage: pick-sim.py small|large|pro")
    listing = json.loads(simctl("list", "devices", "available", "-j"))["devices"]
    runtimes = sorted((k for k in listing if "SimRuntime.iOS-" in k and runtime_version(k) >= (18,)), key=runtime_version, reverse=True)
    if not runtimes:
        sys.exit("no iOS simulator runtime on this runner")
    print("runtimes: " + ", ".join("%s (%s)" % (r.split(".")[-1], ", ".join(d["name"] for d in listing[r] if d["name"].startswith("iPhone"))) for r in runtimes), file=sys.stderr)
    single = lambda r: [d for d in listing[r] if d["name"].startswith("iPhone") and d["name"] != "iPhone Duo"]

    for runtime in runtimes:
        pick = best(single(runtime), PATTERNS[kind])
        if pick:
            return done(pick, runtime)
    types = json.loads(simctl("list", "devicetypes", "-j"))["devicetypes"]
    print("iPhone types: " + ", ".join(t["name"] for t in types if t["name"].startswith("iPhone")), file=sys.stderr)
    for runtime in runtimes:
        for k in [kind, "pro", "large", "small"]:
            pick = create(types, k, runtime)
            if pick:
                return done(pick, runtime)
    for runtime in runtimes:
        if single(runtime):
            return done(best(single(runtime), r"^iPhone") or single(runtime)[0], runtime)
    runtime = runtimes[0]
    devices = [d for d in listing[runtime] if d["name"].startswith("iPhone")]
    if not devices:
        sys.exit("no iPhone simulator in " + runtime)
    print("only %s available, using %s" % (", ".join(d["name"] for d in devices), devices[0]["name"]), file=sys.stderr)
    done(devices[0], runtime)


def done(pick, runtime):
    print("picked %s on %s" % (pick["name"], runtime), file=sys.stderr)
    print("%s\t%s" % (pick["name"], pick["udid"]))


main()
