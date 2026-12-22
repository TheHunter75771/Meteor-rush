--!strict
--[[
	Cutscene: borrows the camera and the screen for a few seconds, and always gives
	them back: at the end, after SKIP, after an error, and when the player dies.

	Cutscene.start() returns a stage, or nil if something else has the screen. A
	film then plays acts on it with stage.play(seconds, draw), where `draw` gets the
	time and says where the camera is. play() returns false once the player skipped.
	Finish with stage.finish().

	While it runs, the HUD, pop-up messages, prompts and walking are off.
]]

local Debris = game:GetService("Debris")
local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local PromptLock = require(script.Parent.PromptLock)
local SoundMix = require(script.Parent.SoundMix)
local SprintController = require(script.Parent.Controllers.SprintController)
local Ui = require(script.Parent.Ui)
local WorldSound = require(script.Parent.WorldSound)

local Cutscene = {}

local STEP_NAME = "Cutscene"
local WORDS = 0.7 -- how far down the title stands, clear of signs in the world
local BAR = 0.09 -- how much of the screen each black bar takes
local LOCK = "Cutscene"
local SOUND_TIME = 14 -- seconds, longer than any sound used here

export type View = {
	Eye: Vector3,
	Look: Vector3,
	Fov: number,
	Shake: number?, -- studs
	Dark: number?, -- 0 = as it is, 1 = nearly black
	Tint: Color3?, -- what little light is left in the dark
	Hush: number?, -- 0 = as it is, 1 = the world is silent
	Cover: number?, -- 0 = none, 1 = the whole screen is CoverColor
	CoverColor: Color3?,
	Title: number?, -- 0 = no words, 1 = all there
}

export type Stage = {
	play: (seconds: number, draw: (t: number) -> View) -> boolean,
	setTitle: (title: string, below: string, color: Color3) -> (),
	setSkip: (on: boolean) -> (),
	isStopped: () -> boolean, -- the player died or left, so there is nothing to film
	finish: () -> (),
}

local player = Players.LocalPlayer
local running = false

function Cutscene.isOn(): boolean
	return running
end

-- Roblox's own walking controls. Without them the player just keeps walking, which
-- the camera doesn't mind.
local function setControls(on: boolean)
	pcall(function()
		local scripts = player:FindFirstChild("PlayerScripts")
		local module = scripts and scripts:FindFirstChild("PlayerModule")
		if module then
			local controls = (require :: any)(module):GetControls()
			if on then
				controls:Enable()
			else
				controls:Disable()
			end
		end
	end)
	GuiService.TouchControlsEnabled = on
end

local function box(name: string, parent: Instance, color: Color3, order: number): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BackgroundColor3 = color
	frame.BorderSizePixel = 0
	frame.ZIndex = order
	frame.Parent = parent
	return frame
end

-- Between 0 and 1, easing in and out, while `t` goes from `from` to `to`.
function Cutscene.ease(t: number, from: number, to: number): number
	local x = math.clamp((t - from) / (to - from), 0, 1)
	return x * x * (3 - 2 * x)
end

-- A piece of World.ogg that plays on while the world is hushed. Nothing plays until
-- that file is uploaded.
function Cutscene.sound(name: string, volume: number, speed: number): Sound?
	if not WorldSound.has(name) then
		return nil
	end
	local sound = WorldSound.create(SoundService, 10, 100)
	sound.SoundGroup = SoundMix.film()
	WorldSound.play(sound, name, volume * Config.Cutscenes.Volume, speed)
	Debris:AddItem(sound, SOUND_TIME)
	return sound
end

function Cutscene.start(): Stage?
	local camera = Workspace.CurrentCamera
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if running or camera == nil or humanoid == nil or humanoid.Health <= 0 or Ui.isFocused() then
		return nil
	end
	running = true
	local homeFov = camera.FieldOfView
	local skipped, ended = false, false

	Ui.setFocused(true)
	Ui.getMessageScreen().Enabled = false
	PromptLock.set(LOCK, true)
	setControls(false)

	-- The cover and the bars reach every edge, also beside a notch.
	local back = Instance.new("ScreenGui")
	back.Name = "CutsceneBack"
	back.ResetOnSpawn = false
	back.ScreenInsets = Enum.ScreenInsets.None
	back.DisplayOrder = 20
	back.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	-- The words and SKIP stay clear of it.
	local gui = Instance.new("ScreenGui")
	gui.Name = "Cutscene"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	gui.DisplayOrder = 21
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	local scale = Instance.new("UIScale")
	scale.Scale = Ui.getScale()
	scale.Parent = gui
	-- It changes only offsets, so in here a scale of 1 is still the whole width.
	local cover = box("Cover", back, Color3.new(0, 0, 0), 1)
	cover.Size = UDim2.fromScale(1, 1)
	cover.BackgroundTransparency = 1
	for _, top in { true, false } do
		local bar = box("Bar", back, Color3.new(0, 0, 0), 2)
		bar.Size = UDim2.fromScale(1, BAR)
		bar.Position = UDim2.fromScale(0, if top then 0 else 1 - BAR)
	end
	local title = Ui.label({
		Name = "Title",
		Text = "",
		Size = UDim2.new(1, -40, 0, 96),
		Position = UDim2.fromScale(0.5, WORDS),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = gui,
	})
	title.ZIndex = 3
	local below = Ui.label({
		Name = "Below",
		Text = "",
		Size = UDim2.new(1, -40, 0, 34),
		Position = UDim2.new(0.5, 0, WORDS, 66),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = gui,
	})
	below.ZIndex = 3
	local lines = { Ui.outline(title, 5), Ui.outline(below, 3) }
	local pop = Instance.new("UIScale")
	pop.Parent = title
	local function setWords(amount: number)
		title.TextTransparency = 1 - amount
		below.TextTransparency = 1 - amount
		for _, line in lines do
			line.Transparency = 1 - amount
		end
		pop.Scale = 1.3 - 0.3 * amount -- it settles as it appears
	end
	setWords(0)
	local skip = Ui.button({
		Name = "Skip",
		Text = "SKIP",
		Size = UDim2.fromOffset(124, 54),
		Position = UDim2.new(1, -24, 1 - BAR, -16),
		AnchorPoint = Vector2.new(1, 1),
		Color = Ui.Colors.Card,
		Parent = gui,
	})
	skip.ZIndex = 4
	skip.Activated:Connect(function()
		skipped = true
	end)
	local playerGui = player:WaitForChild("PlayerGui")
	back.Parent = playerGui
	gui.Parent = playerGui

	local grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "CutsceneGrade"
	grade.Parent = Lighting

	local drawNow: (() -> ())? = nil
	local problem: string? = nil

	local function show(view: View)
		local lens = Workspace.CurrentCamera
		if lens == nil then
			return
		end
		local at = CFrame.lookAt(view.Eye, view.Look)
		local shake = (view.Shake or 0) * Config.Cutscenes.Shake
		if shake > 0 then
			local clock = os.clock() * 17
			at *= CFrame.new(math.noise(clock, 0.5) * shake, math.noise(0.5, clock) * shake, 0)
		end
		lens.CameraType = Enum.CameraType.Scriptable
		lens.CFrame = at
		lens.Focus = CFrame.new(view.Look)
		lens.FieldOfView = view.Fov
		local dark = view.Dark or 0
		grade.TintColor = Color3.new(1, 1, 1):Lerp(view.Tint or Color3.fromRGB(26, 20, 40), dark)
		grade.Contrast = 0.12 * dark
		SoundMix.hush(view.Hush or 0)
		cover.BackgroundColor3 = view.CoverColor or Color3.new(0, 0, 0)
		cover.BackgroundTransparency = 1 - (view.Cover or 0)
		setWords(view.Title or 0)
	end

	RunService:BindToRenderStep(STEP_NAME, Enum.RenderPriority.Camera.Value + 2, function()
		local draw = drawNow
		if draw then
			local ok, message = pcall(draw)
			if not ok then
				drawNow, problem = nil, tostring(message)
			end
		end
	end)

	local function isStopped(): boolean
		return problem ~= nil
			or humanoid.Health <= 0
			or player.Character ~= character
			or player:GetAttribute("InLaunch") == true
	end

	local stage = {} :: Stage
	stage.isStopped = isStopped
	function stage.play(seconds, draw): boolean
		local began = os.clock()
		skipped = false
		drawNow = function()
			show(draw(math.min(os.clock() - began, seconds)))
		end
		while os.clock() - began < seconds and not skipped and not isStopped() do
			RunService.RenderStepped:Wait()
		end
		return not skipped and not isStopped()
	end
	function stage.setTitle(words, small, color)
		title.Text, below.Text = words, small
		title.TextColor3 = color
	end
	function stage.setSkip(on)
		skip.Visible = on
	end
	function stage.finish()
		if ended then
			return
		end
		ended = true
		RunService:UnbindFromRenderStep(STEP_NAME)
		local lens = Workspace.CurrentCamera
		if lens then
			lens.FieldOfView = homeFov
			lens.CameraType = Enum.CameraType.Custom
		end
		-- The player may have started or stopped sprinting since, which changes the lens.
		SprintController.refresh()
		grade:Destroy()
		back:Destroy()
		gui:Destroy()
		SoundMix.hush(0)
		setControls(true)
		PromptLock.set(LOCK, false)
		Ui.getMessageScreen().Enabled = true
		Ui.setFocused(false)
		running = false
		if problem then
			warn(`[Cutscene] {problem}`)
		end
	end
	return stage
end

return Cutscene
