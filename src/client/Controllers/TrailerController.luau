--!strict
--[[
	TrailerController: the camera of the trailer mode (Studio only).

	Press Config.Trailer.Key and it goes through Config.Trailer.Shots. Each one
	starts on a black screen with its number, while TrailerService sets the stage.
	Then the screen is clean: no buttons, no text, only the game. Press the key
	again to stop.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local DayCycle = require(ReplicatedStorage.Shared.DayCycle)
local Pickaxes = require(ReplicatedStorage.Shared.Pickaxes)
local Layout = require(ReplicatedStorage.Shared.RefineryLayout)
local PromptLock = require(script.Parent.Parent.PromptLock)
local Ui = require(script.Parent.Parent.Ui)
local DroneController = require(script.Parent.DroneController)
local SwingController = require(script.Parent.SwingController)

local TrailerController = {}

local tuning = Config.Trailer
local player = Players.LocalPlayer
local STEP_NAME = "MeteorRushTrailer"
local CURTAIN = "TrailerCurtain"
local PATIENCE = 40 -- seconds to wait for a drone to do the right thing

-- What a shot needs to know: where it is.
type Stage = { From: CFrame }
-- Where the camera is, what it looks at and how wide it sees, `t` seconds in.
type Move = (t: number) -> (Vector3, Vector3, number)
type Shot = {
	-- Waits for the right moment, still behind the black screen.
	Ready: (() -> ())?,
	Move: (stage: Stage) -> Move,
	-- Runs beside the camera. It ends with the shot.
	Act: (() -> ())?,
}

local cue: RemoteFunction
local running = false
local stopping = false
local hidden: { [LayerCollector]: boolean } = {}
local watching: RBXScriptConnection? = nil

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function ease(t: number): number
	local x = math.clamp(t, 0, 1)
	return x * x * (3 - 2 * x)
end

-- A small shake that dies out, for things that land.
local function shake(since: number, strength: number): Vector3
	if since < 0 then
		return Vector3.zero
	end
	local left = strength * math.exp(-since * 3)
	return Vector3.new(math.noise(since * 18, 0.3), math.noise(since * 18, 7.3), math.noise(since * 18, 3.9)) * left
end

local LAND_TIME = Config.Meteor.FlareTime + Config.Meteor.FallTime

type MyDrone = { At: Vector3, Aim: Vector3, Trip: any }

-- One of your drones that has just started this part of its trip.
local function findDrone(phase: string, needed: number): MyDrone?
	for _, drone in DroneController.mine() do
		local left = drone.Trip.StartedAt + drone.Trip.Duration - Workspace:GetServerTimeNow()
		if drone.Trip.Phase == phase and left > needed then
			return drone
		end
	end
	return nil
end

local function waitForDrone(phase: string, needed: number)
	local started = os.clock()
	while not stopping and findDrone(phase, needed) == nil and os.clock() - started < PATIENCE do
		task.wait(0.1)
	end
end

-- The same drone again, wherever it is now.
local function droneNow(trip: any): MyDrone?
	for _, drone in DroneController.mine() do
		if drone.Trip.StartedAt == trip.StartedAt and drone.Trip.To == trip.To then
			return drone
		end
	end
	return nil
end

local function swing(others: boolean)
	local more = true
	while more do
		SwingController.playLocal(nil) -- the server already made you face the rock
		task.spawn(function()
			more = cue:InvokeServer("Hit") == true
		end)
		if others then
			for i, thing in Workspace:GetChildren() do
				if thing.Name == "TrailerMiner" and thing:IsA("Model") then
					task.delay(i % 5 * 0.11, SwingController.playFor, thing)
				end
			end
		end
		task.wait(tuning.SwingEvery)
	end
end

-- Positions are in the space of stage.From. In the clearing and on the plot, -Z is
-- ahead; in the village and at the launch site they are places on the map.
local SHOTS: { [string]: Shot } = {
	Shower = {
		Move = function(stage)
			local from = stage.From
			return function(t: number)
				local k = ease((t - LAND_TIME + 1) / 1.2)
				local jolt = shake(t - LAND_TIME, 2.2)
				return from * Vector3.new(0, 3.2, 25), from * Vector3.new(3, lerp(15, 9, k), -14) + jolt, 62 - 5 * k
			end
		end,
	},
	Sky = {
		Move = function(stage)
			return function(t: number)
				return stage.From * Vector3.new(0, 3.2, 25), stage.From * Vector3.new(0, 19, -14), 62 - 0.5 * t
			end
		end,
	},
	Mine = {
		Move = function(stage)
			return function(t: number)
				local around = math.rad(lerp(62, 40, t / 8))
				local at = Vector3.new(math.sin(around) * 15, 4.6, 6 + math.cos(around) * 12)
				return stage.From * at, stage.From * Vector3.new(0, 2.4, 3.5), 52
			end
		end,
		Act = function()
			task.wait(0.6)
			swing(false)
		end,
	},
	Pickaxes = {
		Move = function(stage)
			return function(t: number)
				-- The player faces the camera, which sits a little to their right.
				return stage.From * Vector3.new(lerp(-3.6, -2.4, t / 9), 3.6, 7.4),
					stage.From * Vector3.new(-0.6, 3.5, 0),
					48
			end
		end,
		Act = function()
			local count = #Pickaxes.sorted()
			for i = 1, count do
				task.spawn(cue.InvokeServer, cue, "Pick", i)
				task.wait(0.8)
			end
		end,
	},
	Crusher = {
		Move = function(stage)
			return function(t: number)
				local k = t / 7
				return stage.From * Vector3.new(-9.6, 7.8, 24.5):Lerp(Vector3.new(-9.2, 7.2, 21.5), k),
					stage.From * Vector3.new(1, 3.4, lerp(16, 14, k)),
					60
			end
		end,
	},
	Line = {
		Move = function(stage)
			return function(t: number)
				local k = t / 9
				-- High enough to look over the machines' boards.
				return stage.From * Vector3.new(-20, 17, -20):Lerp(Vector3.new(-13, 14.5, -28), k),
					stage.From * Vector3.new(lerp(2, 3, k), 5, lerp(-62, -66, k)),
					lerp(60, 62, k)
			end
		end,
	},
	Drones = {
		-- Resting on their pads, until one takes off.
		Ready = function()
			waitForDrone("Dock", 1.5)
		end,
		Move = function(stage)
			local leftAt: number? = nil
			return function(t: number)
				local left = leftAt or (if findDrone("Out", 1) then t else math.huge)
				leftAt = if left < math.huge then left else nil
				local k = ease((t - left) / 1.6)
				local bay = stage.From * Layout.DroneBay
				return bay * Vector3.new(-15, 5.6, -26.6), bay * Vector3.new(1, lerp(4.3, 13, k), -1.6), lerp(42, 60, k)
			end
		end,
	},
	Flight = {
		Ready = function()
			waitForDrone("Out", 4)
		end,
		Move = function(stage)
			local first = findDrone("Out", 0) or findDrone("Back", 0)
			local trip = first and first.Trip
			local last = if first then first.At else stage.From.Position
			local ahead = Vector3.zAxis
			if trip then
				ahead = ((trip.To - trip.From) * Vector3.new(1, 0, 1)).Unit
			end
			return function(t: number)
				local drone = trip and droneNow(trip)
				if drone then
					last = drone.At
				end
				local beside = ahead:Cross(Vector3.yAxis) * lerp(5, 9, t / 7)
				return last - ahead * 13 + beside + Vector3.new(0, 4.5, 0), last + ahead * 5, 62
			end
		end,
	},
	Drill = {
		Ready = function()
			waitForDrone("Drill", Config.Drones.DrillTime - 1)
		end,
		Move = function(stage)
			local first = findDrone("Drill", 0)
			local at = if first then first.At else stage.From.Position
			local aim = if first then first.Aim else stage.From.Position - Vector3.yAxis * 5
			local away = (at - aim) * Vector3.new(1, 0, 1)
			local from = if away.Magnitude > 0.1 then away.Unit else Vector3.xAxis
			return function(t: number)
				local turned = CFrame.Angles(0, math.rad(lerp(50, 85, t / 8)), 0) * from
				return aim + turned * 19 + Vector3.new(0, 6, 0), (at + aim) / 2, 52
			end
		end,
	},
	Storm = {
		Move = function()
			return function(t: number)
				return Vector3.new(24, 6.2, 111), Vector3.new(40.5, 10 + t * 0.25, 146), 62
			end
		end,
	},
	Lights = {
		Move = function()
			return function(t: number)
				return Vector3.new(5, 5.4, 43.5), Vector3.new(-1, lerp(16, 23, ease(t / 9)), -12), 68
			end
		end,
	},
	Rocket = {
		Move = function()
			return function(t: number)
				local k = ease(t / 8)
				return Vector3.new(533, 3.4, -197), Vector3.new(582, lerp(22, 38, k), -170), 64 - 5 * k
			end
		end,
	},
	GiantFall = {
		Move = function(stage)
			return function(t: number)
				local k = ease((t - LAND_TIME + 1.6) / 1.6)
				local jolt = shake(t - LAND_TIME, 6)
				return stage.From * Vector3.new(6, 4.6, 44), stage.From * Vector3.new(0, lerp(38, 14, k), 0) + jolt, 72
			end
		end,
	},
	Giant = {
		Move = function(stage)
			return function(t: number)
				local around = math.rad(lerp(24, 4, t / 10))
				local at = Vector3.new(math.sin(around) * 42, 7, math.cos(around) * 42)
				return stage.From * at, stage.From * Vector3.new(0, 11, 0) + shake(t - 6, 2.5), 60
			end
		end,
		Act = function()
			task.delay(6, cue.InvokeServer, cue, "Break")
			swing(true)
		end,
	},
}

-- Hills must not swallow the camera.
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Include
groundParams.FilterDescendantsInstances = { Workspace.Terrain }

local function aboveGround(at: Vector3): Vector3
	local found = Workspace:Raycast(at + Vector3.new(0, 40, 0), Vector3.new(0, -60, 0), groundParams)
	return if found then Vector3.new(at.X, math.max(at.Y, found.Position.Y + 2), at.Z) else at
end

local function buildCurtain(): (ScreenGui, TextLabel)
	local gui = Instance.new("ScreenGui")
	gui.Name = CURTAIN
	gui.DisplayOrder = 1000
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = Color3.new()
	label.TextColor3 = Color3.fromRGB(120, 120, 130)
	label.FontFace = Font.new("rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Bold)
	label.TextSize = 28
	label.Text = "Setting up the trailer..."
	label.Parent = gui
	gui.Parent = player:WaitForChild("PlayerGui")
	return gui, label
end

-- Everything on the screen goes away, also what shows up later. It all remembers
-- whether it was showing.
local function hide(thing: Instance)
	if thing:IsA("LayerCollector") and thing.Name ~= CURTAIN and hidden[thing] == nil then
		hidden[thing] = thing.Enabled
		thing.Enabled = false
	end
end

local function setScreen(on: boolean)
	local playerGui = player:WaitForChild("PlayerGui")
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, on)
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.PlayerList, false)
	end)
	UserInputService.MouseIconEnabled = on
	PromptLock.set("Trailer", not on)
	if on then
		if watching then
			watching:Disconnect()
			watching = nil
		end
		for thing, enabled in hidden do
			thing.Enabled = enabled
		end
		table.clear(hidden)
		Ui.setFocused(false)
	else
		Ui.setFocused(true)
		for _, thing in playerGui:GetDescendants() do
			hide(thing)
		end
		watching = playerGui.DescendantAdded:Connect(hide)
	end
end

local function pause(seconds: number)
	local started = os.clock()
	while not stopping and os.clock() - started < seconds do
		task.wait()
	end
end

local function film(index: number, config: Config.TrailerShot, curtain: ScreenGui, label: TextLabel)
	local shot = SHOTS[config.Id]
	label.Text = `Shot {index} of {#tuning.Shots}: {config.Id}`
	curtain.Enabled = true
	DayCycle.hold(config.Hour)
	local from = cue:InvokeServer("Set", index)
	if typeof(from) ~= "CFrame" or stopping then
		return
	end
	local stage: Stage = { From = from }

	local started = os.clock()
	local move: Move? = nil
	-- The camera is in place before the picture opens, so the world loads there.
	local still = shot.Move(stage)
	RunService:BindToRenderStep(STEP_NAME, Enum.RenderPriority.Camera.Value + 3, function()
		local camera = Workspace.CurrentCamera
		if camera then
			local at, look, fov = (move or still)(if move then os.clock() - started else 0)
			camera.CameraType = Enum.CameraType.Scriptable
			camera.CFrame = CFrame.lookAt(aboveGround(at), look)
			camera.FieldOfView = fov
		end
	end)
	pause(config.Settle)
	if shot.Ready then
		shot.Ready()
	end
	if stopping then
		return
	end

	started = os.clock()
	move = shot.Move(stage)
	task.spawn(cue.InvokeServer, cue, "Roll", index)
	local act = if shot.Act then task.spawn(shot.Act) else nil
	task.wait()
	curtain.Enabled = false
	pause(config.Seconds)
	curtain.Enabled = true
	if act and coroutine.status(act) ~= "dead" then
		task.cancel(act)
	end
end

local function run()
	running, stopping = true, false
	local curtain, label = buildCurtain()
	setScreen(false)
	local ok, problem = pcall(function()
		if cue:InvokeServer("Start") ~= true then
			error("it could not start. Stand in the game first, then try again in a moment", 0)
		end
		for i, config in tuning.Shots do
			if stopping then
				break
			end
			if tuning.Only == "" or tuning.Only == config.Id then
				film(i, config, curtain, label)
				RunService:UnbindFromRenderStep(STEP_NAME)
			end
		end
	end)
	if not ok then
		warn(`[Meteor Rush] Trailer: {problem}`)
	end
	pcall(function()
		RunService:UnbindFromRenderStep(STEP_NAME)
	end)
	DayCycle.hold(nil)
	label.Text = "That's all of it. You can stop recording."
	curtain.Enabled = true
	cue:InvokeServer("Stop")
	task.wait(2)
	local camera = Workspace.CurrentCamera
	if camera then
		camera.CameraType = Enum.CameraType.Custom
		camera.FieldOfView = 70
	end
	setScreen(true)
	curtain:Destroy()
	running = false
end

function TrailerController.init()
	if not (RunService:IsStudio() and tuning.Enabled and Config.Map.World == "Earth") then
		return
	end
	task.spawn(function()
		cue = ReplicatedStorage:WaitForChild("TrailerCue") :: RemoteFunction
		UserInputService.InputBegan:Connect(function(input, taken)
			if input.KeyCode ~= tuning.Key or taken then
				return
			elseif running then
				stopping = true
			elseif not Ui.isFocused() then
				run()
			end
		end)
		print(`[Meteor Rush] Press {tuning.Key.Name} to film the trailer.`)
	end)
end

return TrailerController
