-- Keeps the on-screen quest list to one line for each quest. This file decides which quests are open.
-- Tracker.lua draws them.
--
-- A quest's objectives show while the controller is on it. A quest that moves on lights up for a few
-- seconds, and shows its objectives if it has more than one, as its line only counts the finished ones.

local _, ns = ...

local FLASH_SECONDS = 6			-- how long a quest that moved on is lit up
local CLOSE_DELAY = 0.2			-- leaving the list for its own menu shouldn't fold it
local MENU_CHECK_DELAY = 0.5

local listOpen = false			-- whether the controller is in the list, or in a menu opened from it
local controllerInList = false
local highlighted				-- the quest that the controller is on
local lastProgressed			-- the quest that moved on most recently
local flashUntil = {}			-- quest ID -> when to stop lighting it up

function ns.IsFoldingOn()
	return not (PartyQuestListDB and PartyQuestListDB.foldingOff)
end

function ns.ToggleFolding()
	PartyQuestListDB = PartyQuestListDB or {}
	PartyQuestListDB.foldingOff = ns.IsFoldingOn() or nil
	ns.RefreshTracker()
end

function ns.IsFlashing(questID)
	return (flashUntil[questID] or 0) > GetTime()
end

function ns.GetHighlightedQuest()
	return listOpen and highlighted or nil
end

-- Whether a quest is down to its title and count.
function ns.IsOneLine(questID)
	if not ns.IsFoldingOn() or questID == ns.GetHighlightedQuest() then
		return false
	end
	return not (ns.IsFlashing(questID) and #(C_QuestLog.GetQuestObjectives(questID) or {}) > 1)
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

local function SetListOpen(open)
	if listOpen ~= open then
		listOpen = open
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
		if listOpen then
			ns.RefreshTracker()
		end
	end
end

-- The controller starts on the quest the player picked, or else the last one that moved on.
function ns.ControllerEntered()
	controllerInList = true
	if not listOpen then
		local picked = C_SuperTrack.GetSuperTrackedQuestID()
		highlighted = picked and picked ~= 0 and picked or lastProgressed
		SetListOpen(true)
	end
end

local function CloseUnlessBack()
	if controllerInList or not listOpen then
		return
	elseif IsMenuOpen() then
		-- The menu of a quest in the list hangs off that quest, so keep it in place.
		C_Timer.After(MENU_CHECK_DELAY, CloseUnlessBack)
	else
		SetListOpen(false)
	end
end

hooksecurefunc(ObjectiveTrackerFrame, "FocusGamepad", ns.ControllerEntered)
hooksecurefunc(ObjectiveTrackerFrame, "UnfocusGamepad", function()
	controllerInList = false
	C_Timer.After(CLOSE_DELAY, CloseUnlessBack)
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
