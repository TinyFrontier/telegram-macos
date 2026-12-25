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
    return result | {"elements": place(elements)}
def place(elements):
    W, H = max((e["frame"][2:] for e in elements if e["depth"] == 0), default=(0, 0))
    shift, chat = None, False
    for i, e in enumerate(elements):
        if e["depth"] == 0:
            w, h = e["frame"][2:]
            shift = None if (h != H) else 0 if w in (W, 300) else W - w
            chat = h == H and w not in (W, 300)
        e["shift"], e["inchat"], e["window"] = shift, chat, (W, H)
    return elements
def middle(e): x, y, w, h = e["frame"]; return x + (e.get("shift") or 0) + w // 2, y + h // 2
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
    jobs = [("deleteonce~alice", "alice", ["--type", "Hello lab", "--key", "delete"]), ("deletepaused~alice", "alice", ["--type", "Hello lab", "--wait", "1", "--key", "delete", "--wait", "1", "--key", "delete"]), ("backspace~alice", "alice", ["--type", "Hello lab", "--wait", "1", "--key", "backspace"]), ("left~alice", "alice", ["--type", "Hello lab", "--wait", "1", "--key", "left", "--type", "X"])]
    text = find(base["alice"], lambda e: "That's all" in e.get("text", "") and e["inchat"])
    if text:
        x, y = middle(text)
        jobs += [("menu~alice", "alice", ["--menu", f"{x},{y}"]), ("select~alice", "alice", ["--select", f"{x-20},{y},{x+20},{y},1"]), ("double~alice", "alice", ["--select", f"{x},{y},{x},{y},2"]), ("scroll~alice", "alice", ["--scroll", f"{x-200},{y-150},0,900"])]
    row = find(base["list"], lambda e: "Lab Group" in e.get("text", ""))
    x, y = middle(row)
    jobs += [("row~group", "list", ["--click", f"{x},{y}", "--wait", "5"]), ("rowdown~group", "list", ["--mouse-down", f"{x},{y}", "--wait", "0.2", "--mouse-up", f"{x},{y}", "--wait", "5"]), ("rowmenu~group", "list", ["--menu", f"{x},{y}"]), ("rowfromchat~group", "alice", ["--click", f"{x},{y}", "--wait", "5"])]
    cell = next((e["id"] for e in base["list"]["elements"] if e.get("id", "").startswith("cp") and e.get("tappable")), None)
    jobs += [("rowtap", "list", ["--tap", cell, "--wait", "5"])]
    jobs += [("tab~" + n, "list", ["--click", f"{x},600", "--wait", "3"]) for n, x in (("contacts", 55), ("calls", 118), ("settings", 245))]
    jobs += [("searchclick", "list", ["--click", "150,65", "--type", "lab"]), ("find~alice", "alice", ["--key", "ctrl-f", "--type", "report"]), ("more~alice", "alice", ["--tap", "cluster|menu"]), ("emoji~alice", "alice", ["--tap", "k3.tap.entertainments"])]
    for r in pool.map(lambda j: run(*j), jobs):
        print("CANARY", r["name"], r["code"], r["seconds"], "s", r["count"], "new", [t for t in r["texts"] if t not in base[r["chat"]]["texts"] and not re.fullmatch(r"[0-9]+:[0-9]+.*", t)][:25], "gone", [t for t in base[r["chat"]]["texts"] if t not in r["texts"] and not re.fullmatch(r"[0-9]+:[0-9]+.*", t)][:12], flush=True)
    return bad
if mode == "canary": sys.exit(canary() > 0)
PLANS = [("--day", None, None)] * 8 + [("--night", None, None), ("--day", "640x600", None), ("--day", "1700x1100", None), ("--day", None, {"TG_OFFLINE_SEED_STORIES": "1", "TG_OFFLINE_SEED_TABS": "1", "TG_OFFLINE_SEED_UNREAD": "3"})]
theme, size, env = PLANS[shard]
twins = [i for i, p in enumerate(PLANS) if p == PLANS[shard]]
turn, turns = twins.index(shard), len(twins)
def key(e): return (e["kind"], e.get("id", ""), e.get("text", ""), tuple(e["frame"]))
def mark(r): return hash(tuple(sorted(key(e)[:3] for e in r["elements"])))
TABS = [("tab-contacts", 55), ("tab-calls", 118), ("tab-chats", 181), ("tab-settings", 245)]
def targets(r, old=()):
    known, out, places, ids = {key(e) for e in old}, [], set(), [e.get("id") for e in r["elements"] if e.get("tappable")]
    for e in r["elements"]:
        if key(e) in known or min(e["frame"][2:]) <= 3 or not (e.get("tappable") or (e.get("inchat") and e.get("text"))): continue
        i, (W, H) = e.get("id"), e["window"]
        x, y = middle(e)
        if e["shift"] is not None and 0 < x < W and 0 < y < H and not e.get("offscreen"):
            if (x, y) not in places: places.add((x, y)); out.append((["--click", f"{x},{y}"], f"{x},{y}", i or e.get("text") or e["kind"]))
        elif i and ids.count(i) == 1 and e.get("tappable") and i not in places: places.add(i); out.append((["--tap", i], None, i))
    return out
EDITS = [["--type", "Hello lab"], ["--type", "Hello lab", "--key", "return"], ["--type", "один\nдва 👩‍👩‍👧 end", "--key", "delete", "--key", "delete", "--key", "delete", "--key", "delete", "--key", "delete"], ["--type", "Hello lab", "--key", "ctrl-a", "--key", "delete"],
         ["--type", "Hello lab", "--key", "ctrl-a", "--key", "ctrl-b", "--key", "return"], ["--type", "Hello lab", "--key", "ctrl-z", "--key", "ctrl-shift-z"], ["--type", "**bold** __it__ `code` ||hid||", "--key", "return"], ["--type", "@"], ["--type", "/"], ["--type", ":smi"], ["--type", "x" * 3000], ["--type", "x" * 3000, "--key", "return"],
         ["--type", "\n".join(map(str, range(40)))], ["--key", "up"], ["--key", "ctrl-up"], ["--key", "ctrl-up", "--type", "answer", "--key", "return"], ["--type", "one", "--key", "return", "--type", "two", "--key", "return", "--key", "up", "--type", " more", "--key", "return"], ["--key", "escape"], ["--key", "ctrl-f"], ["--key", "ctrl-f", "--type", "report"], ["--key", "ctrl-f", "--type", "zzzz"], ["--key", "ctrl-k", "--type", "lab"],
         ["--key", "tab", "--key", "tab", "--key", "return"], ["--key", "pageup"], ["--key", "pagedown"], ["--commit", "привет"], ["--preedit", "に", "--commit", "日本"]]
def full():
    make_sample()
    pool, bases, queue = concurrent.futures.ThreadPoolExecutor(4), {}, deque()
    for c, r in zip(CHATS, pool.map(lambda c: run(f"{shard}~open~{c}", c, [], theme, size, env), CHATS)): bases[c] = r
    seen, first = {mark(r) for r in bases.values()}, []
    for c, r in bases.items():
        w, h = max((e["frame"][2:] for e in r["elements"]), default=(1000, 700))
        first += [(c, ["--scroll", f"{w*2//3},{h//2},0,{d}"], "scroll", 1) for d in (300, 5000, -5000)] + [(c, ["--scroll", f"{w//6},{h//2},0,{d}"], "listscroll", 1) for d in (300, -300)] + [(c, s, "edit", 1) for s in EDITS]
        first += [(c, ["--click", f"{x},{h-40}"], n, 1) for n, x in TABS]
        for act, at, n in targets(r): first += [(c, act, n, 1)] + ([(c, ["--menu", at], "menu~" + n, 1), (c, ["--hover", at], "hover~" + n, 3), (c, ["--select", f"{at},{at},2"], "double~" + n, 3)] if at else [])
    print("FACT first", len(first), "bases", {c: r["count"] for c, r in bases.items()}, flush=True)
    queue.extend(first[turn::turns])
    number = [0]
    def step(job):
        c, steps, n, depth = job
        with lock: number[0] += 1; i = number[0]
        r = run(f"{shard}~{i}~{c}~{n[:50]}", c, steps, theme, size, env)
        with lock:
            state = mark(r); fresh = state not in seen; seen.add(state)
        if r["code"] != 0 or not fresh or depth >= 3: return []
        after = targets(r, bases[c]["elements"])[:30]
        kids = [(c, [*steps, "--wait", "1.5", *act], n[:24] + "~" + m, depth + 1) for act, at, m in after]
        return kids + [(c, [*steps, "--wait", "1.5", "--menu", at], n[:24] + "~menu~" + m, 3) for act, at, m in after[:8] if at] + [(c, [*steps, "--wait", "1.5", "--key", "escape"], n[:24] + "~escape", 3)]
    active = set()
    while (queue or active) and time.time() - began < budget:
        while queue and len(active) < 4: active.add(pool.submit(step, queue.popleft()))
        done, active = concurrent.futures.wait(active, timeout=5, return_when=concurrent.futures.FIRST_COMPLETED)
        for f in done:
            try: queue.extend(f.result())
            except Exception as error: print("FACT script", repr(error)[:300], flush=True)
    print("FACT total", len(results), "ok", sum(r["code"] == 0 for r in results), "bad", sum(r["code"] != 0 for r in results), "states", len(seen), "left", len(queue), flush=True)
    pool.shutdown(wait=True, cancel_futures=True)
if mode == "full": full()
