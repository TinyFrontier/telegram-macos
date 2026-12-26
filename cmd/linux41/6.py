def step():
    sh(f"sox -n -r 44100 -c 1 {top}/long.wav synth 5 sine 440; which ffmpeg || sudo apt-get install -y -qq ffmpeg > /dev/null 2>&1; ffmpeg -loglevel error -y -i {top}/long.wav -c:a aac {sample}/audio.m4a; ls -la {sample}/audio.m4a")
    start(root="tune", wait=11); click(450,465,3); shot("z")
    raw=open(top/"o.raw","wb"); rec=subprocess.Popen(["timeout","9","parec","-d","out.monitor","--format=s16le","--rate=16000","--channels=1"],stdout=raw)
    time.sleep(1); click(919,432,2); shot("a"); time.sleep(5); shot("b"); rec.wait(); raw.close()
    import array
    d=(top/"o.raw").read_bytes(); a=array.array("h"); a.frombytes(d[:len(d)//2*2]); idx=[i for i,x in enumerate(a) if abs(x)>300]
    if idx:
        seg=a[idx[0]:idx[-1]]; print("sound for",round(len(seg)/16000,2),"s peak",max(map(abs,a)),"pitch about",round(sum(1 for x,y in zip(seg,seg[1:]) if (x<0)!=(y<0))/2/(len(seg)/16000)),"Hz")
    else: print("silence",len(a))
    sheet("z","a","b",box=(260,110,920,670),cols=3,width=560)
step()
