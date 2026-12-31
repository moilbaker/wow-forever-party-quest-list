package.path = os.getenv("TESTS") .. "/?.lua;" .. package.path
local W = require("wow")
local New, noop = W.New, function() end
local container, module = W.LoadTracker()
local gameUpdate = container.Update	-- the game keeps a reference too, so hooks on it are not run

-- The quest log
Constants = { QuestWatchConsts = { MAX_QUEST_WATCHES = 25 } }
QuestUtils_GetNumPartyMembersOnQuest = function(id) local n = 0; for i = 1, GetNumSubgroupMembers() do if C_QuestLog.IsUnitOnQuest("party" .. i, id) then n = n + 1 end end return n end
QuestUtils_DecorateQuestText = function(_, t) return t end
GetDifficultyColor = function() return { r = 1, g = 1, b = 1 } end
C_PlayerInfo = { GetContentDifficultyQuestForPlayer = noop }
SmartNavigation_MarkFrameIgnored = noop
C_QuestInfoSystem = { GetQuestClassification = noop }
QuestLogQuests_ShowQuestCount = noop
QuestLogButtonTypes = nil
W.Load("Blizzard_SharedXML/LayoutFrame.lua")
W.Load("Blizzard_UIPanels_Game/Mainline/QuestMapFrame.lua")
QuestLogQuests_ShowQuestCount = noop
QuestMapFrame_GetFocusedQuestID = noop
local map = New("Frame", UIParent); map.GetMapID = noop
QuestMapFrame = New("Frame", map); Mixin(QuestMapFrame, QuestLogMixin)
QuestScrollFrame = New("ScrollFrame", QuestMapFrame)
QuestScrollFrame.UpdateBackground = noop
QuestScrollFrame.SearchBox = { UpdateState = noop }
local contents = New("Frame", QuestScrollFrame); QuestScrollFrame.Contents = contents
Mixin(contents, LayoutMixin, VerticalLayoutMixin)
contents:SetPoint("TOPLEFT")
contents.ResetUsage, contents.SelectButtonByQuestID = noop, noop
contents.StoryHeader, contents.Separator = New("Frame", contents), New("Frame", contents)
contents.StoryHeader:Hide(); contents.Separator:SetHeight(15)
contents.icons = {}
contents.GetButtonForQuest = function(_, id) local b = contents.icons[id] or New("Button", contents); b:SetSize(20, 20); contents.icons[id] = b; return b end
local build = W.Build
W.Build = function(template, parent)
	if template == "title" then
		local b = New("Button", contents); Mixin(b, QuestLogTitleMixin); b:SetSize(290, 16); b.leftPadding = 4
		for _, k in ipairs({ "Text", "TagText" }) do b[k] = New("FontString", b) end
		for _, k in ipairs({ "TagTexture", "StorylineTexture", "HighlightTexture" }) do b[k] = New("Texture", b) end
		b.Checkbox = New("Frame", b); b.Checkbox.CheckMark = New("Texture", b.Checkbox)
		b.Text:SetPoint("TOPLEFT", 31, -8); return b
	elseif template == "pin" then
		local b = New("Button", WorldMapFrame); Mixin(b, POIButtonMixin, QuestPinMixin); b:SetSize(20, 20)
		b.Display = New("Frame", b); b.Display.UpdateInProgress, b.Display.SetOffset = noop, noop
		for _, k in ipairs({ "NormalTexture", "PushedTexture", "HighlightTexture", "Glow", "LinkGlow" }) do b[k] = New("Texture", b) end
		b.UpdateButtonStyle, b.UseFrameLevelType, b.SetPosition, b.SetDefaultMapPinScale, b.OnLegendPinMouseEnter, b.EvaluateManagedHighlight = noop, noop, noop, noop, noop, noop
		return b
	elseif template == "header" then
		local b = New("Button", contents); Mixin(b, QuestLogHeaderCodeMixin); b:SetSize(289, 22); b.UpdateCollapsedState = noop; return b
	elseif template == "objective" then
		local f = New("Frame", contents); f.Text = New("FontString", f); return f
	end
	return build(template, parent)
end
for k, t in pairs({ titleFramePool = "title", headerFramePool = "header", objectiveFramePool = "objective", campaignHeaderFramePool = "x", campaignHeaderMinimalFramePool = "x", covenantCallingsHeaderFramePool = "x" }) do
	QuestScrollFrame[k] = W.Pool("Frame", t)
end

-- The world map, with the game's own quest icon code and a plain canvas under it
QuestUtils_IsQuestWorldQuest, QuestUtils_IsQuestBonusObjective, HaveQuestData = noop, noop, function() return true end
QuestUtils_AddQuestTypeToTooltip, GameTooltip_CheckAddQuestTimeToTooltip, GetNumQuestItemDrops = noop, noop, function() return 0 end
MapUtil = { ShouldMapTypeShowQuests = function() return true end }
C_TaskQuest = { DoesMapShowTaskQuestObjectives = noop }
GetQuestsOnMapCached = function(id) return C_QuestLog.GetQuestsOnMap(id) end
MapPinHighlight_CheckHighlightPin = noop
QUEST_DASH = "- "
CreateCounter = function() local n = 0; return function() n = n + 1; return n end end
secureexecuterange = function(t, f, ...) for k, v in pairs(t) do f(k, v, ...) end end
W.Load("Blizzard_POIButton/POIButtonUtil.lua")
W.Load("Blizzard_POIButton/POIButton.lua")
W.Load("Blizzard_MapCanvas/MapCanvas_DataProviderBase.lua")
WorldMapPOIQuantizerMixin = { OnLoad = noop, ClearAndQuantize = noop }
W.Load("Blizzard_SharedMapDataProviders/QuestDataProvider.lua")
POIButtonHighlightManager = { SetHighlight = noop, ClearHighlight = noop, GetQuestID = noop }
W.callbacks = {}
EventRegistry.RegisterCallback = function(_, e, f, owner) W.callbacks[e] = W.callbacks[e] or {}; W.callbacks[e][owner] = f end
EventRegistry.TriggerEvent = function(_, e, ...) for owner, f in pairs(W.callbacks[e] or {}) do f(owner, ...) end end
WorldMapFrame = New("Frame", UIParent)
local pins = W.Pool("Button", "pin")
local provider = CreateFromMixins(QuestDataProviderMixin)
WorldMapFrame.dataProviders = { [provider] = true, [CreateFromMixins(MapCanvasDataProviderMixin)] = true }
function WorldMapFrame:GetMapID() return 10 end
function WorldMapFrame:EnumeratePinsByTemplate(t) assert(t == "QuestPinTemplate"); return pins:EnumerateActive() end
function WorldMapFrame:RemoveAllPinsByTemplate() pins:ReleaseAll() end
function WorldMapFrame:AcquirePin(t)
	assert(t == "QuestPinTemplate")
	local pin, new = pins:Acquire()
	if new then pin:SetScript("OnEnter", pin.OnMouseEnter); pin:OnLoad() end
	pin:Show(); return pin
end
provider.GetMap = function() return WorldMapFrame end
provider.poiQuantizer = WorldMapPOIQuantizerMixin

-- The addon, in the order its .toc lists
local ns = {}
local dir = os.getenv("ADDON") .. "/"
for line in io.lines(dir .. "PartyQuestList.toc") do
	local file = line:match("^([%w_]+%.lua)%s*$")
	if file then assert(loadfile(dir .. file))("PartyQuestList", ns) end
end

-- Helpers ------------------------------------------------------------------------------------------
local function Block(id) return module:GetExistingBlock(id) end
local function Update() module:MarkDirty(); gameUpdate(container, true) end
local function Order() local o = {}; for _, b in ipairs(ns.trackerOrder) do if not b.isSection then o[#o + 1] = b.id end end return table.concat(o, " ") end
local function Sections()
	local o = {}
	for _, f in ipairs({ module.ContentsFrame:GetChildren() }) do if f.count and f:IsShown() then o[#o + 1] = f end end
	table.sort(o, function(a, b) return a:Top() > b:Top() end)
	for i, f in ipairs(o) do o[i] = f.label:GetText() .. "=" .. f.count:GetText() end
	return table.concat(o, "; ")
end
local function NoOverlap()
	-- With the game's two titles hidden, the list moves up into their room.
	local bottom = module.ContentsFrame:Top() + (module.Header:IsShown() and 0 or 38 + 26)
	for _, b in ipairs(ns.trackerOrder) do
		assert(b:Top() < bottom, "overlap at " .. tostring(b.id)); bottom = b:Bottom()
	end
	-- The game itself counts the title as 25 high and draws it 26 high, hence the 1.
	assert(module:Bottom() <= bottom + 1.01, "the list ends before its last quest")
	if module:GetHeight() > 1 then assert(bottom - module:Bottom() < 1.01, "the list leaves a gap below its last quest") end
end
local function Eq(a, b, what) if a ~= b then error((what or "") .. ": expected <" .. tostring(b) .. "> got <" .. tostring(a) .. ">", 2) end end
local function VisibleLines(b) local n = 0; for _, l in pairs(b.usedLines) do if l:IsShown() then n = n + 1 end end return n end
local function Click(label)
	for _, e in ipairs(ns.trackerOrder) do if e.isSection and e.label:GetText() == label then e:Run("OnClick"); return e end end
	error("no section called " .. label, 2)
end
local function Name(b) return b.isSection and b.label:GetText() or tostring(b:GetParent().id) end
local passed, failed = 0, 0
local folding = false	-- most tests are about the full list
local function Test(name, fn)
	W.quests = {
		{ id = 1, zone = "Duskwood", title = "Rot Blossoms", objectives = { { "3/8 Rot Blossom" } } },
		{ id = 2, zone = "Duskwood", title = "Sven's Revenge", objectives = {}, text = "Go to Sven's Farm and find what was buried behind the old stump." },
		{ id = 3, zone = "Duskwood", title = "Night Watch", objectives = { { "1/20 Plague Spreader slain" } } },
		{ id = 4, zone = "Alterac", title = "Syndicate Assassins", objectives = { { "0/12 Footpad" }, { "0/8 Thief" } } },
		{ id = 5, zone = "Alterac", title = "Dark Threat", objectives = {}, text = "Take the powder to Ashlan Stonesmirk, the explosives expert in Dun Modr." },
	}
	W.party, W.combat, W.gamepad, W.collapsed = {}, false, false, nil
	PartyQuestListDB = { foldingOff = not folding or nil }; W.selected, W.menuOpen = nil, nil
	module:SetCollapsed(false); W.time = W.time + 100
	W.rewardQuest = nil; W.zone = nil; W.arrow = nil; W.taxi = nil; PartyQuestListCharDB = nil; container:UnfocusGamepad(); W.Fire("none"); W.Fire("none"); for id = 1, 6 do W.Send("QUEST_REMOVED", id) end
	for id = 1, 5 do local b = Block(id); if b and b.activeAnim then b.activeAnim:Stop() end end
	Update()
	local ok, err = xpcall(fn, debug.traceback)
	if ok then passed = passed + 1; print("ok    " .. name) else failed = failed + 1; print("FAIL  " .. name .. "\n" .. err) end
end

-- Tracker ------------------------------------------------------------------------------------------
Test("alone: finished quests drop to their own section", function()
	Eq(Order(), "1 3 4 2 5"); Eq(Sections(), "In progress=3; Ready to hand in=2"); NoOverlap()
end)
Test("alone with nothing finished: no section titles", function()
	W.quests = { W.quests[1], W.quests[3] }; Update()
	Eq(Sections(), ""); Eq(Order(), "1 3"); NoOverlap()
end)
Test("party of two: named section, no name lines", function()
	W.party = { { name = "Thrain", quests = { 3, 5 } } }; W.Fire("GROUP_ROSTER_UPDATE")
	Eq(Order(), "3 1 4 2 5"); Eq(Sections(), "Shared with Thrain=1; Just you=2; Ready to hand in=2"); NoOverlap()
end)
Test("bigger party: shared quests are named", function()
	W.party = { { name = "Thrain", quests = { 3 } }, { name = "Elsa", quests = { 3, 4 } }, { name = "Bo", quests = {} } }; Update()
	Eq(Sections(), "Shared with party=2; Just you=1; Ready to hand in=2"); NoOverlap()
	Eq(table.concat(ns.GetSharers(3), ", "), "Thrain, Elsa"); Eq(table.concat(ns.GetSharers(4), ", "), "Elsa")
	local found
	for _, c in ipairs({ Block(3):GetChildren() }) do for _, r in ipairs({ c:GetRegions() }) do if r:GetText() == "Thrain, Elsa" and r:IsShown() then found = true end end end
	assert(found, "names not shown")
end)
Test("a party member picking up a quest moves it without a game redraw", function()
	W.party = { { name = "Thrain", quests = {} } }; W.Fire("GROUP_ROSTER_UPDATE"); Eq(Order(), "1 3 4 2 5")
	W.party[1].quests = { 4 }; W.Fire("UNIT_QUEST_LOG_CHANGED", "party1"); Eq(Order(), "4 1 3 2 5"); NoOverlap()
	W.party[1].quests = { 1 }; W.ticker(); W.Fire("none"); Eq(Order(), "1 3 4 2 5", "caught by the safety net")
	W.party = {}; W.Fire("GROUP_ROSTER_UPDATE"); Eq(Sections(), "In progress=3; Ready to hand in=2")
end)
Test("finished quests are one line; text returns if one becomes unfinished", function()
	Eq(VisibleLines(Block(2)), 0); Eq(Block(2):GetHeight(), 16); assert(Block(2).height > 40)
	W.Q(2).objectives = { { "0/1 Thing" } }; Update()
	Eq(Order(), "1 2 3 4 5"); assert(VisibleLines(Block(2)) > 0, "line stayed hidden"); NoOverlap()
end)
Test("completion animation plays before the quest shrinks", function()
	W.Q(1).objectives[1][2] = true; Update()
	Eq(Order(), "1 3 4 2 5", "during the animation")
	W.time = W.time + 5; Update(); Eq(Order(), "3 4 1 2 5", "afterwards"); NoOverlap()
end)
Test("a quest being handed in stays in place", function()
	module:OnEvent("QUEST_TURNED_IN", 2); table.remove(W.quests, 2); Update()
	Eq(Order(), "1 3 4 2 5"); NoOverlap()
	module:RemoveBlockFromCache(Block(2)); Update(); Eq(Order(), "1 3 4 5"); NoOverlap()
end)
Test("collapsing gives the game its own height back", function()
	module:SetCollapsed(true); Update(); Eq(module:GetHeight(), module.contentsHeight); Eq(Order(), "")
	module:SetCollapsed(false); Update(); NoOverlap()
end)
Test("the game's own height reset keeps our change", function()
	local h = module:GetHeight(); module:UpdateHeight(); Eq(module:GetHeight(), h)
end)
Test("click-to-complete quests keep their text", function()
	W.Q(2).auto = true; Update(); assert(VisibleLines(Block(2)) > 0); NoOverlap()
end)
Test("repeated redraws change nothing", function()
	W.party = { { name = "Thrain", quests = { 3 } } }; Update(); local h, o = module:GetHeight(), Order()
	for _ = 1, 5 do Update(); ns.Refresh() end
	Eq(module:GetHeight(), h); Eq(Order(), o)
end)
Test("mouse-over a finished quest brings its text back", function()
	module:OnBlockHeaderEnter(Block(2)); Eq(GameTooltip.lines[3], W.Q(2).text)
end)
Test("hidden (secret) names don't break anything", function()
	issecretvalue = function(v) return v == "SECRET" end
	W.party = { { name = "SECRET", quests = { 3 } } }; Update(); issecretvalue = nil
	Eq(Sections(), "Shared with Party member=1; Just you=2; Ready to hand in=2")
end)
Test("never writes to the game's tracker", function()
	-- A write to one of these is what makes the game refuse clicks on quest item buttons.
	local function Snap(t) local s = {}; for k, v in pairs(t) do if type(k) == "string" and k:sub(1, 1) ~= "_" then s[k] = v end end return s end
	local before = { m = Snap(module), c = Snap(container), b = Snap(Block(1)), r = Snap(Block(2)) }
	W.party = { { name = "Thrain", quests = { 1, 2 } } }; ns.Refresh()
	for k, t in pairs({ m = module, c = container, b = Block(1), r = Block(2) }) do
		local after = Snap(t)
		for f, v in pairs(after) do Eq(v, before[k][f], k .. "." .. f) end
		for f in pairs(before[k]) do assert(after[f] ~= nil, f) end
	end
end)

-- Collapsing ---------------------------------------------------------------------------------------
Test("a section collapses, survives redraws, and opens again", function()
	W.party = { { name = "Thrain", quests = { 3 } } }; Update(); local h = module:GetHeight()
	Click("Just you"); Eq(Order(), "3 2 5"); Eq(Sections(), "Shared with Thrain=1; Just you=2; Ready to hand in=2")
	assert(not Block(1):IsShown() and not Block(4):IsShown() and Block(3):IsShown()); assert(module:GetHeight() < h); NoOverlap()
	Update(); ns.Refresh(); Eq(Order(), "3 2 5"); assert(not Block(1):IsShown(), "came back on redraw"); NoOverlap()
	Click("Just you"); Eq(Order(), "3 1 4 2 5"); assert(Block(1):IsShown()); Eq(module:GetHeight(), h); NoOverlap()
end)
Test("all sections collapsed at once", function()
	W.party = { { name = "Thrain", quests = { 3 } } }; Update()
	Click("Shared with Thrain"); Click("Just you"); Click("Ready to hand in"); Eq(Order(), ""); NoOverlap(); Update(); NoOverlap()
	Eq(PartyQuestListDB.collapsed.shared and PartyQuestListDB.collapsed.alone and PartyQuestListDB.collapsed.ready, true)
end)
Test("a quest moves between open and collapsed sections", function()
	Click("Ready to hand in"); assert(not Block(2):IsShown())
	W.Q(2).objectives = { { "0/1 Thing" } }; Update(); assert(Block(2):IsShown() and VisibleLines(Block(2)) > 0); Eq(Order(), "1 2 3 4"); NoOverlap()
end)
Test("a collapsed lone section keeps its title so it can be opened", function()
	Click("In progress"); W.quests = { W.quests[1], W.quests[3] }; Update()
	Eq(Sections(), "In progress=2"); Click("In progress"); Eq(Sections(), ""); Eq(Order(), "1 3"); NoOverlap()
end)
Test("handing in from a collapsed section updates the count", function()
	Click("Ready to hand in"); module:OnEvent("QUEST_TURNED_IN", 2); table.remove(W.quests, 2); Update()
	Eq(Sections(), "In progress=3; Ready to hand in=1"); NoOverlap()
end)

Test("animations in a collapsed section are never cut short", function()
	Click("In progress"); Eq(Order(), "2 5")
	local _, line = next(Block(1).usedLines); line.state = ObjectiveTrackerAnimLineState.Completing
	ns.Refresh(); Eq(Order(), "1 2 5", "while animating"); assert(Block(1):IsShown()); NoOverlap()
	line.state = ObjectiveTrackerAnimLineState.Completed; W.Fire("none"); Eq(Order(), "2 5", "after"); NoOverlap()
	line.state = ObjectiveTrackerAnimLineState.Adding; ns.Refresh(); Eq(Order(), "1 2 5"); W.time = W.time + 5; W.Fire("none"); Eq(Order(), "2 5", "never stuck open")
	line.state = nil
	Click("Ready to hand in"); Eq(Order(), ""); W.rewardQuest = 2; GetQuestReward(1); assert(Block(2):IsShown(), "shown before the hand-in animation"); NoOverlap()
end)

-- Zones --------------------------------------------------------------------------------------------
local function Places() W.Q(1).at, W.Q(2).at, W.Q(3).at, W.Q(4).at, W.Q(5).at = 10, 11, 12, 11, 10 end
local function Settle(event, ...) W.Fire(event or "ZONE_CHANGED_NEW_AREA", ...); for _ = 1, 4 do W.time = W.time + 3; W.Fire("none") end; Update() end
local function Go(zone) W.zone = zone; Settle() end
Test("tracks what can be done in this zone and untracks the rest", function()
	Places(); Go(10); Eq(Order(), "1 3 5"); Eq(Sections(), "In progress=2; Ready to hand in=1"); NoOverlap()
	Go(11); Eq(Order(), "4 2"); NoOverlap(); Go(10); Eq(Order(), "1 3 5")
	local calls = W.watchCalls; Settle("QUEST_LOG_UPDATE"); Settle("QUEST_POI_UPDATE"); Eq(W.watchCalls, calls, "no needless changes")
end)
Test("a cave counts as its zone, and a neighbour's edge doesn't", function()
	Places(); W.Q(4).edge = 10; Go(12); Eq(Order(), "1 3 5")
end)
Test("quests with no known spot go by the zone name", function() W.Q(4).at = 11; Go(10); Eq(Order(), "1 3 2") end)
Test("unknown zone, continent map or flight changes nothing", function()
	Places(); Go(1); Eq(Order(), "1 3 4 2 5"); W.taxi = true; Go(10); Eq(Order(), "1 3 4 2 5")
	W.taxi = nil; Settle("PLAYER_CONTROL_GAINED"); Eq(Order(), "1 3 5")
end)
Test("nothing changes in combat; catches up after", function()
	Places(); W.combat = true; Go(10); Eq(Order(), "1 3 4 2 5"); W.combat = false; Settle("PLAYER_REGEN_ENABLED"); Eq(Order(), "1 3 5")
end)
Test("choices made by hand stand until the next zone", function()
	Places(); Go(10); C_QuestLog.RemoveQuestWatch(1); C_QuestLog.AddQuestWatch(4); Settle("QUEST_LOG_UPDATE"); Eq(Order(), "3 4 5")
	Go(12); Eq(Order(), "3 4 5", "same zone, in its cave"); Go(11); Go(10); Eq(Order(), "1 3 5")
end)
Test("an accepted quest for another zone doesn't stay", function()
	Places(); Go(10); W.quests[#W.quests + 1] = { id = 6, zone = "Alterac", title = "New", objectives = { { "0/1 X" } }, at = 11, untracked = true }
	C_QuestLog.AddQuestWatch(6); Settle("QUEST_ACCEPTED", 6); Eq(Order(), "1 3 5")
end)
Test("progress here keeps a quest whatever the map says, until it is finished", function()
	Places(); Go(10); W.Send("QUEST_WATCH_UPDATE", 4); C_QuestLog.AddQuestWatch(4); Settle("QUEST_LOG_UPDATE"); Eq(Order(), "1 3 4 5")
	W.Q(4).objectives = { { "12/12", true }, { "8/8", true } }; Settle("QUEST_LOG_UPDATE"); Eq(Order(), "1 3 5")
end)
Test("finishing here with the hand-in elsewhere untracks it", function()
	Places(); Go(10); W.Q(1).objectives = { { "8/8 Rot Blossom", true } }; W.Q(1).at = 11; Settle("QUEST_POI_UPDATE"); Eq(Order(), "3 5")
end)
Test("a brief gap in the map data untracks nothing", function()
	Places(); Go(10); W.Q(1).at = 11; W.Fire("QUEST_POI_UPDATE"); W.Q(1).at = 10; local calls = W.watchCalls; Settle(); Eq(W.watchCalls, calls)
end)
Test("the arrow to a quest elsewhere survives", function() Places(); W.arrow = 4; Go(10); Eq(W.arrow, 4); Eq(Order(), "1 3 5") end)
Test("the game's tracking limit is respected", function()
	Places(); Go(10); Constants = { QuestWatchConsts = { MAX_QUEST_WATCHES = 1 } }; Go(11); Constants = { QuestWatchConsts = { MAX_QUEST_WATCHES = 25 } }
	Eq(C_QuestLog.GetNumQuestWatches(), 1); Settle("QUEST_LOG_UPDATE"); Eq(Order(), "4 2")
end)
Test("/pql zone brings the untracked quests back, and turns on again", function()
	Places(); Go(10); local p = print; print = noop; SlashCmdList.PARTYQUESTLIST("")
	SlashCmdList.PARTYQUESTLIST(" Zone "); Settle(); Eq(Order(), "1 3 4 2 5"); SlashCmdList.PARTYQUESTLIST("zone"); Settle(); Eq(Order(), "1 3 5"); print = p
end)

-- Controller ---------------------------------------------------------------------------------------
Test("controller steps through quests in the order shown", function()
	W.gamepad = true; W.Q(4).item = true; W.party = { { name = "Thrain", quests = { 4 } } }; Update()
	Eq(Order(), "4 1 3 2 5")
	local header, at, seen = module.Header, nil, {}
	at = W.jumps[header].DOWN
	while at do seen[#seen + 1] = Name(at); at = W.jumps[at].DOWN end
	Eq(table.concat(seen, " "), "Shared with Thrain 4 Just you 1 3 Ready to hand in 2 5", "down"); seen = {}
	at = Block(5).poiButton
	while at ~= header do seen[#seen + 1] = Name(at); at = W.jumps[at].UP end
	Eq(table.concat(seen, " "), "5 2 Ready to hand in 3 1 Just you 4 Shared with Thrain", "up")
	Eq(W.jumps[Block(4).poiButton].RIGHT, Block(4).ItemButton, "right to the item")
	Eq(Name(W.jumps[Block(4).ItemButton].DOWN), "Just you", "down from the item")
end)
Test("controller enters at the first quest shown, with a tooltip", function()
	W.gamepad = true; W.party = { { name = "Thrain", quests = { 2, 4 } } }; Update()
	container:OnSmartNavFocus(); Eq(W.selected, Block(4).poiButton)
	local b = Block(2).poiButton; b:Run("OnEnter")
	local text = table.concat(GameTooltip.lines, "|")
	assert(text:find("Ready to hand in", 1, true) and text:find("Thrain", 1, true) and text:find("party progress 2", 1, true), text)
end)
Test("controller skips collapsed quests and can reopen them", function()
	W.gamepad = true; W.party = { { name = "Thrain", quests = { 4 } } }; Update()
	local title = Click("Shared with Thrain"); Eq(Name(W.jumps[title].DOWN), "Just you")
	container:OnSmartNavFocus(); Eq(W.selected, Block(1).poiButton, "first quest on show")
	Click("Just you"); Click("Ready to hand in"); container:OnSmartNavFocus(); Eq(W.selected, title, "first title")
	W.combat = true; Click("Shared with Thrain"); assert(Block(4):IsShown(), "opens in combat")
end)
Test("controller navigation is left alone in combat and catches up after", function()
	W.gamepad = true; Update(); W.combat = true; W.party = { { name = "Thrain", quests = { 4 } } }
	W.jumps = {}; W.Fire("UNIT_QUEST_LOG_CHANGED", "party1"); assert(next(W.jumps) == nil, "changed in combat")
	W.combat = false; W.Fire("PLAYER_REGEN_ENABLED"); Eq(Name(W.jumps[module.Header].DOWN), "Shared with Thrain")
end)
Test("mouse and keyboard players get no controller changes", function()
	W.jumps = {}; ns.Refresh(); assert(next(W.jumps) == nil)
end)

-- One line each ------------------------------------------------------------------------------------------
folding = true
local function Later(seconds) W.time = W.time + (seconds or 0); W.Fire("none") end
local function Deco(id) for _, c in ipairs({ Block(id):GetChildren() }) do if c._kind == "Frame" and c:GetFrameLevel() >= Block(id):GetFrameLevel() + 10 then return c end end end
local function Progress(id) for _, r in ipairs({ Deco(id):GetRegions() }) do if r:IsShown() and (r:GetText() or ""):find("^%d+/%d+$") then return r:GetText() end end end
local function Enter() W.gamepad = true; Update(); container:OnSmartNavFocus(); container:FocusGamepad() end
local function Leave() container:UnfocusGamepad(); Later() end
local function Lit(id) return ns.IsFlashing(id) end
Test("short: one line each with its count, hand-ins collapsed, no game titles", function()
	Eq(Order(), "1 3 4"); Eq(Sections(), "In progress=3; Ready to hand in=2"); NoOverlap()
	for id, text in pairs({ [1] = "3/8", [3] = "1/20", [4] = "0/2" }) do Eq(VisibleLines(Block(id)), 0); Eq(Progress(id), text) end
	assert(not module.Header:IsShown() and not container.Header:IsShown())
	gameUpdate(container, true); assert(not container.Header:IsShown(), "after an update for another part of the list")
	Eq(ns.trackerOrder[1]:Top(), module.ContentsFrame:Top() + 38 + 26 - 8, "moved up into the room of the titles")
end)
Test("short: every group can be minimised and stays that way", function()
	Click("Ready to hand in"); Eq(Order(), "1 3 4 2 5"); Eq(VisibleLines(Block(2)), 0); NoOverlap()
	Click("In progress"); Update(); Eq(Order(), "2 5"); Eq(Sections(), "In progress=3; Ready to hand in=2"); NoOverlap()
	Click("Ready to hand in"); Eq(Order(), ""); NoOverlap(); Click("In progress"); Eq(Order(), "1 3 4")
	W.party = { { name = "Thrain", quests = { 3 } } }; Update(); Eq(Sections(), "Shared with Thrain=1; Just you=2; Ready to hand in=2")
	Click("Shared with Thrain"); Eq(Order(), "1 4"); Click("Just you"); Eq(Order(), ""); NoOverlap()
end)
Test("short: one lone group still has a title to minimise it", function()
	W.quests = { W.quests[1] }; Update(); Eq(Sections(), "In progress=1"); Click("In progress"); Eq(Order(), ""); NoOverlap(); Click("In progress"); Eq(Order(), "1")
end)
Test("short: the choice for the full list is kept apart", function()
	PartyQuestListDB.collapsed = { ready = false }; Update(); Eq(Order(), "1 3 4")
	ns.ToggleFolding(); Eq(Order(), "1 3 4 2 5"); assert(VisibleLines(Block(1)) > 0); ns.ToggleFolding(); Eq(Order(), "1 3 4")
end)
Test("short: a quest that moves on lights up, and opens when it has several objectives", function()
	W.Send("QUEST_WATCH_UPDATE", 1); assert(Lit(1)); Eq(VisibleLines(Block(1)), 0); W.Send("QUEST_WATCH_UPDATE", 4); Eq(VisibleLines(Block(4)), 2); NoOverlap()
	Later(7); assert(not Lit(1)); Eq(VisibleLines(Block(4)), 0); NoOverlap()
end)
Test("short: the controller opens the quest it is on", function()
	W.arrow = 3; Enter(); Eq(Order(), "1 3 4"); Eq(W.selected, Block(3).poiButton); assert(VisibleLines(Block(3)) > 0); Eq(VisibleLines(Block(1)), 0); Eq(Progress(3), nil); NoOverlap()
	SmartNavigation:SelectButton(Block(4).poiButton); Eq(VisibleLines(Block(4)), 2); Eq(VisibleLines(Block(3)), 0); Eq(Progress(3), "1/20")
	Click("Ready to hand in"); SmartNavigation:SelectButton(Block(2).poiButton); assert(VisibleLines(Block(2)) > 0, "where to hand in"); NoOverlap()
	Leave(); Eq(VisibleLines(Block(2)), 0); Eq(VisibleLines(Block(4)), 0)
end)
Test("short: the controller steps over titles and quests", function()
	W.gamepad = true; Update(); local seen, at = {}, W.jumps[module.Header].DOWN
	while at do seen[#seen + 1] = Name(at); at = W.jumps[at].DOWN end
	Eq(table.concat(seen, " "), "In progress 1 3 4 Ready to hand in"); Eq(W.jumps[ns.trackerOrder[1]].UP, nil, "nothing above")
end)
Test("short: a fight changes no controller steps, and the game's selection opens", function()
	W.arrow = 4; W.gamepad = true; Update(); W.combat = true; W.jumps = {}; container:OnSmartNavFocus(); container:FocusGamepad()
	Eq(W.selected, Block(1).poiButton); assert(VisibleLines(Block(1)) > 0); assert(next(W.jumps) == nil)
	SmartNavigation:SelectButton(Block(4).poiButton); assert(VisibleLines(Block(4)) > 0); Leave(); Eq(VisibleLines(Block(4)), 0)
end)
Test("short: a quest's menu keeps that quest open", function()
	W.arrow = 1; Enter(); W.menuOpen = true; Leave(); assert(VisibleLines(Block(1)) > 0); W.menuOpen = nil; Later(); Eq(VisibleLines(Block(1)), 0)
end)
Test("short: with a controller, buttons only on the open quest", function()
	W.gamepad = true; W.Q(3).item, W.Q(4).item = true, true; W.arrow = 3; Update()
	local play = New("Button", Block(4)); local item3, item4 = Block(3).ItemButton, Block(4).ItemButton
	assert(item3:GetAlpha() == 0 and not item3:IsMouseEnabled()); Enter(); Eq(item3:GetAlpha(), 1); assert(item3:IsMouseEnabled())
	Eq(play:GetAlpha(), 0); item4:Run("OnEnter"); Eq(play:GetAlpha(), 1); Eq(item4:GetAlpha(), 1); Eq(item3:GetAlpha(), 0)
	W.Q(3).item = nil; Update(); Eq(item3:GetAlpha(), 1, "given back as it was"); Leave(); play:SetParent(nil)
end)
Test("short: with a mouse, buttons stay, with room for them", function()
	W.Q(3).item = true; Update(); local play = New("Button", Block(3)); Update()
	Eq(Block(3).ItemButton:GetAlpha(), 1); Eq(play:GetAlpha(), 1); Eq(Block(3):GetHeight(), 42); Eq(Progress(3), "1/20"); NoOverlap()
	Click("In progress"); Eq(Block(3).ItemButton:GetAlpha(), 0, "not left floating"); assert(not Block(3).ItemButton:IsMouseEnabled()); play:SetParent(nil)
end)
local function Beside(play, id) for _, r in ipairs({ Deco(id):GetRegions() }) do if r:IsShown() and (r:GetText() or ""):find("^%d+/%d+$") then return -select(4, r:GetPoint()) >= play:GetWidth() end end end
Test("short: a play button that arrives after the list is drawn doesn't cover the count", function()
	W.gamepad = false; Update(); local play = New("Button", Block(1)); play:SetSize(14, 14); play:SetPoint("TOPRIGHT", Block(1), "TOPRIGHT", 0, 0)
	Eq(Beside(play, 1), false, "covered at first"); W.ticker(); Eq(Beside(play, 1), true); Eq(Progress(1), "3/8"); NoOverlap()
	play:Hide(); W.ticker(); Eq(Beside(play, 1), false, "room given back"); play:SetParent(nil)
	W.gamepad = true; Update(); play = New("Button", Block(1)); W.ticker(); Eq(play:GetAlpha(), 0); play:SetParent(nil)
end)
Test("short: mouse-over shows the objectives", function()
	module:OnBlockHeaderEnter(Block(4)); Eq(table.concat(GameTooltip.lines, "|"), "Syndicate Assassins|0/12 Footpad|0/8 Thief")
end)
Test("short: animations are never cut short", function()
	local _, line = next(Block(3).usedLines); line.state = ObjectiveTrackerAnimLineState.Completing
	ns.Refresh(); assert(VisibleLines(Block(3)) > 0); line.state = nil; Later(); Eq(VisibleLines(Block(3)), 0)
end)
Test("short: the game's titles come back when the list is collapsed or in full", function()
	module:SetCollapsed(true); Update(); assert(module.Header:IsShown() and container.Header:IsShown()); Eq(module:GetHeight(), module.contentsHeight)
	module:SetCollapsed(false); Update(); assert(not module.Header:IsShown())
	local p = print; print = noop; SlashCmdList.PARTYQUESTLIST("fold"); assert(module.Header:IsShown() and container.Header:IsShown())
	Eq(Order(), "1 3 4 2 5"); NoOverlap(); SlashCmdList.PARTYQUESTLIST("Fold"); print = p; Eq(Order(), "1 3 4")
end)
Test("short: the main title stays above another part of the list", function()
	local other = setmetatable({ GetContentsHeight = function() return 50 end, Update = noop, IsTruncated = noop, SetPoint = noop }, { __index = New("Frame", container) })
	table.insert(container.modules, 1, other); Update()
	assert(container.Header:IsShown() and not module.Header:IsShown()); Eq(ns.trackerOrder[1]:Top(), module.ContentsFrame:Top() + 26 - 8)
	table.remove(container.modules, 1); Update(); assert(not container.Header:IsShown())
end)
Test("short: never writes to the game's tracker", function()
	local function Snap(t) local s = {}; for k, v in pairs(t) do if type(k) == "string" and k:sub(1, 1) ~= "_" then s[k] = v end end return s end
	W.gamepad = true; Update(); local list = { module, container, Block(1), Block(2) }; local before = {}
	for i, t in ipairs(list) do before[i] = Snap(t) end
	ns.ControllerEntered(); ns.HighlightQuest(1); Leave(); W.Send("QUEST_WATCH_UPDATE", 3)
	for i, t in ipairs(list) do local after = Snap(t); for f, v in pairs(after) do Eq(v, before[i][f], f) end; for f in pairs(before[i]) do assert(after[f] ~= nil, f) end end
end)
folding = false

-- Quest log ----------------------------------------------------------------------------------------
local function Row(id) return QuestLogQuests_GetQuestButton(id) end
local function Art(frame) for _, c in ipairs({ frame:GetChildren() }) do local r = { c:GetRegions() }; if #r >= 2 then return c, r[1], r[2] end end end
local function LogNoOverlap()
	local rows = {}
	for r in QuestScrollFrame.titleFramePool:EnumerateActive() do rows[#rows + 1] = r end
	for r in QuestScrollFrame.headerFramePool:EnumerateActive() do rows[#rows + 1] = r end
	table.sort(rows, function(a, b) return a.layoutIndex < b.layoutIndex end)
	for i = 2, #rows do local gap = rows[i - 1]:Bottom() - rows[i]:Top(); assert(gap >= -3.01 and gap <= 8.01, "gap of " .. gap) end
	assert(math.abs(rows[#rows]:Bottom() - contents:Bottom()) < 1, "scroll height is off")
end
Test("quest log: finished quests ticked, one line, gaps closed", function()
	QuestLogQuests_Update()
	local _, tick, badge = Art(Row(2)); assert(tick:IsShown() and not badge:IsShown())
	Eq(Row(2):GetHeight(), 32); LogNoOverlap()
	for l in QuestScrollFrame.objectiveFramePool:EnumerateActive() do Eq(l:IsShown(), not C_QuestLog.IsComplete(l.questID)) end
	local h = contents:GetHeight(); contents:Layout(); LogNoOverlap(); Eq(contents:GetHeight(), h, "the game laying out again")
end)
Test("quest log: badges, zone counts and no [1] prefix", function()
	W.party = { { name = "Thrain", quests = { 1, 2, 4 } } }; QuestLogQuests_Update()
	Eq(Row(1).Text:GetText(), "[20] Rot Blossoms"); Eq(Row(3).Text:GetText(), "[20] Night Watch")
	local _, _, badge = Art(Row(1)); assert(badge:IsShown()); _, _, badge = Art(Row(3)); assert(not badge:IsShown())
	local counts = {}
	for h in QuestScrollFrame.headerFramePool:EnumerateActive() do local _, _, c = Art(h); counts[#counts + 1] = c:GetText() end
	Eq(table.concat(counts, " "), "2 1"); LogNoOverlap()
end)
Test("quest log: open log follows party changes", function()
	W.party = { { name = "Thrain", quests = {} } }; QuestLogQuests_Update(); local h = contents:GetHeight()
	W.party[1].quests = { 3 }; W.Fire("UNIT_QUEST_LOG_CHANGED", "party1")
	local _, _, badge = Art(Row(3)); assert(badge:IsShown()); Eq(contents:GetHeight(), h); LogNoOverlap()
end)
-- World map ----------------------------------------------------------------------------------------
local function Pins()
	local o = {}
	for pin in pins:EnumerateActive() do
		local text = tostring(pin:GetQuestID())
		for _, f in ipairs({ pin:GetChildren() }) do
			if f ~= pin.Display and f:IsShown() then
				local person, disc, count = f:GetRegions()
				assert(person:IsShown() ~= disc:IsShown(), "one badge at a time")
				text = text .. (person:IsShown() and "*" or "=" .. count:GetText())
			end
		end
		o[#o + 1] = text
	end
	return table.concat(o, " ")
end
local function PinFor(id) for pin in pins:EnumerateActive() do if pin:GetQuestID() == id then return pin end end end
local function OpenMap(...) for _, id in ipairs({ ... }) do W.Q(id).at = 10 end; WorldMapFrame:Show(); provider:RefreshAllData() end
Test("map: no badges when alone", function() OpenMap(1, 2, 3); Eq(Pins(), "1 2 3") end)
Test("map: badge on shared quests, a number when several share", function()
	W.party = { { name = "Thrain", quests = { 1, 2 } }, { name = "Orrik", quests = { 2 } } }
	OpenMap(1, 2, 3); Eq(Pins(), "1* 2=2 3")
end)
Test("map: reused icons don't keep an old badge", function()
	W.party = { { name = "Thrain", quests = { 1 } } }; OpenMap(1, 3); Eq(Pins(), "1* 3")
	W.Q(1).at = nil; W.Q(2).at = 10; provider:RefreshAllData(); Eq(Pins(), "2 3")
end)
Test("map: open map follows party changes", function()
	W.party = { { name = "Thrain", quests = {} } }; OpenMap(1, 3); Eq(Pins(), "1 3")
	W.party[1].quests = { 3 }; W.Fire("UNIT_QUEST_LOG_CHANGED", "party1"); Eq(Pins(), "1 3*")
	W.party = {}; W.Fire("GROUP_ROSTER_UPDATE"); Eq(Pins(), "1 3")
end)
Test("map: tooltip names who shares it and survives the game's rewrites", function()
	W.party = { { name = "Thrain", quests = { 1 } } }
	for _, gamepad in ipairs({ false, true }) do
		W.gamepad = gamepad; OpenMap(1, 3)
		PinFor(1):Run("OnEnter")
		for _ = 1, 3 do
			local text = table.concat(GameTooltip.lines, "|")
			local _, n = text:gsub("Also on this quest: Thrain", ""); Eq(n, 1, text)
			assert(text:find("3/8 Rot Blossom", 1, true) and text:find("party progress 1", 1, true), text)
			PinFor(1):UpdateTooltip()
		end
		PinFor(3):Run("OnEnter"); assert(not table.concat(GameTooltip.lines, "|"):find("Also on", 1, true))
	end
end)
Test("/pql runs", function() local p = print; print = noop; SlashCmdList.PARTYQUESTLIST(""); print = p end)

print(("\n%d passed, %d failed"):format(passed, failed))
os.exit(failed == 0 and 0 or 1)
