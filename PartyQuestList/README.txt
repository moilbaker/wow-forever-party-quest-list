PARTY QUEST LIST 0.6.0, for World of Warcraft: Forever

INSTALL
1. Copy the PartyQuestList folder into
   World of Warcraft\_forever_\Interface\AddOns
   so that you have ...\AddOns\PartyQuestList\PartyQuestList.toc
2. Close the game completely and start it again.
3. On the character screen, click AddOns and check that Party Quest List is ticked.

Only you need it. The people you play with don't have to install anything.

THE SHORT LIST
- While you play, the on-screen list shows one quest with its objectives, and one line for the rest,
  such as "4 more, 5 to hand in". The "All Objectives" and "Quests" titles are hidden.
- The quest in view is the one you picked (the one the game's arrow points to). If you picked none, it is
  the last one you made progress on.
- When another quest moves on, it shows for a few seconds.
- With a controller: hold both shoulder buttons and press up on the D-pad to go into the list. The whole
  list opens, and the quest you are on shows its objectives, its quest item and its voice-over button. Press the
  bottom face button to pick that quest. Leave the list and it folds away again.
- With a mouse: move over the list to open all of it.
- /pql fold turns this off, for the full list all the time.

WHAT IT DOES
- On-screen list: sorts quests into "Shared with <name>" (or "Shared with party"),
  "Just you" and "Ready to hand in". Finished quests shrink to one line with a green tick.
- Tracks the quests you can progress or hand in in your current zone, and untracks the rest. This
  updates by itself as you change zone. Untracked quests stay in your quest log.
- If you track or untrack a quest yourself, that stands until you go to another zone.
- Click a section title to collapse or expand it (with a controller, select it and press
  the select button). It stays that way next time you play.
- Quest log: the same ticks and one-line quests, a blue badge on shared quests, and a
  count of shared quests on each zone.
- In a party of three or more, the names of whoever shares a quest are shown under it.
- World map: the same blue badge on the round "..." and "?" icons of shared quests, with a number when
  two or more people share one. Point at an icon to see who they are and their progress.
- Mouse over a quest (or select it with a controller) for the full text and party progress.

GOOD TO KNOW
- It only knows about people in your party. In a raid, that is your own group.
- Badges appear on the world map, not the minimap.
- Tracking doesn't change during combat or on a flight path. It catches up afterwards.
- The arrow to the quest you have selected stays, even when that quest is for another zone.
- Zones come from the quest spots the game shows on the map. A quest without one goes by the
  zone it is listed under in the quest log.
- The game decides how many quests fit on screen before finished ones are shrunk, so with a
  very long list it can still leave some out.
- With a controller, the order can lag behind until combat ends, because the game doesn't
  let addons change controller navigation during a fight.

COMMANDS
/pql        lists the shared quests and the zone decision for each quest, and redraws both lists
/pql fold   turns the short list on or off
/pql zone   turns tracking by zone on or off (off brings back the quests it untracked)
