def step():
    raw=open(top/"o.raw","wb"); rec=subprocess.Popen(["timeout","7","parec","-d","out.monitor","--format=s16le","--rate=16000","--channels=1"],stdout=raw)
    time.sleep(1); click(919,432,1.5); shot("a"); time.sleep(3); shot("b"); rec.wait(); raw.close()
    import array
    d=(top/"o.raw").read_bytes(); a=array.array("h"); a.frombytes(d[:len(d)//2*2]); idx=[i for i,x in enumerate(a) if abs(x)>300]
    if idx:
        seg=a[idx[0]:idx[-1]]; print("sound for",round(len(seg)/16000,2),"s peak",max(map(abs,a)),"pitch about",round(sum(1 for x,y in zip(seg,seg[1:]) if (x<0)!=(y<0))/2/(len(seg)/16000)),"Hz")
    else: print("silence",len(a))
    sheet("a","b",box=(260,110,920,670),cols=2,width=700)
step()
