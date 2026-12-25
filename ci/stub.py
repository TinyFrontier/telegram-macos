import re, sys
text = open('packages/TelegramCallsCore/Sources/CCallEngine/include/call_engine.h').read()
names = sorted(set(re.findall(r'^CALL_ENGINE_API[^;(]*?(\w+)\(', text, re.M)))
open(sys.argv[1], 'w').write(''.join(f'__declspec(dllexport) void *{n}(void) {{ return 0; }}\n' for n in names))
print('FACT', len(names), 'call functions')
