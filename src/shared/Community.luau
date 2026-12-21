--!strict
--[[
	Community: the Coin boost everyone gets from the game's likes, favorites and
	group members.

	CommunityService (server) puts the three counts on Workspace. Clients can read
	them to show the boost. A client that changes its own copy fools only itself.
	The numbers are in Config.Community.
]]

local Workspace = game:GetService("Workspace")

local Config = require(script.Parent.Config)

local Community = {}

export type Counts = { [string]: number }
export type Kind = { Key: string, Name: string }

-- What is counted. Key is the name in the counts file too.
Community.Kinds = {
	{ Key = "Likes", Name = "Likes" },
	{ Key = "Favorites", Name = "Favorites" },
	{ Key = "Members", Name = "Group members" },
} :: { Kind }

local BIGGEST = 1e12

function Community.attribute(key: string): string
	return "Community" .. key
end

-- A count that is safe to use, or nil if `value` isn't one.
function Community.clean(value: unknown): number?
	if typeof(value) ~= "number" or value ~= value or value < 0 then
		return nil
	end
	return math.floor(math.min(value, BIGGEST))
end

function Community.count(key: string): number
	return Community.clean(Workspace:GetAttribute(Community.attribute(key))) or 0
end

-- How many steps a count has reached, and the counts where the last one was
-- reached and the next one will be.
function Community.steps(count: number): (number, number, number)
	local size = Config.Community.FirstStep
	local from, total = 0, 0
	while count >= size * Config.Community.StepsPerSize do
		local upTo = size * Config.Community.StepsPerSize
		total += (upTo - from) / size
		from = upTo
		size *= 10
	end
	local extra = math.floor((count - from) / size)
	return total + extra, from + extra * size, from + (extra + 1) * size
end

-- What refined ore is worth with these counts: 1 = no boost.
function Community.multiplierFor(counts: Counts): number
	local total = 0
	for _, kind in Community.Kinds do
		total += (Community.steps(counts[kind.Key] or 0))
	end
	return 1 + total * Config.Community.PerStep
end

function Community.counts(): Counts
	local counts: Counts = {}
	for _, kind in Community.Kinds do
		counts[kind.Key] = Community.count(kind.Key)
	end
	return counts
end

-- The boost right now.
function Community.multiplier(): number
	return Community.multiplierFor(Community.counts())
end

-- 1.2 -> "1.20x". Shows more digits when the steps are smaller than 0.01.
function Community.format(multiplier: number): string
	local text = string.format("%.4f", multiplier):gsub("0?0$", "")
	return text .. "x"
end

function Community.changed(callback: () -> ())
	for _, kind in Community.Kinds do
		Workspace:GetAttributeChangedSignal(Community.attribute(kind.Key)):Connect(callback)
	end
end

return Community
