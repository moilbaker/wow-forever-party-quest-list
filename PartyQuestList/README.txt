PARTY QUEST LIST 0.7.1, for World of Warcraft: Forever

INSTALL
1. Copy the PartyQuestList folder into
   World of Warcraft\_forever_\Interface\AddOns
   so that you have ...\AddOns\PartyQuestList\PartyQuestList.toc
2. Close the game completely and start it again.
3. On the character screen, click AddOns and check that Party Quest List is ticked.

Only you need it. The people you play with don't have to install anything.

THE SHORT LIST
- Every quest in the on-screen list is one line with its progress: "8/10", or for a quest with several
  objectives how many of them are done. The "All Objectives" and "Quests" titles are hidden.
- Every group can be minimised to its title and count: click the title, or select it with a controller.
  "Ready to hand in" starts out minimised.
- A quest you make progress on lights up for a few seconds. If it has several objectives, they show too.
- With a controller: hold both shoulder buttons and press up on the D-pad to go into the list. The quest
  you are on shows its objectives, its quest item and its voice-over button.
- With a mouse: point at a quest to see its objectives.
- /pql fold switches to the full list and back.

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
/pql fold   switches between the short list and the full list
/pql zone   turns tracking by zone on or off (off brings back the quests it untracked)
