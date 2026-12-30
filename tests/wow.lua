-- A small stand-in for the game: just enough frames and API to run the game's own quest list
-- code (extracted from the client) with the addon on top of it, and to work out where things land.
local W = { quests = {}, party = {}, time = 100, timers = {}, combat = false, gamepad = false, watches = {} }
local UI = os.getenv("WOW_UI") .. "/Interface/AddOns/"
local noop = function() end

local Region = {}
local function New(kind, parent, name)
	local f = setmetatable({ _kind = kind, _pts = {}, _shown = true, _children = {}, _scripts = {}, _level = 1, _w = 0, _h = 0 }, { __index = Region })
	f._parent = parent
	if parent then table.insert(parent._children, f); f._level = parent._level + 1 end
	if name then _G[name] = f end
	return f
end
W.New = New
function Region:SetPoint(p, a, b, c, d)
	local rel, rp, x, y
	if type(a) == "table" then rel = a; if type(b) == "string" then rp, x, y = b, c, d else rp, x, y = p, b, c end
	elseif type(a) == "string" then rel, rp, x, y = _G[a], b, c, d
	else rel, rp, x, y = self._parent, p, a, b end
	for i, e in ipairs(self._pts) do if e[1] == p then table.remove(self._pts, i) break end end
	assert(rel ~= self, "anchored to itself")
	table.insert(self._pts, { p, rel, rp, x or 0, y or 0 })
end
function Region:GetPoint(i) local e = self._pts[i or 1]; if e then return e[1], e[2], e[3], e[4], e[5] end end
function Region:ClearAllPoints() self._pts = {} end
function Region:SetAllPoints() self._pts = {}; self:SetPoint("TOPLEFT"); self:SetPoint("BOTTOMRIGHT") end
local depth = 0
local function Edge(f, p) if p:find("TOP") then return f:Top() elseif p:find("BOTTOM") then return f:Top() - f:GetHeight() end return f:Top() - f:GetHeight() / 2 end
function Region:Top()
	depth = depth + 1; assert(depth < 150, "anchor loop")
	local r
	for _, e in ipairs(self._pts) do if e[1]:find("TOP") then r = Edge(e[2], e[3]) + e[5] end end
	if not r then for _, e in ipairs(self._pts) do
		if e[1]:find("BOTTOM") then r = Edge(e[2], e[3]) + e[5] + self:GetHeight()
		elseif not r and (e[1] == "LEFT" or e[1] == "RIGHT" or e[1] == "CENTER") then r = Edge(e[2], e[3]) + e[5] + self:GetHeight() / 2 end end end
	depth = depth - 1
	return r or 0
end
function Region:Bottom() return self:Top() - self:GetHeight() end
function Region:GetWidth() return self._kind == "FontString" and 200 or self._w end
function Region:GetStringWidth() return #(self._text or "") * 6 end
function Region:GetStringHeight() return self:GetHeight() end
function Region:GetHeight()
	if self._kind == "FontString" then return math.max(1, math.ceil(self:GetStringWidth() / 200)) * 14 end
	return self._h
end
function Region:GetSize() return self:GetWidth(), self:GetHeight() end
function Region:SetHeight(h) assert(h >= 0, "negative height"); self._h = h end
function Region:SetWidth(w) self._w = w end
function Region:SetSize(w, h) self._w, self._h = w, h end
function Region:Show() self._shown = true end
function Region:Hide() self._shown = false end
function Region:SetShown(s) self._shown = not not s end
function Region:IsShown() return self._shown end
function Region:IsVisible() return self._shown and (not self._parent or self._parent:IsVisible()) end
function Region:SetText(t) self._text = t and tostring(t) end
function Region:SetFormattedText(f, ...) self._text = f:format(...) end
function Region:GetText() return self._text end
function Region:SetParent(p)
	if self._parent then for i, c in ipairs(self._parent._children) do if c == self then table.remove(self._parent._children, i) break end end end
	self._parent = p; if p then table.insert(p._children, self) end
end
function Region:GetParent() return self._parent end
function Region:GetChildren() local o = {}; for _, c in ipairs(self._children) do if c._kind ~= "FontString" and c._kind ~= "Texture" then o[#o + 1] = c end end return unpack(o) end
function Region:GetRegions() local o = {}; for _, c in ipairs(self._children) do if c._kind == "FontString" or c._kind == "Texture" then o[#o + 1] = c end end return unpack(o) end
function Region:GetFrameLevel() return self._level end
function Region:SetFrameLevel(l) self._level = l end
function Region:GetScale() return 1 end
function Region:CreateTexture() return New("Texture", self) end
function Region:CreateFontString() return New("FontString", self) end
function Region:SetScript(n, f) self._scripts[n] = f; if n == "OnUpdate" then W.ticking = W.ticking or {}; W.ticking[self] = true end end
function Region:GetScript(n) return self._scripts[n] end
function Region:HookScript(n, f) local o = self._scripts[n]; self._scripts[n] = function(...) if o then o(...) end; f(...) end end
function Region:Run(n, ...) if self._scripts[n] then self._scripts[n](self, ...) end end
function Region:RegisterEvent(e) W.listeners = W.listeners or {}; W.listeners[e] = W.listeners[e] or {}; W.listeners[e][self] = true end
for _, n in ipairs({ "SetTextColor", "SetDrawLayer", "SetMaxLines", "SetJustifyH", "SetTexture", "SetColorTexture", "SetGradient", "SetAtlas", "SetTexCoord", "SetDesaturated", "Restart", "RegisterForClicks", "SetPingWorldMap", "SetStyle", "SetSelected", "UpdateButtonStyle", "SetFontObject", "SetVertexColor", "UnregisterEvent" }) do Region[n] = noop end
function Region:SetAlpha(a) self._alpha = a end
function Region:GetAlpha() return self._alpha or 1 end
function Region:EnableMouse(on) self._mouse = on end
function Region:IsMouseEnabled() return self._mouse ~= false end
function Region:IsMouseOver() return W.mouseOver == self end
function Region:IsObjectType(t) return self._kind == t end
function Region:SetAttribute(k, v) self._attributes = self._attributes or {}; self._attributes[k] = v end
function Region:GetAttribute(k) return self._attributes and self._attributes[k] end
IsMouselooking = function() return W.mouselook end
Menu = { GetManager = function() return { IsAnyMenuOpen = function() return W.menuOpen or false end } end }
function Region:SetQuestID(id) self.questID = id end

-- Lua extras the client provides
wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
table.wipe = wipe
tContains = function(t, v) for _, x in ipairs(t) do if x == v then return true end end return false end
tDeleteItem = function(t, v) for i = #t, 1, -1 do if t[i] == v then table.remove(t, i) end end end
max, min = math.max, math.min
Clamp = function(v, a, b) return math.max(a, math.min(b, v)) end
RoundToNearestMultiple = function(v, m) return math.floor(v / m + 0.5) * m end
assertsafe = assert
securecallfunction = function(f, ...) return f(...) end
Mixin = function(o, ...) for _, m in ipairs({ ... }) do for k, v in pairs(m) do o[k] = v end end return o end
CreateFromMixins = function(...) return Mixin({}, ...) end
GenerateClosure = function(f, ...) local a = { ... }; return function(...) local b = { unpack(a) }; for _, v in ipairs({ ... }) do b[#b + 1] = v end return f(unpack(b)) end end
EnumUtil = { MakeEnum = function(...) local e = {}; for i, n in ipairs({ ... }) do e[n] = i end return e end }
hooksecurefunc = function(t, n, f)
	if type(t) == "string" then t, n, f = _G, t, n end
	local o = assert(t[n], "nothing to hook: " .. tostring(n))
	t[n] = function(...) local r = { o(...) }; f(...); return unpack(r) end
end
function Region:Play() self.playing = true end
function Region:Stop() if self.playing then self.playing = false; self:Run("OnStop") end end
GetQuestID = function() return W.rewardQuest end; GetQuestReward = function() end
GetTime = function() return W.time end
C_Timer = { After = function(_, f) table.insert(W.timers, f) end, NewTicker = function(_, f) W.ticker = f end }
CreateFrame = function(kind, name, parent) return New(kind, parent, name) end
CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a, GetRGB = function() return r, g, b end } end
SlashCmdList = {}
UIParent = New("Frame")
InCombatLockdown = function() return W.combat end
InputUtil = { IsGamepadUIEnabled = function() return W.gamepad end, IsMKBUIEnabled = function() return not W.gamepad end, RegisterForInterfaceTransitions = noop, RegisterGamepadSetup = noop, RegisterGamepadInit = noop, RegisterGamepadUninit = noop }
GetNumSubgroupMembers = function() return #W.party end
IsInGroup = function() return #W.party > 0 end
UnitName = function(u) local m = W.party[tonumber(u:match("%d+"))]; return m and m.name end

local function Q(id) for _, q in ipairs(W.quests) do if q.id == id then return q end end end
W.Q = Q
local function complete(q) for _, o in ipairs(q.objectives or {}) do if not o[2] then return false end end return true end
local function Entries() local o, zone = {}, nil
	for _, q in ipairs(W.quests) do
		if q.zone ~= zone then zone = q.zone; o[#o + 1] = { isHeader = true, title = zone, questID = 0, questLogIndex = #o + 1, isCollapsed = W.collapsed == zone } end
		o[#o + 1] = { title = q.title, questID = q.id, questLogIndex = #o + 1, difficultyLevel = q.level or 20, isHeader = false, isAutoComplete = q.auto }
	end return o end
local function Watched() local o = {}; for _, q in ipairs(W.quests) do if not q.untracked then o[#o + 1] = q.id end end return o end
W.watchCalls = 0
function W.Send(event, ...) for f in pairs((W.listeners or {})[event] or {}) do f:Run("OnEvent", event, ...) end end
UnitOnTaxi = function() return W.taxi end
CopyTable = function(t) local o = {}; for k, v in pairs(t) do o[k] = v end return o end
-- W.zone is the map the player is on (nil: unknown); a quest's "at" is the map with its spot
W.maps = { [1] = { name = "Kingdoms", mapType = 2 }, [10] = { name = "Duskwood", mapType = 3, parentMapID = 1 }, [11] = { name = "Alterac", mapType = 3, parentMapID = 1 }, [12] = { name = "Old Crypt", mapType = 5, parentMapID = 10 } }
C_Map = { GetBestMapForUnit = function() return W.zone end, GetMapInfo = function(id) return W.maps[id] end }
GetRealZoneText = function() return "" end
strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end
C_QuestLog = setmetatable({
	GetQuestsOnMap = function(map) local o = {}; for _, q in ipairs(W.quests) do if q.at and (q.at == map or q.edge == map or (W.maps[q.at].parentMapID == map)) then o[#o + 1] = { questID = q.id, mapID = q.at } end end return o end,
	GetDistanceSqToQuest = function(id) if Q(id).at then return 100, true end end,
	IsUnitOnQuest = function(u, id) local m = W.party[tonumber(u:match("%d+"))]; return m ~= nil and tContains(m.quests, id) end,
	IsOnQuest = function(id) return Q(id) ~= nil end,
	IsComplete = function(id) local q = Q(id); return q ~= nil and complete(q) end,
	GetNumQuestLogEntries = function() local e = Entries(); return #e, #W.quests end,
	GetInfo = function(i) return Entries()[i] end,
	GetLogIndexForQuestID = function(id) for i, e in ipairs(Entries()) do if e.questID == id then return i end end end,
	GetQuestObjectives = function(id) local o = {}; for i, x in ipairs(Q(id).objectives or {}) do local a, b = x[1]:match("^(%d+)/(%d+)"); o[i] = { text = x[1], finished = x[2] or false, numFulfilled = tonumber(a), numRequired = tonumber(b) } end return o end,
	GetTitleForQuestID = function(id) local q = Q(id); return q and q.title end,
	GetNumQuestWatches = function() return #Watched() end,
	GetQuestIDForQuestWatchIndex = function(i) return Watched()[i] end,
	GetQuestWatchType = function(id) local q = Q(id); if q and not q.untracked then return 1 end end,
	AddQuestWatch = function(id) W.watchCalls = W.watchCalls + 1; assert(not W.combat); Q(id).untracked = nil; W.Send("QUEST_WATCH_LIST_CHANGED", id, true) end,
	RemoveQuestWatch = function(id) W.watchCalls = W.watchCalls + 1; assert(not W.combat); Q(id).untracked = true; if W.arrow == id then W.arrow = nil end; W.Send("QUEST_WATCH_LIST_CHANGED", id, false) end, GetRequiredMoney = function() return 0 end,
}, { __index = function() return noop end })
local byIndex = function(i) local e = Entries()[i]; return e and Q(e.questID) end
GetNumQuestLeaderBoards = function(i) local q = byIndex(i); return q and #(q.objectives or {}) or 0 end
GetQuestLogLeaderBoard = function(n, i) local o = byIndex(i).objectives[n]; return o[1], "monster", o[2] end
GetQuestLogCompletionText = function(i) return byIndex(i).text end
QuestCache = { Get = function(_, id) local q = Q(id); return { title = q.title, requiredMoney = 0, isAutoComplete = q.auto, GetID = function() return id end, IsComplete = function() return complete(q) end,
	GetQuestLogIndex = function() return C_QuestLog.GetLogIndexForQuestID(id) end, IsCalling = noop, IsDisabledForSession = noop, GetQuestClassification = noop, overridesSortOrder = false } end }

GameTooltip = New("GameTooltip"); GameTooltip.lines = {}
function GameTooltip:SetOwner(o) self.owner = o; self.lines = {} end
function GameTooltip:GetOwner() return self.owner end
function GameTooltip:SetText(t) self.lines = { t } end
function GameTooltip:AddLine(t) table.insert(self.lines, t) end
function GameTooltip:SetQuestPartyProgress(id) table.insert(self.lines, "<party progress " .. id .. ">") end

-- Any other global the game's files mention while loading becomes a harmless blank.
local Blank
Blank = setmetatable({}, { __index = function() return Blank end, __call = function() return Blank end, __concat = function() return "" end })
W.Blank = Blank

local function Pool(kind, template)
	local p = { active = {}, free = {} }
	function p:Acquire() local f = table.remove(self.free); local new = not f
		if new then f = W.Build(template, self.parent) end
		self.active[#self.active + 1] = f; return f, new end
	function p:Release(f) for i, x in ipairs(self.active) do if x == f then table.remove(self.active, i) break end end f:Hide(); f:ClearAllPoints(); self.free[#self.free + 1] = f end
	function p:ReleaseAll() while self.active[1] do self:Release(self.active[1]) end end
	function p:EnumerateActive() local i = 0; return function() i = i + 1; return self.active[i] end end
	return p
end
W.Pool = Pool
CreateFramePool = function(kind, parent, template) local p = Pool(kind, template); p.parent = parent; return p end
CreateFramePoolCollection = function() local c = { pools = {} }
	function c:GetOrCreatePool(kind, parent, template) c.pools[template] = c.pools[template] or Pool(kind, template); return c.pools[template] end
	function c:Release(f) c.pools[f.template]:Release(f) end
	return c end
C_XMLUtil = { GetTemplateInfo = function() return { type = "Frame" } end }

function W.Load(path)
	local env = setmetatable({}, { __index = function(_, k) local v = rawget(_G, k); if v == nil then return Blank end return v end, __newindex = _G })
	local f = assert(loadfile(UI .. path)); setfenv(f, env); f()
end

-- Builds the pieces that the game describes in XML.
function W.Build(template, parent)
	if template == "ObjectiveTrackerPOIButtonTemplate" then local b = New("Button", parent); b:SetSize(20, 20); b.AddAnim = New("Anim"); b:SetScript("OnEnter", noop); return b end
	if template == "ObjectiveTrackerQuestPOIBlockTemplate" then
		local b = New("Frame", parent); Mixin(b, ObjectiveTrackerAnimBlockMixin, ObjectiveTrackerQuestPOIBlockMixin)
		b:SetWidth(240); b.HeaderText = New("FontString", b); b.HeaderText:SetPoint("TOPLEFT"); b.HeaderButton = New("Button", b)
		b.AddAnim, b.TurnInAnim, b.RemoveAnim = New("Anim"), New("Anim"), New("Anim"); b.template = template; return b end
	if template == "QuestObjectiveLineTemplate" then
		local l = New("Frame", parent); Mixin(l, QuestObjectiveLineMixin); l.Text, l.Dash, l.Icon, l.Glow, l.CheckGlow = New("FontString", l), New("FontString", l), New("Texture", l), New("Texture", l), New("Texture", l)
		l.GlowAnim, l.CheckAnim, l.FadeOutAnim, l.FadeInAnim = New("Anim"), New("Anim"), New("Anim"), New("Anim"); return l end
	if template == "QuestObjectiveItemButtonTemplate" then local b = New("Button", parent); b:SetSize(26, 26); b.SetUp = function(s, i) s:SetAttribute("questID", C_QuestLog.GetInfo(i).questID) end; b:SetScript("OnEnter", noop); return b end
	error("unknown template " .. tostring(template))
end

function W.Fire(event, ...)
	for f in pairs((W.listeners or {})[event] or {}) do f:Run("OnEvent", event, ...) end
	local t = W.timers; W.timers = {}; for _, f in ipairs(t) do f() end
end

function W.LoadTracker()
	QuestUtilsOverrides = { GetQuestTagText = noop, GetQuestTitlePrefix = function(i) return "[" .. i.difficultyLevel .. "] " end }
	QuestUtil = { QuestShowsItemByIndex = function(i) local q = byIndex(i); return q and q.item end, CanCreateQuestGroup = noop, CanRemoveQuestWatch = function() return true end, IsQuestTagIconHidden = function() return true end }
	AutoQuestPopupTrackerMixin = { AddAutoQuestObjectives = noop }
	SetQuestTitleLevelAndDifficultyColor = function(id, t) return "[20] " .. t end
	GetCVarBool = function(n) return n == "questPOI" or n == "showQuestObjectivesInLog" end
	IsInInstance = function() return false, "none" end; GetMoney = function() return 0 end; IsQuestSequenced = noop
	QuestMapFrame_GetFocusedQuestID = noop; C_SuperTrack = { GetSuperTrackedQuestID = function() return W.arrow end, IsSuperTrackingAnything = function() return W.arrow ~= nil end, SetSuperTrackedQuestID = function(id) W.arrow = id end }; ManageFramePositions = noop
	QUEST_WATCH_QUEST_READY = "Ready for turn-in"; WAYPOINT_OBJECTIVE_FORMAT_OPTIONAL = "%s"
	GetQuestLogSpecialItemInfo = noop; PlaySound = noop; SOUNDKIT = Blank; C_GameRules = { IsGameRuleActive = noop }; Enum = setmetatable({ UIMapType = { Zone = 3 } }, { __index = function() return Blank end })
	DirtiableMixin = { SetDirtyMethod = function(s, f) s.dm = f end, MarkDirty = function(s) s.isD = true end }; ManagedFrameMixin = { OnShow = noop }
	EventRegistry = { RegisterCallback = noop, TriggerEvent = noop, RegisterFrameEventAndCallback = noop }; CVarCallbackRegistry = { RegisterCallback = noop, GetCVarValueBool = noop }
	EventUtil = { ContinueAfterAllEvents = noop }
	local D = "Blizzard_ObjectiveTracker/Blizzard_"
	for _, n in ipairs({ "ObjectiveTrackerManager", "ObjectiveTrackerShared", "ObjectiveTrackerBlock", "ObjectiveTrackerModule", "ObjectiveTrackerContainer", "ObjectiveTrackerAnimTemplates", "ObjectiveTrackerQuestPOIBlock", "QuestObjectiveTracker", "ObjectiveTracker" }) do W.Load(D .. n .. ".lua") end
	-- gamepad navigation calls, recorded
	W.jumps = {}
	SMART_NAV_INPUT_DIRECTION = { UP = "UP", DOWN = "DOWN", LEFT = "LEFT", RIGHT = "RIGHT" }
	SmartNavigation_AddJumpNavigationOverride = function(b, d, t) W.jumps[b] = W.jumps[b] or {}; W.jumps[b][d] = t end
	SmartNavigation_ClearJumpNavigationOverrides = function(b) W.jumps[b] = nil end
	SmartNavigation_AddIgnoreInputNavigationOverride = function(b, d) SmartNavigation_AddJumpNavigationOverride(b, d, true) end
	SmartNavigation_MarkFrameIgnored = noop; SmartNavigation_ClearIgnoreStatus = noop
	SmartNavigation = { GetCurrentButton = function() return W.selected end, SelectButton = function(_, b) W.selected = b; b:Run("OnEnter") end, SetTargetButtonForFrame = function(s, _, b) s:SelectButton(b) end }

	local c = New("Frame", UIParent, "ObjectiveTrackerFrame"); Mixin(c, ObjectiveTrackerContainerMixin, ObjectiveTrackerFrameMixin)
	c.modules, c.topPaddingProviders, c.topModulePadding, c.bottomModulePadding, c.moduleSpacing = {}, {}, 0, 10, 10
	c.gamepadFooter = Blank
	c:SetSize(260, 2000); c.Header = New("Frame", c); c.NineSlice = New("Frame", c); c.IsInDefaultPosition = noop
	local m = New("Frame", c, "QuestObjectiveTracker"); Mixin(m, QuestObjectiveTrackerMixin)
	m.Header = New("Frame", m); m.Header:SetHeight(26); m.Header:SetPoint("TOPLEFT"); m.Header.Text = New("FontString", m.Header); m.Header.PlayAddAnimation = noop; m.Header.SetCollapsed = noop
	m.ContentsFrame = New("Frame", m); m.ContentsFrame:SetPoint("TOP", m.Header, "BOTTOM"); m.headerText = "Quests"
	m.isModule, m.uiOrder = true, 1; ObjectiveTrackerModuleMixin.OnLoad(m)
	ObjectiveTrackerManager.containers[c] = true; ObjectiveTrackerManager.moduleToContainerMap[m] = c; c:AddModule(m)
	return c, m
end
return W
