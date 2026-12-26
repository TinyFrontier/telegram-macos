def place(): sh("wmctrl -r Telegram -b remove,maximized_vert,maximized_horz; wmctrl -r Telegram -e 0,20,20,1340,840"); time.sleep(1.5)
def step():
    start(root="s1", wait=12, TG_OFFLINE_SEED_STORIES="1"); place(); shot("a")
    click(60,125,3); shot("b"); click(170,128,2); shot("c")
    sheet("a","b","c",cols=2,width=1000)
step()
