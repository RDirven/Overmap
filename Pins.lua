-- Marker providers. Each one adds { x, y, atlas|file, size, title, desc, r, g, b } entries.
-- Every API is checked first, so missing ones (WoW Forever vs Retail) are simply skipped.

local _, ns = ...
local try, XY = ns.try, ns.XY

local function add(out, x, y, d)
	d.x, d.y = x, y
	out[#out + 1] = d
end

ns.providers = {}
local P = ns.providers

-- Quests: ! to pick up (Retail), ? to turn in, a gold marker for ones in progress
local QUEST_START = "Interface\\GossipFrame\\AvailableQuestIcon"
local QUEST_DONE = "Interface\\GossipFrame\\ActiveQuestIcon"
P[#P + 1] = { key = "showQuests", fn = function(mapID, out)
	if not (C_QuestLog and C_QuestLog.GetQuestsOnMap) then return end
	ns.debugQuests = 0
	for _, q in ipairs(try(C_QuestLog.GetQuestsOnMap, mapID) or {}) do
		local x, y = q.x, q.y
		if x and y and not ns.issecret(x) and not ns.issecret(y) then
			local id = q.questID
			local title = C_QuestLog.GetTitleForQuestID and try(C_QuestLog.GetTitleForQuestID, id)
			local done
			if C_QuestLog.IsComplete then done = try(C_QuestLog.IsComplete, id)
			elseif IsQuestComplete then done = try(IsQuestComplete, id) end
			if q.isQuestStart then
				add(out, x, y, { file = QUEST_START, size = 20, title = title, desc = "New quest", level = 4, keep = true })
			elseif done then
				add(out, x, y, { file = QUEST_DONE, size = 20, title = title, desc = "Ready to turn in", level = 4, keep = true })
			else
				-- gold dot with a dark ring, big enough to see on a busy map
				add(out, x, y, { file = ns.DOT, size = 18, r = 0, g = 0, b = 0, level = 3, keep = true })
				add(out, x, y, { file = ns.DOT, size = 13, r = 1, g = 0.82, b = 0, title = title, desc = "In progress", level = 3, keep = true })
			end
			ns.debugQuests = ns.debugQuests + 1
		end
	end
end }

local function OK(x, y) return x and y and not ns.issecret(x) and not ns.issecret(y) end

-- Quests to pick up, as the world map shows them (Retail): the yellow !
P[#P + 1] = { key = "showQuests", fn = function(mapID, out)
	if not (C_QuestLine and C_QuestLine.GetAvailableQuestLines) then return end
	-- the game fills this in for a map only after it is asked once
	if C_QuestLine.RequestQuestLinesForMap then try(C_QuestLine.RequestQuestLinesForMap, mapID) end
	local seen = {}
	for _, q in ipairs(try(C_QuestLine.GetAvailableQuestLines, mapID) or {}) do
		if OK(q.x, q.y) and not q.isHidden and q.questID and not seen[q.questID] then
			seen[q.questID] = true
			local onQuest = C_QuestLog.IsOnQuest and try(C_QuestLog.IsOnQuest, q.questID)
			if not onQuest then
				add(out, q.x, q.y, {
					atlas = q.isCampaign and "Quest-Campaign-Available" or (q.isDaily and "QuestDaily" or nil),
					file = QUEST_START, size = 20, title = q.questName,
					desc = q.questLineName and ("New quest  (" .. q.questLineName .. ")") or "New quest",
					level = 4, keep = true,
				})
				ns.debugQuests = (ns.debugQuests or 0) + 1
			end
		end
	end
end }

-- World quests and bonus objectives (Retail)
P[#P + 1] = { key = "showQuests", fn = function(mapID, out)
	if not C_TaskQuest then return end
	local get = C_TaskQuest.GetQuestsOnMap or C_TaskQuest.GetQuestsForPlayerByMapID
	if not get then return end
	for _, q in ipairs(try(get, mapID) or {}) do
		local id = q.questID or q.questId
		if id and OK(q.x, q.y) and (q.mapID == nil or q.mapID == mapID) then
			local title = C_TaskQuest.GetQuestInfoByQuestID and try(C_TaskQuest.GetQuestInfoByQuestID, id)
			local isWorld = C_QuestLog.IsWorldQuest and try(C_QuestLog.IsWorldQuest, id)
			add(out, q.x, q.y, {
				atlas = isWorld and "worldquest-icon" or "Bonus-Objective-Star",
				file = ns.DOT, r = 0.4, g = 0.8, b = 1,
				size = 18, title = title, desc = isWorld and "World quest" or "Bonus objective",
				level = 3,
			})
			ns.debugQuests = (ns.debugQuests or 0) + 1
		end
	end
end }

-- Rares, treasures, events (vignettes): great for farming
P[#P + 1] = { key = "showVignettes", fn = function(mapID, out)
	if not (C_VignetteInfo and C_VignetteInfo.GetVignettes) then return end
	for _, guid in ipairs(try(C_VignetteInfo.GetVignettes) or {}) do
		local info = try(C_VignetteInfo.GetVignetteInfo, guid)
		if info and (info.onMinimap or info.onWorldMap) then
			local x, y = XY(try(C_VignetteInfo.GetVignettePosition, guid, mapID))
			if x then
				add(out, x, y, { atlas = info.atlasName, file = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1", size = 20, title = info.name, level = 5 })
			end
		end
	end
end }

-- Points of interest (towns, events, portals...)
P[#P + 1] = { key = "showPOIs", fn = function(mapID, out)
	if not (C_AreaPoiInfo and C_AreaPoiInfo.GetAreaPOIForMap) then return end
	for _, id in ipairs(try(C_AreaPoiInfo.GetAreaPOIForMap, mapID) or {}) do
		local info = try(C_AreaPoiInfo.GetAreaPOIInfo, mapID, id)
		if info then
			local x, y = XY(info.position)
			if x then
				local d = { atlas = info.atlasName, size = 18, title = info.name, desc = info.description, level = 2 }
				if not info.atlasName and info.textureIndex and GetPOITextureCoords then
					local l, r, t, b = GetPOITextureCoords(info.textureIndex)
					if l then
						d.file = "Interface\\Minimap\\POIIcons"
						d.coords = { l, r, t, b }
					end
				end
				if d.atlas or d.file then add(out, x, y, d) end
			end
		end
	end
end }

-- Flight masters (only your faction's and neutral ones)
P[#P + 1] = { key = "showTaxi", fn = function(mapID, out)
	if not (C_TaxiMap and C_TaxiMap.GetTaxiNodesForMap) then return end
	local mine = UnitFactionGroup("player")
	local myFaction = (mine == "Horde" and 1) or (mine == "Alliance" and 2) or nil
	for _, n in ipairs(try(C_TaxiMap.GetTaxiNodesForMap, mapID) or {}) do
		local f = n.faction
		if f == nil or f == 0 or f == myFaction then
			local x, y = XY(n.position)
			if x then
				add(out, x, y, { atlas = n.atlasName, file = "Interface\\Minimap\\Tracking\\FlightMaster", size = 16, title = n.name, level = 2 })
			end
		end
	end
end }

-- Your corpse
P[#P + 1] = { key = "showCorpse", fn = function(mapID, out)
	if not (C_DeathInfo and C_DeathInfo.GetCorpseMapPosition) then return end
	if not UnitIsDeadOrGhost("player") then return end
	local x, y = XY(try(C_DeathInfo.GetCorpseMapPosition, mapID))
	if x then
		add(out, x, y, { file = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull", size = 20, title = "Your corpse", level = 6 })
	end
end }

-- Map pin you placed (Retail: Ctrl-click on the world map)
P[#P + 1] = { key = "showWaypoint", fn = function(mapID, out)
	if not (C_Map.HasUserWaypoint and C_Map.GetUserWaypoint) then return end
	if not try(C_Map.HasUserWaypoint) then return end
	local p = try(C_Map.GetUserWaypoint)
	if p and p.uiMapID == mapID then
		local x, y = XY(p.position)
		if x then
			add(out, x, y, { atlas = "Waypoint-MapPin-Untracked", file = ns.DOT, r = 1, g = 0.9, b = 0.2, size = 20, title = "Map pin", level = 6 })
		end
	end
end }

-- Waypoint set with /way x y (or /om way)
P[#P + 1] = { key = "showWay", fn = function(mapID, out)
	local w = OvermapDB.way
	if w and w.m == mapID then
		add(out, w.x, w.y, {
			atlas = "Waypoint-MapPin-Tracked", file = ns.DOT, r = 0.3, g = 0.9, b = 1,
			size = 22, level = 8,
			title = w.label or "Waypoint",
			desc = ("%.1f, %.1f  -  /way clear removes it"):format(w.x * 100, w.y * 100),
		})
	end
end }

-- GatherMate2: your saved herb, ore, fishing and treasure nodes
local gmCache = { mapID = nil, time = 0, list = {} }
local function GatherMateNodes(mapID)
	local GM = LibStub and LibStub("AceAddon-3.0", true)
	GM = GM and GM:GetAddon("GatherMate2", true)
	if not (GM and GM.GetNodesForZone and GM.DecodeLoc and GM.nodeTextures) then return {} end
	local now = GetTime()
	if gmCache.mapID == mapID and now - gmCache.time < 10 then return gmCache.list end

	local list = {}
	local show = GM.db and GM.db.profile and GM.db.profile.show
	for nodeType, textures in pairs(GM.nodeTextures) do
		if not (show and show[nodeType] == "never") then
			local ok, iter, state, start = pcall(GM.GetNodesForZone, GM, mapID, nodeType)
			if ok and type(iter) == "function" then
				for coord, nodeID in iter, state, start do
					local x, y = GM:DecodeLoc(coord)
					if x and y and x > 0 and y > 0 then
						local name = GM.GetNameForNode and try(GM.GetNameForNode, GM, nodeType, nodeID)
						list[#list + 1] = {
							x = x, y = y, file = textures[nodeID] or ns.DOT,
							size = 14, level = 2, title = name, desc = nodeType, node = true,
						}
					end
				end
			end
		end
	end
	gmCache.mapID, gmCache.time, gmCache.list = mapID, now, list
	return list
end

P[#P + 1] = { key = "showGatherMate", fn = function(mapID, out, db)
	-- the cached tables are reused, so pins that did not change keep their icon
	local own = db and db.showNodes and ns.NearOwnNode
	for _, d in ipairs(GatherMateNodes(mapID)) do
		-- Overmap's own node memory already shows this spot (and dims it after gathering)
		if not (own and own(mapID, d.x, d.y)) then out[#out + 1] = d end
	end
end }

-- Your own farm marks (/om mark)
local ICON_NAMES = { "Star", "Circle", "Diamond", "Triangle", "Moon", "Square", "Cross", "Skull" }
P[#P + 1] = { key = "showMarks", fn = function(mapID, out, db)
	local marks = OvermapDB.marks[mapID] or {}
	-- with a route, marks get their number and the next one is bigger
	local route = db and db.showRoute and #marks >= 2
	local nxt = route and (ns.routeNext and ns.routeNext[mapID] or 1)
	for i, m in ipairs(marks) do
		local isNext = route and i == nxt
		add(out, m.x, m.y, {
			file = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_" .. (m.icon or 1),
			size = isNext and 24 or 16, level = 5, mini = true,
			tag = route and (isNext and ("|cff66ccff" .. i .. "  next|r") or tostring(i)) or nil,
			title = m.label or ("Farm mark (" .. (ICON_NAMES[m.icon or 1] or "") .. ")"),
			desc = ("%s%.1f, %.1f  -  /om unmark removes the nearest"):format(
				route and ("Route stop " .. i .. (isNext and ", next" or "") .. ". ") or "", m.x * 100, m.y * 100),
		})
	end
end }

-- Party and raid members, coloured by class (updated often)
function ns.CollectGroup(mapID, out)
	local raid = IsInRaid()
	local prefix = raid and "raid" or "party"
	local count = raid and GetNumGroupMembers() or GetNumSubgroupMembers()
	for i = 1, count do
		local unit = prefix .. i
		if UnitExists(unit) and not UnitIsUnit(unit, "player") then
			local x, y = ns.UnitPos(mapID, unit)
			if x then
				local _, class = UnitClass(unit)
				local c = class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[class]
				add(out, x, y, {
					file = ns.DOT, size = 10, level = 7,
					r = c and c.r or 0.4, g = c and c.g or 0.7, b = c and c.b or 1,
					title = UnitName(unit),
				})
			end
		end
	end
end
