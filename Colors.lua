-- SkillScribe: corrected recipe colour thresholds (orange/yellow/green/grey).
--
-- Wowhead's Forever data is wrong for some recipes: in Leatherworking and
-- Tailoring several turn yellow 5-15 points earlier in game than listed. Two
-- sources fix that here, applied after Plan.lua's guesses:
--   1. ns.COLOR_FIX below: thresholds confirmed in game (from LoreScribe data,
--      13 Dec 2026), so everyone gets them, LoreScribe or not.
--   2. If LoreScribe is installed, its recorded colours are read at login, so
--      every colour you have seen since keeps the plan right.
-- Each recipe row is r = { name, yellow, green, grey, ... }.
local _, ns = ...

-- [spellID] = { yellow, green, grey }; 0 = keep SkillScribe's value
ns.COLOR_FIX = {
	[16639] = { 230, 232, 235 }, -- Dense Grinding Stone
	[16641] = { 230, 232, 235 }, -- Dense Sharpening Stone
	[16640] = { 230, 232, 235 }, -- Dense Weightstone
	[3337] = { 100, 112, 0 }, -- Heavy Grinding Stone
	[2674] = { 0, 107, 115 }, -- Heavy Sharpening Stone
	[3117] = { 0, 107, 115 }, -- Heavy Weightstone
	[9920] = { 0, 180, 185 }, -- Solid Grinding Stone
	[10531] = { 215, 0, 0 }, -- Big Voodoo Mask
	[19063] = { 270, 0, 0 }, -- Chimeric Boots
	[3817] = { 90, 97, 0 }, -- Cured Medium Hide
	[19047] = { 0, 230, 235 }, -- Cured Rugged Hide
	[9195] = { 160, 0, 0 }, -- Dusky Leather Leggings
	[2159] = { 70, 0, 0 }, -- Fine Leather Cloak
	[19062] = { 265, 0, 0 }, -- Ironfeather Shoulders
	[2165] = { 90, 97, 0 }, -- Medium Armor Kit
	[20648] = { 0, 84, 0 }, -- Medium Leather
	[10507] = { 200, 0, 0 }, -- Nightscape Headband
	[10548] = { 225, 0, 0 }, -- Nightscape Pants
	[19058] = { 0, 235, 245 }, -- Rugged Armor Kit
	[19068] = { 270, 0, 0 }, -- Warbear Harness
	[19049] = { 255, 0, 0 }, -- Wicked Leather Gauntlets
	[10566] = { 240, 0, 0 }, -- Wild Leather Boots
	[10574] = { 245, 0, 0 }, -- Wild Leather Cloak
	[10572] = { 245, 0, 0 }, -- Wild Leather Leggings
	[1229737] = { 0, 3, 5 }, -- Basic Campfire
	[8760] = { 130, 135, 140 }, -- Azure Silk Hood
	[3859] = { 145, 0, 0 }, -- Azure Silk Vest
	[3839] = { 110, 115, 120 }, -- Bolt of Silk Cloth
	[2964] = { 70, 0, 0 }, -- Bolt of Woolen Cloth
	[3755] = { 30, 0, 0 }, -- Linen Bag
	[3813] = { 145, 0, 0 }, -- Small Silk Pack
	[25124] = { 31, 0, 0 }, -- Minor Wizard Oil
}

ns.ColorFixed = {} -- [r] = true when a threshold was corrected

local function ByID()
	local map = {}
	for _, recipes in pairs(ns.RECIPES or {}) do
		for id, r in pairs(recipes) do map[id] = r end
	end
	return map
end

local function Set(r, idx, v)
	if v and v > 0 and r[idx] ~= v then
		r[idx] = v
		ns.ColorFixed[r] = true
		ns.RecipeGuessed[r] = nil
		return true
	end
	return false
end

-- keep yellow <= green <= grey after a change
local function Tidy(r)
	if r[3] < r[2] then r[3] = r[2] end
	if r[4] < r[3] then r[4] = r[3] end
end

local function ApplyStatic()
	local map, n = ByID(), 0
	for id, t in pairs(ns.COLOR_FIX) do
		local r = map[id]
		if r then
			local changed = Set(r, 2, t[1])
			changed = Set(r, 3, t[2]) or changed
			changed = Set(r, 4, t[3]) or changed
			if changed then Tidy(r); n = n + 1 end
		end
	end
	return n
end
ApplyStatic()

-- From one recipe's recorded colour ranges d = { o = {min, max}, y = ..., g = ..., x = ... }
-- work out each threshold. LoreScribe sometimes records skill 0 (a window
-- read before the skill was known), so a range starting at 0 tells nothing
-- about where that colour starts.
local LOWER = { { "o" }, { "o", "y" }, { "o", "y", "g" } }
local UPPER = { { "y", "g", "x" }, { "g", "x" }, { "x" } }
local SELF = { "y", "g", "x" } -- the colour that starts at each threshold

function ns.ThresholdsFromRanges(d, cur)
	local out = {}
	-- The game shows recipes you can't use yet (skill below the learn level)
	-- as grey, so grey only counts once another colour was seen too.
	local seenColour = false
	for _, c in ipairs({ "o", "y", "g" }) do
		local rg = d[c]
		if rg and rg[2] and rg[2] > 0 then seenColour = true end
	end
	for i = 1, 3 do
		local lo, hi
		for _, c in ipairs(LOWER[i]) do
			local rg = d[c]
			if rg and rg[2] and rg[2] > 0 then lo = math.max(lo or 0, rg[2]) end
		end
		for _, c in ipairs(UPPER[i]) do
			local rg = d[c]
			if rg and rg[1] and rg[1] > 0 and (c ~= "x" or seenColour) then hi = math.min(hi or 1e9, rg[1]) end
		end
		local want = cur[i]
		local v
		if lo and hi and lo >= hi then
			v = nil -- contradictory (maybe changed between builds): leave it
		elseif hi and want > hi then
			v = hi -- seen this colour already at hi: the threshold is at most hi
		elseif want == 0 and d[SELF[i]] and d[SELF[i]][1] and d[SELF[i]][1] > 0 and d[SELF[i]][1] == hi then
			-- no value from Wowhead: use where this colour was first seen
			v = hi
		elseif lo and want <= lo then
			v = lo + 1 -- still the lower colour at lo: the threshold is above it
		end
		out[i] = v
	end
	return out
end

-- Merge every live build's ranges for each recipe (LoreScribe files data
-- per game build).
local function Merged(ldb)
	local all = {}
	for _, part in pairs(ldb.data or {}) do
		for id, rec in pairs(part.recipes or {}) do
			local d = rec.d
			if d then
				local m = all[id] or {}
				all[id] = m
				for c, rg in pairs(d) do
					local lo, hi = rg[1], rg[2]
					if lo and hi then
						local cur = m[c]
						if not cur then
							m[c] = { lo, hi }
						else
							-- ignore 0 starts when merging, they carry no information
							if lo > 0 and (cur[1] == 0 or lo < cur[1]) then cur[1] = lo end
							if hi > cur[2] then cur[2] = hi end
						end
					end
				end
			end
		end
	end
	return all
end

function ns.ApplyLoreColors()
	local ldb = _G.LoreScribeDB
	if type(ldb) ~= "table" then return 0 end
	local map, n = ByID(), 0
	for id, d in pairs(Merged(ldb)) do
		local r = map[id]
		if r then
			local t = ns.ThresholdsFromRanges(d, { r[2], r[3], r[4] })
			local changed = Set(r, 2, t[1])
			changed = Set(r, 3, t[2]) or changed
			changed = Set(r, 4, t[3]) or changed
			if changed then Tidy(r); n = n + 1 end
		end
	end
	return n
end
