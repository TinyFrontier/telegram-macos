import re, subprocess, sys, shutil, json
from pathlib import Path
from concurrent.futures import ThreadPoolExecutor
from PIL import Image, ImageDraw
exe, out = sys.argv[1], Path("C:/o"); out.mkdir(exist_ok=True)
files = sorted(f for d in sys.argv[2:] for f in Path(d).rglob("*.pdf") if f.stat().st_size < 3_000_000)
def run(f):
    d = Path("C:/w") / (f.stem + str(abs(hash(str(f))) % 9999)); d.mkdir(parents=True, exist_ok=True)
    try: r = subprocess.run([exe, str(f), str(d)], capture_output=True, text=True, timeout=90, errors="replace"); t, c = r.stdout, r.returncode
    except subprocess.TimeoutExpired as e: t, c = (e.stdout or b"").decode(errors="replace") if isinstance(e.stdout, bytes) else (e.stdout or ""), "timeout"
    return f, d, c, t
rows, docs = [], []
with ThreadPoolExecutor(4) as pool:
    for f, d, c, t in pool.map(run, files):
        m = re.search(r"DOC (-?\d+) (-?\d+)", t); docs.append((f.name, c, *(map(int, m.groups()) if m else (None, None))))
        for l in t.splitlines():
            m = re.match(r"PAGE (\d+) native=(\w+) shared=(\w+) size=(\S+) mean=(\S+) far=(\S+) ms=(\d+)/(\d+)", l)
            if m: rows.append((float(m[6]), float(m[5]), f.name, int(m[1]), m[2] == "true", m[3] == "true", m[4], int(m[7]), int(m[8]), str(d)))
(out / "rows.json").write_text(json.dumps({"rows": rows, "docs": docs}))
both = [r for r in rows if r[4] and r[5]]
print("documents", len(docs), "crash/timeout", [d for d in docs if d[1] != 0][:20])
print("opened native/shared/both", sum((d[2] or -1) > 0 for d in docs), sum((d[3] or -1) > 0 for d in docs), sum((d[2] or -1) > 0 and (d[3] or -1) > 0 for d in docs))
print("pages", len(rows), "both", len(both), "native only", sum(r[4] and not r[5] for r in rows), "shared only", sum(r[5] and not r[4] for r in rows), "size differs", sum(len(set(r[6].split("/"))) > 1 for r in both))
for k in (0, .1, .5, 1, 2, 5, 10, 20): print("far <=", k, "%:", sum(r[0] <= k for r in both))
def sheet(rs, name):
    W = 300; m = Image.new("RGB", (W * 2 * 4 + 30, 0 + 330 * ((len(rs) + 3) // 4)), "gray"); dr = ImageDraw.Draw(m)
    for k, r in enumerate(rs):
        for j, s in enumerate("ab"):
            p = Path(r[9]) / f"{r[3]}-{s}.ppm"
            if p.exists():
                i = Image.open(p); i.thumbnail((W - 6, 310)); m.paste(i, ((k % 4) * (W * 2 + 10) + j * W, (k // 4) * 330 + 14))
        dr.text(((k % 4) * (W * 2 + 10), (k // 4) * 330), f"{r[2][:40]} p{r[3]} far {r[0]}", fill="yellow")
    m.save(out / name, quality=88)
both.sort(reverse=True)
sheet(both[:16], "worst.jpg"); mid = [r for r in both if 1 < r[0] < 6]; sheet(mid[:: max(1, len(mid) // 16)][:16], "middle.jpg")
sheet([r for r in rows if r[4] != r[5]][:16], "one.jpg")
