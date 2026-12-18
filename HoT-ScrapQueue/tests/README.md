# Tests

`mock_wow.lua` is a small fake of the WoW 3.3.5a API plus a simulated Item Scrapper. Each file in
`scenarios/` runs in a fresh Lua 5.1 state and uses `check(label, actual, expected)`.

```
pip install lupa
python tests/run_tests.py [name-filter]
```

Write a new scenario by copying a short one such as `03_manual_scrap_is_safe.lua`. Useful helpers:
`W.put(bag, slot, {quality=, ilvl=, catalyst=, name=, equip=, noIlvl=})`, `W.pickAll()`, `W.open()`,
`W.run(seconds)`, `W.loaded()`, `W.remaining(bag, from, to)`, `W.tickCatalyst(name, on)`, `W.setIlvl(text)`.
