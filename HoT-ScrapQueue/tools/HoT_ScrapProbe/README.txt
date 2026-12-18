HoT Scrap Probe 1.0 (diagnostic, WoW 3.3.5a)

Purpose: the Item Scrapper isn't an addon file on disk, so this tool looks at it
inside the running game and writes down how it is built and what it does.

Steps
  1. Put the HoT_ScrapProbe folder in Interface\AddOns\ and log in.
  2. Open the Item Scrapper tab so it is visible on screen.
  3. Type  /sprobe scan   -> a window opens with a report.
     Click in the text, press Ctrl+A then Ctrl+C, and paste it to Claude.
  4. Type  /sprobe focus  then move your mouse over an item slot of the scrapper
     within 3 seconds. Repeat over the "Start" button and over the tab itself.
     Then  /sprobe show  and copy everything again.
  5. Type  /sprobe log   (starts recording), do one scrap by hand: put an item in a
     slot, click Start, wait until it finishes, then  /sprobe log  again.
     The window opens with every call the scrapper made. Copy it too.

The log can include chat you type while recording, so only do the scrapper
actions while it is on. /sprobe clear wipes everything.
