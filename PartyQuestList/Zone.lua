-- Keeps the tracked quests to the ones that can be progressed or handed in in the current zone.
--
-- The game knows where most quests take place: it draws those spots on the world map, showing the
-- objectives of an unfinished quest and the hand-in spot of a finished one. A quest with a spot in
-- the current zone belongs here. For the few quests with no known spot, the zone name they are
-- listed under in the quest log decides.
--
-- Quests are tracked and untracked with the same two calls as the tick boxes in the quest log. The
-- game answers those by sending itself an event, and code started by an event doesn't take over
-- the caller's taint, so the quest list and its item buttons stay usable. It is still only done
-- outside combat.

local _, ns = ...

local MAX_PARENTS = 5
local LOGIN_DELAY = 2			-- the game needs a moment to load quest spots
local EVENT_DELAY = 0.5
local AWAY_SECONDS = 2			-- how long a quest must belong elsewhere before it is untracked
local OWN_CHANGE_SECONDS = 2	-- how long to wait for the event that a change of ours causes

local started = false
local syncQueued = false
local currentZoneID
local here = {}				-- quest ID -> why the quest belongs here
local awaySince = {}		-- quest ID -> when it was first seen to belong elsewhere
local ownChange = {}		-- quest ID -> when we last tracked or untracked it
local gameChange = {}		-- quest ID -> when the game last had a reason to track it by itself

-- What happened in this zone. Forgotten on moving to another zone.
local trackedByHand = {}
local untrackedByHand = {}
local progressedHere = {}

function ns.IsZoneTrackingOn()
	return not (PartyQuestListDB and PartyQuestListDB.zoneTrackingOff)
end

-- The quests we have untracked, so that turning this off can bring them back.
local function UntrackedByUs()
	PartyQuestListCharDB = PartyQuestListCharDB or {}
	PartyQuestListCharDB.untracked = PartyQuestListCharDB.untracked or {}
	return PartyQuestListCharDB.untracked
end

-- WHERE QUESTS BELONG -----------------------------------------------------------------------------

-- The zone that a map is part of, for caves and buildings with a map of their own.
local function ZoneOf(mapID)
	local current = mapID
	for _ = 1, MAX_PARENTS do
		local info = current and C_Map.GetMapInfo(current)
		if not info or info.mapType < Enum.UIMapType.Zone then
			return mapID
		elseif info.mapType == Enum.UIMapType.Zone then
			return current
		end
		current = info.parentMapID
	end
	return mapID
end

local function AddQuestsWithSpotOn(mapID, zoneID, inInstance)
	for _, spot in ipairs(C_QuestLog.GetQuestsOnMap(mapID) or {}) do
		-- A zone's map also shows the edges of the zones around it.
		if inInstance or not spot.mapID or ZoneOf(spot.mapID) == zoneID then
			here[spot.questID] = "map"
		end
	end
end

local function HasKnownSpot(questID)
	local distance = C_QuestLog.GetDistanceSqToQuest(questID)
	return (distance and distance > 0) or C_QuestLog.GetNextWaypoint(questID) ~= nil
end

-- Quests that the player can tick in the quest log.
local function ForEachQuest(func)
	local zoneTitle
	for i = 1, C_QuestLog.GetNumQuestLogEntries() do
		local info = C_QuestLog.GetInfo(i)
		if info and info.isHeader then
			zoneTitle = info.title
		elseif info and not info.isHidden and not info.isTask and not info.isBounty then
			func(info.questID, info.title, zoneTitle)
		end
	end
end

-- Fills in "here". Returns the zone's map ID and name, or nothing when the zone isn't known.
local function LookUpZone()
	wipe(here)
	local mapID = C_Map.GetBestMapForUnit("player")
	local mapInfo = mapID and C_Map.GetMapInfo(mapID)
	if not mapInfo or mapInfo.mapType < Enum.UIMapType.Zone then
		return
	end

	local inInstance = IsInInstance()
	local zoneID = inInstance and mapID or ZoneOf(mapID)
	AddQuestsWithSpotOn(zoneID, zoneID, inInstance)
	if mapID ~= zoneID then
		AddQuestsWithSpotOn(mapID, zoneID, inInstance)
	end

	local zoneName, realZoneName = C_Map.GetMapInfo(zoneID).name, GetRealZoneText()
	ForEachQuest(function(questID, _, zoneTitle)
		if here[questID] then
			return
		elseif progressedHere[questID] and not C_QuestLog.IsComplete(questID) then
			here[questID] = "progress"
		elseif (zoneTitle == zoneName or zoneTitle == realZoneName)
			and (inInstance or not HasKnownSpot(questID)) then
			-- In a dungeon the known spot is often its entrance, so there the name is enough.
			here[questID] = "name"
		end
	end)
	return zoneID, zoneName
end

-- TRACKING ----------------------------------------------------------------------------------------

local function IsTracked(questID)
	return C_QuestLog.GetQuestWatchType(questID) ~= nil
end

local function Track(questID)
	if C_QuestLog.GetNumQuestWatches() < Constants.QuestWatchConsts.MAX_QUEST_WATCHES then
		ownChange[questID] = GetTime()
		C_QuestLog.AddQuestWatch(questID)
		UntrackedByUs()[questID] = nil
	end
end

local function Untrack(questID)
	-- Untracking also clears the game's arrow to a quest. Put it back, so that the way to another
	-- zone isn't lost while passing through this one.
	local hadArrow = C_SuperTrack.GetSuperTrackedQuestID() == questID
	ownChange[questID] = GetTime()
	C_QuestLog.RemoveQuestWatch(questID)
	UntrackedByUs()[questID] = true
	if hadArrow then
		C_Timer.After(0.1, function()
			if C_QuestLog.IsOnQuest(questID) and not C_SuperTrack.IsSuperTrackingAnything() then
				C_SuperTrack.SetSuperTrackedQuestID(questID)
			end
		end)
	end
end

local QueueSync

local function Sync()
	syncQueued = false
	if not ns.IsZoneTrackingOn() or InCombatLockdown() or UnitOnTaxi("player") then
		return	-- the end of combat or of the flight brings us back here
	end
	local zoneID = LookUpZone()
	if not zoneID then
		return
	end
	started = true
	if zoneID ~= currentZoneID then
		currentZoneID = zoneID
		wipe(trackedByHand)
		wipe(untrackedByHand)
		wipe(progressedHere)
		LookUpZone()
	end

	local toTrack, toUntrack, checkAgain = {}, {}, false
	ForEachQuest(function(questID)
		if here[questID] then
			awaySince[questID] = nil
			if not IsTracked(questID) and not untrackedByHand[questID] then
				table.insert(toTrack, questID)
			end
		elseif IsTracked(questID) and not trackedByHand[questID] then
			awaySince[questID] = awaySince[questID] or GetTime()
			if GetTime() - awaySince[questID] >= AWAY_SECONDS then
				table.insert(toUntrack, questID)
			else
				checkAgain = true
			end
		end
	end)

	-- Untrack first, to make room under the game's limit.
	if QuestUtil.CanRemoveQuestWatch() then
		for _, questID in ipairs(toUntrack) do
			awaySince[questID] = nil
			Untrack(questID)
		end
	end
	for _, questID in ipairs(toTrack) do
		Track(questID)
	end
	if checkAgain then
		QueueSync(AWAY_SECONDS)
	end
end

function QueueSync(delay)
	if not syncQueued then
		syncQueued = true
		C_Timer.After(delay, Sync)
	end
end

function ns.ToggleZoneTracking()
	PartyQuestListDB = PartyQuestListDB or {}
	PartyQuestListDB.zoneTrackingOff = ns.IsZoneTrackingOn() or nil
	if ns.IsZoneTrackingOn() then
		QueueSync(0)
		return
	end
	for questID in pairs(CopyTable(UntrackedByUs())) do
		if C_QuestLog.IsOnQuest(questID) and not IsTracked(questID) then
			Track(questID)
		end
	end
	wipe(UntrackedByUs())
end

-- A quest was tracked or untracked. If neither we nor the game did it, the player did, and their
-- choice stands until they go to another zone.
local function OnWatchChanged(questID, added)
	if not started or not questID then
		return
	end
	if ownChange[questID] and GetTime() - ownChange[questID] < OWN_CHANGE_SECONDS then
		ownChange[questID] = nil
		return
	end
	-- The game's own reason, such as accepting the quest, can arrive just after this event.
	C_Timer.After(0.2, function()
		local byGame = gameChange[questID] and GetTime() - gameChange[questID] < OWN_CHANGE_SECONDS
		if byGame or not C_QuestLog.IsOnQuest(questID) then
			return
		end
		trackedByHand[questID] = added or nil
		untrackedByHand[questID] = not added or nil
		UntrackedByUs()[questID] = nil
	end)
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("ZONE_CHANGED")
events:RegisterEvent("ZONE_CHANGED_INDOORS")
events:RegisterEvent("ZONE_CHANGED_NEW_AREA")
events:RegisterEvent("PLAYER_CONTROL_GAINED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:RegisterEvent("QUEST_LOG_UPDATE")
events:RegisterEvent("QUEST_POI_UPDATE")
events:RegisterEvent("QUEST_ACCEPTED")
events:RegisterEvent("QUEST_REMOVED")
events:RegisterEvent("QUEST_WATCH_UPDATE")
events:RegisterEvent("QUEST_WATCH_LIST_CHANGED")
events:SetScript("OnEvent", function(_, event, questID, added)
	if event == "QUEST_WATCH_LIST_CHANGED" then
		OnWatchChanged(questID, added)
		return
	elseif event == "QUEST_ACCEPTED" then
		gameChange[questID] = GetTime()
	elseif event == "QUEST_WATCH_UPDATE" then
		-- An objective moved on, so the quest can be progressed here whatever the map says.
		gameChange[questID] = GetTime()
		progressedHere[questID] = true
	elseif event == "QUEST_REMOVED" then
		trackedByHand[questID], untrackedByHand[questID], progressedHere[questID] = nil, nil, nil
		awaySince[questID], UntrackedByUs()[questID] = nil, nil
	end
	QueueSync(event == "PLAYER_ENTERING_WORLD" and LOGIN_DELAY or EVENT_DELAY)
end)

-- For /pql: what was decided about each quest, and why.
function ns.PrintZone()
	if not ns.IsZoneTrackingOn() then
		print("  Tracking by zone is off. Type /pql zone to turn it on.")
		return
	end
	local zoneID, zoneName = LookUpZone()
	if not zoneID then
		print("  The game doesn't say which zone this is, so tracked quests are left alone.")
		return
	end
	local reasons = { map = "here (on the map)", name = "here (by zone name)", progress = "here (progressed)" }
	print("  Zone: " .. zoneName .. ". Type /pql zone to stop tracking by zone.")
	ForEachQuest(function(questID, title)
		local byHand = (trackedByHand[questID] and ", tracked by you")
			or (untrackedByHand[questID] and ", untracked by you") or ""
		print("  " .. title .. ": " .. (reasons[here[questID]] or "other zone") .. byHand)
	end)
end
