# Party Quest List

An addon for World of Warcraft: Forever that keeps the on-screen quest list to one line for each quest and shows which quests your party is also on.

- **One line each:** every quest in the on-screen list is one line with its progress, such as "8/10". Its objectives show while your controller is on it, or in a tooltip when you point at it.
- **Shared quests:** groups quests into "Shared with …", "Just you" and "Ready to hand in", and marks shared quests in the quest log and on the world map. Nobody else has to install anything.
- **Current zone only:** tracks the quests you can progress or hand in where you are, and untracks the rest.
- **Finished quests:** shrink to one line with a green tick.
- **Collapsible groups:** click a heading, or select it with a controller, to minimise or open that group. "Ready to hand in" starts minimised.
- **Controller support:** works with the game's gamepad interface.

> **Status:** the automated tests pass, but the addon hasn't been confirmed in the live game yet.

## Download

**[Download PartyQuestList.zip](https://github.com/moilbaker/wow-forever-party-quest-list/raw/main/download/PartyQuestList.zip)** (version 0.7.0)

## Install

1. Unzip the download and copy the `PartyQuestList` folder into `World of Warcraft\_forever_\Interface\AddOns`.
2. Restart the game.
3. On the character screen, click **AddOns** and check that Party Quest List is ticked.

## Commands

| Command | What it does |
| --- | --- |
| `/pql` | Lists shared quests and says why each quest is or isn't tracked here |
| `/pql zone` | Turns tracking by zone on or off |
| `/pql fold` | Switches between one line for each quest and the full list |

Behaviour and limits are described in [PartyQuestList/README.txt](PartyQuestList/README.txt).

## Code

| File | Purpose |
| --- | --- |
| `Core.lua` | Party lookups, shared artwork, events and the slash command |
| `Zone.lua` | Decides which quests belong to the current zone, and tracks them |
| `Fold.lua` | Decides which quests in the on-screen list are open |
| `Tracker.lua` | Arranges the on-screen quest list |
| `Gamepad.lua` | Controller navigation and tooltips |
| `QuestLog.lua` | Ticks, badges and counts in the quest log |
| `Map.lua` | Badges and tooltips on the world map's quest icons |

The addon never writes to the game's own tables or calls its update functions, because that can make the game block clicks on quest items. Keep to that when changing it.

## Making the download

After changing the addon, commit it, rebuild the zip and update the version number under Download:

```sh
git archive --format=zip -o download/PartyQuestList.zip HEAD PartyQuestList
```

## Tests

The tests load the game's own quest list code on top of simulated frames. They need Lua 5.1.

```sh
git clone --depth 1 -b forever https://github.com/Gethe/wow-ui-source
tests/run.sh
```
