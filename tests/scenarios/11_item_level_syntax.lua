-- Item level box: "N" = exactly N, "N+" = N and above, "A-B" = a range, and they can be combined.
W.load()
for i, level in ipairs({199, 200, 201, 230, 231}) do W.put(1, i, {ilvl = level}) end
W.pickAll()
W.open()
W.run(1)
check("no filter: everything loaded", W.loaded(), "1:1,1:2,1:3,1:4,1:5")

W.setIlvl("200+");        W.run(3)
check("200+ keeps 200 and above", W.loaded(), "1:1")
W.setIlvl("230");         W.run(3)
check("a plain 230 keeps only 230", W.loaded(), "1:1,1:2,1:3,1:5")
W.setIlvl("199-200, 231+"); W.run(3)
check("ranges can be combined", W.loaded(), "1:3,1:4")
W.setIlvl("");            W.run(3)
check("clearing the box keeps nothing", #W.scrapList, 5)
