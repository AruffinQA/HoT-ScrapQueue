-- The addon's own overhead between batches must stay tiny: the next batch is loaded and Scrap is
-- re-clicked almost as soon as the previous batch is gone from the bags.
W.load()
W.scrapDelay = 1.5                                  -- how long the (simulated) game takes to destroy a batch
for s = 1, 16 do W.put(0, s) end
for s = 1, 11 do W.put(1, s) end                   -- 27 items = exactly three batches of 9
W.pickAll()
W.open()
W.run(0.3)
CraftingScrapBtn:Click()
W.run(30)
check("three batches", W.counts.clicks, 3)
check("everything scrapped", W.bagCount(), 0)
for i = 2, 3 do
    local overhead = W.clickTimes[i] - (W.clickTimes[i - 1] + W.scrapDelay)
    check(string.format("batch %d started within 0.2s of the previous one finishing (took %.2fs)", i, overhead),
        overhead <= 0.2, true)
end
