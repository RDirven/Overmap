-- Farming: Overmap's own node memory (works without GatherMate2), dimming of
-- nodes you gathered a moment ago, a farm counter and a route between your
-- farm marks.

local _, ns = ...
local try = ns.try
local floor, max, min, abs = math.floor, math.max, math.min, math.abs

local function DB() return ns.db end

---------------------------------------------------------------------------
-- What did you just gather?
---------------------------------------------------------------------------

local function SpellName(id)
	if C_Spell and C_Spell.GetSpellName then return try(C_Spell.GetSpellName, id) end
	if GetSpellInfo then return (try(GetSpellInfo, id)) end
end

-- the gathering casts, by name so every rank and every language works
local KINDS
local function GatherKind(spellID)
	if not KINDS then
		KINDS = { ["Herb Gathering"] = "herb", ["Mining"] = "mine" }
		local herb, mine = SpellName(2366), SpellName(2575)
		if herb then KINDS[herb] = "herb" end
		if mine then KINDS[mine] = "mine" end
	end
	if not spellID or ns.issecret(spellID) then return end
	local name = SpellName(spellID)
	if not name or ns.issecret(name) then return end
	if KINDS[name] then return KINDS[name] end
	-- Retail has a gathering cast per expansion, with names like these
	local l = name:lower()
	if l:find("herb") then return "herb" end
	if l:find("mining") then return "mine" end
end

local KIND_NAME = { herb = "Herb", mine = "Ore" }

local ICONS = {
	herb = "Interface\\Icons\\INV_Misc_Flower_02",
	mine = "Interface\\Icons\\INV_Ore_Copper_01",
}
local KIND_TEXT = { herb = "Herb", mine = "Ore" }
local ICON_CROP = { 0.08, 0.92, 0.08, 0.92 }

---------------------------------------------------------------------------
-- Node memory: OvermapDB.nodes[mapID] = { { x, y, name, kind, n, last }, ... }
---------------------------------------------------------------------------

local function Nodes(mapID, create)
	OvermapDB.nodes = OvermapDB.nodes or {}
	local list = OvermapDB.nodes[mapID]
	if not list and create then
		list = {}
		OvermapDB.nodes[mapID] = list
	end
	return list
end

-- how close (in map units) counts as the same spot: about 15 yards
local function MergeRadius(mapID)
	local size = ns.MapYards and ns.MapYards(mapID)
	if size then return 15 / max(size[1], size[2]) end
	return 0.004
end

function ns.NearOwnNode(mapID, x, y)
	local list = Nodes(mapID)
	if not list then return false end
	local r = MergeRadius(mapID) * 1.5
	for _, n in ipairs(list) do
		if abs(n.x - x) < r and abs(n.y - y) < r then return true end
	end
	return false
end

local session -- the farm counter

local function Remember(mapID, x, y, name, kind)
	local list = Nodes(mapID, true)
	local r = MergeRadius(mapID)
	local now = time()
	for _, n in ipairs(list) do
		if n.name == name and (n.x - x) ^ 2 + (n.y - y) ^ 2 < r * r then
			-- the same node again: you stand a bit elsewhere each time, so average
			local w = min(n.n, 5)
			n.x = floor((n.x * w + x) / (w + 1) * 100000 + 0.5) / 100000
			n.y = floor((n.y * w + y) / (w + 1) * 100000 + 0.5) / 100000
			n.n, n.last = n.n + 1, now
			return
		end
	end
	list[#list + 1] = {
		x = floor(x * 100000 + 0.5) / 100000, y = floor(y * 100000 + 0.5) / 100000,
		name = name, kind = kind, n = 1, last = now,
	}
end

local function Count(name)
	local now = time()
	-- a long break starts a new farm session
	if not session or now - session.lastAt > 30 * 60 then
		session = { start = now, lastAt = now, total = 0, names = {} }
	end
	session.total = session.total + 1
	session.lastAt = now
	session.names[name] = (session.names[name] or 0) + 1
	ns:UpdateFarm()
end

local pending = {}
local ev = CreateFrame("Frame")
ev:RegisterEvent("UNIT_SPELLCAST_SENT")
ev:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("LOOT_OPENED")

-- Retail often gives no target name for a node: then the name comes from
-- the loot (the herb or ore you got), or "Herb" / "Ore" if there is none
local waiting
local function Store(w, name)
	Remember(w.mapID, w.x, w.y, name, w.kind)
	Count(name)
	if ns.CollectSlow then ns:CollectSlow() end
end

ev:SetScript("OnEvent", function(_, event, unit, a, b, c)
	if event == "LOOT_OPENED" then
		local w = waiting
		if not w then return end
		waiting = nil
		local name = GetNumLootItems and GetNumLootItems() > 0 and select(2, GetLootSlotInfo(1))
		if type(name) ~= "string" or name == "" or ns.issecret(name) then name = KIND_NAME[w.kind] end
		Store(w, name)
		return
	end
	if event == "PLAYER_LOGIN" then
		if C_Timer and C_Timer.NewTicker then
			C_Timer.NewTicker(0.5, function() ns:RouteTick() end)
			C_Timer.NewTicker(1, function() ns:UpdateFarm() end)
		end
		ns:UpdateFarm()
		return
	end
	if unit ~= "player" then return end
	if event == "UNIT_SPELLCAST_SENT" then
		-- unit, target name, cast id, spell id
		local target, castID, spellID = a, b, c
		local kind = GatherKind(spellID)
		if kind then
			local ok = type(target) == "string" and target ~= "" and not ns.issecret(target)
			if castID and ns.issecret(castID) then castID = nil end
			pending[castID or 0] = { name = ok and target or nil, kind = kind }
		end
	else
		-- unit, cast id, spell id
		local castID = a
		if castID and ns.issecret(castID) then castID = nil end
		local p = pending[castID or 0] or (next(pending) and GatherKind(b) and select(2, next(pending)))
		pending[castID or 0] = nil
		if not p then return end
		wipe(pending)
		local mapID = C_Map and try(C_Map.GetBestMapForUnit, "player")
		if not mapID or ns.issecret(mapID) then return end
		local x, y = ns.UnitPos(mapID, "player")
		if not x then return end
		local w = { mapID = mapID, x = x, y = y, kind = p.kind }
		if p.name then Store(w, p.name) return end
		waiting = w
		C_Timer.After(3, function() -- no loot window came: still remember it
			if waiting == w then waiting = nil; Store(w, KIND_NAME[w.kind]) end
		end)
	end
end)

local function Ago(sec)
	if sec < 90 then return "just now" end
	if sec < 3600 then return floor(sec / 60 + 0.5) .. " min ago" end
	if sec < 86400 then return floor(sec / 3600 + 0.5) .. " h ago" end
	return floor(sec / 86400 + 0.5) .. " days ago"
end

ns.providers[#ns.providers + 1] = { key = "showNodes", fn = function(mapID, out, db)
	local list = Nodes(mapID)
	if not list then return end
	local now = time()
	local fade = (db.nodeFade or 5) * 60
	for _, n in ipairs(list) do
		local since = now - (n.last or 0)
		local fresh = fade > 0 and since < fade
		out[#out + 1] = {
			x = n.x, y = n.y, file = ICONS[n.kind] or ns.DOT, coords = ICON_CROP,
			size = 14, level = 2, node = true, mini = true,
			alpha = fresh and 0.3 or 1,
			title = n.name,
			desc = ("%s, gathered %d time%s, last %s%s"):format(KIND_TEXT[n.kind] or "Node", n.n,
				n.n == 1 and "" or "s", Ago(since), fresh and "  (not back yet)" or ""),
		}
	end
end }

function ns:ClearNodes()
	local mapID = C_Map and try(C_Map.GetBestMapForUnit, "player")
	if mapID and OvermapDB.nodes then OvermapDB.nodes[mapID] = nil end
	ns.Print("your saved nodes on this map are removed")
	ns:CollectSlow()
end

---------------------------------------------------------------------------
-- Route: your farm marks in the order you placed them, as a dotted loop
---------------------------------------------------------------------------

local routeCache = {}
function ns.RouteDots(mapID)
	local marks = OvermapDB.marks and OvermapDB.marks[mapID]
	if not marks or #marks < 2 then return nil end
	local key = #marks
	for _, m in ipairs(marks) do key = key .. ":" .. m.x .. "," .. m.y end
	local c = routeCache[mapID]
	if c and c.key == key then return c.dots end

	local size = ns.MapYards and ns.MapYards(mapID)
	local step = size and 15 / max(size[1], size[2]) or 0.004 -- a dot every ~15 yards
	local dots = {}
	local count = #marks
	local last = (count >= 3) and count or count - 1 -- 3 or more marks make a loop
	for i = 1, last do
		local a, b = marks[i], marks[i % count + 1]
		local dx, dy = b.x - a.x, b.y - a.y
		local len = math.sqrt(dx * dx + dy * dy)
		local steps = floor(len / step)
		for s = 1, steps - 1 do
			local t = s / steps
			dots[#dots + 1] = { a.x + dx * t, a.y + dy * t }
		end
	end
	routeCache[mapID] = { key = key, dots = dots }
	return dots
end

-- which mark is next: the one after the last mark you walked past
ns.routeNext = {}
function ns:RouteTick()
	local db = DB()
	if not (db and db.showRoute and db.showMarks) then return end
	local mapID = C_Map and try(C_Map.GetBestMapForUnit, "player")
	if not mapID or ns.issecret(mapID) then return end
	local marks = OvermapDB.marks and OvermapDB.marks[mapID]
	if not marks or #marks < 2 then return end
	local x, y = ns.UnitPos(mapID, "player")
	if not x then return end
	local size = ns.MapYards and ns.MapYards(mapID)
	local r = size and 20 / max(size[1], size[2]) or 0.006
	for i, m in ipairs(marks) do
		if (m.x - x) ^ 2 + (m.y - y) ^ 2 < r * r then
			local nxt = i % #marks + 1
			if ns.routeNext[mapID] ~= nxt then
				ns.routeNext[mapID] = nxt
				ns:CollectSlow()
			end
			return
		end
	end
end

---------------------------------------------------------------------------
-- Farm counter window
---------------------------------------------------------------------------

local farm
local function CreateFarm()
	farm = CreateFrame("Frame", "OvermapFarm", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
	farm:SetSize(190, 60)
	farm:SetFrameStrata("MEDIUM")
	farm:SetClampedToScreen(true)
	farm:SetMovable(true)
	farm:EnableMouse(true)
	farm:RegisterForDrag("LeftButton")
	if farm.SetBackdrop then
		farm:SetBackdrop({
			bgFile = "Interface\\Buttons\\WHITE8X8",
			edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
			edgeSize = 12, insets = { left = 3, right = 3, top = 3, bottom = 3 },
		})
		farm:SetBackdropColor(0, 0, 0, 0.55)
		farm:SetBackdropBorderColor(0.6, 0.6, 0.6, 0.8)
	end
	farm.title = farm:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	farm.title:SetPoint("TOPLEFT", 8, -7)
	farm.time = farm:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	farm.time:SetPoint("TOPRIGHT", -8, -7)
	farm.body = farm:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	farm.body:SetPoint("TOPLEFT", 8, -22)
	farm.body:SetJustifyH("LEFT")
	farm.body:SetSpacing(2)

	farm:SetScript("OnDragStart", function(self) self:StartMoving() end)
	farm:SetScript("OnDragStop", function(self)
		self:StopMovingOrSizing()
		local p, _, rp, x, y = self:GetPoint()
		DB().farmPos = { p, rp, x, y }
	end)
	farm:SetScript("OnMouseUp", function(_, button)
		if button == "RightButton" then
			session = nil
			ns:UpdateFarm()
			ns.Print("farm counter reset")
		end
	end)
	farm:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText("Farm counter", 1, 1, 1)
		GameTooltip:AddLine("Nodes you gathered this session. Drag to move, right-click to reset. A break of 30 minutes starts a new session.", nil, nil, nil, true)
		GameTooltip:Show()
	end)
	farm:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function Clock(sec)
	local h, m, s = floor(sec / 3600), floor(sec / 60) % 60, sec % 60
	if h > 0 then return ("%d:%02d:%02d"):format(h, m, s) end
	return ("%d:%02d"):format(m, s)
end

function ns:UpdateFarm()
	local db = DB()
	if not db then return end
	local show = db.showFarm and session ~= nil and session.total > 0
	if not show then
		if farm then farm:Hide() end
		return
	end
	if not farm then CreateFarm() end
	if not farm.placed then
		farm.placed = true
		farm:ClearAllPoints()
		local p = db.farmPos
		if p then farm:SetPoint(p[1], UIParent, p[2], p[3], p[4])
		else farm:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -240, -260) end
	end
	local now = time()
	local secs = max(now - session.start, 1)
	farm.title:SetText("Farm")
	farm.time:SetText(Clock(secs))

	local perHour = (secs >= 60) and floor(session.total / secs * 3600 + 0.5) or nil
	local lines = { ("%d node%s%s"):format(session.total, session.total == 1 and "" or "s",
		perHour and ("  |cffaaaaaa(%d per hour)|r"):format(perHour) or "") }
	local sorted = {}
	for name, n in pairs(session.names) do sorted[#sorted + 1] = { name, n } end
	table.sort(sorted, function(a, b) return a[2] > b[2] end)
	for i = 1, min(#sorted, 5) do
		lines[#lines + 1] = ("|cffffd100%dx|r %s"):format(sorted[i][2], sorted[i][1])
	end
	farm.body:SetText(table.concat(lines, "\n"))
	farm:SetHeight(30 + #lines * 14)
	farm:SetWidth(max(190, farm.body:GetStringWidth() + 20))
	farm:Show()
end

function ns:ResetFarm()
	session = nil
	ns:UpdateFarm()
	ns.Print("farm counter reset")
end
