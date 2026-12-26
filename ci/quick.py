import re, sys
from pathlib import Path
p = Path('packages/TelegramHost/build.py'); s = p.read_text(encoding='utf-8')
for a, b in (('        call_engine(options.jobs)\n', ''), ('            build_helpers(output, options.jobs, helpers)\n', '            pass\n'), ('not (library.parents[1] / "SHA256SUMS").is_file()', 'False')):
    assert s.count(a) == 1, a
    s = s.replace(a, b)
if sys.platform != 'win32': s = s.replace('"-Xswiftc", "-use-ld=lld", ', '')
p.write_text(s, encoding='utf-8', newline='\n')
names = lambda path, tag: sorted(set(re.findall(r'\b(call_\w+|CallEngine\w*|\w+)\(', '\n'.join(l for l in open(path).read().split('\n') if tag in l))))
for h, n in (('packages/TelegramCallsCore/Sources/CCallEngine/include/call_engine.h', 'engine'), ('packages/CallsMediaIsolation/Sources/CCallMedia/include/call_media.h', 'media')):
    t = open(h).read()
    f = sorted(set(re.findall(r'^\s*(?:CALL_\w+_API|extern)?[^;(#/{}]*?\b(\w+)\([^;{]*\);', t, re.M)))
    f = [x for x in f if x.startswith('call') or x.startswith('tg')]
    open(n + '.c', 'w').write(''.join(('__declspec(dllexport) ' if sys.platform == 'win32' else '') + f'void *{x}(void) {{ return 0; }}\n' for x in f))
    print('FACT stub', n, len(f))
