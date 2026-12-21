--!strict
--[[
	LaunchController: plays a rocket launch on this device.

	The server says when a launch began and who is flying (LaunchService). Everyone
	sees the rocket leave the site. The pilot also gets the film: cameras around
	the pad, the climb, and space at the end, with a button to skip it.

	Only for show: skipping early just asks the server to put you back.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Launch = require(ReplicatedStorage.Shared.Launch)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Rocket = require(ReplicatedStorage.Shared.Rocket)
local LaunchSpace = require(script.Parent.Parent.LaunchSpace)
local LaunchStage = require(script.Parent.Parent.LaunchStage)
local PromptLock = require(script.Parent.Parent.PromptLock)
local Ui = require(script.Parent.Parent.Ui)
local WorldSound = require(script.Parent.Parent.WorldSound)
local EffectsController = require(script.Parent.EffectsController)
local RocketController = require(script.Parent.RocketController)
local SkyController = require(script.Parent.SkyController)
local SprintController = require(script.Parent.SprintController)
local WeatherController = require(script.Parent.WeatherController)

local LaunchController = {}

local player = Players.LocalPlayer
local tuning = Config.Rocket.Launch
local STEP_NAME = "RocketLaunch"
local WHITE_OUT = 0.9 -- seconds of cloud before space
local FADE_OUT = 0.9 -- seconds to black at the very end

local site: Instance -- the models (ReplicatedStorage.RocketSite)
local places: Instance -- the launch site in the world

-- The launch being drawn now.
local beganAt: number? = nil
local stage: LaunchStage.Stage? = nil
local played: { [string]: boolean } = {}
local sounds: { Instance } = {}
local lastCount: number? = nil
local shakeAt = 0

-- The pilot's film.
local riding = false
local space: LaunchSpace.Space? = nil
local homeFov = 70

type Film = { Gui: ScreenGui, Cover: Frame, Bars: { Frame }, Count: TextLabel, Words: TextLabel, Skip: TextButton }
local film: Film? = nil

-- Sounds ---------------------------------------------------------------------------------

local function sound(name: string, spare: string, parent: Instance, volume: number, spareSpeed: number)
	local item: Sound
	if WorldSound.has(name) then
		item = WorldSound.create(parent, 90, tuning.SoundRange)
		WorldSound.play(item, name, volume * tuning.Volume, 1)
	else
		-- Until the sound file is uploaded, a built-in sound stands in.
		if spare == "" then
			return
		end
		item = Instance.new("Sound")
		item.SoundId = spare
		item.PlaybackSpeed = spareSpeed
		item.Volume = volume * tuning.Volume
		item.RollOffMinDistance = 90
		item.RollOffMaxDistance = tuning.SoundRange
		item.Parent = parent
		item:Play()
	end
	table.insert(sounds, item)
end

local function once(name: string, due: boolean): boolean
	if due and not played[name] then
		played[name] = true
		return true
	end
	return false
end

local function playSounds(current: LaunchStage.Stage, t: number)
	local at = current.Exhaust
	-- `late` keeps someone who joins halfway from hearing everything at once.
	local function moment(name: string, when: number): boolean
		return once(name, t >= when) and t < when + 0.5
	end
	if moment("arm", tuning.BoardTime * 0.35) then
		sound("Clunk", Config.Sounds.BuildClank, at, 0.7, 0.45)
	end
	if moment("steam", 0.3) then
		sound("Steam", "", at, 0.5, 1)
	end
	if moment("fire", Launch.Fire) then
		sound("Launch", Config.Sounds.MeteorImpact, at, 1, 0.5)
		if not WorldSound.has("Launch") then
			sound("Launch", Config.Sounds.RefineryHum, at, 1, 0.35)
		end
	end
	local count = Launch.count(t)
	if count ~= lastCount then
		lastCount = count
		if count then
			sound("CountBeep", Config.Sounds.Deposit, at, 0.5, 1)
		elseif moment("lift", Launch.Lift) then
			sound("LiftoffBeep", Config.Sounds.Deposit, at, 0.5, 1.6)
		end
	end
	if riding then
		if moment("space", Launch.Space + 0.2) then
			sound("Space", "", SoundService, 0.6, 1)
		end
		if moment("split", Launch.Space + Launch.Split) then
			sound("Clunk", Config.Sounds.BuildClank, SoundService, 0.6, 0.5)
		end
	end
end

-- The pilot's film ----------------------------------------------------------------------

local function makeFilm(): Film
	local gui = Instance.new("ScreenGui")
	gui.Name = "RocketFilm"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 4
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	local function frame(name: string, size: UDim2, position: UDim2, color: Color3): Frame
		local made = Instance.new("Frame")
		made.Name = name
		made.Size = size
		made.Position = position
		made.BackgroundColor3 = color
		made.BorderSizePixel = 0
		made.Parent = gui
		return made
	end
	local cover = frame("Cover", UDim2.fromScale(1, 1), UDim2.new(), Color3.new())
	cover.BackgroundTransparency = 1
	local bars = {
		frame("TopBar", UDim2.fromScale(1, 0.09), UDim2.new(), Color3.new()),
		frame("BottomBar", UDim2.fromScale(1, 0.09), UDim2.fromScale(0, 0.91), Color3.new()),
	}
	local count = Ui.label({
		Name = "Count",
		Text = "",
		Size = UDim2.fromScale(0.3, 0.2),
		Position = UDim2.fromScale(0.5, 0.22),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = gui,
	})
	Ui.outline(count, 4)
	local words = Ui.label({
		Name = "Words",
		Text = "",
		Size = UDim2.fromScale(0.7, 0.07),
		Position = UDim2.fromScale(0.5, 0.84),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = gui,
	})
	Ui.outline(words, 3)
	local skip = Ui.button({
		Name = "Skip",
		Text = "SKIP",
		Size = UDim2.fromOffset(120, 52),
		Position = UDim2.new(1, -24, 0.91, -14),
		AnchorPoint = Vector2.new(1, 1),
		Color = Ui.Colors.CardDeep,
		Parent = gui,
	})
	skip.Activated:Connect(function()
		Remotes.get().Launch:FireServer("Skip")
	end)
	gui.Parent = player:WaitForChild("PlayerGui")
	return { Gui = gui, Cover = cover, Bars = bars, Count = count, Words = words, Skip = skip }
end

local function updateFilm(current: Film, t: number)
	local count = Launch.count(t)
	current.Count.Text = if count
		then tostring(count)
		elseif t >= Launch.Lift and t < Launch.Lift + 1.6 then "LIFTOFF!"
		else ""
	if count then
		-- Every number pops in big and settles.
		local age = 1 - ((Launch.Lift - t) % 1)
		local size = 1 + 0.5 * math.max(0, 1 - age * 5)
		current.Count.Size = UDim2.fromScale(0.3 * size, 0.2 * size)
	end
	current.Words.Text = if t > Launch.Finish - 3 then "The next world is still being explored" else ""

	-- White through the clouds, black at the end and for the first moment.
	local white = math.max(
		Launch.ease(t, Launch.Space - WHITE_OUT, Launch.Space - 0.1) * (if t < Launch.Space then 1 else 0),
		if t >= Launch.Space then 1 - Launch.ease(t, Launch.Space + 0.25, Launch.Space + 1.1) else 0
	)
	local black = math.max(1 - Launch.ease(t, 0, 0.5), Launch.ease(t, Launch.Finish - FADE_OUT, Launch.Finish - 0.15))
	current.Cover.BackgroundColor3 = if black > 0 then Color3.new() else Color3.new(1, 1, 1)
	current.Cover.BackgroundTransparency = 1 - math.max(white, black)
end

local function shakenView(shot: Launch.Shot, origin: CFrame, t: number, power: number): CFrame
	local view = origin * CFrame.lookAt(shot.Eye, shot.Look)
	local reach = math.rad(0.9) * power * tuning.Shake
	return view
		* CFrame.Angles(
			math.noise(t * 11, 1.5) * reach,
			math.noise(t * 11, 7.5) * reach,
			math.noise(t * 9, 13.5) * reach
		)
end

local function updateCamera(t: number)
	local camera = Workspace.CurrentCamera
	local current = stage
	if camera == nil or current == nil then
		return
	end
	local shot: Launch.Shot
	local view: CFrame
	if t < Launch.Space then
		shot = Launch.siteShot(t)
		view = shakenView(shot, current.PadAt, t, Launch.thrust(t))
	else
		local s = t - Launch.Space
		if space == nil then
			WeatherController.setPaused(true)
			SkyController.setSpace(true)
			space = LaunchSpace.build(site, places)
		end
		local scene = space
		if scene == nil then
			return
		end
		LaunchSpace.update(scene, s)
		shot = Launch.spaceShot(s)
		local bump = math.max(0, 1 - math.abs(s - Launch.Split - 0.15) / 0.35)
		view = shakenView(shot, scene.At, t, bump)
	end
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = view
	camera.Focus = view * CFrame.new(0, 0, -20)
	camera.FieldOfView = shot.Fov
end

local function board()
	riding = true
	local camera = Workspace.CurrentCamera
	homeFov = if camera then camera.FieldOfView else 70
	Ui.setFocused(true)
	PromptLock.set("Launch", true)
	GuiService.TouchControlsEnabled = false
	film = makeFilm()
end

-- Back to the player, after the end or a skip.
local function leave()
	if not riding then
		return
	end
	riding = false
	if space then
		LaunchSpace.destroy(space)
		space = nil
	end
	SkyController.setSpace(false)
	WeatherController.setPaused(false)
	if film then
		film.Gui:Destroy()
		film = nil
	end
	local camera = Workspace.CurrentCamera
	if camera then
		camera.FieldOfView = homeFov
		camera.CameraType = Enum.CameraType.Custom
	end
	Ui.setFocused(false)
	PromptLock.set("Launch", false)
	GuiService.TouchControlsEnabled = true
	SprintController.refresh()
end

-- Every launch ---------------------------------------------------------------------------

local function stop()
	leave()
	beganAt = nil
	if stage then
		LaunchStage.destroy(stage)
		stage = nil
		RocketController.release()
	end
	for _, item in sounds do
		item:Destroy()
	end
	table.clear(sounds)
	table.clear(played)
	lastCount = nil
end

local function begin(start: number)
	stop()
	if Workspace:GetServerTimeNow() - start >= Launch.Finish then
		return
	end
	local mine = Rocket.groups(Rocket.unpack(player:GetAttribute("RocketOwned")))
	stage = LaunchStage.build(site, places, RocketController.hold(), mine)
	if stage == nil then
		RocketController.release()
		return
	end
	beganAt = start
end

-- People on foot near the pad feel the engines too.
local function shakeOnFoot(current: LaunchStage.Stage, t: number)
	local camera = Workspace.CurrentCamera
	local thrust = Launch.thrust(t)
	if riding or camera == nil or thrust == 0 or os.clock() < shakeAt or t > Launch.Space then
		return
	end
	shakeAt = os.clock() + 0.25
	local near = 1 - (camera.CFrame.Position - current.Exhaust.Position).Magnitude / tuning.ShakeRange
	if near > 0 then
		EffectsController.shake(0.45 * near * thrust * tuning.Shake, 0.5)
	end
end

local function update()
	local start, current = beganAt, stage
	if start == nil or current == nil then
		return
	end
	local t = Workspace:GetServerTimeNow() - start
	local aboard = player:GetAttribute("InLaunch") == true
	if aboard and not riding then
		board()
	elseif riding and not aboard then
		leave()
	end
	if t < Launch.Space then
		LaunchStage.update(current, t)
	elseif once("gone", true) then
		-- Out of sight above the clouds. Its smoke may drift on for a moment.
		LaunchStage.vanish(current)
	end
	playSounds(current, t)
	shakeOnFoot(current, t)
	if riding and film then
		updateCamera(t)
		updateFilm(film, t)
	end
end

local function start()
	local map = Workspace:WaitForChild("Map")
	local found = map:WaitForChild("LaunchSite", 60)
	local models = ReplicatedStorage:WaitForChild("RocketSite", 60)
	if found == nil or models == nil then
		return -- this world has no launch site
	end
	places, site = found, models

	-- The prompt at the hatch only shows once your own rocket is finished. There is
	-- no prompt at all while launching is closed.
	local function refreshPrompt()
		local hatch = places:FindFirstChild("RocketHatch")
		local prompt = hatch and hatch:FindFirstChild("Board")
		if prompt and prompt:IsA("ProximityPrompt") then
			prompt.Enabled = beganAt == nil and Rocket.isComplete(Rocket.unpack(player:GetAttribute("RocketOwned")))
		end
	end
	places.DescendantAdded:Connect(function(thing)
		if thing:IsA("ProximityPrompt") then
			task.defer(refreshPrompt)
		end
	end)
	player:GetAttributeChangedSignal("RocketOwned"):Connect(refreshPrompt)

	local function follow()
		local value = Workspace:GetAttribute("RocketLaunchStart")
		if typeof(value) == "number" then
			begin(value)
		else
			stop()
		end
		refreshPrompt()
	end
	Workspace:GetAttributeChangedSignal("RocketLaunchStart"):Connect(follow)
	follow()

	RunService:BindToRenderStep(STEP_NAME, Enum.RenderPriority.Camera.Value + 2, update)
	if RunService:IsStudio() and Config.Rocket.StudioTest then
		UserInputService.InputBegan:Connect(function(input, taken)
			if not taken and input.KeyCode == tuning.StudioKey and not Ui.isFocused() then
				Remotes.get().Launch:FireServer("Test")
			end
		end)
	end
end

function LaunchController.init()
	task.spawn(start)
end

return LaunchController
