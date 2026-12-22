--!strict
--[[
	SprintController: run faster, with no stamina limit.

	- Keyboard: hold Shift.
	- Gamepad: click the left stick (L3) to toggle.
	- Touch: tap the SPRINT button to toggle (it lights up while on).

	Sprinting sets the Humanoid's WalkSpeed to Config.Player.SprintSpeed; the
	rest of the time it is Config.Player.WalkSpeed. While sprinting the camera
	widens a little and the character kicks up wind streaks.

	Movement is client-owned in Roblox, so this lives on the client. Speed
	never touches currency or data, so there is nothing for the server to
	guard here.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Passes = require(ReplicatedStorage.Shared.Passes)
local WorldEvents = require(ReplicatedStorage.Shared.WorldEvents)
local ThumbButtons = require(script.Parent.Parent.ThumbButtons)
local Ui = require(script.Parent.Parent.Ui)
local UiSound = require(script.Parent.Parent.UiSound)

local player = Players.LocalPlayer

local SprintController = {}

local NORMAL_FOV = 70
local SPRINT_FOV = 78
local OFF_COLOR = Color3.fromRGB(74, 144, 255)
local ON_COLOR = Color3.fromRGB(80, 210, 120)

local shiftHeld = false
local toggled = false -- gamepad / touch toggle
local wading = 1 -- how much of the speed is left while walking through flood water
local button: TextButton? = nil

local function isSprinting(): boolean
	return shiftHeld or toggled
end

local function getHumanoid(): Humanoid?
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

local function setWind(on: boolean)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root == nil then
		return
	end
	local wind = root:FindFirstChild("SprintWind")
	if wind == nil then
		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = "SprintWind"
		emitter.Texture = "rbxasset://textures/particles/explosion01_smoke_main.dds"
		emitter.Color = ColorSequence.new(Color3.fromRGB(230, 240, 255))
		emitter.Transparency = NumberSequence.new(0.7, 1)
		emitter.Size = NumberSequence.new(0.6, 1.4)
		emitter.Lifetime = NumberRange.new(0.25, 0.4)
		emitter.Rate = 0
		emitter.Speed = NumberRange.new(0, 1)
		emitter.LockedToPart = false
		emitter.EmissionDirection = Enum.NormalId.Back
		emitter.Parent = root
		wind = emitter
	end
	if wind and wind:IsA("ParticleEmitter") then
		wind.Rate = if on then 20 else 0
	end
end

local function applySpeed()
	local humanoid = getHumanoid()
	if humanoid then
		local sprint = if Passes.has(player, "FasterSprint")
			then Config.PassPerks.SprintSpeed
			else Config.Player.SprintSpeed
		humanoid.WalkSpeed = wading
			* WorldEvents.speedMultiplier(player)
			* (if isSprinting() then sprint else Config.Player.WalkSpeed)
	end
end

-- 1 is full speed. FloodController lowers it in deep water.
function SprintController.setWading(share: number)
	if share ~= wading then
		wading = share
		applySpeed()
	end
end

local function apply()
	local sprinting = isSprinting()
	applySpeed()
	local camera = Workspace.CurrentCamera
	-- A shop may be using the camera. It calls refresh() when it is done.
	if camera and camera.CameraType ~= Enum.CameraType.Scriptable then
		TweenService:Create(camera, TweenInfo.new(0.25), { FieldOfView = if sprinting then SPRINT_FOV else NORMAL_FOV })
			:Play()
	end
	setWind(sprinting)
	if button then
		button.BackgroundColor3 = if sprinting then ON_COLOR else OFF_COLOR
		button.Text = if toggled then "SPRINT!" else "SPRINT"
	end
end

function SprintController.refresh()
	apply()
end

local function buildButton()
	local screen = Ui.getPlayScreen()
	-- Between MINE and the jump button, so the right thumb can reach all three.
	local b = Ui.button({
		Quiet = true,
		Round = true,
		Name = "SprintButton",
		Text = "SPRINT",
		Size = UDim2.fromOffset(78, 78),
		Color = OFF_COLOR,
		Parent = screen,
	})
	ThumbButtons.put(b, "Sprint")
	b.Activated:Connect(function()
		toggled = not toggled
		UiSound.play(if toggled then "SwitchOn" else "SwitchOff")
		apply()
	end)
	-- Keyboard players have Shift; only show the button on touch screens.
	Ui.onTouch(function(touching)
		b.Visible = touching
	end)
	button = b
end

function SprintController.init()
	buildButton()

	UserInputService.InputBegan:Connect(function(input, processed)
		if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
			if not processed then
				shiftHeld = true
				apply()
			end
		elseif input.KeyCode == Enum.KeyCode.ButtonL3 then
			toggled = not toggled
			apply()
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
			shiftHeld = false
			apply()
		end
	end)

	-- Losing window focus would otherwise leave Shift "stuck" down.
	UserInputService.WindowFocusReleased:Connect(function()
		shiftHeld = false
		apply()
	end)

	player:GetAttributeChangedSignal(Passes.attribute("FasterSprint")):Connect(applySpeed)

	local booted = WorldEvents.speedMultiplier(player)
	player:GetAttributeChangedSignal(WorldEvents.charmAttribute("Boots")):Connect(function()
		local now = WorldEvents.speedMultiplier(player)
		if now ~= booted then -- not on every second that ticks away
			booted = now
			applySpeed()
		end
	end)

	-- Keep the speed right after respawning.
	player.CharacterAdded:Connect(function(character)
		character:WaitForChild("Humanoid")
		apply()
	end)
	if player.Character then
		apply()
	end
end

return SprintController
