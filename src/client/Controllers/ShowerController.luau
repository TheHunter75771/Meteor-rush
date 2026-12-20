--!strict
--[[
	ShowerController: shows the meteor shower on screen.

	Reads the Workspace attributes ShowerService sets (ShowerPhase,
	ShowerStartsAt, ShowerEndsAt) and:
	- keeps a countdown pill in the top left ("Shower in 12:34"),
	- shows a big pulsing banner during the warning and the shower,
	- turns the sky red during the warning and deep red-purple during the
	  shower, then fades it back.

	All of this is visual and local. The server decides when showers happen.
]]

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Ui = require(script.Parent.Parent.Ui)

local ShowerController = {}

type SkyLook = {
	Tint: Color3,
	Saturation: number,
	Contrast: number,
	AtmosphereColor: Color3,
	AtmosphereDecay: Color3,
	Density: number,
}

local SKY_LOOKS: { [string]: SkyLook } = {
	Idle = {
		Tint = Color3.new(1, 1, 1),
		Saturation = 0,
		Contrast = 0,
		AtmosphereColor = Config.Worlds[Config.Map.World].AtmosphereColor,
		AtmosphereDecay = Config.Worlds[Config.Map.World].AtmosphereDecay,
		Density = Config.Worlds[Config.Map.World].AtmosphereDensity,
	},
	Warning = {
		Tint = Color3.fromRGB(255, 190, 180),
		Saturation = 0.15,
		Contrast = 0.1,
		AtmosphereColor = Color3.fromRGB(220, 80, 60),
		AtmosphereDecay = Color3.fromRGB(140, 30, 30),
		Density = 0.4,
	},
	Active = {
		Tint = Color3.fromRGB(255, 170, 190),
		Saturation = 0.3,
		Contrast = 0.15,
		AtmosphereColor = Color3.fromRGB(230, 60, 110),
		AtmosphereDecay = Color3.fromRGB(110, 20, 90),
		Density = 0.45,
	},
}

local function formatTime(seconds: number): string
	local s = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", s // 60, s % 60)
end

local function getNumber(name: string): number
	local value = Workspace:GetAttribute(name)
	return if typeof(value) == "number" then value else 0
end

local function getPhase(): string
	local value = Workspace:GetAttribute("ShowerPhase")
	return if typeof(value) == "string" then value else "Idle"
end

local function playSound(speed: number)
	local sound = Instance.new("Sound")
	sound.SoundId = Config.Sounds.MeteorImpact
	sound.Volume = 0.7
	sound.PlaybackSpeed = speed
	sound.Parent = SoundService
	SoundService:PlayLocalSound(sound)
	task.delay(4, function()
		sound:Destroy()
	end)
end

function ShowerController.init()
	local screen = Ui.getScreen()

	-- Countdown pill ------------------------------------------------------
	local pill = Instance.new("Frame")
	pill.Name = "ShowerTimer"
	pill.Position = UDim2.fromOffset(16, 70)
	pill.Size = UDim2.fromOffset(200, 40)
	pill.BackgroundColor3 = Ui.Colors.Panel
	pill.BackgroundTransparency = 0.1
	pill.Parent = screen
	Ui.corner(pill, 20)
	local pillStroke = Instance.new("UIStroke")
	pillStroke.Thickness = 2
	pillStroke.Color = Color3.fromRGB(90, 160, 255)
	pillStroke.Parent = pill
	local icon = Instance.new("Frame")
	icon.Name = "Icon"
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Position = UDim2.new(0, 10, 0.5, 0)
	icon.Size = UDim2.fromOffset(20, 20)
	icon.BackgroundColor3 = Color3.fromRGB(90, 160, 255)
	icon.Parent = pill
	Ui.corner(icon, 10)
	local pillLabel = Ui.label({
		Name = "Value",
		Text = "Shower in --:--",
		Size = UDim2.new(1, -44, 0.7, 0),
		Position = UDim2.new(0, 36, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		Parent = pill,
	})
	pillLabel.TextXAlignment = Enum.TextXAlignment.Left

	-- Big banner ------------------------------------------------------------
	local banner = Ui.label({
		Name = "ShowerBanner",
		Text = "",
		Size = UDim2.fromOffset(560, 70),
		Position = UDim2.fromScale(0.5, 0.24),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Color = Color3.fromRGB(255, 90, 70),
		Parent = screen,
	})
	banner.Visible = false
	local bannerStroke = Instance.new("UIStroke")
	bannerStroke.Thickness = 3
	bannerStroke.Color = Color3.fromRGB(40, 0, 0)
	bannerStroke.Parent = banner
	local bannerScale = Instance.new("UIScale")
	bannerScale.Parent = banner
	local bannerPulse = TweenService:Create(
		bannerScale,
		TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Scale = 1.08 }
	)

	-- Sky ---------------------------------------------------------------------
	local correction = Instance.new("ColorCorrectionEffect")
	correction.Name = "ShowerTint"
	correction.Parent = Lighting

	local function applySky(phase: string)
		local look = SKY_LOOKS[phase] or SKY_LOOKS.Idle
		local info = TweenInfo.new(if phase == "Idle" then 4 else 2.5, Enum.EasingStyle.Sine)
		TweenService:Create(correction, info, {
			TintColor = look.Tint,
			Saturation = look.Saturation,
			Contrast = look.Contrast,
		}):Play()
		local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
		if atmosphere then
			TweenService:Create(atmosphere, info, {
				Color = look.AtmosphereColor,
				Decay = look.AtmosphereDecay,
				Density = look.Density,
			}):Play()
		end
	end

	local currentPhase = ""
	local function onPhase()
		local phase = getPhase()
		if phase == currentPhase then
			return
		end
		currentPhase = phase
		applySky(phase)
		if phase == "Idle" then
			banner.Visible = false
			bannerPulse:Cancel()
			bannerScale.Scale = 1
			pillStroke.Color = Color3.fromRGB(90, 160, 255)
			icon.BackgroundColor3 = Color3.fromRGB(90, 160, 255)
		else
			banner.Visible = true
			bannerPulse:Play()
			local color = if phase == "Warning" then Color3.fromRGB(255, 90, 70) else Color3.fromRGB(120, 200, 255)
			banner.TextColor3 = color
			pillStroke.Color = color
			icon.BackgroundColor3 = color
			playSound(if phase == "Warning" then 0.5 else 0.7)
		end
	end
	Workspace:GetAttributeChangedSignal("ShowerPhase"):Connect(onPhase)
	onPhase()

	-- Text updates a few times a second.
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		if elapsed < 0.2 then
			return
		end
		elapsed = 0
		local now = Workspace:GetServerTimeNow()
		local phase = getPhase()
		if phase == "Active" then
			local left = getNumber("ShowerEndsAt") - now
			pillLabel.Text = `Shower! {formatTime(left)}`
			banner.Text = `METEOR SHOWER! {formatTime(left)}`
		elseif phase == "Warning" then
			local left = getNumber("ShowerStartsAt") - now
			pillLabel.Text = `Shower in {formatTime(left)}`
			banner.Text = `METEOR SHOWER IN {formatTime(left)}`
		else
			local startsAt = getNumber("ShowerStartsAt")
			pillLabel.Text = if startsAt > 0 then `Shower in {formatTime(startsAt - now)}` else "Shower in --:--"
		end
	end)
end

return ShowerController
