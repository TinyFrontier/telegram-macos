import concurrent.futures, glob, json, os, shutil, signal, subprocess, sys, tempfile, threading, time, random, re
from pathlib import Path
program, out, mode, shard, shards = Path(sys.argv[1]).resolve(), Path(sys.argv[2]).resolve(), sys.argv[3], int(sys.argv[4]), int(sys.argv[5])
out.mkdir(parents=True, exist_ok=True)
ids = sorted({Path(p).name[:-5] for p in (p.replace("\\", "/") for p in glob.glob("packages/*/Sources/**/*.loom", recursive=True)) if "/packages/Loom/" not in "/" + p and not p.endswith((".test.loom", ".mock.loom"))})
def run(name, steps):
    name = re.sub(r'[<>:"/\\|?*]', "_", name)
    home = Path(tempfile.mkdtemp(prefix="sweep-"))
    for part in ("Local", "Roaming", "LocalLow"): (home / "AppData" / part).mkdir(parents=True)
    tree, shot = home / "tree.json", out / (name + ".png")
    command = [str(program), "--root", str(home / "root"), "--day", "--sample", str(home), "--wait", "5", *steps, "--shot", str(shot), "--tree", str(tree)]
    env = os.environ | {"HOME": str(home), "XDG_CONFIG_HOME": str(home), "USERPROFILE": str(home), "APPDATA": str(home / "AppData/Roaming"), "LOCALAPPDATA": str(home / "AppData/Local"), "SWIFT_BACKTRACE": "enable=yes,color=no,threads=crashed,limit=30,interactive=no"}
    try:
        done = subprocess.run(command, capture_output=True, text=True, errors="replace", timeout=150, env=env)
        code, log = done.returncode, done.stderr[-9000:]
    except subprocess.TimeoutExpired as error:
        code, log = "hang", ((error.stderr or b"").decode(errors="replace"))[-3000:]
    try: elements = json.loads(tree.read_text(encoding="utf-8"))
    except Exception: elements = []
    shutil.rmtree(home, ignore_errors=True)
    return {"name": name, "steps": steps, "code": code, "log": log, "elements": elements}
def slim(result):
    texts = [e["text"] for e in result["elements"] if e.get("text")]
    return {k: result[k] for k in ("name", "steps", "code", "log")} | {"count": len(result["elements"]), "texts": texts[:60]}
results, lock, began, budget = [], threading.Lock(), time.time(), 50 * 60
def note(result):
    with lock:
        results.append(slim(result))
        if result["code"] not in (0, 1): print("FACT", result["code"], result["name"], next((l for l in result["log"].splitlines() if "atal" in l or "rash" in l or "recondition" in l), "")[:300], flush=True)
        (out / f"results-{shard}.json").write_text(json.dumps(results, ensure_ascii=False, indent=1), encoding="utf-8")
    return result
def tap(job):
    if time.time() - began < budget: note(run(*job))
first = run("settings.general", ["--open", "settings.general", "--wait", "3"])
print("FACT check", first["code"], len(first["elements"]), flush=True)
if first["code"] != 0 or not first["elements"]: print(first["log"]); sys.exit(1)
with concurrent.futures.ThreadPoolExecutor(4) as pool:
    pages = list(pool.map(lambda i: note(run(i, ["--open", i, "--wait", "3"])), ids[shard::shards]))
    print("pages", len(pages), round(time.time() - began), "s", flush=True)
    if mode == "tap":
        jobs = []
        for page in pages:
            if page["code"] != 0: continue
            seen = list(dict.fromkeys(e["id"] for e in page["elements"] if e.get("id")))
            jobs += [(page["name"] + "~" + i.replace("/", "_")[:80], ["--open", page["name"], "--wait", "3", "--tap", i, "--wait", "2"]) for i in seen[:40]]
        print("taps", len(jobs), flush=True)
        random.Random(1).shuffle(jobs)
        list(pool.map(tap, jobs))
print("FACT total", len(results), "ok", sum(r["code"] == 0 for r in results), "one", sum(r["code"] == 1 for r in results), "other", sum(r["code"] not in (0, 1) for r in results))
