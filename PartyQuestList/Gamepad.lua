-- Controller support for the on-screen quest list.
--
-- The game steps between quests by where they are on screen, but also stores jumps that follow its
-- own order (from the "Quests" title to the first quest, and between quest item buttons). Those
-- are pointed at our order instead, which includes the section titles. The game
-- only lets addons change them outside combat.

local _, ns = ...

local hookedButtons = ns.WeakTable()

local function IsGamepad()
	return InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled() or false
end
ns.IsGamepad = IsGamepad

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
	ns.HighlightQuest(questID)
	GameTooltip:SetOwner(button, "ANCHOR_LEFT")
	GameTooltip:SetText(C_QuestLog.GetTitleForQuestID(questID) or "")
	ns.AddReadyText(GameTooltip, questID)
	if ns.IsShared(questID) then
		ns.AddSharersText(GameTooltip, questID)
	end
	GameTooltip:Show()
end

local function OnIconLeave(button)
	if GameTooltip:GetOwner() == button then
		GameTooltip:Hide()
	end
end

local function HookIcon(block)
	local itemButton = block.ItemButton
	if itemButton and not hookedButtons[itemButton] then
		hookedButtons[itemButton] = true
		itemButton:HookScript("OnEnter", function(self)
			local questID = self:GetAttribute("questID")
			if IsGamepad() and type(questID) == "number" then
				ns.HighlightQuest(questID)
			end
		end)
	end
	local button = block.poiButton
	if button and not hookedButtons[button] then
		hookedButtons[button] = true
		button:HookScript("OnEnter", OnIconEnter)
		button:HookScript("OnLeave", OnIconLeave)
	end
end

function ns.UpdateGamepadNavigation()
	local order = ns.navigationOrder
	if not IsGamepad() or #order == 0 then
		return
	end
	for _, block in ipairs(order) do
		HookIcon(block)
	end
	if InCombatLockdown() then
		return
	end
	local UP, DOWN = SMART_NAV_INPUT_DIRECTION.UP, SMART_NAV_INPUT_DIRECTION.DOWN
	local Jump = SmartNavigation_AddJumpNavigationOverride
	local header = QuestObjectiveTracker.Header
	local top = header:IsShown() and header or nil

	Jump(header, DOWN, NavButton(order[1]))
	for i, block in ipairs(order) do
		local above, below = order[i - 1], order[i + 1]
		-- With nothing above or below, clear the jump so the game can carry on to the next part of the list.
		local up = above and NavButton(above) or top
		local down = below and NavButton(below) or nil
		Jump(NavButton(block), UP, up)
		Jump(NavButton(block), DOWN, down)
		if block.ItemButton then
			-- Another quest's item only appears once that quest is selected, so go by the quests.
			Jump(block.ItemButton, UP, up)
			Jump(block.ItemButton, DOWN, down)
		end
	end
end

hooksecurefunc(ObjectiveTrackerFrame, "UpdateSmartNavigationOverrides", ns.UpdateGamepadNavigation)

-- The quest to start on: the one that was in view, or else the first on show, or the first section
-- title when every section is collapsed.
local function FirstStop()
	local first
	for _, entry in ipairs(ns.trackerOrder) do
		if not entry.isSection then
			if entry.id == ns.GetHighlightedQuest() then
				return entry
			end
			first = first or entry
		end
	end
	return first or ns.trackerOrder[1]
end

-- On entering the list the game selects its own first quest, which may now be further down.
hooksecurefunc(ObjectiveTrackerFrame, "OnSmartNavFocus", function(self)
	if not IsGamepad() then
		return
	end
	ns.ControllerEntered()
	if InCombatLockdown() then
		-- The selection can't be moved during a fight, so go along with the game's.
		local button = SmartNavigation:GetCurrentButton()
		if button and type(button.questID) == "number" then
			ns.HighlightQuest(button.questID)
		end
		return
	end
	local first = FirstStop()
	if first then
		SmartNavigation:SetTargetButtonForFrame(self, NavButton(first))
	end
end)
