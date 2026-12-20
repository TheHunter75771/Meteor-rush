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

local PlotService = {}

local plotOwners: { [Model]: Player } = {}
local playerPlots: { [Player]: Model } = {}

function PlotService.getPlot(player: Player): Model?
	return playerPlots[player]
end

function PlotService.getOwner(plot: Model): Player?
	return plotOwners[plot]
end

local function setSign(plot: Model, text: string)
	local sign = plot:FindFirstChild("Sign")
	local gui = sign and sign:FindFirstChild("Owner")
	local label = gui and gui:FindFirstChild("Label")
	if label and label:IsA("TextLabel") then
		label.Text = text
	end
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
				character:PivotTo(spawn.CFrame + Vector3.new(0, 3, 0))
			end
		end)
	end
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
	setSign(freePlot, `{player.DisplayName}'s Base`)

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
		plot:SetAttribute("OwnerUserId", 0)
		setSign(plot, "Free plot")
		local refinery = plot:FindFirstChild("Refinery")
		local gui = refinery and refinery:FindFirstChild("Status")
		local label = gui and gui:FindFirstChild("Label")
		if label and label:IsA("TextLabel") then
			label.Text = "Refinery"
		end
		local chimney = plot:FindFirstChild("Chimney")
		local smoke = chimney and chimney:FindFirstChild("Smoke")
		if smoke and smoke:IsA("Smoke") then
			smoke.Enabled = false
		end
		local window = plot:FindFirstChild("Window")
		if window and window:IsA("BasePart") then
			window.Material = Enum.Material.Glass
			window.Color = Color3.fromRGB(90, 70, 60)
		end
	end
	playerPlots[player] = nil
end

function PlotService.init()
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
end

return PlotService
