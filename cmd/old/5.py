def edit(): back(); right(1190,512,1.2); click(1042,598,1.5)
def step():
    edit(); shot("edit0"); one(); dnd(BIG,(840,300),"editbig",1.5)
    edit(); dnd(NOTE,(840,300),"editsmall",2)
    edit(); copy(NOTE); click(600,825,.6); key("ctrl","v"); time.sleep(2); shot("editpaste")
    back(); click(332,827,1.5); click(362,710,3); shot("dialog"); sh("wmctrl -lG"); log(600)
    sheet("edit0","editbig-over","editbig-after","editsmall-over","editsmall-after","editpaste","dialog",cols=2,width=1000)
step()
