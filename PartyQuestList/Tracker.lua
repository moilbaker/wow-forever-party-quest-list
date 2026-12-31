-- The on-screen quest list: sorts the game's own quest blocks into sections and shrinks finished
-- quests to one line. Each section can be collapsed. Which quests are down to one
-- line is up to Fold.lua. The blocks stay the game's, so level colours, quest item buttons and other addons'
-- buttons (such as Spoken's play button) keep working and move along with them.

local _, ns = ...

local SHARED, ALONE, READY = 1, 2, 3
local SAVED_KEYS = { [SHARED] = "shared", [ALONE] = "alone", [READY] = "ready" }

local BLOCK_GAP = 10
local ROW_GAP = 6				-- between quests that are down to one line
local LIST_TITLE_HEIGHT = 38	-- the room the game leaves for its "All Objectives" title
local TOP_GAP = 8
local SECTION_HEIGHT = 19
local SECTION_GAP = 8
local MIN_BLOCK_HEIGHT = 16
local NAMES_HEIGHT = 16
local COMPLETION_ANIMATION_SECONDS = 4
local BUTTON_CHECK_SECONDS = 0.5	-- how often to look for buttons from other addons
local MAX_ANIMATION_SECONDS = 4

local sectionFrames = {}
local decorations = ns.WeakTable()	-- block -> our artwork on it
local hiddenLines = ns.WeakTable()	-- objective lines we have hidden
local dimmed = ns.WeakTable()		-- item buttons and the like that we have made invisible
local lastSection = {}				-- questID -> the section it was last shown in
local completedAt = {}				-- questID -> when we first saw it complete
local busySince = {}				-- quest ID -> when an animation on it was first seen
local handingInUntil = {}			-- quest ID -> when to stop expecting its closing animation
local checkQueued = false
local heightChange = 0				-- how much taller or shorter we made the module

local titleShift = 0				-- how far the list moved up into the room of hidden titles

-- The section titles and quest blocks on show, from top to bottom. Read by Gamepad.lua.
ns.trackerOrder = {}

-- COLLAPSING --------------------------------------------------------------------------------------

-- Which sections are collapsed, kept between sessions by the SavedVariables line in the .toc.
local function CollapsedSections()
	PartyQuestListDB = PartyQuestListDB or {}
	PartyQuestListDB.collapsed = PartyQuestListDB.collapsed or {}
	return PartyQuestListDB.collapsed
end

-- With one line for each quest, "Ready to hand in" starts out collapsed to its title and count. That
-- choice is kept apart from the one for the full list.
local function SavedKey(index)
	return index == READY and ns.IsFoldingOn() and "readyShort" or SAVED_KEYS[index]
end

local function IsCollapsed(index)
	local key = SavedKey(index)
	local saved = CollapsedSections()[key]
	if saved == nil then
		return key == "readyShort"
	end
	return saved
end

local function ToggleSection(index)
	CollapsedSections()[SavedKey(index)] = not IsCollapsed(index)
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
			progress = frame:CreateFontString(nil, "ARTWORK", "ObjectiveTrackerLineFont"),
			wash = ns.CreateWash(block, 0.16, 0.51, 0.78),
			glow = ns.CreateWash(block, 1, 0.82, 0),
		}
		deco.namesBadge:SetPoint("BOTTOMLEFT", 0, 0)
		deco.names:SetPoint("LEFT", deco.namesBadge, "RIGHT", 5, 0)
		deco.names:SetPoint("RIGHT")
		deco.names:SetJustifyH("LEFT")
		deco.names:SetMaxLines(1)
		deco.names:SetTextColor(ns.BLUE.r, ns.BLUE.g, ns.BLUE.b)
		deco.progress:SetTextColor(0.8, 0.8, 0.8)
		deco.wash:SetPoint("TOPLEFT", 0, 4)
		deco.wash:SetPoint("BOTTOMRIGHT", 0, -4)
		deco.glow:SetPoint("TOPLEFT", 0, 4)
		deco.glow:SetPoint("BOTTOMRIGHT", 0, -4)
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

-- Makes a frame invisible and unclickable, or undoes that. It stays "shown", because the game and
-- other addons look at that to decide where to put things.
local function SetDimmed(frame, dim)
	if dim then
		dimmed[frame] = dimmed[frame] or { alpha = frame:GetAlpha(), mouse = frame:IsMouseEnabled() }
		frame:SetAlpha(0)
		frame:EnableMouse(false)
	elseif dimmed[frame] then
		frame:SetAlpha(dimmed[frame].alpha)
		frame:EnableMouse(dimmed[frame].mouse)
		dimmed[frame] = nil
	end
end

-- The game hands these frames out again for other quests, so give them back as they were.
hooksecurefunc(ObjectiveTrackerManager, "ReleaseFrame", function(_, frame)
	SetDimmed(frame, false)
end)

-- The quest item button and other extras of a block. Most don't belong to the block, so they
-- wouldn't disappear along with it.
local function DimExtras(block, dim)
	for region, isManaged in pairs(block.addedRegions or {}) do
		if isManaged then
			SetDimmed(region, dim)
		end
	end
end

-- Buttons that other addons put on the block, such as Spoken's play button.
local function ForeignButtons(block)
	local buttons = {}
	for _, child in ipairs({ block:GetChildren() }) do
		if child:IsObjectType("Button") and child ~= block.HeaderButton and child ~= block.poiButton then
			table.insert(buttons, child)
		end
	end
	return buttons
end

local function CountShown(buttons)
	local count = 0
	for _, button in ipairs(buttons) do
		if button:IsShown() then
			count = count + 1
		end
	end
	return count
end

-- Puts "8/10" at the end of a quest's line. Returns the height that the line needs.
local function PlaceProgress(block, progress, text)
	local right, height = 2, 0
	if text and not ns.IsGamepad() then
		-- The mouse can reach the buttons at any time, so they stay, and the text goes beside them.
		-- Spoken puts its play button under the item button.
		if block.ItemButton then
			right, height = 30, 26
		end
		if CountShown(ForeignButtons(block)) > 0 then
			right, height = math.max(right, 20), block.ItemButton and 42 or height
		end
	end
	progress:SetText(text or "")
	progress:ClearAllPoints()
	progress:SetPoint("TOPRIGHT", -right, 0)
	-- A long title needs the room itself.
	progress:SetShown(text ~= nil and text ~= ""
		and block.HeaderText:GetStringWidth() + progress:GetStringWidth() + right + 6 <= block:GetWidth())
	return height
end

-- With oneLine, only the title and how far along the quest is.
local function DressBlock(block, section, oneLine)
	local questID = block.id
	local deco = GetDecoration(block)
	local finished = section == READY
	-- Where to hand in a finished quest is worth knowing while the controller is on it.
	local compact = oneLine
		or (finished and questID ~= ns.GetHighlightedQuest() and CanCompact(questID))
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
	-- With a controller, the buttons of a quest appear once it is selected.
	local dim = oneLine and ns.IsGamepad()
	DimExtras(block, dim)
	local buttons = ForeignButtons(block)
	for _, button in ipairs(buttons) do
		SetDimmed(button, dim)
	end
	deco.buttonsSeen = CountShown(buttons)
	height = math.max(height, PlaceProgress(block, deco.progress, oneLine and ns.ProgressText(questID) or nil))
	deco.glow:SetShown(ns.IsFoldingOn() and ns.IsFlashing(questID))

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
	local showNames = shared and not finished and not oneLine and ns.PartySize() > 1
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

-- TITLES ------------------------------------------------------------------------------------------

-- Whether the quests are the first part of the list, right under the "All Objectives" title.
local function IsFirstModule()
	for _, module in ipairs(ObjectiveTrackerFrame.modules) do
		if module == QuestObjectiveTracker then
			return true
		elseif module:GetContentsHeight() > 0 then
			return false
		end
	end
	return false
end

-- Hides the game's "All Objectives" and "Quests" titles, and returns how much room that frees up.
-- They stay when the list was collapsed with them, as they are the way to open it again.
local function UpdateTitles()
	local module, container = QuestObjectiveTracker, ObjectiveTrackerFrame
	local hide = ns.IsFoldingOn() and module.firstBlock ~= nil and module:IsShown()
		and not module:IsCollapsed() and not container:IsCollapsed()
	local hideMain = hide and IsFirstModule()
	module.Header:SetShown(not hide)
	if hideMain then
		container.Header:Hide()
	elseif container:ShouldShowHeader() then
		container.Header:Show()
	end
	return (hide and module.Header:GetHeight() or 0) + (hideMain and LIST_TITLE_HEIGHT or 0)
end

-- ARRANGING ---------------------------------------------------------------------------------------

-- Arranges everything below the "Quests" title. Every block hangs directly off the module rather
-- than off the block above it, so changing the order can never make two blocks anchor in a loop.
local function Arrange()
	local module = QuestObjectiveTracker
	for _, frame in pairs(sectionFrames) do
		frame:Hide()
	end
	wipe(ns.trackerOrder)
	titleShift = UpdateTitles()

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
	local y = TOP_GAP - titleShift	-- where the next thing goes
	local bottom = y				-- where the last thing ended

	local function Place(target, height, gap)
		target:ClearAllPoints()
		target:SetPoint("TOP", contents, "TOP", 0, -y)
		target:SetPoint("LEFT", contents, "LEFT", target.offsetX or module.blockOffsetX, 0)
		if not target.fixedWidth then
			target:SetPoint("RIGHT", contents, "RIGHT")
		end
		bottom = y + height
		y = bottom + (gap or BLOCK_GAP)
	end

	for _, popup in ipairs(popups) do
		Place(popup, popup.height)
		table.insert(ns.trackerOrder, popup)
	end

	-- Alone and with nothing finished there is only one group, which needs no title, unless it is
	-- collapsed: then the title is the only way to open it again. The game's own titles are hidden
	-- when every quest has one line, so then ours always show.
	local showTitles = ns.IsFoldingOn() or #sections[SHARED] > 0 or #sections[READY] > 0 or IsCollapsed(ALONE)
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
			local oneLine = ns.IsOneLine(questBlock.id)
			-- An animation is never cut short, whether by hiding the quest or by hiding its lines.
			local busy = (collapsed or oneLine) and MustStayVisible(questBlock)
			if busy then
				CheckAgainSoon()
				oneLine = false
			end
			-- The game shows each block again whenever it redraws, so this is set every time.
			local shown = busy or not collapsed
			questBlock:SetShown(shown)
			if shown then
				Place(questBlock, DressBlock(questBlock, index, oneLine), oneLine and ROW_GAP or BLOCK_GAP)
				table.insert(ns.trackerOrder, questBlock)
			else
				DimExtras(questBlock, true)
			end
		end
	end

	-- Whatever sits below the quests in the list is anchored to this frame's bottom edge.
	local total = math.max(module.headerHeight + bottom, 1)
	heightChange = total - module.contentsHeight
	module:SetHeight(total + module.bottomSpacing)
end

function ns.RefreshTracker()
	Arrange()
	ns.UpdateGamepadNavigation()
end

hooksecurefunc(QuestObjectiveTracker, "EndLayout", Arrange)

-- Other addons can add or remove a button without a redraw of the list. Spoken does so once its voice
-- packs have loaded, some time after logging in, and its button would then cover the count.
C_Timer.NewTicker(BUTTON_CHECK_SECONDS, function()
	if not ns.IsFoldingOn() or not QuestObjectiveTracker:IsVisible() then
		return
	end
	for _, block in ipairs(ns.trackerOrder) do
		local deco = decorations[block]
		if deco and deco.buttonsSeen ~= CountShown(ForeignButtons(block)) then
			ns.RefreshTracker()
			return
		end
	end
end)

-- The game brings its main title back on every update, and another part of the list may have come in
-- above the quests. This is the last step of the game's update. The update itself can't be hooked,
-- as the game keeps its own reference to it.
hooksecurefunc(ObjectiveTrackerFrame, "UpdateHeaderPosition", function()
	if UpdateTitles() ~= titleShift then
		Arrange()
	end
end)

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
	if not IsQuestBlock(block) then
		return
	end
	local complete = C_QuestLog.IsComplete(block.id)
	if not complete and (IsInGroup() or not ns.IsOneLine(block.id)) then
		return
	end
	if not IsInGroup() then
		GameTooltip:ClearAllPoints()
		GameTooltip:SetPoint("TOPRIGHT", block, "TOPLEFT", 0, 0)
		GameTooltip:SetOwner(block, "ANCHOR_PRESERVE")
		GameTooltip:SetText(C_QuestLog.GetTitleForQuestID(block.id))
	end
	if not complete then
		for _, objective in ipairs(C_QuestLog.GetQuestObjectives(block.id) or {}) do
			local shade = objective.finished and 0.6 or 1
			GameTooltip:AddLine(objective.text, shade, shade, shade, true)
		end
	end
	ns.AddReadyText(GameTooltip, block.id)
	GameTooltip:Show()
end)
