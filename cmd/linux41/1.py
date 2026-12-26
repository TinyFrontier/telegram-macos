def step():
    sh("pactl info | grep -i default; pactl list short sinks")
    start(root="voice", wait=10); click(450,255,1.5); shot("a")
    g.moveTo(1138,740); g.mouseDown(); time.sleep(4); g.mouseUp(); time.sleep(2); shot("b")
    rec=subprocess.Popen("timeout 7 parec -d @DEFAULT_MONITOR@ --format=s16le --rate=16000 --channels=1 > "+str(top/"o.raw"),shell=True)
    time.sleep(1); click(960,685,3); shot("c"); time.sleep(3); rec.wait()
    import array
    a=array.array("h"); d=(top/"o.raw").read_bytes(); a.frombytes(d[:len(d)//2*2]); print("samples",len(a),"peak",max(map(abs,a),default=0))
    sheet("a","b","c",box=(260,110,920,670),cols=3,width=560)
step()
