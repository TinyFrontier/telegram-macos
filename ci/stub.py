import re,sys
names=sorted(set(re.findall(r'CALL_ENGINE_API[^;(]*?(\w+)\(',open('packages/TelegramCallsCore/Sources/CCallEngine/include/call_engine.h').read())))
open(sys.argv[1],'w').write(''.join(f'void *{n}(void) {{ return 0; }}\n' for n in names))
print(len(names),'functions')
