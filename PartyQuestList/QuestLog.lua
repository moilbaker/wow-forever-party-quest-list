-- The quest log beside the map: ticks finished quests and shrinks them to one line, marks shared
-- quests, and counts shared quests on each zone title.

local _, ns = ...

local ROW_PADDING = 18	-- the space the game leaves around a title that has no objectives under it

local rowArt = ns.WeakTable()
local headerArt = ns.WeakTable()

local function GetRowArt(row)
	local art = rowArt[row]
	if not art then
		local frame = CreateFrame("Frame", nil, row)
		frame:SetAllPoints()
		art = {
			frame = frame,
			tick = ns.CreateIcon(frame, "tick", 22),
			badge = ns.CreateIcon(frame, "badge", 14),
			wash = ns.CreateWash(row, 0.16, 0.51, 0.78),
		}
		-- Centred on the game's round quest icon, which sits 6 across and 4 down and is 20 wide.
		art.tick:SetPoint("CENTER", row, "TOPLEFT", 16, -14)
		art.wash:SetPoint("TOPLEFT", 4, -2)
		art.wash:SetPoint("BOTTOMRIGHT", 0, 4)
		rowArt[row] = art
	end
	-- The icon is a sibling of the row, so stay well above it. Rows are reused at other levels.
	art.frame:SetFrameLevel(row:GetFrameLevel() + 20)
	return art
end

local function GetHeaderArt(header)
	local art = headerArt[header]
	if not art then
		local frame = CreateFrame("Frame", nil, header)
		frame:SetAllPoints()
		art = {
			frame = frame,
			badge = ns.CreateIcon(frame, "badge", 14),
			count = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal"),
		}
		art.count:SetPoint("RIGHT", -32, 0)
		art.count:SetTextColor(ns.BLUE.r, ns.BLUE.g, ns.BLUE.b)
		art.badge:SetPoint("RIGHT", art.count, "LEFT", -4, 0)
		headerArt[header] = art
	end
	return art
end

local function CountSharedUnder(headerIndex)
	local count = 0
	for i = headerIndex + 1, C_QuestLog.GetNumQuestLogEntries() do
		local info = C_QuestLog.GetInfo(i)
		if not info or info.isHeader then
			break
		end
		if not info.isHidden and ns.IsShared(info.questID) then
			count = count + 1
		end
	end
	return count
end

-- The game writes "[1] " before a title when one party member shares it, which is easy to confuse
-- with the level in the next brackets. The badge replaces it.
local function RemovePartyCount(row)
	local text = row.Text:GetText()
	if text and not (issecretvalue and issecretvalue(text)) then
		local rest = text:match("^%[[1-4]%] (%[.*)$")
		if rest then
			row.Text:SetText(rest)
		end
	end
end

local function MarkRows()
	for row in QuestScrollFrame.titleFramePool:EnumerateActive() do
		local art = GetRowArt(row)
		local shared = ns.IsShared(row.questID)
		RemovePartyCount(row)
		art.tick:SetShown(C_QuestLog.IsComplete(row.questID))
		art.badge:SetShown(shared)
		art.wash:SetShown(shared)
		if shared then
			ns.PlaceAfterText(art.badge, row.Text)
		end
	end
	for header in QuestScrollFrame.headerFramePool:EnumerateActive() do
		local art = GetHeaderArt(header)
		local count = header.questLogIndex and CountSharedUnder(header.questLogIndex) or 0
		art.frame:SetShown(count > 0)
		art.count:SetText(count)
	end
end

-- Shrinks finished quests and closes the gaps. Only runs straight after the game has laid the log
-- out, while every row is at the position and height the game gave it.
local function CompactRows()
	local saved = {}
	local totalSaved = 0
	for row in QuestScrollFrame.titleFramePool:EnumerateActive() do
		if C_QuestLog.IsComplete(row.questID) then
			local height = ROW_PADDING + row.Text:GetHeight()
			local saving = row:GetHeight() - height
			if saving > 0 then
				saved[row] = saving
				totalSaved = totalSaved + saving
				row:SetHeight(height)
			end
		end
	end
	if totalSaved == 0 then
		return
	end

	for line in QuestScrollFrame.objectiveFramePool:EnumerateActive() do
		if C_QuestLog.IsComplete(line.questID) then
			line:Hide()
		end
	end

	local contents = QuestScrollFrame.Contents
	local children = {}
	for _, child in ipairs({ contents:GetChildren() }) do
		if child.layoutIndex and child:IsShown() then
			table.insert(children, child)
		end
	end
	table.sort(children, function(a, b) return a.layoutIndex < b.layoutIndex end)

	local shift = 0
	for _, child in ipairs(children) do
		if shift > 0 then
			local point, relativeTo, relativePoint, x, y = child:GetPoint(1)
			if point then
				child:SetPoint(point, relativeTo, relativePoint, x, y + shift)
			end
		end
		shift = shift + (saved[child] or 0)
	end
	contents:SetHeight(contents:GetHeight() - totalSaved)
end

function ns.RefreshQuestLog()
	if QuestScrollFrame:IsVisible() then
		MarkRows()
	end
end

hooksecurefunc("QuestLogQuests_Update", function()
	MarkRows()
	CompactRows()
end)
