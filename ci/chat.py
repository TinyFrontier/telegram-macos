import concurrent.futures, json, os, re, shutil, struct, subprocess, sys, tempfile, threading, time, zlib
from collections import deque
from pathlib import Path
program, out, mode, shard, shards = Path(sys.argv[1]).resolve(), Path(sys.argv[2]).resolve(), sys.argv[3], int(sys.argv[4]), int(sys.argv[5])
(out / "trees").mkdir(parents=True, exist_ok=True); (out / "shots").mkdir(exist_ok=True)
sample = out.parent / "sample"
CHATS = {"alice": 7770002, "saved": 7770001, "group": 7770100, "channel": 7770200, "list": None}
SEEDED = {"alice": ["That's all"], "saved": ["Quarterly Report.pdf"], "group": ["Lab Group"], "channel": ["Results are in: every sample passed"], "list": ["Alice Cooper", "Lab Group", "Lab Channel"]}
def make_sample():
    sample.mkdir(exist_ok=True)
    media = Path("packages/Loom/Devkit/media/fixtures")
    for a, b in {"sample.jpg": "photo.jpg", "sample.mp4": "video.mp4", "sd-709.mp4": "animation.mp4", "tone.m4a": "audio.m4a", "plane.tgs": "sticker.tgs"}.items(): shutil.copyfile(media / a, sample / b)
    w, h = 640, 400
    raw = b"".join(b"\0" + b"".join(bytes((x * 255 // w, y * 255 // h, 120)) for x in range(w)) for y in range(h))
    part = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
    (sample / "photo.png").write_bytes(b"\x89PNG\r\n\x1a\n" + part(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + part(b"IDAT", zlib.compress(raw)) + part(b"IEND", b""))
    (sample / "document.pdf").write_bytes(b"%PDF-1.4\n1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj\n2 0 obj<</Type/Pages/Kids[3 0 R]/Count 1>>endobj\n3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 200 200]>>endobj\ntrailer<</Root 1 0 R>>\n%%EOF\n")
results, lock, began, budget = [], threading.Lock(), time.time(), (12 if mode == "canary" else 80) * 60
def run(name, chat, steps, theme="--day", size=None, env=None, late="2"):
    home = Path(tempfile.mkdtemp(prefix="chat-"))
    name = re.sub(r"[^A-Za-z0-9._~-]+", "_", name)[:110]
    tree, shot, start = home / "tree.json", out / "shots" / (name + ".png"), time.time()
    command = [str(program), "--root", str(home / "root"), theme, "--sample", str(sample)]
    if CHATS[chat]: command += ["--open", "chat.screen", "--peer", str(CHATS[chat])]
    if size: command += ["--size", size]
    command += ["--wait", "12", *steps, "--wait", late, "--shot", str(shot), "--tree", str(tree)]
    full = os.environ | {"HOME": str(home), "XDG_CONFIG_HOME": str(home), "XDG_DATA_HOME": str(home), "SWIFT_BACKTRACE": "enable=yes,color=no,threads=crashed,limit=40,interactive=no"} | (env or {})
    try:
        done = subprocess.run(command, capture_output=True, text=True, errors="replace", timeout=180, env=full)
        code, log = done.returncode, done.stderr[-12000:]
    except subprocess.TimeoutExpired as error: code, log = "hang", ((error.stderr or b"").decode(errors="replace"))[-6000:]
    try: elements = json.loads(tree.read_text())
    except Exception as error:
        elements = []
        if code == 0: code = "no tree: " + str(error)[:80]
    if isinstance(elements, dict): elements = elements.get("elements") or next((v for v in elements.values() if isinstance(v, list)), [])
    shutil.rmtree(home, ignore_errors=True)
    texts = [e["text"] for e in elements if e.get("text")]
    result = {"name": name, "chat": chat, "theme": theme, "size": size, "env": env, "steps": steps, "code": code, "seconds": round(time.time() - start), "count": len(elements), "texts": texts, "log": log}
    with lock:
        results.append(result)
        if code != 0: print("FACT", code, name, steps, next((l for l in log.splitlines() if re.search("atal|rash|recondition|rror", l)), log[-200:])[:300], flush=True)
        (out / f"results-{shard}.json").write_text(json.dumps(results, ensure_ascii=False, indent=1))
        if elements: (out / "trees" / (name + ".json")).write_text(json.dumps(elements, ensure_ascii=False))
    return result | {"elements": elements}
def middle(e): x, y, w, h = e["frame"]; return x + w // 2, y + h // 2
def find(r, test): return next((e for e in r["elements"] if test(e)), None)
def canary():
    make_sample()
    pool = concurrent.futures.ThreadPoolExecutor(4)
    base = dict(zip(CHATS, pool.map(lambda c: run("open~" + c, c, []), CHATS)))
    bad = 0
    for c, r in base.items():
        missing = [t for t in SEEDED[c] if not any(t in x for x in r["texts"])]
        print("CANARY", c, r["code"], r["seconds"], "s", r["count"], "missing", missing, "kinds", sorted({e["kind"] for e in r["elements"]}), "tappable", sum(bool(e.get("tappable")) for e in r["elements"]), flush=True)
        bad += bool(missing) or r["code"] != 0
    jobs = []
    text = find(base["alice"], lambda e: "That's all" in e.get("text", ""))
    if text:
        x, y = middle(text)
        jobs += [("menu~alice", "alice", ["--menu", f"{x},{y}"]), ("select~alice", "alice", ["--select", f"{x-20},{y},{x+20},{y},2"]), ("scroll~alice", "alice", ["--scroll", f"{x},{y-150},0,600"]), ("scrollback~alice", "alice", ["--scroll", f"{x},{y-150},0,-600"])]
    row = find(base["list"], lambda e: "Lab Group" in e.get("text", ""))
    if row: x, y = middle(row); jobs += [("row~group", "list", ["--click", f"{x},{y}"]), ("rowmenu~group", "list", ["--menu", f"{x},{y}"])]
    jobs += [("type~alice", "alice", ["--type", "Hello lab"]), ("typedelete~alice", "alice", ["--type", "Hello lab", "--key", "delete", "--key", "delete"]), ("send~alice", "alice", ["--type", "Hello lab", "--key", "return"]), ("find~alice", "alice", ["--key", "ctrl-f", "--type", "report"])]
    for r in pool.map(lambda j: run(*j), jobs):
        print("CANARY", r["name"], r["code"], r["seconds"], "s", r["count"], "new", [t for t in r["texts"] if t not in base[r["chat"]]["texts"]][:25], flush=True)
    return bad
if mode == "canary": sys.exit(canary() > 0)
