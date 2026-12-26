def rdrag(x,y,a,b,name=None):
    g.moveTo(x,y); time.sleep(0.2); g.mouseDown(button="right"); time.sleep(0.8); g.moveTo(a,b,0.6); time.sleep(0.3)
    if name: shot(name)
    g.mouseUp(button="right"); time.sleep(1)
box=(270,108,900,667)
click(515,730,2); click(420,265,2)
click(684,379,1); text("I beleive you wook here "); time.sleep(2.5); shot("a")
right(650,379,2.5); shot("b"); key("escape")
right(735,379,2.5); shot("c")
sh("wmctrl -r Telegram -e 0,271,152,900,300"); time.sleep(2); shot("d"); sh("wmctrl -lG")
right(735,379,2.5); shot("e"); 
sh("wmctrl -r Telegram -e 0,271,152,900,640"); time.sleep(2); shot("f")
sheet("a","b","c","d","e","f",box=box,cols=2,width=900)
