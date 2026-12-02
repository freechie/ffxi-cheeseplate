# Keybinds: THF / DNC / NIN

Ctrl and Alt plus 1-0 run the **in-game macro book**. The keylabels overlay describes the set that is selected. It does not press those keys.

**Maintained book:** **1 THF/DNC** (set 1 Ctrl = Dancer, Alt = Evisceration openers; set 2 Ctrl = utility, Alt = Exenterator openers). Books 2–20 are blank. DNC-main and NIN-main books come back when those jobs hit 99. Regenerate with `python windower/scripts/sync_macro_names.py` (close FFXI first). It writes the repo copy and the Steam client's `FFXINA\SquareEnix\FINAL FANTASY XI\USER\158678d`.

| Keys | What happens |
| --- | --- |
| Ctrl or Alt + 1-0 | Runs that slot on the current macro set |
| Ctrl or Alt + Shift + 1-0 | Switches to that set (0 is set 10) |
| Ctrl or Alt + Up or Down | Cycles macro sets |
| Alt+F1 | TP set toggle (GearSwap) |
| Alt+F2 | Idle set toggle (GearSwap) |
| Alt+F3 | Force TH set (GearSwap) |

Hold Ctrl or Alt (or a trigger) to see the current set. `//kl refresh` re-reads the book, `//kl page <1-10>` selects a set, and `//kl pos <x> <y>` moves the overlay.

Building Flourish (50), Wild Flourish (60), and Chocobo Jig II wait for Dancer main. Subjob cap is 49. Alt+F1–F3 stay GearSwap binds. Reload with `//gs reload` and `//lua r keylabels`.

Controller uses the native gamepad + in-game Ctrl/Alt books (no padmacros). Hold **LT** for the Ctrl overlay, **RT** for Alt (keylabels only). Keyboard modifiers always win over triggers so the overlay matches the in-game macro bar. LB tap for autorun can stay in the Steam layout when you use it.

Alt+F1–F3 (TP / Idle / TH) are GearSwap binds only — they show in the keylabels overlay, not on the in-game 1–0 macro bar.

## THF / DNC (book 1)

| Key | Ctrl (Dancer) | Alt (Evisceration) |
| --- | --- | --- |
| 1 | Box Step | Evisceration (WS only) |
| 2 | Quickstep | SA Evisc (SA → Feint → Evisceration; skip CDs) |
| 3 | Haste Samba | TA Evisc (TA → Feint → Evisceration; skip CDs) |
| 4 | Stutter Step | SATA Evisc (SA → TA → Feint → Evisceration; skip CDs) |
| 5 | Reverse Flourish | Feint |
| 6 | Violent Flourish | Hide |
| 7 | Curing Waltz III | Despoil (TH tag) |
| 8 | Healing Waltz | Conspirator |
| 9 | Divine Waltz | Perfect Dodge |
| 0 | Animated Flourish | Flee |

### Set 2 (utility)

| Key | Ctrl | Alt (Exenterator) |
| --- | --- | --- |
| 1 | Spectral Jig | Exenterator (WS only) |
| 2 | Drain Samba II | SA Exen (SA → Feint → Exenterator; skip CDs) |
| 3 | Aspir Samba | TA Exen (TA → Feint → Exenterator; skip CDs) |
| 4 | Assassin's Charge | SATA Exen (SA → TA → Feint → Exenterator; skip CDs) |
| 5 | Collaborator (`<stpt>`) | Aeolian Edge |
| 6 | Accomplice (`<stpt>`) | |
| 7 | Bully | |
| 8 | Steal | |
| 9 | Mug | |
| 0 | Larceny | |

Despoil is the JA TH tag on set 1; Alt+F3 still toggles force TH gear when `sets.TP.TH` has real TH pieces (e.g. Chaac Belt). Evisceration SATA is Alt+4 on set 1. Exenterator SATA is Alt+4 on set 2. Change to that page from the macro book; Alt+1–4 on set 2 run Exenterator.

## DNC (deferred)

Dancer-main macro book is not maintained until DNC 99. The `DNC.lua` GearSwap file still has older binds for leveling.

## NIN (deferred)

Ninja-main macro book is not maintained until NIN 99. The `NIN.lua` GearSwap file still has older binds for leveling.
