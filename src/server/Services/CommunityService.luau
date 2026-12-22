--!strict
--[[
	CommunityService: likes, favorites and group members make everyone's refined
	ore worth more (see Shared/Community for the sums).

	Roblox doesn't let a game read its own likes. A GitHub workflow asks Roblox
	twice an hour and saves the counts in a small file, and this reads that file.
	If it can't be read, the last counts stay until it can.

	It also keeps the board in the village square up to date (World/CommunityScreen).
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
local CommunityScreen = require(script.Parent.Parent.World.CommunityScreen)

local CommunityService = {}

local screens: { CommunityScreen.Screen } = {}
local loaded = false -- true once this server has real counts

local function draw()
	for _, screen in screens do
		CommunityScreen.draw(screen)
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
		Remotes.get().Notify:FireAllClients(`Community boost is now {Community.format(now)} Coins!`, "good", "Info")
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
				table.insert(screens, CommunityScreen.build(panel, face))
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
