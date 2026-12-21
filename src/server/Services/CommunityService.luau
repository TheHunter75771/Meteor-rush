--!strict
--[[
	CommunityService: likes, favorites and group members make everyone's refined
	ore worth more (see Shared/Community for the sums).

	Roblox doesn't let a game read its own likes. A GitHub workflow asks Roblox
	twice an hour and saves the counts in a small file, and this reads that file.
	If it can't be read, the last counts stay until it can.

	It also writes the counts on the board in the village square.
]]

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Community = require(ReplicatedStorage.Shared.Community)
local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)
local RefineryService = require(script.Parent.RefineryService)
local WorldParts = require(script.Parent.Parent.World.WorldParts)

local CommunityService = {}

type Row = { count: TextLabel, boost: TextLabel, fill: Frame, nextStep: TextLabel }
type Screen = { total: TextLabel, rows: { [string]: Row } }

local FONT = Enum.Font.FredokaOne
local TEXT = Color3.fromRGB(255, 246, 226)
local QUIET = Color3.fromRGB(206, 190, 168)
local GOLD = Color3.fromRGB(255, 208, 80)
local HEADER = Color3.fromRGB(206, 84, 110)
local BAR = Color3.fromRGB(24, 18, 18)
local ROW_COLORS: { [string]: Color3 } = {
	Likes = Color3.fromRGB(96, 206, 120),
	Favorites = Color3.fromRGB(255, 196, 70),
	Members = Color3.fromRGB(104, 176, 255),
}

local screens: { Screen } = {}
local loaded = false -- true once this server has real counts

-- 12345 -> "12,345"
local function commas(n: number): string
	local text = string.format("%.0f", n)
	while true do
		local longer, changed = text:gsub("^(%d+)(%d%d%d)", "%1,%2")
		text = longer
		if changed == 0 then
			return text
		end
	end
end

-- The board ------------------------------------------------------------------------

local function box(parent: Instance, name: string, position: UDim2, size: UDim2, color: Color3): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.Position = position
	frame.Size = size
	frame.BackgroundColor3 = color
	frame.BorderSizePixel = 0
	frame.Parent = parent
	return frame
end

local function buildScreen(panel: BasePart, face: Enum.NormalId): Screen
	local gui = WorldParts.surfaceScreen(panel, "Community" .. face.Name, face)
	gui.LightInfluence = 0.2
	gui.MaxDistance = 110
	local at = UDim2.fromScale
	local header = box(gui, "Header", at(0, 0), at(1, 0.15), HEADER)
	WorldParts.screenText(header, "Title", "COMMUNITY BOOST", at(0.05, 0.15), at(0.9, 0.7), TEXT, FONT)
	local total = WorldParts.screenText(gui, "Total", "", at(0.05, 0.17), at(0.9, 0.15), GOLD, FONT)

	local rows: { [string]: Row } = {}
	for i, kind in Community.Kinds do
		local y = 0.345 + (i - 1) * 0.215
		local color = ROW_COLORS[kind.Key] or TEXT
		local function text(name: string, words: string, x: number, width: number, tint: Color3): TextLabel
			local label = WorldParts.screenText(gui, name, words, at(x, y), at(width, 0.095), tint, FONT)
			label.TextXAlignment = Enum.TextXAlignment.Left
			return label
		end
		text("Name", kind.Name, 0.05, 0.4, color)
		local count = text("Count", "0", 0.46, 0.28, TEXT)
		count.TextXAlignment = Enum.TextXAlignment.Right
		local boost = text("Boost", "", 0.76, 0.19, GOLD)
		boost.TextXAlignment = Enum.TextXAlignment.Right
		local bar = box(gui, "Bar", at(0.05, y + 0.105), at(0.9, 0.075), BAR)
		local fill = box(bar, "Fill", at(0, 0), at(0, 1), color:Lerp(Color3.new(), 0.35))
		local nextStep = WorldParts.screenText(bar, "Next", "", at(0.02, 0.08), at(0.96, 0.84), QUIET, FONT)
		rows[kind.Key] = { count = count, boost = boost, fill = fill, nextStep = nextStep }
	end
	return { total = total, rows = rows }
end

local function draw()
	local multiplier = Community.multiplier()
	for _, screen in screens do
		screen.total.Text = `{Community.format(multiplier)} Coins for everyone`
		for _, kind in Community.Kinds do
			local count = Community.count(kind.Key)
			local reached, from, goal = Community.steps(count)
			local row = screen.rows[kind.Key]
			row.count.Text = commas(count)
			row.boost.Text = "+" .. Community.format(reached * Config.Community.PerStep)
			row.fill.Size = UDim2.fromScale((count - from) / (goal - from), 1)
			row.nextStep.Text = `Next step at {commas(goal)}`
		end
	end
end

-- The counts -----------------------------------------------------------------------

local function apply(counts: Community.Counts)
	local before = Community.multiplier()
	for _, kind in Community.Kinds do
		Workspace:SetAttribute(Community.attribute(kind.Key), counts[kind.Key] or 0)
	end
	draw()
	local now = Community.multiplier()
	if now ~= before then
		-- Shows the new pay on refinery screens and in the shops.
		for _, player in Players:GetPlayers() do
			if DataService.getData(player) then
				DataService.sync(player)
				RefineryService.refresh(player)
			end
		end
	end
	if loaded and now > before then
		Remotes.get().Notify:FireAllClients(`Community boost is now {Community.format(now)} Coins!`, "good")
	end
	loaded = true
end

-- Reads the file. Returns false if that didn't work. A count that is missing or
-- broken keeps its last value.
local function readCounts(): boolean
	local ok, result = pcall(function(): any
		return HttpService:JSONDecode(HttpService:GetAsync(Config.Community.Url, true))
	end)
	if not ok or typeof(result) ~= "table" then
		warn(`[Community] Could not read the likes: {result}`)
		return false
	end
	-- Counts of another game would be wrong, for example right after the id was changed.
	if result.UniverseId ~= Config.Community.UniverseId then
		warn("[Community] The counts are for another game. They update within the hour.")
		return false
	end
	local counts = Community.counts()
	for _, kind in Community.Kinds do
		counts[kind.Key] = Community.clean(result[kind.Key]) or counts[kind.Key]
	end
	apply(counts)
	return true
end

function CommunityService.init()
	for _, panel in CollectionService:GetTagged("CommunityPanel") do
		if panel:IsA("BasePart") then
			for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
				table.insert(screens, buildScreen(panel, face))
			end
		end
	end
	draw()

	if RunService:IsStudio() then
		if Config.Community.UniverseId == 0 and game.GameId ~= 0 then
			print(`[Community] Put this in Config.Community: UniverseId = {game.GameId}`)
		end
		apply(Config.Community.StudioCounts)
		return
	end
	if Config.Community.UniverseId == 0 then
		return
	end
	task.spawn(function()
		while true do
			task.wait(if readCounts() then Config.Community.CheckEvery else Config.Community.RetryAfter)
		end
	end)
end

return CommunityService
