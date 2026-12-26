def step():
    click(420,445,2); shot("a"); wheel(-8,870,600); shot("b")
    start(root="rtl2", wait=6)
    for i in range(6): click(450,255+70*(i%4),1.2); shot(f"t{i}")
    sheet("a","b",*[f"t{i}" for i in range(6)],box=(260,110,920,670),cols=3,width=560)
step()
