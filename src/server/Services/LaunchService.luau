--!strict
--[[
	LaunchService: starts rocket launches.

	A player with a finished rocket boards at the hatch, up on the tower's bridge.
	The server checks that, says when the launch began, and keeps the pilot safe
	under the pad until it is over. Every device then draws the launch by itself
	from the start time (LaunchController).

	Launching is closed in the live game until Config.Rocket.Launch.Open is true.
	In Studio it is open while Config.Rocket.StudioTest is on, and a key plays the
	launch without a rocket.

	For everyone: Workspace attributes RocketLaunchStart (server time, nil = no
	launch) and RocketLaunchPilot (user id). The pilot has the attribute InLaunch
	while riding. Once the film is in space, PlanetService already brings them to the
	planet, out of sight under the landing platform. After the film, or a skip, they
	stand in front of the lander.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Launch = require(ReplicatedStorage.Shared.Launch)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local PlanetService = require(script.Parent.PlanetService)
local RocketService = require(script.Parent.RocketService)

local LaunchService = {}

local tuning = Config.Rocket.Launch
local TESTING = Config.Rocket.StudioTest and RunService:IsStudio()
local BOARD_RANGE = 14 -- studs from the hatch
local HIDE = CFrame.new(0, -14, 0) -- under the pad, where the pilot waits
local BACK = CFrame.new(0, 3.2, -31) * CFrame.Angles(0, math.rad(180), 0) -- in front of the pad, facing the rocket

type Ride = { Pilot: Player, Character: Model, Root: BasePart, Humanoid: Humanoid, There: boolean }

local ride: Ride? = nil -- who is flying now
local startedAt: number? = nil
local readyAt = 0
local pad = CFrame.identity

-- Asks PlanetService, which may say no: the planet may still be being built.
local function try(player: Player, step: (player: Player) -> boolean): boolean
	local ok, result = pcall(step, player)
	if not ok then
		warn(`[Launch] Could not land {player.Name} on the planet: {result}`)
	end
	return ok and result == true
end

-- Ends the ride for the pilot. The launch itself goes on for everyone watching.
local function land(current: Ride)
	ride = nil
	local pilot = current.Pilot
	pilot:SetAttribute("InLaunch", nil) -- first: the planet's sky and gravity wait for this
	if pilot.Parent == nil or pilot.Character ~= current.Character or current.Root.Parent == nil then
		return
	end
	if current.Humanoid.Health > 0 then
		local landed = try(pilot, if current.There then PlanetService.stepOut else PlanetService.arrive)
		if not landed then
			pilot:SetAttribute("World", "Earth")
			current.Character:PivotTo(pad * BACK)
		end
	end
	current.Root.Anchored = false
	current.Root.AssemblyLinearVelocity = Vector3.zero
end

local function start(player: Player): (boolean, string)
	local now = Workspace:GetServerTimeNow()
	if startedAt or ride or now < readyAt then
		return false, "The launch pad is busy. Try again in a moment."
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if character == nil or root == nil or not root:IsA("BasePart") or humanoid == nil or humanoid.Health <= 0 then
		return false, "You can't board right now."
	end
	ride = { Pilot = player, Character = character, Root = root, Humanoid = humanoid, There = false }
	startedAt = now
	humanoid.Sit = false
	root.Anchored = true
	character:PivotTo(pad * HIDE)
	player:SetAttribute("InLaunch", true)
	Workspace:SetAttribute("RocketLaunchPilot", player.UserId)
	Workspace:SetAttribute("RocketLaunchStart", now)
	for _, other in Players:GetPlayers() do
		if other ~= player then
			Remotes.get().Notify
				:FireClient(other, `{player.DisplayName} is launching a rocket! Look to the launch site.`, "info")
		end
	end
	return true, ""
end

local function board(player: Player, hatch: Vector3)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") or (root.Position - hatch).Magnitude > BOARD_RANGE then
		return
	end
	local ok, problem = false, "Finish your rocket first."
	if RocketService.isComplete(player) then
		ok, problem = start(player)
	end
	if not ok then
		Remotes.get().Notify:FireClient(player, problem, "bad")
	end
end

local function update()
	local current = ride
	if current then
		local gone = current.Pilot.Parent == nil
			or current.Pilot.Character ~= current.Character
			or current.Humanoid.Health <= 0
		if gone then
			land(current)
		end
	end
	local began = startedAt
	if ride and began then
		local t = Workspace:GetServerTimeNow() - began
		if t >= Launch.Space and not ride.There then
			ride.There = try(ride.Pilot, PlanetService.approach)
			if t >= Launch.Land and not ride.There then
				land(ride) -- no planet: back to the pad
			end
		end
	end
	if began and Workspace:GetServerTimeNow() - began >= Launch.Finish then
		if ride then
			land(ride)
		end
		startedAt = nil
		readyAt = Workspace:GetServerTimeNow() + tuning.Rest
		Workspace:SetAttribute("RocketLaunchStart", nil)
		Workspace:SetAttribute("RocketLaunchPilot", nil)
	end
end

function LaunchService.init()
	local map = Workspace:FindFirstChild("Map")
	local site = map and map:FindFirstChild("LaunchSite")
	if site == nil or not (tuning.Open or TESTING) then
		return
	end
	local padAt, hatchAt = site:GetAttribute("PadAt"), site:GetAttribute("HatchAt")
	assert(typeof(padAt) == "CFrame" and typeof(hatchAt) == "CFrame", "The launch site has no PadAt or HatchAt")
	pad = padAt

	local hatch = Instance.new("Part")
	hatch.Name = "RocketHatch"
	hatch.Size = Vector3.one
	hatch.Transparency = 1
	hatch.Anchored = true
	hatch.CanCollide = false
	hatch.CanTouch = false
	hatch.CanQuery = false
	hatch.CFrame = hatchAt
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "Board"
	prompt.ObjectText = "Your rocket"
	prompt.ActionText = "Launch"
	prompt.KeyboardKeyCode = Enum.KeyCode.F
	prompt.HoldDuration = 0.6
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = hatch
	hatch.Parent = site
	prompt.Triggered:Connect(function(player)
		board(player, hatchAt.Position)
	end)

	Remotes.get().Launch.OnServerEvent:Connect(function(player: Player, action: unknown)
		if action == "Skip" then
			local current = ride
			if current and current.Pilot == player then
				land(current)
			end
		elseif action == "Test" and TESTING then
			start(player)
		end
	end)
	RunService.Heartbeat:Connect(update)
end

return LaunchService
