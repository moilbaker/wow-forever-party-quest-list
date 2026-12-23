-- The on-screen quest list: sorts the game's own quest blocks into sections and shrinks finished
-- quests to one line. Each section can be collapsed. The blocks stay the game's, so level colours,
-- quest item buttons and other addons' buttons (such as Spoken's play button) keep working and move
-- along with them.

local _, ns = ...

local SHARED, ALONE, READY = 1, 2, 3
local SAVED_KEYS = { [SHARED] = "shared", [ALONE] = "alone", [READY] = "ready" }

local BLOCK_GAP = 10
local TOP_GAP = 8
local SECTION_HEIGHT = 19
local SECTION_GAP = 8
local MIN_BLOCK_HEIGHT = 16
local NAMES_HEIGHT = 16
local COMPLETION_ANIMATION_SECONDS = 4
local MAX_ANIMATION_SECONDS = 4

local sectionFrames = {}
local decorations = ns.WeakTable()	-- block -> our artwork on it
local hiddenLines = ns.WeakTable()	-- objective lines we have hidden
local lastSection = {}				-- questID -> the section it was last shown in
local completedAt = {}				-- questID -> when we first saw it complete
local busySince = {}				-- quest ID -> when an animation on it was first seen
local handingInUntil = {}			-- quest ID -> when to stop expecting its closing animation
local checkQueued = false
local heightChange = 0				-- how much taller or shorter we made the module

-- The section titles and quest blocks on show, from top to bottom. Read by Gamepad.lua.
ns.trackerOrder = {}

-- COLLAPSING --------------------------------------------------------------------------------------

-- Which sections are collapsed, kept between sessions by the SavedVariables line in the .toc.
local function CollapsedSections()
	PartyQuestListDB = PartyQuestListDB or {}
	PartyQuestListDB.collapsed = PartyQuestListDB.collapsed or {}
	return PartyQuestListDB.collapsed
end

local function IsCollapsed(index)
	return CollapsedSections()[SAVED_KEYS[index]] == true
end

local function ToggleSection(index)
	CollapsedSections()[SAVED_KEYS[index]] = not IsCollapsed(index)
	PlaySound(SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
	ns.RefreshTracker()
end

-- SECTION TITLES AND QUEST ARTWORK ----------------------------------------------------------------

local function CreateSection(index)
	-- A real button, so that a controller can select and press it like a mouse can.
	local frame = CreateFrame("Button", nil, QuestObjectiveTracker.ContentsFrame)
	frame.isSection = true
	frame:SetHeight(SECTION_HEIGHT)
	frame:SetScript("OnClick", function() ToggleSection(index) end)

	local highlight = frame:CreateTexture(nil, "HIGHLIGHT")
	highlight:SetAllPoints()
	highlight:SetColorTexture(1, 1, 1, 0.12)

	-- The same plus and minus as the "Quests" title above.
	frame.arrow = frame:CreateTexture(nil, "ARTWORK")
	frame.arrow:SetPoint("RIGHT", 1, 1)

	frame.label = frame:CreateFontString(nil, "ARTWORK", "ObjectiveTrackerLineFont")
	frame.label:SetPoint("LEFT", 2, 1)
	frame.count = frame:CreateFontString(nil, "ARTWORK", "ObjectiveTrackerLineFont")
	frame.count:SetPoint("RIGHT", -22, 1)

	local color = (index == SHARED and ns.BLUE) or (index == READY and ns.GREEN) or ns.GOLD
	frame.label:SetTextColor(color.r, color.g, color.b)
	frame.count:SetTextColor(color.r, color.g, color.b)

	local line = frame:CreateTexture(nil, "ARTWORK")
	line:SetColorTexture(color.r, color.g, color.b, 0.7)
	line:SetHeight(1)
	line:SetPoint("BOTTOMLEFT")
	line:SetPoint("BOTTOMRIGHT")

	if index == SHARED then
		frame.badge = ns.CreateIcon(frame, "badge", 15)
		frame.badge:SetPoint("LEFT", 1, 1)
		frame.label:SetPoint("LEFT", 21, 1)
	end
	return frame
end

local function GetSection(index)
	if not sectionFrames[index] then
		sectionFrames[index] = CreateSection(index)
	end
	return sectionFrames[index]
end

local function GetDecoration(block)
	local deco = decorations[block]
	if not deco then
		-- A frame of our own above the block, without mouse input, so the tick covers the game's
		-- question mark while clicks still reach the button under it.
		local frame = CreateFrame("Frame", nil, block)
		frame:SetAllPoints()
		frame:SetFrameLevel(block:GetFrameLevel() + 10)
		deco = {
			frame = frame,
			tick = ns.CreateIcon(frame, "tick", 22),
			badge = ns.CreateIcon(frame, "badge", 14),
			namesBadge = ns.CreateIcon(frame, "badge", 12),
			names = frame:CreateFontString(nil, "ARTWORK", "ObjectiveTrackerLineFont"),
			wash = ns.CreateWash(block),
		}
		deco.namesBadge:SetPoint("BOTTOMLEFT", 0, 0)
		deco.names:SetPoint("LEFT", deco.namesBadge, "RIGHT", 5, 0)
		deco.names:SetPoint("RIGHT")
		deco.names:SetJustifyH("LEFT")
		deco.names:SetMaxLines(1)
		deco.names:SetTextColor(ns.BLUE.r, ns.BLUE.g, ns.BLUE.b)
		deco.wash:SetPoint("TOPLEFT", 0, 4)
		deco.wash:SetPoint("BOTTOMRIGHT", 0, -4)
		decorations[block] = deco
	end
	return deco
end

-- True while the game is still playing its "objective finished" animation on this block. The
-- quest is shrunk once that ends, or after a few seconds if it never does.
local function IsAnimatingCompletion(block, questID)
	completedAt[questID] = completedAt[questID] or GetTime()
	if GetTime() - completedAt[questID] > COMPLETION_ANIMATION_SECONDS then
		return false
	end
	for _, line in pairs(block.usedLines) do
		if line.state == ObjectiveTrackerAnimLineState.Completing
			or line.state == ObjectiveTrackerAnimLineState.Fading then
			return true
		end
	end
	return false
end

local function PickSection(block)
	local questID = block.id
	if not C_QuestLog.IsOnQuest(questID) then
		-- Just handed in: the block stays up for its closing animation, so leave it in place.
		return lastSection[questID] or READY
	end
	if not C_QuestLog.IsComplete(questID) then
		completedAt[questID] = nil
	elseif not IsAnimatingCompletion(block, questID) then
		return READY
	end
	return ns.IsShared(questID) and SHARED or ALONE
end

local function IsQuestBlock(block)
	return block.HeaderText ~= nil and type(block.id) == "number"
end

-- Quests the game finishes with a click keep their "click to complete" lines.
local function CanCompact(questID)
	-- Asked of the quest log and not of the game's QuestCache, which would store our answer.
	local index = C_QuestLog.GetLogIndexForQuestID(questID)
	local info = index and C_QuestLog.GetInfo(index)
	return not (info and info.isAutoComplete)
end

local function DressBlock(block, section)
	local questID = block.id
	local deco = GetDecoration(block)
	local finished = section == READY
	local compact = finished and CanCompact(questID)
	local shared = ns.IsShared(questID)
	local height = compact and block.HeaderText:GetHeight() or block.height

	for _, line in pairs(block.usedLines) do
		if compact then
			line:Hide()
			hiddenLines[line] = true
		elseif hiddenLines[line] then
			-- The game only shows a line when it first creates it, so put back what we hid.
			line:Show()
			hiddenLines[line] = nil
		end
	end

	deco.tick:SetShown(finished)
	if finished then
		deco.tick:ClearAllPoints()
		if block.poiButton then
			deco.tick:SetPoint("CENTER", block.poiButton, "CENTER")
		else
			deco.tick:SetPoint("CENTER", block.HeaderText, "TOPLEFT", -17, -5)
		end
	end

	-- In a party of two the "Shared with" title already says who it is. In a bigger party, name them.
	local showNames = shared and not finished and ns.PartySize() > 1
	deco.names:SetShown(showNames)
	deco.namesBadge:SetShown(showNames)
	if showNames then
		deco.names:SetText(table.concat(ns.GetSharers(questID), ", "))
		height = height + NAMES_HEIGHT
	end

	local markReady = shared and finished
	deco.badge:SetShown(markReady)
	deco.wash:SetShown(markReady)
	if markReady then
		ns.PlaceAfterText(deco.badge, block.HeaderText)
	end

	height = math.max(height, MIN_BLOCK_HEIGHT)
	block:SetHeight(height)
	return height
end

-- A quest in a collapsed section shows until the game's animation on it has ended. Hiding it halfway
-- could stop the animation, and the game waits for the end of it to finish updating the quest.
local function MustStayVisible(block)
	local questID = block.id
	if not C_QuestLog.IsOnQuest(questID) or (handingInUntil[questID] or 0) > GetTime() then
		return true
	end
	local busy = block.HasActiveAnim and block:HasActiveAnim()
	for _, line in pairs(block.usedLines) do
		busy = busy or line.state == ObjectiveTrackerAnimLineState.Completing
			or line.state == ObjectiveTrackerAnimLineState.Fading
			or line.state == ObjectiveTrackerAnimLineState.Adding
	end
	if not busy then
		busySince[questID] = nil
		return false
	end
	busySince[questID] = busySince[questID] or GetTime()
	return GetTime() - busySince[questID] < MAX_ANIMATION_SECONDS
end

-- Not every animation ends with a redraw, so look again shortly while one is running.
local function CheckAgainSoon()
	if not checkQueued then
		checkQueued = true
		C_Timer.After(0.5, function()
			checkQueued = false
			ns.RefreshTracker()
		end)
	end
end

-- A quest just handed in keeps its block for a moment but no longer counts.
local function CountInLog(blocks)
	local count = 0
	for _, block in ipairs(blocks) do
		if C_QuestLog.IsOnQuest(block.id) then
			count = count + 1
		end
	end
	return count
end

-- Arranges everything below the "Quests" title. Every block hangs directly off the module rather
-- than off the block above it, so changing the order can never make two blocks anchor in a loop.
local function Arrange()
	local module = QuestObjectiveTracker
	for _, frame in pairs(sectionFrames) do
		frame:Hide()
	end
	wipe(ns.trackerOrder)

	if not module.firstBlock or not module:IsShown() or module:IsCollapsed() then
		-- Nothing of ours to show, so give the module back the height the game chose.
		if heightChange ~= 0 then
			module:SetHeight(module:GetHeight() - heightChange)
			heightChange = 0
		end
		return
	end

	local popups, sections = {}, { {}, {}, {} }
	local block = module.firstBlock
	while block do
		if IsQuestBlock(block) then
			local section = PickSection(block)
			lastSection[block.id] = section
			table.insert(sections[section], block)
		else
			table.insert(popups, block)
		end
		block = block.nextBlock
	end

	local contents = module.ContentsFrame
	local y = TOP_GAP		-- where the next thing goes
	local bottom = TOP_GAP	-- where the last thing ended

	local function Place(target, height)
		target:ClearAllPoints()
		target:SetPoint("TOP", contents, "TOP", 0, -y)
		target:SetPoint("LEFT", contents, "LEFT", target.offsetX or module.blockOffsetX, 0)
		if not target.fixedWidth then
			target:SetPoint("RIGHT", contents, "RIGHT")
		end
		table.insert(ns.trackerOrder, target)
		bottom = y + height
		y = bottom + BLOCK_GAP
	end

	for _, popup in ipairs(popups) do
		Place(popup, popup.height)
	end

	-- Alone and with nothing finished there is only one group, which needs no title, unless it is
	-- collapsed: then the title is the only way to open it again.
	local showTitles = #sections[SHARED] > 0 or #sections[READY] > 0 or IsCollapsed(ALONE)
	local titles = {
		[SHARED] = ns.SharedHeaderText(),
		[ALONE] = ns.PartySize() > 0 and "Just you" or "In progress",
		[READY] = "Ready to hand in",
	}

	for index, blocks in ipairs(sections) do
		local collapsed = IsCollapsed(index)
		if #blocks > 0 and showTitles then
			local frame = GetSection(index)
			frame.label:SetText(titles[index])
			frame.count:SetText(CountInLog(blocks))
			frame.arrow:SetAtlas(collapsed and "ui-questtrackerbutton-secondary-expand"
				or "ui-questtrackerbutton-secondary-collapse", true)
			frame:ClearAllPoints()
			frame:SetPoint("TOPLEFT", contents, "TOPLEFT", 0, -y)
			frame:SetPoint("RIGHT", contents, "RIGHT")
			frame:Show()
			table.insert(ns.trackerOrder, frame)
			bottom = y + SECTION_HEIGHT
			y = bottom + SECTION_GAP
		end
		for _, questBlock in ipairs(blocks) do
			-- The game shows each block again whenever it redraws, so this is set every time.
			local stays = collapsed and MustStayVisible(questBlock)
			questBlock:SetShown(stays or not collapsed)
			if stays or not collapsed then
				Place(questBlock, DressBlock(questBlock, index))
			end
			if stays then
				CheckAgainSoon()
			end
		end
	end

	-- Whatever sits below the quests in the list is anchored to this frame's bottom edge.
	local total = module.headerHeight + bottom
	heightChange = total - module.contentsHeight
	module:SetHeight(total + module.bottomSpacing)
end

function ns.RefreshTracker()
	Arrange()
	ns.UpdateGamepadNavigation()
end

hooksecurefunc(QuestObjectiveTracker, "EndLayout", Arrange)

-- The game measures the list from scratch for every redraw, so our last correction no longer applies.
hooksecurefunc(QuestObjectiveTracker, "BeginLayout", function(module)
	if heightChange ~= 0 then
		module:SetHeight(module:GetHeight() - heightChange)
		heightChange = 0
	end
end)

-- Handing in a quest from a collapsed section: show it before the game starts its closing animation.
hooksecurefunc("GetQuestReward", function()
	local questID = GetQuestID()
	if questID and questID ~= 0 then
		handingInUntil[questID] = GetTime() + MAX_ANIMATION_SECONDS
		ns.RefreshTracker()
	end
end)

-- The game can also reset the height on its own, between layouts.
hooksecurefunc(QuestObjectiveTracker, "UpdateHeight", function(module)
	if heightChange ~= 0 then
		module:SetHeight(module:GetHeight() + heightChange)
	end
end)

-- In a party the game already shows everyone's progress here, so only the missing text is added.
hooksecurefunc(QuestObjectiveTracker, "OnBlockHeaderEnter", function(_, block)
	if not IsQuestBlock(block) or not C_QuestLog.IsComplete(block.id) then
		return
	end
	if not IsInGroup() then
		GameTooltip:ClearAllPoints()
		GameTooltip:SetPoint("TOPRIGHT", block, "TOPLEFT", 0, 0)
		GameTooltip:SetOwner(block, "ANCHOR_PRESERVE")
		GameTooltip:SetText(C_QuestLog.GetTitleForQuestID(block.id))
	end
	ns.AddReadyText(GameTooltip, block.id)
	GameTooltip:Show()
end)
