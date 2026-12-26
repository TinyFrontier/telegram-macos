import os, statistics, subprocess, sys
exe = {'before': sys.argv[1], 'after': sys.argv[2]}
print('FACT mode size before_us after_us ratio before_peak_KB after_peak_KB')
for name, size, rounds in (('1KB', 1 << 10, 4000), ('1MB', 1 << 20, 300), ('100MB', 100 << 20, 5)):
    path = os.path.abspath('sample-' + name)
    open(path, 'wb').write(os.urandom(size))
    for mode in ('none', 'readFile', 'range', 'contents', 'open', 'limit'):
        got = {k: [] for k in exe}
        for turn in range(7):
            for side in (('before', 'after') if turn % 2 else ('after', 'before')):
                out = subprocess.run([exe[side], mode, path, str(rounds)], capture_output=True, text=True, check=True).stdout.split()
                got[side].append((float(out[0]), int(out[1])))
        t = {k: statistics.median(x[0] for x in v) for k, v in got.items()}; m = {k: statistics.median(x[1] for x in v) for k, v in got.items()}
        print(f"FACT {mode} {name} {t['before']:.2f} {t['after']:.2f} {t['after'] / max(t['before'], 0.001):.2f} {m['before']} {m['after']}", flush=True)
