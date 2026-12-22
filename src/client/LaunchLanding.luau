--!strict
--[[
	LaunchLanding: the last act of the trip, which only the pilot sees. The lander
	falls through Vesper's sky, brakes on its engine and sets down on the platform.

	It ends exactly where the lander on the platform always stands. That one is out
	of sight until then, so nothing changes when the player takes over. Everything
	is measured from the middle of the platform (Shared/Launch).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Launch = require(ReplicatedStorage.Shared.Launch)
local LaunchParts = require(script.Parent.LaunchParts)

local LaunchLanding = {}

local settings = Config.Planet
local DUST = Color3.fromRGB(150, 138, 146)

export type Landing = {
	Folder: Folder,
	At: CFrame,
	Lander: LaunchParts.Mover,
	Ramp: LaunchParts.Mover?, -- folded up against the door until it stands
	Still: { BasePart }, -- the lander that always stands there, hidden for now
	Sign: BillboardGui?,
	Heat: LaunchParts.Flame,
	Bow: ParticleEmitter,
	HeatTrail: { ParticleEmitter },
	Fire: LaunchParts.Flame,
	FireSparks: ParticleEmitter,
	Glow: PointLight,
	Dust: { ParticleEmitter },
	Steam: ParticleEmitter,
	Door: PointLight,
	Cooled: boolean,
	Touched: boolean,
}

-- The middle of the platform (PlanetBuilder puts it on the ground at LandingSite).
function LaunchLanding.site(): CFrame
	return CFrame.new(settings.Center + settings.LandingSite + Vector3.new(0, settings.Ground + 1.35, 0))
end

local function hideStill(at: CFrame): ({ BasePart }, BillboardGui?)
	local still: { BasePart } = {}
	local sign: BillboardGui? = nil
	local map = Workspace:FindFirstChild("Map")
	for _, part in (map or Workspace):GetDescendants() do
		if
			part:IsA("BasePart")
			and part.Name:sub(1, 6) == "Lander"
			and (part.Position - at.Position).Magnitude < 40
		then
			table.insert(still, part)
			part.LocalTransparencyModifier = 1
			sign = sign or part:FindFirstChildWhichIsA("BillboardGui", true)
		end
	end
	if sign then
		sign.Enabled = false
	end
	return still, sign
end

function LaunchLanding.build(site: Instance): Landing?
	local original = site:FindFirstChild("Lander")
	if original == nil then
		return nil
	end
	local at = LaunchLanding.site()
	local folder = Instance.new("Folder")
	folder.Name = "LaunchLanding"
	local copy = original:Clone()
	copy.Parent = folder
	local ramp = Instance.new("Folder")
	ramp.Name = "Ramp"
	for _, part in copy:GetChildren() do
		if Launch.RampParts[part.Name] then
			part.Parent = ramp
		end
	end
	ramp.Parent = folder

	-- The hot air it falls through, all around its belly and up behind it.
	local belly = LaunchParts.hidden(folder, "Belly", Vector3.new(9, 1, 9), at)
	local heat = LaunchParts.flame(folder, {
		Edge = Color3.fromRGB(255, 84, 36),
		Core = Color3.fromRGB(255, 226, 180),
		Width = 21,
		Length = 80,
		Tail = 0.7,
		Strength = 0.75,
		Soft = true,
		Glow = 0.6,
		Bright = 1.25,
	})
	-- The air piles up in front of it, and that is where it is hottest.
	local bow = LaunchParts.emitter(LaunchParts.hidden(folder, "Bow", Vector3.one * 2, at), {
		Texture = LaunchParts.SMOKE,
		From = Color3.fromRGB(255, 214, 160),
		To = Color3.fromRGB(255, 104, 44),
		Small = 9,
		Big = 14,
		Clear = 0.88,
		Life = NumberRange.new(0.16, 0.3),
		Speed = NumberRange.new(0, 0),
		Spread = 0,
		Rate = 40,
		Side = Enum.NormalId.Bottom,
		Glow = 0.8,
	})
	bow.LockedToPart = true
	bow.Brightness = 1.4
	local heatSparks = LaunchParts.emitter(belly, {
		Texture = LaunchParts.SPARKS,
		From = Color3.fromRGB(255, 230, 170),
		To = Color3.fromRGB(255, 120, 50),
		Small = 2,
		Big = 0.6,
		Clear = 0,
		Life = NumberRange.new(0.5, 1.3),
		Speed = NumberRange.new(50, 110),
		Spread = 16,
		Rate = 70,
		Side = Enum.NormalId.Bottom,
		Glow = 1,
	})
	local heatFire = LaunchParts.emitter(belly, {
		Texture = LaunchParts.FIRE,
		From = Color3.fromRGB(255, 160, 80),
		To = Color3.fromRGB(255, 70, 24),
		Small = 9,
		Big = 4,
		Clear = 0.76,
		Life = NumberRange.new(0.4, 1),
		Speed = NumberRange.new(60, 95),
		Spread = 7,
		Rate = 110,
		Side = Enum.NormalId.Bottom,
		Glow = 1,
	})
	local fire = LaunchParts.flame(folder, {
		Edge = Color3.fromRGB(255, 120, 40),
		Core = Color3.fromRGB(255, 250, 232),
		Width = 6.4,
		Length = 34,
		Tail = 0.5,
		Strength = 1,
		Glow = 0.9,
	})
	local fireSparks = LaunchParts.emitter(belly, {
		Texture = LaunchParts.FIRE,
		From = Color3.fromRGB(255, 230, 170),
		To = Color3.fromRGB(255, 120, 50),
		Small = 2.6,
		Big = 4.4,
		Clear = 0.3,
		Life = NumberRange.new(0.2, 0.45),
		Speed = NumberRange.new(34, 48),
		Spread = 6,
		Rate = 60,
		Side = Enum.NormalId.Bottom,
		Glow = 1,
	})
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(255, 176, 96)
	glow.Range = 60
	glow.Brightness = 0
	glow.Parent = belly

	-- Dust that races away over the platform and the ground around it.
	local dust: { ParticleEmitter } = {}
	for i = 0, 7 do
		local from = at * CFrame.Angles(0, math.rad(i * 45 + 22), 0) * CFrame.new(0, 0.6, -5)
		dust[i + 1] = LaunchParts.emitter(LaunchParts.hidden(folder, "Dust", Vector3.new(6, 0.4, 1), from), {
			Texture = LaunchParts.SMOKE,
			From = DUST:Lerp(Color3.fromRGB(255, 200, 150), 0.12),
			To = DUST,
			Small = 2,
			Big = 15,
			Clear = 0.2,
			Fade = 0.2,
			Life = NumberRange.new(1.6, 3.4),
			Speed = NumberRange.new(26, 44),
			Spread = 7,
			Rate = 30,
			Side = Enum.NormalId.Front,
			Drag = 1.1,
			Lift = 0.8,
		})
	end
	local steam = LaunchParts.emitter(belly, {
		Texture = LaunchParts.SMOKE,
		From = Color3.new(1, 1, 1),
		To = Color3.fromRGB(226, 230, 244),
		Small = 0.8,
		Big = 5,
		Clear = 0.5,
		Life = NumberRange.new(1, 2.2),
		Speed = NumberRange.new(5, 12),
		Spread = 80,
		Rate = 0,
		Side = Enum.NormalId.Bottom,
		Drag = 1.5,
	})
	local lamp = LaunchParts.hidden(folder, "DoorLight", Vector3.one, at * CFrame.new(0, 7, -4.6))
	local door = Instance.new("PointLight")
	door.Color = Color3.fromRGB(255, 214, 150)
	door.Range = 22
	door.Brightness = 0
	door.Parent = lamp

	local still, sign = hideStill(at)
	folder.Parent = Workspace
	return {
		Folder = folder,
		At = at,
		Lander = LaunchParts.mover({ copy }),
		Ramp = if #ramp:GetChildren() > 0 then LaunchParts.mover({ ramp }) else nil,
		Still = still,
		Sign = sign,
		Heat = heat,
		Bow = bow,
		HeatTrail = { heatSparks, heatFire },
		Fire = fire,
		FireSparks = fireSparks,
		Glow = glow,
		Dust = dust,
		Steam = steam,
		Door = door,
		Cooled = false,
		Touched = false,
	}
end

function LaunchLanding.update(landing: Landing, l: number)
	local at = landing.At
	local spot = Launch.descent(l)
	local foot = at * spot
	-- The pieces are measured from the zero point, where they were built.
	LaunchParts.move(landing.Lander, CFrame.identity, foot)
	if landing.Ramp then
		LaunchParts.move(landing.Ramp, CFrame.identity, foot * Launch.unfoldRamp(l))
	end

	local heat = Launch.heat(l)
	local belly = landing.Glow.Parent :: BasePart
	if heat > 0 then
		-- The fire streams up behind it, against the way it falls.
		local way = (Launch.descent(l + 0.05).Position - spot.Position).Unit
		local nose = foot.Position + at:VectorToWorldSpace(way) * 4 + foot.UpVector * 5
		local along = CFrame.lookAt(nose, nose + at:VectorToWorldSpace(way)) * CFrame.Angles(math.rad(-90), 0, 0)
		LaunchParts.burn(landing.Heat, along * CFrame.new(0, 5, 0), heat, 1, l)
		belly.CFrame = along
		local front = landing.Bow.Parent :: BasePart
		front.CFrame = CFrame.new(nose)
	else
		LaunchParts.burn(landing.Heat, foot, 0, 1, l)
		belly.CFrame = foot * CFrame.new(0, 1.6, 0)
	end
	LaunchParts.switch(landing.HeatTrail, heat > 0)
	landing.Bow.Enabled = heat > 0.35
	if heat == 0 and not landing.Cooled then
		landing.Cooled = true
		for _, item in landing.HeatTrail do
			item:Clear() -- the view has cut away from it
		end
		landing.Bow:Clear()
	end

	local brake = Launch.brake(l)
	local height = spot.Position.Y
	LaunchParts.burn(landing.Fire, foot * CFrame.new(0, 1.8, 0), brake, math.clamp(height / 22, 0.14, 1), l)
	landing.FireSparks.Enabled = brake > 0 and heat < 0.3 and height > 5
	landing.Glow.Brightness = 1.8 * math.max(brake, heat) * (0.85 + 0.2 * math.noise(l * 14, 2.3))
	LaunchParts.switch(landing.Dust, brake > 0 and height < 55)
	landing.Door.Brightness = 2.4 * Launch.ease(l, Launch.Touch + 1, Launch.Touch + 1.8)
	if not landing.Touched and l >= Launch.Touch + 0.1 then
		landing.Touched = true
		landing.Steam:Emit(36)
	end
end

function LaunchLanding.destroy(landing: Landing)
	for _, part in landing.Still do
		part.LocalTransparencyModifier = 0
	end
	if landing.Sign then
		landing.Sign.Enabled = true
	end
	landing.Folder:Destroy()
end

return LaunchLanding
