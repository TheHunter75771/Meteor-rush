--!strict
--[[
	SpawnService: gives players their character.

	Roblox would spawn players the moment they join. Here they first pick a save in
	the main menu, so this spawns them after that, and again whenever they die.
	PlotService then puts each new character on its plot.

	Until a player has a character, Roblox doesn't know which part of the map to
	send them. The menu shows the village, so that is what they get.

	The player's attributes VillageStreamed and BaseStreamed say that the map around the
	menu and around their first spawn has been sent. The loading page waits for them.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local DataService = require(script.Parent.DataService)
local MapService = require(script.Parent.MapService)

local SpawnService = {}

local STREAM_TIME = 30 -- seconds Roblox may take to send the map around a place
local LAND_TIME = 0.2 -- seconds until PlotService has put a new character on its plot
local CHECK_TIME = 3 -- seconds between checks for players left without a character

local spawning: { [Player]: boolean } = {}
local menuSpot: BasePart

-- Sends the map around a place, and then says so with the attribute.
local function stream(player: Player, position: Vector3, attribute: string)
	pcall(function()
		player:RequestStreamAroundAsync(position, STREAM_TIME)
	end)
	if player.Parent == Players then
		player:SetAttribute(attribute, true)
	end
end

local function streamBase(player: Player)
	task.wait(LAND_TIME)
	local character = player.Character
	if character then
		stream(player, character:GetPivot().Position, "BaseStreamed")
	end
end

local function spawnPlayer(player: Player)
	if spawning[player] or player.Parent ~= Players then
		return
	end
	spawning[player] = true
	local ok, problem = pcall(function()
		player:LoadCharacterAsync()
	end)
	spawning[player] = nil
	if ok then
		player.ReplicationFocus = nil -- the map follows the character from here
		if player:GetAttribute("BaseStreamed") == nil then
			task.spawn(streamBase, player)
		end
	else
		warn(`[SpawnService] Could not spawn {player.Name}: {problem}`) -- the check below tries again
	end
end

local function isAlive(character: Model?): boolean
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return character ~= nil and character.Parent ~= nil and humanoid ~= nil and humanoid.Health > 0
end

local function onPlayerAdded(player: Player)
	if player.Character == nil then
		player.ReplicationFocus = menuSpot
		task.spawn(stream, player, menuSpot.Position, "VillageStreamed")
	end
	player.CharacterAdded:Connect(function(character)
		local humanoid = character:WaitForChild("Humanoid", 10)
		if humanoid and humanoid:IsA("Humanoid") then
			humanoid.Died:Once(function()
				task.wait(Players.RespawnTime)
				if player.Character == character then
					spawnPlayer(player)
				end
			end)
		end
	end)
end

-- Catches everyone the usual way missed, such as a character that fell out of the
-- world or a spawn that failed.
local function watch()
	local missing: { [Player]: number } = {}
	while true do
		task.wait(CHECK_TIME)
		for _, player in Players:GetPlayers() do
			if DataService.getData(player) == nil or isAlive(player.Character) then
				missing[player] = nil
			else
				local waited = (missing[player] or 0) + CHECK_TIME
				missing[player] = waited
				if waited > Players.RespawnTime + CHECK_TIME then
					missing[player] = nil
					task.spawn(spawnPlayer, player)
				end
			end
		end
		for player in missing do
			if player.Parent ~= Players then
				missing[player] = nil
			end
		end
	end
end

function SpawnService.init()
	local spot = Instance.new("Part")
	spot.Name = "MenuSpot"
	spot.Size = Vector3.one
	spot.Position = MapService.groundAt(0, 0) + Vector3.new(0, 20, 0)
	spot.Transparency = 1
	spot.Anchored = true
	spot.CanCollide = false
	spot.CanQuery = false
	spot.CanTouch = false
	spot.Parent = Workspace
	menuSpot = spot

	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	DataService.onLoaded(spawnPlayer)
	task.spawn(watch)
end

return SpawnService
