#!/bin/sh
# Runs the tests. Needs Lua 5.1 and a copy of the game's interface code:
#   git clone --depth 1 -b forever https://github.com/Gethe/wow-ui-source
#   WOW_UI=wow-ui-source tests/run.sh
cd "$(dirname "$0")/.." || exit 1
WOW_UI="${WOW_UI:-wow-ui-source}" TESTS=tests ADDON=PartyQuestList lua5.1 tests/run.lua
