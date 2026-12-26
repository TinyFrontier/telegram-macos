sh("wmctrl -r Telegram -e 0,271,130,900,640"); time.sleep(1.5); sh("wmctrl -lG")
click(420,195+2,1); shot("a")
key("escape"); click(450,730,2); 
click(420,195,1); text("lab"); right(330,195,1.5); shot("b"); key("down"); key("down"); shot("c"); key("escape",wait=1); shot("d")
key("escape"); key("escape")
click(450,465,2); right(870,692,1.5); shot("e"); key("escape"); key("menu"); time.sleep(1); shot("f"); 
sheet("a","b","c","d","e","f",box=(270,108,900,667),cols=2,width=900)
