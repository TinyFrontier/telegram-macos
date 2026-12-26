def pick(path):
    click(332,827,1.2); click(362,710,3.5); key("ctrl","l"); text(str(path)); key("enter",wait=2.5)
def step():
    key("escape"); time.sleep(1); back(); pick(top/"files/big-film.mp4"); shot("clipbig")
    back(); pick(top/"files/small-note.txt"); shot("clipsmall")
    back(); key("escape"); time.sleep(1); shot("home"); click(76,820,2); shot("tab1")
    sheet("clipbig","clipsmall","home","tab1",cols=2,width=1000)
step()
