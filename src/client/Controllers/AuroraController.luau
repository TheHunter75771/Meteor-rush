--!strict
--[[
	AuroraController: northern lights, on this device only.

	Each curtain is a row of tall strips of light (Beams) that hang side by side in
	the sky. The row bends slowly and the strips brighten and fade one by one, which
	makes the light ripple along it. Like the stars, the curtains stay at the same
	distance from the camera, so nobody can walk up to them.

	SkyController clears the clouds and gives the land a green shine.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local DayCycle = require(ReplicatedStorage.Shared.DayCycle)
local Planet = require(ReplicatedStorage.Shared.Planet)
local WorldEvents = require(ReplicatedStorage.Shared.WorldEvents)
local NatureController = require(script.Parent.NatureController)
local Ui = require(script.Parent.Parent.Ui)

local AuroraController = {}

local STRIPS = 40 -- per curtain, with full graphics
local STEP = 1 / 20 -- seconds between moves

-- Middle and width of each curtain in degrees around you, how high it hangs
-- (studs), how tall it is, and how far away.
local CURTAINS = {
	{ Middle = 270, Spread = 130, Up = 170, Tall = 230, Away = 560, Strength = 1 },
	{ Middle = 235, Spread = 90, Up = 270, Tall = 190, Away = 500, Strength = 0.75 },
	{ Middle = 60, Spread = 110, Up = 190, Tall = 200, Away = 570, Strength = 0.8 },
}
local COLORS = ColorSequence.new({
	ColorSequenceKeypoint.new(0, Color3.fromRGB(190, 255, 170)),
	ColorSequenceKeypoint.new(0.14, Color3.fromRGB(60, 255, 140)),
	ColorSequenceKeypoint.new(0.5, Color3.fromRGB(50, 200, 200)),
	ColorSequenceKeypoint.new(1, Color3.fromRGB(150, 70, 235)),
})

type Strip = { Beam: Beam, Bottom: Attachment, Top: Attachment, Curtain: number, Along: number }

local strips: { Strip } = {}
local anchor: Part? = nil

local function build(): Part
	local part = Instance.new("Part")
	part.Name = "NorthernLights"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.one
	local count = math.max(18, math.round(STRIPS * NatureController.quality()))
	for i, curtain in CURTAINS do
		local width = math.rad(curtain.Spread) * curtain.Away / count
		for k = 1, count do
			local bottom, top = Instance.new("Attachment"), Instance.new("Attachment")
			bottom.Parent = part
			top.Parent = part
			local beam = Instance.new("Beam")
			beam.Attachment0 = bottom
			beam.Attachment1 = top
			beam.Width0 = width * 2.6 -- wide enough to melt into the next ones
			beam.Width1 = width * 3.2
			beam.Segments = 1
			beam.FaceCamera = true
			beam.LightEmission = 1
			beam.LightInfluence = 0
			beam.Color = COLORS
			beam.Transparency = NumberSequence.new(1)
			beam.Parent = part
			table.insert(strips, {
				Beam = beam,
				Bottom = bottom,
				Top = top,
				Curtain = i,
				Along = (k - 0.5) / count,
			})
		end
	end
	return part
end

local function move(now: number, strength: number)
	for _, strip in strips do
		local curtain = CURTAINS[strip.Curtain]
		local along = strip.Along
		local seed = strip.Curtain * 9.7
		-- Two slow waves bend the curtain, and the whole of it drifts.
		local bend = math.sin(along * 9 + now * 0.16 + seed) * 7 + math.sin(along * 21 - now * 0.23 + seed) * 2.5
		local angle = math.rad(curtain.Middle + (along - 0.5) * curtain.Spread + bend * 0.5)
		local away = curtain.Away + bend * 5
		local up = curtain.Up + math.sin(along * 6 - now * 0.11 + seed) * 32
		local tall = curtain.Tall * (0.8 + 0.4 * math.noise(along * 5, now * 0.12, seed))
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		strip.Bottom.Position = out * away + Vector3.new(0, up, 0)
		strip.Top.Position = out * (away * 0.93) + Vector3.new(0, up + tall, 0)

		-- Rays run along the curtain, and its ends melt into the dark.
		local rays = 0.62 + 0.9 * math.noise(along * 17 + now * 0.21, now * 0.35, seed)
		local ends = math.clamp(math.min(along, 1 - along) * 5, 0, 1)
		local glow = math.clamp(rays, 0.12, 1) * ends * curtain.Strength * strength
		strip.Beam.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.07, 1 - 0.36 * glow),
			NumberSequenceKeypoint.new(0.3, 1 - 0.24 * glow),
			NumberSequenceKeypoint.new(0.65, 1 - 0.1 * glow),
			NumberSequenceKeypoint.new(1, 1),
		})
	end
end

function AuroraController.init()
	local shown = 0 -- 0 = dark, 1 = full brightness
	local elapsed = 0
	RunService.RenderStepped:Connect(function(dt)
		local on = WorldEvents.isOn("Aurora")
		if shown == 0 and not on then
			-- Built again next time, for the graphics setting of that moment.
			if anchor then
				anchor:Destroy()
				anchor = nil
				table.clear(strips)
			end
			return
		end
		local target = if on then DayCycle.darkness(DayCycle.hour()) else 0
		shown = if target > shown then math.min(target, shown + dt / 8) else math.max(target, shown - dt / 6)
		local part = anchor or build()
		anchor = part
		-- A shop or the launch may use the camera somewhere the sky doesn't belong.
		local camera = Workspace.CurrentCamera
		local away = camera ~= nil and Planet.isAt(camera.CFrame.Position)
		part.Parent = if shown > 0 and not away and not Ui.isFocused() then Workspace else nil
		if part.Parent == nil or camera == nil then
			return
		end
		part.CFrame = CFrame.new(camera.CFrame.Position)
		elapsed += dt
		if elapsed >= STEP then
			elapsed = 0
			move(Workspace:GetServerTimeNow() % 36000, shown)
		end
	end)
end

return AuroraController
