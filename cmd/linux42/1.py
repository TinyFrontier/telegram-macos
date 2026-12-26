def step():
    start(root="rtl", wait=10); click(515,731,1.5); wheel(-10,450,550); shot("a")
    wheel(-20,450,550); shot("b"); click(450,560,1.5); shot("c")
    sheet("a","b","c",box=(260,110,920,670),cols=3,width=560)
step()
