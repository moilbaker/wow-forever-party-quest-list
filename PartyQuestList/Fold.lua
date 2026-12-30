-- Folds the on-screen quest list down to the one quest you are working on, and unfolds it while you
-- use it. This file decides what should be showing. Tracker.lua draws it.
--
-- While you play, only the quest you picked shows its objectives. A quest that moves on shows for a
-- few seconds. The whole list is there while the controller is in it, or the mouse is over it.

local _, ns = ...

local FLASH_SECONDS = 6			-- how long a quest that moved on stays in view
local CLOSE_DELAY = 0.2			-- leaving the list for its own menu shouldn't fold it
local MENU_CHECK_DELAY = 0.5
local MOUSE_POLL_SECONDS = 0.1
local MOUSE_OPEN_SECONDS = 0.2	-- so that passing over the list doesn't open it
local MOUSE_CLOSE_SECONDS = 0.7

local openedBy					-- nil while folded, otherwise "controller" or "mouse"
local controllerInList = false
local highlighted				-- the quest that the controller is on
local lastProgressed			-- the quest that moved on most recently
local flashUntil = {}			-- quest ID -> when to stop showing it

function ns.IsFoldingOn()
	return not (PartyQuestListDB and PartyQuestListDB.foldingOff)
end

function ns.ToggleFolding()
	PartyQuestListDB = PartyQuestListDB or {}
	PartyQuestListDB.foldingOff = ns.IsFoldingOn() or nil
	ns.RefreshTracker()
end

-- "off", "folded", "controller" or "mouse".
function ns.ListMode()
	return not ns.IsFoldingOn() and "off" or openedBy or "folded"
end

function ns.IsFlashing(questID)
	return (flashUntil[questID] or 0) > GetTime()
end

function ns.GetHighlightedQuest()
	return highlighted
end

-- The quest to keep in view: the one the player picked, or else the last one that moved on, or
-- else the first in the list. "questIDs" is every quest in the list, in order.
function ns.PickMainQuest(questIDs)
	local picked = C_SuperTrack.GetSuperTrackedQuestID()
	local progressed
	for _, questID in ipairs(questIDs) do
		if questID == picked then
			return questID
		elseif questID == lastProgressed and not C_QuestLog.IsComplete(questID) then
			progressed = questID
		end
	end
	return progressed or questIDs[1]
end

-- How far along a quest is, for its line in the list: "8/10", or how many of its objectives are done.
function ns.ProgressText(questID)
	local objectives = C_QuestLog.GetQuestObjectives(questID) or {}
	if #objectives == 0 or C_QuestLog.IsComplete(questID) then
		return ""
	elseif #objectives == 1 then
		local only = objectives[1]
		return (only.numRequired or 0) > 0 and only.numFulfilled .. "/" .. only.numRequired or ""
	end
	local done = 0
	for _, objective in ipairs(objectives) do
		done = done + (objective.finished and 1 or 0)
	end
	return done .. "/" .. #objectives
end

-- OPENING AND CLOSING -----------------------------------------------------------------------------

local function SetOpenedBy(who)
	if openedBy ~= who then
		openedBy = who
		ns.RefreshTracker()
	end
end

local function IsMenuOpen()
	local manager = Menu and Menu.GetManager and Menu.GetManager()
	return manager and manager:IsAnyMenuOpen() or false
end

-- The controller moved to this quest.
function ns.HighlightQuest(questID)
	if highlighted ~= questID then
		highlighted = questID
		if openedBy == "controller" then
			ns.RefreshTracker()
		end
	end
end

function ns.ControllerEntered()
	controllerInList = true
	if openedBy ~= "controller" then
		highlighted = ns.mainQuest
		SetOpenedBy("controller")
	end
end

local function CloseUnlessBack()
	if controllerInList or openedBy ~= "controller" then
		return
	elseif IsMenuOpen() then
		-- The menu of a quest in the list hangs off that quest, so keep it in place.
		C_Timer.After(MENU_CHECK_DELAY, CloseUnlessBack)
	else
		SetOpenedBy(nil)
	end
end

hooksecurefunc(ObjectiveTrackerFrame, "FocusGamepad", ns.ControllerEntered)
hooksecurefunc(ObjectiveTrackerFrame, "UnfocusGamepad", function()
	controllerInList = false
	C_Timer.After(CLOSE_DELAY, CloseUnlessBack)
end)

-- The mouse has no "entered the list" event that leaves clicks alone, so look where it is.
local sinceLook, sinceChange = 0, 0
local mouse = CreateFrame("Frame")
mouse:SetScript("OnUpdate", function(_, elapsed)
	sinceLook = sinceLook + elapsed
	if sinceLook < MOUSE_POLL_SECONDS then
		return
	end
	elapsed, sinceLook = sinceLook, 0
	if openedBy == "controller" or not ns.IsFoldingOn() then
		return
	end
	local over = not ns.IsGamepad() and not IsMouselooking() and ns.IsMouseOverTracker()
	if over == (openedBy == "mouse") or (openedBy == "mouse" and IsMenuOpen()) then
		sinceChange = 0
		return
	end
	sinceChange = sinceChange + elapsed
	if sinceChange >= (over and MOUSE_OPEN_SECONDS or MOUSE_CLOSE_SECONDS) then
		sinceChange = 0
		SetOpenedBy(over and "mouse" or nil)
	end
end)

-- PROGRESS ----------------------------------------------------------------------------------------

local events = CreateFrame("Frame")
events:RegisterEvent("QUEST_WATCH_UPDATE")
events:RegisterEvent("QUEST_ACCEPTED")
events:RegisterEvent("QUEST_REMOVED")
events:SetScript("OnEvent", function(_, event, questID)
	if event == "QUEST_REMOVED" then
		flashUntil[questID] = nil
		if lastProgressed == questID then
			lastProgressed = nil
		end
		return
	end
	if event == "QUEST_WATCH_UPDATE" then
		lastProgressed = questID
	end
	flashUntil[questID] = GetTime() + FLASH_SECONDS
	ns.RefreshTracker()
	C_Timer.After(FLASH_SECONDS + 0.1, ns.RefreshTracker)
end)
