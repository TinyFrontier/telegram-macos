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
PLANS = [("--day", None, None)] * 8 + [("--night", None, None), ("--day", "640x600", None), ("--day", "1700x1100", None), ("--day", None, {"TG_OFFLINE_SEED_STORIES": "1", "TG_OFFLINE_SEED_TABS": "1", "TG_OFFLINE_SEED_UNREAD": "3"})]
theme, size, env = PLANS[shard]
twins = [i for i, p in enumerate(PLANS) if p == PLANS[shard]]
turn, turns = twins.index(shard), len(twins)
def key(e): return (e["kind"], e.get("id", ""), e.get("text", ""), tuple(e["frame"]))
def mark(r): return hash(tuple(sorted(key(e)[:3] for e in r["elements"])))
def targets(r, old=()):
    known, out, places = {key(e) for e in old}, [], set()
    w, h = max((e["frame"][2:] for e in r["elements"]), default=(0, 0))
    for e in r["elements"]:
        x, y = middle(e)
        if e.get("tappable") and key(e) not in known and 0 < x < w and 0 < y < h and min(e["frame"][2:]) > 3 and (x, y) not in places:
            places.add((x, y)); out.append((x, y, e.get("id") or e.get("text") or e["kind"]))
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
        for x, y, n in targets(r): first += [(c, ["--click", f"{x},{y}"], n, 1), (c, ["--menu", f"{x},{y}"], "menu~" + n, 1), (c, ["--hover", f"{x},{y}"], "hover~" + n, 3), (c, ["--select", f"{x-15},{y},{x+15},{y},2"], "select~" + n, 3)]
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
        kids = [(c, [*steps, "--wait", "1.5", "--click", f"{x},{y}"], n[:24] + "~" + m, depth + 1) for x, y, m in after]
        return kids + [(c, [*steps, "--wait", "1.5", "--menu", f"{x},{y}"], n[:24] + "~menu~" + m, 3) for x, y, m in after[:8]] + [(c, [*steps, "--wait", "1.5", "--key", "escape"], n[:24] + "~escape", 3)]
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
