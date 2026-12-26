def typed(name, s): text(s, 0.8); shot(name)
def step():
    start(root="ev", wait=12); shot("start"); click(450,255,2); click(800,740,1); typed("typed","before ")
    sh("wmctrl -lG; xdotool getactivewindow getwindowname; xprop -root _NET_SUPPORTING_WM_CHECK _NET_CLIENT_LIST; xrandr | head -8")
    sh("pkill openbox; sleep 2"); shot("nowm"); text("nowm "); shot("nowm2")
    subprocess.Popen(["openbox"],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL); time.sleep(3); shot("wmback"); click(800,740,1); typed("wmback2","wmback "); sh("wmctrl -lG")
    subprocess.Popen(["metacity","--replace"],stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL); time.sleep(4); shot("metacity"); click(800,740,1); typed("metacity2","meta "); sh("wmctrl -lG")
    sheet("typed","nowm2","wmback2","metacity2",cols=2,width=900); log(1500)
step()
