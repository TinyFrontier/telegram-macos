def step():
    click(450,255,1.5); shot("a")
    sh("sudo apt-get install -y -qq pulseaudio pulseaudio-utils sox libasound2-plugins > /dev/null 2>&1; pulseaudio --start --exit-idle-time=-1; sleep 1; pactl load-module module-null-sink sink_name=mic; pactl load-module module-null-sink sink_name=out; pactl set-default-sink out; pactl load-module module-remap-source master=mic.monitor source_name=realmic; pactl set-default-source realmic; pactl list short sources")
    subprocess.Popen("sox -n -t raw -r 16000 -e signed -b 16 -c 1 - synth 40 sine 440 2>/dev/null | pacat --raw --format=s16le --rate=16000 --channels=1 -d mic",shell=True,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
step()
