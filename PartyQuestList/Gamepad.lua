-- Controller support for the on-screen quest list.
--
-- The game steps between quests by where they are on screen, but also stores jumps that follow its
-- own order (from the "Quests" title to the first quest, and between quest item buttons). Those
-- are pointed at our order instead, which includes the section titles. The game
-- only lets addons change them outside combat.

local _, ns = ...

local hookedButtons = ns.WeakTable()

local function IsGamepad()
	return InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled()
end

-- What the controller lands on for a section title or a quest block.
local function NavButton(block)
	if block.isSection then
		return block
	end
	return block.poiButton or block.HeaderButton or block
end

-- The gamepad selects the round quest icon, which has no tooltip of its own.
local function OnIconEnter(button)
	local questID = button.questID
	if not IsGamepad() or type(questID) ~= "number" then
		return
	end
	GameTooltip:SetOwner(button, "ANCHOR_LEFT")
	GameTooltip:SetText(C_QuestLog.GetTitleForQuestID(questID) or "")
	ns.AddReadyText(GameTooltip, questID)
	if ns.IsShared(questID) then
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine("Also on this quest: " .. table.concat(ns.GetSharers(questID), ", "),
			ns.BLUE.r, ns.BLUE.g, ns.BLUE.b, true)
		local omitTitle, ignoreActivePlayer = true, false
		GameTooltip:SetQuestPartyProgress(questID, omitTitle, ignoreActivePlayer)
	end
	GameTooltip:Show()
end

local function OnIconLeave(button)
	if GameTooltip:GetOwner() == button then
		GameTooltip:Hide()
	end
end

local function HookIcon(block)
	local button = block.poiButton
	if button and not hookedButtons[button] then
		hookedButtons[button] = true
		button:HookScript("OnEnter", OnIconEnter)
		button:HookScript("OnLeave", OnIconLeave)
	end
end

function ns.UpdateGamepadNavigation()
	if not IsGamepad() or InCombatLockdown() or #ns.trackerOrder == 0 then
		return
	end
	local UP, DOWN = SMART_NAV_INPUT_DIRECTION.UP, SMART_NAV_INPUT_DIRECTION.DOWN
	local Jump = SmartNavigation_AddJumpNavigationOverride
	local header = QuestObjectiveTracker.Header

	Jump(header, DOWN, NavButton(ns.trackerOrder[1]))
	for i, block in ipairs(ns.trackerOrder) do
		local above, below = ns.trackerOrder[i - 1], ns.trackerOrder[i + 1]
		HookIcon(block)
		Jump(NavButton(block), UP, above and NavButton(above) or header)
		-- With nothing below, clear the jump so the game can carry on to the next part of the list.
		Jump(NavButton(block), DOWN, below and NavButton(below) or nil)
		if block.ItemButton then
			Jump(block.ItemButton, UP, above and (above.ItemButton or NavButton(above)) or header)
			Jump(block.ItemButton, DOWN, below and (below.ItemButton or NavButton(below)) or nil)
		end
	end
end

hooksecurefunc(ObjectiveTrackerFrame, "UpdateSmartNavigationOverrides", ns.UpdateGamepadNavigation)

-- The first quest on show, or the first section title when every section is collapsed.
local function FirstStop()
	for _, entry in ipairs(ns.trackerOrder) do
		if not entry.isSection then
			return entry
		end
	end
	return ns.trackerOrder[1]
end

-- On entering the list the game selects its own first quest, which may now be further down.
hooksecurefunc(ObjectiveTrackerFrame, "OnSmartNavFocus", function(self)
	local first = FirstStop()
	if first and IsGamepad() and not InCombatLockdown() then
		SmartNavigation:SetTargetButtonForFrame(self, NavButton(first))
	end
end)
