def step():
    click(450,325,1.5); click(660,615,2.5); shot("a"); key("esc",wait=1); click(660,695,2.5); shot("b")
    sheet("a","b",box=(260,110,920,670),cols=2,width=700)
step()
