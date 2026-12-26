import sys
p='packages/PlatformServices/Sources/PlatformServices/PlatformOpenFile.swift';s=open(p,newline='').read()
a='        bytes.reserveCapacity(min(count, max(0, size - Int(offset)) + 1))'
b={'full':a,'piece':'        bytes.reserveCapacity(chunk.count)','none':''}[sys.argv[1]]
assert s.count(a)==1; open(p,'w',newline='').write(s.replace(a,b))
