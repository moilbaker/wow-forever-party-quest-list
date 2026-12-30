-- Party Quest List: shared state, party lookups and events.
--
-- One rule holds everywhere in this addon: never write to a field on one of the game's own
-- tables or frames, and never call the game's MarkDirty/Update functions. Doing so "taints" the
-- quest list, after which the game refuses clicks on quest item buttons. The game's fields are
-- only read, its functions are only hooked after they run, and frames are only moved, resized,
-- shown or hidden.

local ADDON_NAME, ns = ...

ns.MEDIA = "Interface\\AddOns\\" .. ADDON_NAME .. "\\Media\\"
ns.BLUE = { r = 0.42, g = 0.77, b = 1.0 }
ns.GREEN = { r = 0.39, g = 0.94, b = 0.44 }
ns.GOLD = { r = 1.0, g = 0.82, b = 0.0 }

function ns.WeakTable()
	return setmetatable({}, { __mode = "k" })
end

-- PARTY -------------------------------------------------------------------------------------------

-- The game can hide player names from addons in some situations. Such a "secret" name can't be
-- compared or joined safely, so it is replaced with a plain description.
local function MemberName(unit)
	local name = UnitName(unit)
	if (issecretvalue and issecretvalue(name)) or not name or name == "" then
		return "Party member"
	end
	return name
end

function ns.PartySize()
	return GetNumSubgroupMembers()
end

-- Names of the party members who are on this quest, in party order. Empty when none are.
function ns.GetSharers(questID)
	local names = {}
	for i = 1, GetNumSubgroupMembers() do
		local unit = "party" .. i
		if C_QuestLog.IsUnitOnQuest(unit, questID) then
			names[#names + 1] = MemberName(unit)
		end
	end
	return names
end

function ns.IsShared(questID)
	for i = 1, GetNumSubgroupMembers() do
		if C_QuestLog.IsUnitOnQuest("party" .. i, questID) then
			return true
		end
	end
	return false
end

function ns.SharedHeaderText()
	if GetNumSubgroupMembers() == 1 then
		return "Shared with " .. MemberName("party1")
	end
	return "Shared with party"
end

-- ARTWORK -----------------------------------------------------------------------------------------

function ns.CreateIcon(parent, texture, size)
	local icon = parent:CreateTexture(nil, "OVERLAY")
	icon:SetTexture(ns.MEDIA .. texture)
	icon:SetSize(size, size)
	return icon
end

-- A blue wash that fades in from the left, behind a shared quest.
function ns.CreateWash(parent)
	local wash = parent:CreateTexture(nil, "BACKGROUND", nil, -8)
	wash:SetColorTexture(1, 1, 1, 1)
	wash:SetGradient("HORIZONTAL", CreateColor(0.16, 0.51, 0.78, 0), CreateColor(0.16, 0.51, 0.78, 0.35))
	return wash
end

-- Puts an icon straight after a title's text, or over its last few pixels when the title already
-- fills the row.
function ns.PlaceAfterText(icon, fontString)
	local room = fontString:GetWidth() - icon:GetWidth()
	local x = math.min(fontString:GetStringWidth() + 5, room)
	icon:ClearAllPoints()
	icon:SetPoint("TOPLEFT", fontString, "TOPLEFT", math.max(x, 0), 1)
end

-- TOOLTIP -----------------------------------------------------------------------------------------

-- The "what do I do now" text that a compacted quest no longer shows in the list.
function ns.AddReadyText(tooltip, questID)
	if not C_QuestLog.IsComplete(questID) then
		return false
	end
	local index = C_QuestLog.GetLogIndexForQuestID(questID)
	local text = index and GetQuestLogCompletionText(index)
	tooltip:AddLine("Ready to hand in", ns.GREEN.r, ns.GREEN.g, ns.GREEN.b)
	if text and text ~= "" then
		tooltip:AddLine(text, 1, 1, 1, true)
	end
	return true
end

-- Who else is on a quest, and how far each of them is.
function ns.AddSharersText(tooltip, questID)
	tooltip:AddLine(" ")
	tooltip:AddLine("Also on this quest: " .. table.concat(ns.GetSharers(questID), ", "),
		ns.BLUE.r, ns.BLUE.g, ns.BLUE.b, true)
	local omitTitle, ignoreActivePlayer = true, false
	tooltip:SetQuestPartyProgress(questID, omitTitle, ignoreActivePlayer)
end

-- EVENTS ------------------------------------------------------------------------------------------

-- A short text that changes whenever anyone in the party picks up or drops one of our quests.
local function PartySignature()
	local parts = { GetNumSubgroupMembers() }
	for i = 1, C_QuestLog.GetNumQuestLogEntries() do
		local info = C_QuestLog.GetInfo(i)
		if info and not info.isHeader then
			for member = 1, GetNumSubgroupMembers() do
				if C_QuestLog.IsUnitOnQuest("party" .. member, info.questID) then
					parts[#parts + 1] = info.questID .. ":" .. member
				end
			end
		end
	end
	return table.concat(parts, ",")
end

local lastSignature
local refreshQueued = false

function ns.Refresh()
	refreshQueued = false
	lastSignature = PartySignature()
	ns.RefreshTracker()
	ns.RefreshQuestLog()
	ns.RefreshMap()
end

-- Several events can arrive together, so they are answered once, a moment later.
local function QueueRefresh()
	if not refreshQueued then
		refreshQueued = true
		C_Timer.After(0.2, ns.Refresh)
	end
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_ENTERING_WORLD")
events:RegisterEvent("GROUP_ROSTER_UPDATE")
events:RegisterEvent("UNIT_QUEST_LOG_CHANGED")
events:RegisterEvent("UNIT_NAME_UPDATE")
events:RegisterEvent("PARTY_MEMBER_ENABLE")
events:RegisterEvent("PARTY_MEMBER_DISABLE")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event, unit)
	if event == "PLAYER_REGEN_ENABLED" then
		-- Controller navigation can't be changed during combat, so catch up afterwards.
		ns.UpdateGamepadNavigation()
	elseif event == "UNIT_NAME_UPDATE" or event == "UNIT_QUEST_LOG_CHANGED" then
		if type(unit) == "string" and unit:match("^party%d$") then
			QueueRefresh()
		end
	else
		QueueRefresh()
	end
end)

-- A safety net for a party member's change that arrives without an event.
C_Timer.NewTicker(5, function()
	if GetNumSubgroupMembers() > 0 and PartySignature() ~= lastSignature then
		QueueRefresh()
	end
end)

-- /pql prints what the addon sees, for working out why a quest is or isn't shown. "/pql zone"
-- turns tracking by zone on or off, and "/pql fold" the folding of the on-screen list.
SLASH_PARTYQUESTLIST1 = "/pql"
SlashCmdList.PARTYQUESTLIST = function(text)
	local command = strtrim(text or ""):lower()
	if command == "fold" then
		ns.ToggleFolding()
		print("|cff6cc4ffParty Quest List|r: folding the quest list is " .. (ns.IsFoldingOn() and "on." or "off."))
		return
	elseif command == "zone" then
		ns.ToggleZoneTracking()
		print("|cff6cc4ffParty Quest List|r: tracking by zone is " .. (ns.IsZoneTrackingOn() and "on." or "off."))
		return
	end
	print("|cff6cc4ffParty Quest List|r: " .. GetNumSubgroupMembers() .. " other party member(s).")
	for i = 1, C_QuestLog.GetNumQuestLogEntries() do
		local info = C_QuestLog.GetInfo(i)
		if info and not info.isHeader and ns.IsShared(info.questID) then
			print("  " .. info.title .. ": " .. table.concat(ns.GetSharers(info.questID), ", "))
		end
	end
	ns.PrintZone()
	ns.Refresh()
end
