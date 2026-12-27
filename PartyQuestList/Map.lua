-- The world map: puts the party badge on the round quest icons ("..." and "?") of shared quests, and
-- says who shares a quest, and how far they are, when an icon is pointed at.

local _, ns = ...

local PIN_TEMPLATE = "QuestPinTemplate"
local BADGE_SIZE = 14

local pinArt = ns.WeakTable()

local function GetPinArt(pin)
	local art = pinArt[pin]
	if not art then
		-- A frame of our own, without mouse input, so the icon keeps its clicks.
		local frame = CreateFrame("Frame", nil, pin)
		frame:SetSize(BADGE_SIZE, BADGE_SIZE)
		frame:SetPoint("CENTER", pin, "CENTER", 9, 9)
		art = {
			frame = frame,
			person = ns.CreateIcon(frame, "badge", BADGE_SIZE),
			disc = ns.CreateIcon(frame, "badge-count", BADGE_SIZE),
			count = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall"),
		}
		art.person:SetPoint("CENTER")
		art.disc:SetPoint("CENTER")
		art.disc:SetDrawLayer("ARTWORK")
		art.count:SetPoint("CENTER", 0.5, 0)
		pinArt[pin] = art
	end
	-- Above the icon's own dots or question mark. Icons are reused at other levels.
	art.frame:SetFrameLevel(pin:GetFrameLevel() + 2)
	return art
end

-- Icons are reused for other quests, so every icon on the map is set each time.
local function MarkPins()
	for pin in WorldMapFrame:EnumeratePinsByTemplate(PIN_TEMPLATE) do
		local sharers = #ns.GetSharers(pin:GetQuestID())
		if sharers > 0 or pinArt[pin] then
			local art = GetPinArt(pin)
			art.frame:SetShown(sharers > 0)
			art.person:SetShown(sharers == 1)
			art.disc:SetShown(sharers > 1)
			art.count:SetText(sharers > 1 and sharers or "")
		end
	end
end

function ns.RefreshMap()
	if WorldMapFrame:IsVisible() then
		MarkPins()
	end
end

-- The game redraws all of its quest icons in one go. Follow the part of the map that does it.
for provider in pairs(WorldMapFrame.dataProviders) do
	if provider.GetPinTemplate == QuestDataProviderMixin.GetPinTemplate then
		hooksecurefunc(provider, "RefreshAllData", MarkPins)
	end
end

-- Sent when an icon is pointed at with the mouse or the controller, and again each time the game
-- rewrites the tooltip while it stays open.
EventRegistry:RegisterCallback("MapCanvas.QuestPin.OnEnter", function(_, pin, questID)
	if GameTooltip:GetOwner() == pin and ns.IsShared(questID) then
		ns.AddSharersText(GameTooltip, questID)
		GameTooltip:Show()
	end
end, ns)
