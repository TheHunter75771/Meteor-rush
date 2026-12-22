--!strict
--[[
	AuroraController: northern lights, on this device only.

	Each curtain is a row of tall strips of light (Beams) that hang edge to edge
	along a line in the sky. The line folds over itself and drifts, rays run along
	it, and every strip has its own height and colors: green at the foot, then
	blue, violet and pink, with a pink hem where the light is strongest. Like the
	stars, the curtains stay at the same distance from the camera, so nobody can
	walk up to them. Small sparks of light drift down around you.

	SkyController clears the clouds and gives the land a green shine, the village
	puts out lanterns (AuroraNight, server) and SkyLanternController lets more of
	them float up.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local DayCycle = require(ReplicatedStorage.Shared.DayCycle)
local Film = require(ReplicatedStorage.Shared.Film)
local Planet = require(ReplicatedStorage.Shared.Planet)
local WorldEvents = require(ReplicatedStorage.Shared.WorldEvents)
local NatureController = require(script.Parent.NatureController)
local Ui = require(script.Parent.Parent.Ui)

local AuroraController = {}

local STEP = 1 / 15 -- seconds between moves
local RECOLOR = 24 -- a strip gets new colors every this many moves
local FEWEST = 0.4 -- share of the strips on the slowest devices
local VEIL = 0.5 -- at this NatureController.quality() or less, the faint curtains (Faint) stay away

type Curtain = {
	Middle: number, -- degrees around you
	Spread: number, -- degrees from end to end
	Up: number, -- studs above you
	Tall: number,
	Away: number,
	Strength: number,
	Fold: number, -- degrees; how far the line swings from side to side
	Strips: number, -- with full graphics
	Hue: number, -- 0 = mostly green, 1 = mostly violet
	Faint: boolean?, -- slow devices do without it
}

local CURTAINS: { Curtain } = {
	-- The big one, a second one behind it, one on the other side of the sky, and a
	-- faint violet veil high above.
	{ Middle = 262, Spread = 165, Up = 150, Tall = 330, Away = 620, Strength = 1, Fold = 9, Strips = 84, Hue = 0.1 },
	{ Middle = 228, Spread = 105, Up = 300, Tall = 250, Away = 570, Strength = 0.7, Fold = 8, Strips = 46, Hue = 0.45 },
	{ Middle = 62, Spread = 125, Up = 175, Tall = 270, Away = 620, Strength = 0.8, Fold = 9, Strips = 52, Hue = 0.25 },
	{
		Middle = 285,
		Spread = 170,
		Up = 330,
		Tall = 380,
		Away = 680,
		Strength = 0.4,
		Fold = 5,
		Strips = 30,
		Hue = 1,
		Faint = true,
	},
}

local GREEN = {
	Color3.fromRGB(150, 255, 150),
	Color3.fromRGB(66, 255, 140),
	Color3.fromRGB(38, 214, 176),
	Color3.fromRGB(112, 92, 240),
}
local VIOLET = {
	Color3.fromRGB(150, 255, 226),
	Color3.fromRGB(70, 196, 255),
	Color3.fromRGB(148, 100, 255),
	Color3.fromRGB(255, 84, 190),
}
local HEM = Color3.fromRGB(255, 70, 160)

type Strip = { Beam: Beam, Bottom: Attachment, Top: Attachment, Curtain: number, First: number, Last: number }

local strips: { Strip } = {}
local anchor: Part? = nil
local moves = 0
local builtFor = 1 -- the quality the strips were made for

-- Where the line of a curtain runs: degrees around you, and studs away.
local function lineAt(curtain: Curtain, along: number, now: number, seed: number): (number, number)
	local swing = math.sin(along * 11 + now * 0.1 + seed) + 0.35 * math.sin(along * 27 - now * 0.17 + seed)
	local depth = math.cos(along * 11 + now * 0.1 + seed)
	return curtain.Middle + (along - 0.5) * curtain.Spread + swing * curtain.Fold, curtain.Away * (1 + 0.07 * depth)
end

local function build(): Part
	local part = Instance.new("Part")
	part.Name = "NorthernLights"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.one
	local quality = NatureController.quality()
	builtFor = quality
	moves = 0
	for i, curtain in CURTAINS do
		if curtain.Faint and quality <= VEIL then
			continue
		end
		local count = math.round(curtain.Strips * math.clamp(quality, FEWEST, 1))
		for k = 1, count do
			local bottom, top = Instance.new("Attachment"), Instance.new("Attachment")
			bottom.Parent = part
			top.Parent = part
			local beam = Instance.new("Beam")
			beam.Attachment0 = bottom
			beam.Attachment1 = top
			beam.Segments = 1
			beam.FaceCamera = true
			beam.LightEmission = 1
			beam.LightInfluence = 0
			beam.Transparency = NumberSequence.new(1)
			beam.Parent = part
			table.insert(strips, {
				Beam = beam,
				Bottom = bottom,
				Top = top,
				Curtain = i,
				First = (k - 1) / count,
				Last = k / count,
			})
		end
	end
	return part
end

local function colorsOf(hue: number, bright: number): ColorSequence
	local mixed = {}
	for k = 1, 4 do
		mixed[k] = GREEN[k]:Lerp(VIOLET[k], hue)
	end
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, mixed[1]:Lerp(HEM, math.clamp(bright * 1.5 - 0.45, 0, 0.9))),
		ColorSequenceKeypoint.new(0.09, mixed[1]),
		ColorSequenceKeypoint.new(0.2, mixed[2]),
		ColorSequenceKeypoint.new(0.5, mixed[3]),
		ColorSequenceKeypoint.new(1, mixed[4]),
	})
end

local function move(now: number, strength: number)
	moves += 1
	for index, strip in strips do
		local curtain = CURTAINS[strip.Curtain]
		local seed = strip.Curtain * 9.7
		local along = (strip.First + strip.Last) / 2
		local first, away0 = lineAt(curtain, strip.First, now, seed)
		local last, away1 = lineAt(curtain, strip.Last, now, seed)
		local angle, away = math.rad((first + last) / 2), (away0 + away1) / 2

		-- Long waves of light travel along the curtain, with fine rays inside them.
		local wave = 0.5 + math.noise(along * 6 - now * 0.09, now * 0.05, seed)
		local ray = 0.5 + math.noise(along * 30 + now * 0.18, now * 0.3, seed)
		local bright = math.clamp(wave * 0.75 + ray * 0.5 - 0.1, 0.05, 1)

		local up = curtain.Up + math.sin(along * 5 - now * 0.07 + seed) * 36 + math.sin(along * 23 + now * 0.2) * 5
		local tall = curtain.Tall * (0.45 + 0.5 * wave + 0.35 * ray)
		local out = Vector3.new(math.cos(angle), 0, math.sin(angle))
		strip.Bottom.Position = out * away + Vector3.new(0, up, 0)
		strip.Top.Position = out * (away * 0.94) + Vector3.new(0, up + tall, 0)

		-- Each strip reaches over both neighbors, so the steps between them don't
		-- show. Where the line folds, strips pile up; each then gives less light.
		local even = curtain.Spread * (strip.Last - strip.First)
		local wide = math.max(math.abs(last - first), even * 0.4)
		local width = math.rad(wide) * away
		strip.Beam.Width0 = width * 3
		strip.Beam.Width1 = width * 3.2

		if (moves + index) % 2 == 1 and moves > 1 then
			continue -- how bright it is changes slowly, so every other move is enough
		end
		local ends = math.clamp(math.min(along, 1 - along) * 4.5, 0, 1)
		local glow = bright * math.clamp(wide / even, 0.45, 1.15) * ends * curtain.Strength * strength
		strip.Beam.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.05, 1 - math.min(0.2 * glow, 1)),
			NumberSequenceKeypoint.new(0.13, 1 - math.min(0.31 * glow, 1)),
			NumberSequenceKeypoint.new(0.35, 1 - math.min(0.16 * glow, 1)),
			NumberSequenceKeypoint.new(0.7, 1 - math.min(0.075 * glow, 1)),
			NumberSequenceKeypoint.new(1, 1),
		})
		if (moves + index) % RECOLOR == 0 or moves == 1 then
			local hue = math.clamp(curtain.Hue + math.noise(along * 4 + now * 0.03, seed) * 0.9, 0, 1)
			strip.Beam.Color = colorsOf(hue, bright)
		end
	end
end

-- Sparks of light in the air around you.
local function buildSparks(): (Part, ParticleEmitter)
	local box = Instance.new("Part")
	box.Name = "AuroraSparks"
	box.Anchored = true
	box.CanCollide = false
	box.CanQuery = false
	box.CanTouch = false
	box.Transparency = 1
	box.Size = Vector3.new(110, 34, 110)
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	sparks.Color = ColorSequence.new(GREEN[2], VIOLET[3])
	sparks.LightEmission = 1
	sparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.3, 0.32),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparks.Lifetime = NumberRange.new(4, 8)
	sparks.Speed = NumberRange.new(0.2, 0.9)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.Acceleration = Vector3.new(0, -0.12, 0)
	sparks.Rate = 22 * NatureController.quality()
	sparks.Parent = box
	return box, sparks
end

function AuroraController.init()
	local shown = 0 -- 0 = dark, 1 = full brightness
	local elapsed = 0
	local sparkBox: Part? = nil
	local sparks: ParticleEmitter? = nil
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
		-- The device turned out to be slower than when the lights came on.
		if anchor and NatureController.quality() < builtFor - 0.2 then
			anchor:Destroy()
			anchor = nil
			table.clear(strips)
			elapsed = STEP
		end
		local part = anchor or build()
		anchor = part
		if sparkBox == nil then
			sparkBox, sparks = buildSparks()
		end
		-- A shop or the launch may use the camera somewhere the sky doesn't belong.
		local camera = Workspace.CurrentCamera
		local elsewhere = camera ~= nil and Planet.isAt(camera.CFrame.Position)
		local hidden = elsewhere or (Ui.isFocused() and not Film.isOn()) -- the trailer films the lights
		local parent = if shown > 0 and not hidden then Workspace else nil
		part.Parent = parent
		if sparkBox then
			sparkBox.Parent = parent
		end
		if parent == nil or camera == nil then
			return
		end
		part.CFrame = CFrame.new(camera.CFrame.Position)
		if sparkBox and sparks then
			sparkBox.CFrame = CFrame.new(camera.CFrame.Position + Vector3.new(0, 8, 0))
			sparks.Enabled = shown > 0.4
		end
		elapsed += dt
		if elapsed >= STEP then
			elapsed = 0
			move(Workspace:GetServerTimeNow() % 36000, shown)
		end
	end)
end

return AuroraController
