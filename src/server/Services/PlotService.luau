--!strict
--[[
	PlotService: gives each player their own base plot and spawns them on it.

	There are Config.Map.PlotCount plots. Set the place's Max Players to the
	same number (Game Settings > Places) so every player gets one.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MapService = require(script.Parent.MapService)
local Config = require(ReplicatedStorage.Shared.Config)
local PlotSigns = require(script.Parent.Parent.World.PlotSigns)

local PlotService = {}

local STREAM_TIME = 5 -- longest wait, in seconds, for the plot to load around a player

local plotOwners: { [Model]: Player } = {}
local playerPlots: { [Player]: Model } = {}
local elsewhere: { [Player]: CFrame } = {}

function PlotService.getPlot(player: Player): Model?
	return playerPlots[player]
end

function PlotService.getOwner(plot: Model): Player?
	return plotOwners[plot]
end

-- Updates every sign for this plot, here and in the village.
local function setSign(plot: Model, username: string?)
	local index = plot:GetAttribute("Index")
	if typeof(index) == "number" then
		PlotSigns.setOwner(index, username)
	end
end

-- Makes a player spawn somewhere else than on their plot, or on it again (nil).
function PlotService.setSpawn(player: Player, place: CFrame?)
	elsewhere[player] = place :: any
end

local function spawnOnPlot(player: Player, character: Model)
	-- Base walk speed (the client raises it while sprinting).
	local humanoid = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 5)
	if humanoid and humanoid:IsA("Humanoid") then
		humanoid.WalkSpeed = Config.Player.WalkSpeed
	end

	local plot = playerPlots[player]
	if plot == nil then
		return
	end
	local spawn = plot:FindFirstChild("Spawn")
	if spawn and spawn:IsA("BasePart") then
		-- Wait one frame so Roblox finishes placing the character first.
		task.defer(function()
			if character.Parent then
				character:PivotTo(elsewhere[player] or spawn.CFrame)
			end
		end)
	end
end

-- Brings a player who is already in the game back to their plot.
function PlotService.sendHome(player: Player)
	local plot, character = playerPlots[player], player.Character
	local spawn = plot and plot:FindFirstChild("Spawn")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if character == nil or root == nil or not root:IsA("BasePart") or spawn == nil or not spawn:IsA("BasePart") then
		return
	end
	local place = spawn.CFrame
	root.AssemblyLinearVelocity = Vector3.zero
	character:PivotTo(place)
	-- If the map loads in pieces, the plot may not be on their device yet.
	task.spawn(function()
		pcall(function()
			player:RequestStreamAroundAsync(place.Position, STREAM_TIME)
		end)
	end)
end

local function onPlayerAdded(player: Player)
	local freePlot: Model? = nil
	for _, plot in MapService.getPlots() do
		if plotOwners[plot] == nil then
			freePlot = plot
			break
		end
	end

	if freePlot == nil then
		player:Kick(`This server is full ({Config.Map.PlotCount} plots). Please join another server.`)
		return
	end

	plotOwners[freePlot] = player
	playerPlots[player] = freePlot
	freePlot:SetAttribute("OwnerUserId", player.UserId)
	player:SetAttribute("PlotIndex", freePlot:GetAttribute("Index"))
	setSign(freePlot, player.Name)

	player.CharacterAdded:Connect(function(character)
		spawnOnPlot(player, character)
	end)
	if player.Character then
		spawnOnPlot(player, player.Character)
	end
end

local function onPlayerRemoving(player: Player)
	local plot = playerPlots[player]
	if plot then
		plotOwners[plot] = nil
		-- RefineryService watches this attribute and resets the refinery screen.
		plot:SetAttribute("OwnerUserId", 0)
		setSign(plot, nil)
	end
	playerPlots[player] = nil
	elsewhere[player] = nil
end

function PlotService.init()
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
end

return PlotService
