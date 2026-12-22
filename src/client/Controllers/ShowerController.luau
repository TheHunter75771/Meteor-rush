--!strict
--[[
	ShowerController: shows the meteor shower on screen.

	Reads the Workspace attributes ShowerService sets (ShowerPhase,
	ShowerStartsAt, ShowerEndsAt) and:
	- keeps a countdown pill in the top left ("Shower in 12:34"),
	- shows a big pulsing banner during the warning and the shower,
	- tints the screen red during the warning and red-purple during the
	  shower, then fades it back. (SkyController colors the air.)

	All of this is visual and local. The server decides when showers happen.
]]

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Look = require(script.Parent.Parent.Look)
local TopBar = require(script.Parent.Parent.TopBar)
local Ui = require(script.Parent.Parent.Ui)

local ShowerController = {}

local IDLE_COLOR = Ui.Colors.Panel

type SkyLook = {
	Tint: Color3,
	Saturation: number,
	Contrast: number,
}

local SKY_LOOKS: { [string]: SkyLook } = {
	Idle = {
		Tint = Color3.new(1, 1, 1),
		Saturation = 0,
		Contrast = 0,
	},
	Warning = {
		Tint = Color3.fromRGB(255, 226, 212),
		Saturation = 0.04,
		Contrast = 0.03,
	},
	Active = {
		Tint = Color3.fromRGB(255, 218, 200),
		Saturation = 0.08,
		Contrast = 0.04,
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
	sound:Play()
	task.delay(4, function()
		sound:Destroy()
	end)
end

local BANNER_AT = 0.2 -- down the screen
local BANNER_TIME = 5 -- seconds; after that the timer at the top counts on its own

local banner: Frame? = nil
local away = false
local refresh: (() -> ())? = nil

-- On the planet there are no showers: no countdown, banner or red screen.
function ShowerController.setAway(on: boolean)
	away = on
	if refresh then
		refresh()
	end
end

-- Moves the big banner down when something else sits under the top bar.
function ShowerController.setBannerDrop(pixels: number)
	if banner then
		banner.Position = UDim2.new(0.5, 0, BANNER_AT, pixels)
	end
end

function ShowerController.init()
	local screen = Ui.getScreen()

	-- Countdown pill ------------------------------------------------------
	local pill = Instance.new("Frame")
	pill.Name = "ShowerTimer"
	pill.Position = UDim2.fromOffset(0, 6)
	pill.Size = UDim2.fromOffset(TopBar.TIMER, 44)
	pill.BackgroundColor3 = IDLE_COLOR
	pill.Parent = TopBar.getLeft()
	Ui.chunky(pill, 16, 3)
	Ui.meteorIcon({
		Size = 32,
		Position = UDim2.new(0, 6, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		Parent = pill,
	})
	local pillLabel = Ui.label({
		Name = "Value",
		Text = "Shower in --:--",
		Size = UDim2.new(1, -56, 0, 25),
		Position = UDim2.new(0, 44, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		Parent = pill,
	})
	pillLabel.TextXAlignment = Enum.TextXAlignment.Left

	-- Big banner ------------------------------------------------------------
	-- Only up for a moment, so it doesn't hang over the health bar of a meteor.
	local plate =
		Look.box("ShowerBanner", UDim2.fromOffset(440, 64), UDim2.fromScale(0.5, BANNER_AT), Ui.Colors.Bad, screen)
	plate.AnchorPoint = Vector2.new(0.5, 0.5)
	plate.Visible = false
	banner = plate
	Ui.chunky(plate, 18, 4)
	Ui.topper(plate, 170)
	for side = 0, 1 do
		Ui.meteorIcon({
			Size = 46,
			Position = UDim2.new(side, if side == 0 then 34 else -34, 0.5, 0),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Parent = plate,
		})
	end
	local bigText = Ui.label({
		Name = "Words",
		Text = "",
		Size = UDim2.new(1, -124, 0, 36),
		Position = UDim2.fromScale(0.5, 0.52),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = plate,
	})
	Ui.outline(bigText, 2)
	local bannerScale = Instance.new("UIScale")
	bannerScale.Parent = plate
	local bannerPulse = TweenService:Create(
		bannerScale,
		TweenInfo.new(0.5, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ Scale = 1.05 }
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
	end

	local function hideBanner()
		plate.Visible = false
		bannerPulse:Cancel()
		bannerScale.Scale = 1
	end

	local currentPhase = ""
	local function onPhase()
		local phase = if away then "Idle" else getPhase()
		pill.Visible = not away
		if phase == currentPhase then
			return
		end
		currentPhase = phase
		applySky(phase)
		if phase == "Idle" then
			hideBanner()
			pill.BackgroundColor3 = IDLE_COLOR
		else
			local color = if phase == "Warning" then Ui.Colors.Bad else Ui.Colors.Info
			plate.BackgroundColor3 = color
			pill.BackgroundColor3 = color
			plate.Visible = true
			bannerPulse:Play()
			task.delay(BANNER_TIME, function()
				if currentPhase == phase then
					hideBanner()
				end
			end)
			playSound(if phase == "Warning" then 0.5 else 0.7)
		end
	end
	Workspace:GetAttributeChangedSignal("ShowerPhase"):Connect(onPhase)
	refresh = onPhase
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
			bigText.Text = `METEOR SHOWER! {formatTime(left)}`
		elseif phase == "Warning" then
			local left = getNumber("ShowerStartsAt") - now
			pillLabel.Text = `Shower in {formatTime(left)}`
			bigText.Text = `METEOR SHOWER IN {formatTime(left)}`
		else
			local startsAt = getNumber("ShowerStartsAt")
			pillLabel.Text = if startsAt > 0 then `Shower in {formatTime(startsAt - now)}` else "Shower in --:--"
		end
	end)
end

return ShowerController
