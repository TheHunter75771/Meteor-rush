--!strict
--[[
	LaunchStage: the launch as it looks at the launch site.

	Makes a finished rocket from the models in ReplicatedStorage.RocketSite, so
	it also works for players who are still building, then moves it and its fire,
	smoke and steam. Shared/Launch says where everything is at each moment.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Launch = require(ReplicatedStorage.Shared.Launch)
local Rocket = require(ReplicatedStorage.Shared.Rocket)
local LaunchParts = require(script.Parent.LaunchParts)

local LaunchStage = {}

local SMOKE, SPARKS, FIRE = LaunchParts.SMOKE, LaunchParts.SPARKS, LaunchParts.FIRE
local emitter, hidden, flame, switch = LaunchParts.emitter, LaunchParts.hidden, LaunchParts.flame, LaunchParts.switch
local move, mover = LaunchParts.move, LaunchParts.mover

export type Stage = {
	Folder: Folder,
	Rocket: LaunchParts.Mover,
	Arm: LaunchParts.Mover?,
	Hinge: CFrame,
	Hoses: BasePart?,
	HosesAt: CFrame,
	HosesSize: Vector3,
	RocketAt: CFrame, -- the engines' foot before the launch
	PadAt: CFrame,
	Flame: LaunchParts.Flame,
	Fire: { ParticleEmitter }, -- on while the engines burn
	Ground: { ParticleEmitter }, -- smoke rolling away from the pad
	Wave: { ParticleEmitter }, -- dust the engines blow over the land in one go
	Frost: { ParticleEmitter }, -- ice that shakes loose from the cold tanks
	Blaze: ParticleEmitter, -- fire on the pad itself
	Mist: Part, -- the cone of mist around it at the speed of sound
	MistRing: ParticleEmitter,
	Steam: { ParticleEmitter },
	Clouds: ParticleEmitter,
	CloudPart: BasePart,
	Exhaust: BasePart,
	Glow: PointLight,
}

-- `shown` lists the groups this player still sees, which need no copy. `mine` are
-- the ones the player has built, so they can be stood on.
function LaunchStage.build(
	site: Instance,
	places: Instance,
	shown: { [string]: boolean },
	mine: { [string]: boolean }
): Stage?
	local padAt, rocketAt = places:GetAttribute("PadAt"), places:GetAttribute("RocketAt")
	local hinge = places:GetAttribute("ArmHinge")
	if typeof(padAt) ~= "CFrame" or typeof(rocketAt) ~= "CFrame" or typeof(hinge) ~= "CFrame" then
		return nil
	end
	local everything: Rocket.Owned = {}
	for _, piece in Config.Rocket.Pieces do
		everything[piece.Id] = true
	end
	local folder = Instance.new("Folder")
	folder.Name = "RocketLaunch"
	local flying: { Instance } = {}
	local arm: Instance? = nil
	local hoses: BasePart? = nil
	for name in Rocket.groups(everything) do
		local original = site:FindFirstChild(name)
		if shown[name] or original == nil then
			continue
		end
		local copy = original:Clone()
		local flies = table.find(Rocket.Flying, name) ~= nil
		for _, part in copy:GetDescendants() do
			if part:IsA("BasePart") and (flies or not mine[name]) then
				part.CanCollide = false
			end
		end
		copy.Parent = folder
		if flies then
			table.insert(flying, copy)
		elseif name == "Tower" then
			arm = copy:FindFirstChild("Arm")
		elseif name == "Umbilicals" then
			hoses = copy:FindFirstChildWhichIsA("BasePart")
		end
	end

	-- Fire under the engines, and the smoke it leaves behind.
	local exhaust = hidden(folder, "Exhaust", Vector3.new(6, 1, 6), rocketAt)
	local down = Enum.NormalId.Bottom
	local white = Color3.fromRGB(236, 234, 230)
	local fire = {
		emitter(exhaust, {
			Texture = FIRE,
			From = Color3.fromRGB(255, 236, 170),
			To = Color3.fromRGB(255, 110, 30),
			Small = 6,
			Big = 11,
			Clear = 0.15,
			Life = NumberRange.new(0.3, 0.6),
			Speed = NumberRange.new(60, 80),
			Spread = 5,
			Rate = 70,
			Side = down,
			Glow = 1,
		}),
		emitter(exhaust, {
			Texture = SPARKS,
			From = Color3.fromRGB(255, 220, 140),
			To = Color3.fromRGB(255, 120, 40),
			Small = 1.6,
			Big = 0.4,
			Clear = 0.1,
			Life = NumberRange.new(0.5, 1.1),
			Speed = NumberRange.new(50, 90),
			Spread = 14,
			Rate = 30,
			Side = down,
			Glow = 1,
		}),
		emitter(exhaust, {
			Texture = SMOKE,
			From = Color3.fromRGB(255, 214, 170),
			To = Color3.fromRGB(196, 194, 192),
			Small = 6,
			Big = 20,
			Clear = 0.25,
			Fade = 0.25,
			Life = NumberRange.new(2.5, 5),
			Speed = NumberRange.new(22, 34),
			Spread = 9,
			Rate = 45,
			Side = down,
			Glow = 0.15,
			Drag = 1.2,
		}),
	}
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(255, 176, 96)
	glow.Range = 60
	glow.Brightness = 0
	glow.Shadows = false
	glow.Parent = exhaust

	-- Smoke rolls out of the flame trench at the back and around the pad.
	local ground: { ParticleEmitter } = {}
	local function roll(cframe: CFrame, size: Vector3, speed: number, rate: number)
		table.insert(
			ground,
			emitter(hidden(folder, "PadSmoke", size, padAt * cframe * CFrame.Angles(math.rad(9), 0, 0)), {
				Texture = SMOKE,
				From = Color3.fromRGB(252, 238, 222),
				To = white,
				Small = 9,
				Big = 34,
				Clear = 0.25,
				Fade = 0.3,
				Life = NumberRange.new(3, 5.5),
				Speed = NumberRange.new(speed * 0.7, speed),
				Spread = 11,
				Rate = rate,
				Side = Enum.NormalId.Front,
				Drag = 1,
				Lift = 1.5,
			})
		)
	end
	roll(CFrame.new(0, 3, 22) * CFrame.Angles(0, math.rad(180), 0), Vector3.new(10, 6, 1), 74, 40)
	for _, side in { -125, -75, -25, 125 } do
		-- Not through the trench, which has its own, and not toward the film's cameras
		-- (at 50 degrees), or the smoke hides the whole rocket.
		local angle = math.rad(side)
		roll(CFrame.Angles(0, angle, 0) * CFrame.new(0, 5, -10), Vector3.new(9, 2, 1), 40, 11)
	end

	-- Fire that splashes off the pad until the rocket is clear of it.
	local blaze = emitter(hidden(folder, "Blaze", Vector3.new(9, 1, 9), rocketAt * CFrame.new(0, -3.5, 0)), {
		Texture = FIRE,
		From = Color3.fromRGB(255, 226, 150),
		To = Color3.fromRGB(255, 104, 30),
		Small = 5,
		Big = 11,
		Clear = 0.25,
		Life = NumberRange.new(0.3, 0.65),
		Speed = NumberRange.new(10, 24),
		Spread = 80,
		Rate = 90,
		Side = Enum.NormalId.Top,
		Glow = 1,
	})

	-- The first blast sweeps the dust off the land all around.
	local wave: { ParticleEmitter } = {}
	for i = 2, 7 do -- the first two would blow into the film's cameras
		local at = padAt * CFrame.Angles(0, math.rad(i * 45 + 20), 0) * CFrame.new(0, 2, -22)
		table.insert(
			wave,
			emitter(hidden(folder, "Wave", Vector3.new(16, 1, 1), at), {
				Texture = SMOKE,
				From = Color3.fromRGB(206, 192, 168),
				To = Color3.fromRGB(226, 218, 204),
				Small = 5,
				Big = 17,
				Clear = 0.45,
				Life = NumberRange.new(1.6, 2.8),
				Speed = NumberRange.new(55, 85),
				Spread = 8,
				Rate = 26,
				Side = Enum.NormalId.Front,
				Drag = 1.3,
				Lift = 1,
			})
		)
	end
	local frost: { ParticleEmitter } = {}
	for i = 0, 2 do
		local angle = math.rad(i * 120 + 30)
		local at = rocketAt * CFrame.Angles(0, angle, 0) * CFrame.new(0, 40, -5.2)
		table.insert(
			frost,
			emitter(hidden(folder, "Frost", Vector3.new(6, 30, 0.4), at), {
				Texture = SPARKS,
				From = Color3.new(1, 1, 1),
				To = Color3.fromRGB(214, 234, 250),
				Small = 0.9,
				Big = 0.5,
				Clear = 0,
				Life = NumberRange.new(1, 2),
				Speed = NumberRange.new(1, 4),
				Spread = 40,
				Rate = 40,
				Side = Enum.NormalId.Front,
				Lift = -46,
			})
		)
	end
	local mist = hidden(folder, "Mist", Vector3.new(19, 2, 19), rocketAt)
	local mistRing = emitter(mist, {
		Texture = SMOKE,
		From = Color3.new(1, 1, 1),
		To = Color3.new(1, 1, 1),
		Small = 7,
		Big = 15,
		Clear = 0.55,
		Life = NumberRange.new(0.35, 0.6),
		Speed = NumberRange.new(5, 14),
		Spread = 60,
		Rate = 170,
		Side = down,
	})

	-- Cold gas hisses from the rocket's side until it leaves.
	local steam: { ParticleEmitter } = {}
	for i, height in { 16, 33, 58 } do
		local side = CFrame.Angles(0, math.rad(({ 40, -50, 25 })[i]), 0)
		local vent =
			hidden(folder, "Vent", Vector3.one, rocketAt * CFrame.new(0, height, 0) * side * CFrame.new(0, 0, -5))
		table.insert(
			steam,
			emitter(vent, {
				Texture = SMOKE,
				From = Color3.new(1, 1, 1),
				To = Color3.fromRGB(232, 240, 248),
				Small = 1,
				Big = 7,
				Clear = 0.45,
				Life = NumberRange.new(1.2, 2.2),
				Speed = NumberRange.new(9, 15),
				Spread = 10,
				Rate = 16,
				Side = Enum.NormalId.Front,
				Drag = 1.5,
				Lift = -5,
			})
		)
	end

	-- Clouds it flies through. The part stays above the rocket and leaves them hanging.
	local cloudPart = hidden(folder, "CloudMaker", Vector3.new(130, 1, 130), rocketAt)
	local clouds = emitter(cloudPart, {
		Texture = SMOKE,
		From = Color3.new(1, 1, 1),
		To = Color3.fromRGB(240, 246, 252),
		Small = 40,
		Big = 58,
		Clear = 0.5,
		Life = NumberRange.new(1.6, 2.2),
		Speed = NumberRange.new(0, 3),
		Spread = 180,
		Rate = 70,
		Side = Enum.NormalId.Top,
	})

	folder.Parent = Workspace
	return {
		Folder = folder,
		Rocket = mover(flying),
		Arm = if arm then mover({ arm }) else nil,
		Hinge = hinge,
		Hoses = hoses,
		HosesAt = if hoses then hoses.CFrame else CFrame.identity,
		HosesSize = if hoses then hoses.Size else Vector3.one,
		RocketAt = rocketAt,
		PadAt = padAt,
		Flame = flame(folder, {
			Edge = Color3.fromRGB(255, 124, 26),
			Core = Color3.fromRGB(255, 250, 232),
			Width = 11,
			Length = 66,
			Tail = 0.6,
			Strength = 1.6,
			Glow = 0.12, -- it has to stand out against a bright sky
		}),
		Fire = fire,
		Ground = ground,
		Wave = wave,
		Frost = frost,
		Blaze = blaze,
		Mist = mist,
		MistRing = mistRing,
		Steam = steam,
		Clouds = clouds,
		CloudPart = cloudPart,
		Exhaust = exhaust,
		Glow = glow,
	}
end

function LaunchStage.update(stage: Stage, t: number)
	local by = Launch.flight(t)
	local thrust = Launch.thrust(t)
	local up = Launch.height(t)
	local foot = stage.RocketAt * by
	if t >= Launch.Fire then
		move(stage.Rocket, stage.RocketAt, by)
	end
	if stage.Arm then
		move(stage.Arm, stage.Hinge, CFrame.Angles(0, -math.rad(Launch.arm(t)), 0))
	end

	-- The hoses shorten toward the tower, which is on their right.
	local hoses = stage.Hoses
	if hoses then
		local left = 1 - 0.85 * Launch.hoses(t)
		local size = stage.HosesSize
		hoses.Size = Vector3.new(size.X * left, size.Y, size.Z)
		-- Measured along the pad, because an uploaded piece is turned around.
		local aside = stage.PadAt:VectorToWorldSpace(Vector3.new(size.X * (1 - left) / 2, 0, 0))
		hoses.CFrame = stage.HosesAt + aside
	end

	stage.Exhaust.CFrame = foot
	stage.Glow.Brightness = 4 * thrust * (0.85 + 0.15 * math.noise(t * 14, 2.3))
	-- On the pad there is no room for a long flame: it is a wide ball of fire at first.
	LaunchParts.burn(
		stage.Flame,
		foot * CFrame.new(0, 0.8, 0),
		thrust,
		math.clamp(0.2 + up / 30, 0, 1),
		t,
		Launch.air(t)
	)
	switch(stage.Fire, thrust > 0)
	switch(stage.Ground, thrust > 0 and up < 170)
	switch(stage.Steam, t < Launch.Lift)
	switch(stage.Wave, t > Launch.Fire + 0.5 and t < Launch.Lift + 0.5)
	switch(stage.Frost, t > Launch.Lift - 0.3 and t < Launch.Lift + 2)
	for _, item in stage.Frost do
		local part = item.Parent :: BasePart
		part.CFrame += Vector3.yAxis * (foot.Y + 40 - part.Position.Y)
	end
	local mist = Launch.vapor(t)
	stage.Mist.CFrame = foot * CFrame.new(0, 47 - 5 * mist, 0)
	stage.MistRing.Enabled = mist > 0.3
	stage.Blaze.Enabled = thrust > 0 and up < 16

	local cloudy = t > Launch.Space - 2.6
	stage.CloudPart.CFrame = foot * CFrame.new(0, 175, 0)
	stage.Clouds.Enabled = cloudy and t < Launch.Space
end

-- The rocket is out of sight. What stands on the site stays until the launch ends.
function LaunchStage.vanish(stage: Stage)
	switch(stage.Fire, false)
	switch(stage.Ground, false)
	switch(stage.Steam, false)
	switch(stage.Wave, false)
	switch(stage.Frost, false)
	stage.Clouds.Enabled = false
	stage.MistRing.Enabled = false
	stage.Blaze.Enabled = false
	stage.Glow.Brightness = 0
	LaunchParts.burn(stage.Flame, stage.RocketAt, 0, 1, 0)
	for _, part in stage.Rocket.Parts do
		part:Destroy()
	end
end

function LaunchStage.destroy(stage: Stage)
	stage.Folder:Destroy()
end

return LaunchStage
