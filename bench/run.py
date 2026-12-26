import os, statistics, subprocess, sys
exe = {os.path.basename(p).split('.')[0]: os.path.abspath(p) for p in sys.argv[1:]}
print('FACT mode size | time_us: ' + ' '.join(exe) + ' | peak_KB: ' + ' '.join(exe))
for name, size, rounds in (('1KB', 1 << 10, 4000), ('1MB', 1 << 20, 300), ('8MB', 8 << 20, 40), ('100MB', 100 << 20, 5)):
    path = os.path.abspath('sample-' + name)
    open(path, 'wb').write(os.urandom(size))
    for mode in ('none', 'readFile', 'range', 'contents', 'open', 'limit'):
        got = {k: [] for k in exe}
        for turn in range(9):
            order = list(exe)
            order = order[turn % len(order):] + order[:turn % len(order)]
            for side in order:
                out = subprocess.run([exe[side], mode, path, str(rounds)], capture_output=True, text=True, check=True).stdout.split()
                got[side].append((float(out[0]), int(out[1])))
        print('FACT', mode, name, '|', ' '.join(f'{statistics.median(x[0] for x in got[k]):.2f}' for k in exe), '|', ' '.join(str(statistics.median(x[1] for x in got[k])) for k in exe), flush=True)
