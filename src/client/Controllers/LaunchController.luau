--!strict
--[[
	LaunchController: plays a rocket launch on this device.

	The server says when a launch began and who is flying (LaunchService). Everyone
	sees the rocket leave the site. The pilot also gets the film of the whole trip:
	boarding, the capsule from the inside, the climb, space and the landing on
	Vesper, with a button to skip it. It ends with the camera behind the pilot, so
	the player goes on from there without a cut.

	Only for show: skipping early just asks the server to put you back.
]]

local ContentProvider = game:GetService("ContentProvider")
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
local LaunchCabin = require(script.Parent.Parent.LaunchCabin)
local LaunchLanding = require(script.Parent.Parent.LaunchLanding)
local LaunchLook = require(script.Parent.Parent.LaunchLook)
local LaunchParts = require(script.Parent.Parent.LaunchParts)
local LaunchPilot = require(script.Parent.Parent.LaunchPilot)
local LaunchScreen = require(script.Parent.Parent.LaunchScreen)
local LaunchSpace = require(script.Parent.Parent.LaunchSpace)
local LaunchStage = require(script.Parent.Parent.LaunchStage)
local PromptLock = require(script.Parent.Parent.PromptLock)
local Ui = require(script.Parent.Parent.Ui)
local WorldSound = require(script.Parent.Parent.WorldSound)
local EffectsController = require(script.Parent.EffectsController)
local PlanetController = require(script.Parent.PlanetController)
local RocketController = require(script.Parent.RocketController)
local SkyController = require(script.Parent.SkyController)
local SprintController = require(script.Parent.SprintController)
local WeatherController = require(script.Parent.WeatherController)

local LaunchController = {}

local player = Players.LocalPlayer
local tuning = Config.Rocket.Launch
local STEP_NAME = "RocketLaunch"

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
local cabin: LaunchCabin.Cabin? = nil
local landing: LaunchLanding.Landing? = nil
local double: LaunchPilot.Double? = nil
local look: LaunchLook.Look? = nil
local lost = false -- there is no planet to land on, so the screen stays black
local homeFov = 70

local film: LaunchScreen.Screen? = nil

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

-- What only the pilot hears, after the rocket has left the site.
local CLANK, IMPACT = Config.Sounds.BuildClank, Config.Sounds.MeteorImpact
type Cue = { Key: string, At: number, Sound: string, Spare: string, Volume: number, Speed: number }
local CUES: { Cue } = {
	{ Key = "score", At = 0, Sound = "Journey", Spare = "", Volume = 0.55, Speed = 1 },
	{ Key = "hatch", At = Launch.Seated, Sound = "Clunk", Spare = CLANK, Volume = 0.8, Speed = 0.4 },
	{ Key = "space", At = Launch.Space + 0.2, Sound = "Space", Spare = "", Volume = 0.6, Speed = 1 },
	{ Key = "split", At = Launch.Space + Launch.Split, Sound = "Clunk", Spare = CLANK, Volume = 0.6, Speed = 0.5 },
	{ Key = "legs", At = Launch.Space + Launch.Unfold, Sound = "Steam", Spare = "", Volume = 0.3, Speed = 1 },
	{ Key = "rush", At = Launch.Space + Launch.Jump - 0.5, Sound = "Rush", Spare = "", Volume = 0.8, Speed = 1 },
	{ Key = "part", At = Launch.Space + Launch.Release, Sound = "Clunk", Spare = CLANK, Volume = 0.5, Speed = 0.6 },
	{
		Key = "entry",
		At = Launch.Land - 0.4,
		Sound = "Entry",
		Spare = Config.Sounds.RefineryHum,
		Volume = 0.9,
		Speed = 0.4,
	},
	{ Key = "touch", At = Launch.Land + Launch.Touch, Sound = "Touchdown", Spare = IMPACT, Volume = 0.6, Speed = 0.7 },
	{ Key = "door", At = Launch.Land + Launch.Touch + 1, Sound = "Steam", Spare = "", Volume = 0.4, Speed = 1 },
}

local function playSounds(current: LaunchStage.Stage, t: number)
	local at = current.Exhaust
	-- `late` keeps someone who joins halfway from hearing everything at once.
	local function moment(name: string, when: number): boolean
		return once(name, t >= when) and t < when + 0.5
	end
	if moment("arm", Launch.Seated + 0.6) then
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
		for _, cue in CUES do
			if moment(cue.Key, cue.At) then
				sound(cue.Sound, cue.Spare, SoundService, cue.Volume, cue.Speed)
			end
		end
	end
end

-- The pilot's film ----------------------------------------------------------------------

local function shakenView(shot: Launch.Shot, origin: CFrame, t: number): CFrame
	local view = origin * CFrame.lookAt(shot.Eye, shot.Look)
	local reach = math.rad(0.9) * shot.Shake * tuning.Shake
	return view
		* CFrame.Angles(
			math.noise(t * 11, 1.5) * reach,
			math.noise(t * 11, 7.5) * reach,
			math.noise(t * 9, 13.5) * reach
		)
end

-- Builds and takes away the acts as the film gets to them.
local function openAct(t: number)
	if t >= Launch.Space and t < Launch.Land and space == nil then
		WeatherController.setPaused(true)
		SkyController.setSpace(true)
		space = LaunchSpace.build(site, places)
	elseif t >= Launch.Land and landing == nil and not lost then
		if space then
			LaunchSpace.destroy(space)
			space = nil
		end
		if cabin then
			LaunchCabin.destroy(cabin)
			cabin = nil
		end
		SkyController.setSpace(false)
		-- The server has moved us there by now, unless something went wrong.
		if player:GetAttribute("World") == Config.Planet.Name then
			PlanetController.setLanding(true)
			landing = LaunchLanding.build(site)
		end
		lost = landing == nil
	end
end

local function updateCamera(t: number)
	local camera = Workspace.CurrentCamera
	local current = stage
	if camera == nil or current == nil then
		return
	end
	openAct(t)
	if lost then
		return
	end
	local shot = Launch.shot(t)
	local origins: { [string]: CFrame } = {
		Site = current.PadAt,
		Space = if space then space.At else current.PadAt,
		Cabin = if space then LaunchSpace.cabinAt(space) else if cabin then cabin.At else current.PadAt,
		Land = if landing then landing.At else current.PadAt,
	}
	if space then
		LaunchSpace.update(space, t - Launch.Space)
	end
	if cabin then
		LaunchCabin.update(cabin, t, if space then origins.Cabin else nil, shot.Place == "Cabin")
	end
	if landing then
		LaunchLanding.update(landing, t - Launch.Land)
	end
	if double then
		local pilot = Launch.pilot(t)
		if pilot then
			LaunchPilot.update(double, pilot.Pose, origins[pilot.Place] * pilot.At)
		else
			LaunchPilot.update(double, "", nil)
		end
	end
	if look then
		LaunchLook.update(look, shot)
	end
	local view = shakenView(shot, origins[shot.Place], t)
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
	Ui.getMessageScreen().Enabled = false -- no "A meteor is falling!" over the film
	PromptLock.set("Launch", true)
	GuiService.TouchControlsEnabled = false
	film = LaunchScreen.build(function()
		Remotes.get().Launch:FireServer("Skip")
	end)
	cabin = LaunchCabin.build(site)
	double = LaunchPilot.build(player.Character)
	look = LaunchLook.build()
	task.spawn(function()
		-- The painted worlds have to be here before the film gets to them.
		local wanted: { any } = { LaunchParts.SMOKE, LaunchParts.FIRE, LaunchParts.SPARKS }
		for _, name in { "Space", "Cabin", "Lander" } do
			table.insert(wanted, site:FindFirstChild(name))
		end
		pcall(function()
			ContentProvider:PreloadAsync(wanted)
		end)
	end)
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
	if cabin then
		LaunchCabin.destroy(cabin)
		cabin = nil
	end
	if landing then
		LaunchLanding.destroy(landing)
		landing = nil
	end
	if double then
		LaunchPilot.destroy(double)
		double = nil
	end
	if look then
		LaunchLook.destroy(look)
		look = nil
	end
	lost = false
	SkyController.setSpace(false)
	WeatherController.setPaused(false)
	PlanetController.setLanding(false)
	if film then
		LaunchScreen.destroy(film)
		film = nil
	end
	local camera = Workspace.CurrentCamera
	if camera then
		camera.FieldOfView = homeFov
		camera.CameraType = Enum.CameraType.Custom
	end
	Ui.setFocused(false)
	Ui.getMessageScreen().Enabled = true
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
		LaunchScreen.update(film, t, lost)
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
