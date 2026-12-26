import io, json, os, shutil, struct, subprocess, sys, time, traceback, contextlib, zlib
from pathlib import Path
target, program = sys.argv[1], Path(sys.argv[2]).resolve()
import pyautogui as g
from PIL import ImageGrab
g.FAILSAFE = False; g.PAUSE = 0.05
WIN = sys.platform == "win32"
top = Path.cwd(); sample = top / "sample"; sample.mkdir(exist_ok=True)
media = top / "packages/Loom/Devkit/media/fixtures"
for a, b in {"sample.jpg": "photo.jpg", "sample.mp4": "video.mp4", "sd-709.mp4": "animation.mp4", "tone.m4a": "audio.m4a", "plane.tgs": "sticker.tgs"}.items():
    if (media / a).exists(): shutil.copyfile(media / a, sample / b)
w, h = 640, 400
raw = b"".join(b"\0" + b"".join(bytes((x * 255 // w, y * 255 // h, 120)) for x in range(w)) for y in range(h))
part = lambda t, d: struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
(sample / "photo.png").write_bytes(b"\x89PNG\r\n\x1a\n" + part(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0)) + part(b"IDAT", zlib.compress(raw)) + part(b"IEND", b""))
(sample / "document.pdf").write_bytes(b"%PDF-1.4\n1 0 obj<</Type/Catalog/Pages 2 0 R>>endobj\n2 0 obj<</Type/Pages/Kids[3 0 R]/Count 1>>endobj\n3 0 obj<</Type/Page/Parent 2 0 R/MediaBox[0 0 200 200]>>endobj\ntrailer<</Root 1 0 R>>\n%%EOF\n")
out, p = None, None
def shot(name, region=None):
    im = ImageGrab.grab() if WIN else ImageGrab.grab(xdisplay=os.environ["DISPLAY"]); im.convert("RGB").save(out / (name + ".jpg"), quality=80)
def sheet(*names, box=None, cols=2, width=760, to="m"):
    from PIL import Image
    ims = [Image.open(out / (n + ".jpg")) for n in names]
    if box: ims = [i.crop((box[0], box[1], box[0] + box[2], box[1] + box[3])) for i in ims]
    ims = [i.resize((width, i.height * width // i.width)) for i in ims]; hh = max(i.height for i in ims)
    m = Image.new("RGB", (width * cols, hh * ((len(ims) + cols - 1) // cols)), "red")
    for k, i in enumerate(ims): m.paste(i, ((k % cols) * width, (k // cols) * hh))
    m.save(out / (to + ".jpg"), quality=85)
def start(*args, root="root", wait=9, sample_=True, **env):
    global p
    stop()
    command = [str(program), "--root", str(top / root), "--day"] + (["--sample", str(sample)] if sample_ else []) + list(args)
    log = open(top / "app.log", "wb")
    p = subprocess.Popen(command, stdout=log, stderr=log, env=os.environ | {"TG_OFFLINE_SEED_MESSAGES": "1"} | env); time.sleep(wait)
    print("started, code", p.poll())
def stop():
    if p and p.poll() is None: p.kill(); p.wait()
def log(n=3000): print((top / "app.log").read_bytes().decode(errors="replace")[-n:])
def click(x, y, wait=1, **k): g.moveTo(x, y); time.sleep(0.15); g.click(x, y, **k); time.sleep(wait)
def right(x, y, wait=1): click(x, y, wait, button="right")
def double(x, y, wait=1): click(x, y, wait, clicks=2, interval=0.08)
def drag(x, y, a, b, t=0.6, wait=1): g.moveTo(x, y); g.mouseDown(); g.moveTo(a, b, t); time.sleep(0.2); g.mouseUp(); time.sleep(wait)
def key(*k, wait=0.6): g.hotkey(*k); time.sleep(wait)
def text(s, wait=0.6): g.write(s, interval=0.03); time.sleep(wait)
def wheel(n, x=None, y=None, wait=0.8):
    if x: g.moveTo(x, y)
    for _ in range(abs(n)): g.scroll((1 if n > 0 else -1) * (120 if WIN else 1)); time.sleep(0.03)
    time.sleep(wait)
def sh(c): r = subprocess.run(c, shell=True, capture_output=True, text=True, errors="replace"); print((r.stdout + r.stderr)[-4000:]); return r
git = lambda *a, cwd=top, **k: subprocess.run(["git", *a], cwd=cwd, capture_output=True, text=True, **k)
url = f"https://x-access-token:{os.environ['GH_TOKEN']}@github.com/{os.environ['GITHUB_REPOSITORY']}.git"
store = top.parent / "store"; shutil.rmtree(store, ignore_errors=True); store.mkdir()
git("init", "-q", cwd=store); git("config", "user.name", "ci", cwd=store); git("config", "user.email", "ci@localhost", cwd=store)
def send(n):
    git("add", "-A", cwd=store); git("commit", "-q", "-m", str(n), cwd=store)
    r = git("push", "-q", "-f", url, f"HEAD:refs/heads/ci-small-live-{target}", cwd=store)
    if r.returncode: print("push failed", r.stderr.replace(os.environ["GH_TOKEN"], "***")[-300:], file=sys.__stdout__, flush=True)
step_n, last = 1, time.time()
(store / "ready").write_text(str(g.size())); send("ready")
space = globals()
while time.time() - last < 3000:
    r = git("fetch", "-q", "--depth", "1", url, "+refs/heads/ci-small-cmd:refs/ci/live")
    c = git("show", f"refs/ci/live:cmd/{target}/{step_n}.py")
    if c.returncode: time.sleep(3); continue
    out = store / str(step_n); out.mkdir(); buffer = io.StringIO()
    with contextlib.redirect_stdout(buffer), contextlib.redirect_stderr(buffer):
        try: exec(c.stdout, space)
        except SystemExit: break
        except Exception: traceback.print_exc()
        if p: print("alive" if p.poll() is None else f"EXIT CODE {p.returncode}")
    try: shot("end")
    except Exception as e: buffer.write(repr(e))
    (out / "log.txt").write_text(buffer.getvalue(), encoding="utf-8"); send(step_n); print(step_n, "done", flush=True); step_n += 1; last = time.time()
