def step():
    start(root="voice2", wait=9); click(450,255,1.5); click(450,325,1.5); click(450,255,2); shot("a")
    subprocess.Popen("sox -n -t raw -r 16000 -e signed -b 16 -c 1 - synth 30 sine 440 2>/dev/null | pacat --raw --format=s16le --rate=16000 --channels=1 -d mic",shell=True,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL); time.sleep(1)
    g.moveTo(1138,740); g.mouseDown(); time.sleep(4); g.mouseUp(); time.sleep(2.5); shot("b")
    raw=open(top/"o.raw","wb"); rec=subprocess.Popen(["timeout","6","parec","-d","out.monitor","--format=s16le","--rate=16000","--channels=1"],stdout=raw)
    time.sleep(1); click(970,690,3.5); shot("c"); rec.wait(); raw.close()
    import array
    d=(top/"o.raw").read_bytes(); a=array.array("h"); a.frombytes(d[:len(d)//2*2]); loud=[x for x in a if abs(x)>500]; first=next((i for i,x in enumerate(a) if abs(x)>500),0); seg=a[first+4000:first+20000]
    print("samples",len(a),"peak",max(map(abs,a),default=0),"zero crossings/2 per s",sum(1 for x,y in zip(seg,seg[1:]) if (x<0)!=(y<0))/2/(max(1,len(seg))/16000))
    sheet("a","b","c",box=(260,110,920,670),cols=3,width=560)
step()
