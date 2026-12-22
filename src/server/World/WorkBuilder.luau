--!strict
--[[
	WorkBuilder: the parts that work on the ore, out on the open belt in front
	of each machine, where everyone can see them.

	  Crusher   two toothed jaws that snap shut on each rock
	  Washer    a shower and two spinning brushes
	  Sorter    a magnet on a gantry that carries rich nuggets to the bins
	  Smelter   blowtorches, and a gate that lifts for each piece
	  Engine    coils that send lightning into the metal (Overdrive Engine)
	  Polisher  two spinning wheels that dip onto the metal
	  Press     a forge hammer
	  Motor     four rubber wheels that shoot the bars along (Belt Motor)

	This only builds them. BeltWorks, on each player's device, moves them in
	time with the ore that passes.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Layout = require(ReplicatedStorage.Shared.RefineryLayout)
local MeshKit = require(script.Parent.MeshKit)
local WorldParts = require(script.Parent.WorldParts)

local WorkBuilder = {}

local add = WorldParts.detail
local place = MeshKit.place
local work = MeshKit.work

local METAL = Enum.Material.Metal
local PAINT = Enum.Material.SmoothPlastic
local NEON = Enum.Material.Neon

local STEEL = Color3.fromRGB(96, 102, 110)
local DARK = Color3.fromRGB(44, 46, 52)
local PALE = Color3.fromRGB(176, 181, 188)
local STAINLESS = Color3.fromRGB(196, 203, 209)
local YELLOW = Color3.fromRGB(226, 176, 44)
local RED = Color3.fromRGB(176, 40, 34)
local COPPER = Color3.fromRGB(196, 112, 66)
local WORK_OFF = Color3.fromRGB(80, 66, 56)

local BIG: MeshKit.Options = { Shadow = true }
local HIDDEN: WorldParts.DetailOptions = { Transparency = 1 }
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90))
local BELT = Layout.BeltTop - 0.1 -- the belt's surface, measured from `at` below

local function turned(degrees: number): CFrame
	return CFrame.Angles(0, math.rad(degrees), 0)
end

-- Stops players from walking through a post.
local function post(parent: Instance, at: CFrame, size: Vector3)
	add(
		parent,
		"WorkStop",
		size,
		at * CFrame.new(0, size.Y / 2, 0),
		STEEL,
		METAL,
		{ Solid = true, Transparency = 1, Shadow = false }
	)
end

-- Marks a burst or a sound that goes off each time ore passes machine `id`.
local function onHit(effect: Instance, id: string, count: number)
	effect:SetAttribute("HitId", id)
	effect:SetAttribute("HitCount", count)
	CollectionService:AddTag(effect, "RefineryHit")
end

type Burst = {
	Texture: string,
	Color: Color3,
	Count: number,
	Size: number,
	Speed: number,
	Spread: number,
	Fall: number, -- studs per second squared; below 0 it drops
	Life: number,
	Glow: boolean,
}
local SPARKS = "rbxasset://textures/particles/fire_sparks_main.dds"
local GLITTER = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"

local function burst(parent: Instance, at: CFrame, id: string, look: Burst)
	local from = add(parent, "HitPoint", Vector3.new(1.6, 0.3, 1.2), at, DARK, PAINT, HIDDEN)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "Burst"
	emitter.Texture = look.Texture
	emitter.Color = ColorSequence.new(look.Color)
	emitter.LightEmission = if look.Glow then 1 else 0
	emitter.LightInfluence = if look.Glow then 0 else 1
	emitter.Size = if look.Texture == SMOKE
		then NumberSequence.new(look.Size * 0.4, look.Size)
		else NumberSequence.new(look.Size, 0)
	emitter.Transparency = if look.Texture == SMOKE then NumberSequence.new(0.55, 1) else NumberSequence.new(0)
	emitter.Lifetime = NumberRange.new(look.Life * 0.6, look.Life)
	emitter.Speed = NumberRange.new(look.Speed * 0.5, look.Speed)
	emitter.SpreadAngle = Vector2.new(look.Spread, look.Spread)
	emitter.Acceleration = Vector3.new(0, look.Fall, 0)
	emitter.Enabled = false
	emitter.Parent = from
	onHit(emitter, id, look.Count)
	return from
end

local function sound(parent: BasePart, id: string, soundId: string, speed: number, volume: number)
	local hit = Instance.new("Sound")
	hit.Name = "HitSound"
	hit.SoundId = soundId
	hit.PlaybackSpeed = speed
	hit.Volume = volume * Config.Refinery.WorkVolume
	hit.RollOffMode = Enum.RollOffMode.InverseTapered
	hit.RollOffMinDistance = 8
	hit.RollOffMaxDistance = 60
	hit.Parent = parent
	onHit(hit, id, 1)
end

-- Machines ---------------------------------------------------------------------------

type Make = (parent: Instance, at: CFrame, z: number, color: Color3) -> ()

local MACHINES: { [string]: Make } = {
	RefinerySpeed = function(parent, at, z, color)
		place(parent, "JawFrame", at, color:Lerp(DARK, 0.35), METAL, BIG)
		for _, side in { -1, 1 } do
			post(parent, at * CFrame.new(side * 6, 0, 0), Vector3.new(2.6, 4.8, 2.2))
			-- Shut, its teeth almost meet those of the other jaw.
			local shut = at * CFrame.new(side * 0.5, BELT + 1.4, 0)
			local jaw = place(parent, "JawPlate", shut * turned(if side > 0 then 0 else 180), PALE, METAL, BIG)
			if jaw then
				work(jaw, { Kind = "Jaw", Home = shut, Z = z, Side = side })
			end
		end
		local point = burst(parent, at * CFrame.new(0, BELT + 1.4, 0), "RefinerySpeed", {
			Texture = SPARKS,
			Color = Color3.fromRGB(205, 150, 255),
			Count = 14,
			Size = 0.5,
			Speed = 16,
			Spread = 70,
			Fall = -45,
			Life = 0.6,
			Glow = true,
		})
		burst(parent, at * CFrame.new(0, BELT + 1.2, 0), "RefinerySpeed", {
			Texture = SMOKE,
			Color = Color3.fromRGB(150, 138, 156),
			Count = 5,
			Size = 3.4,
			Speed = 4,
			Spread = 80,
			Fall = 2,
			Life = 0.9,
			Glow = false,
		})
		sound(point, "RefinerySpeed", Config.Sounds.BuildClank, 0.65, 1)
	end,

	Washer = function(parent, at, z, color)
		place(parent, "WashArch", at, STAINLESS, METAL, BIG)
		for _, side in { -1, 1 } do
			post(parent, at * CFrame.new(side * 4.9, 0, 0), Vector3.new(1, 7.6, 4.4))
			local home = at * CFrame.new(side * 2.1, BELT + 1.75, 0)
			local brush = place(
				parent,
				"BrushRoller",
				home * UPRIGHT,
				color,
				Enum.Material.Fabric,
				{ Scale = Vector3.new(0.36, 0.9, 0.9), Shadow = true }
			)
			if brush then
				work(brush, { Kind = "Brush", Home = home, Z = z, Side = side, Turn = UPRIGHT, Spin = side * 11 })
			end
		end
		-- The shower runs all the time and splashes when ore goes through.
		local shower = add(parent, "Shower", Vector3.new(5, 0.2, 4), at * CFrame.new(0, 7, 0), DARK, PAINT, HIDDEN)
		local drops = Instance.new("ParticleEmitter")
		drops.Name = "Drops"
		drops.Texture = SPARKS
		drops.Color = ColorSequence.new(Color3.fromRGB(180, 222, 245))
		drops.LightEmission = 0.5
		drops.Size = NumberSequence.new(0.35, 0.2)
		drops.Lifetime = NumberRange.new(0.3, 0.38)
		drops.Rate = 70
		drops.Speed = NumberRange.new(8, 10)
		drops.EmissionDirection = Enum.NormalId.Bottom
		drops.SpreadAngle = Vector2.new(6, 6)
		drops.Acceleration = Vector3.new(0, -30, 0)
		drops.Enabled = false
		drops:SetAttribute("WhileWorking", true)
		drops.Parent = shower
		burst(parent, at * CFrame.new(0, BELT + 0.8, 0), "Washer", {
			Texture = SPARKS,
			Color = Color3.fromRGB(190, 228, 248),
			Count = 16,
			Size = 0.45,
			Speed = 13,
			Spread = 75,
			Fall = -40,
			Life = 0.6,
			Glow = true,
		})
	end,

	Sorter = function(parent, at, z, color)
		place(parent, "MagnetGantry", at, YELLOW, METAL, BIG)
		for _, side in { -1, 1 } do
			post(parent, at * CFrame.new(side * 12, 0, 0), Vector3.new(1, 10.4, 2.4))
		end
		local rail = at * CFrame.new(0, 10.84, 0)
		local trolley = place(parent, "MagnetTrolley", rail, STEEL, METAL, BIG)
		if trolley then
			work(trolley, { Kind = "Trolley", Home = rail, Z = z })
		end
		-- Where the magnet touches the ore.
		local touch = at * CFrame.new(0, BELT + 1, 0)
		local magnet = place(parent, "MagnetHead", touch, RED, METAL, BIG)
		if magnet then
			work(magnet, { Kind = "Magnet", Home = touch, Z = z })
		end
		local ring = add(
			parent,
			"MagnetGlow",
			Vector3.new(0.12, 2.2, 2.2),
			touch * CFrame.new(0, 0.02, 0) * UPRIGHT,
			WORK_OFF,
			NEON,
			{ Shape = Enum.PartType.Cylinder }
		)
		ring:SetAttribute("WorkColor", color)
		work(ring, { Kind = "Magnet", Home = touch, Z = z })
	end,

	Smelter = function(parent, at, z, _color)
		place(parent, "TorchStand", at, STEEL, METAL, BIG)
		for _, side in { -1, 1 } do
			post(parent, at * CFrame.new(side * 6.6, 0, 0), Vector3.new(3.4, 5.6, 4))
			for _, along in { -1.2, 1.2 } do
				-- A steady flame at the tip of each torch.
				local tip = Vector3.new(side * 3.2, 4.05, along * 0.7)
				local aim = CFrame.lookAt(tip, Vector3.new(0, BELT + 0.5, along * 0.35))
				local flame = add(
					parent,
					"TorchFlame",
					Vector3.new(0.5, 0.5, 0.2),
					at * aim,
					WORK_OFF,
					NEON,
					{ Shape = Enum.PartType.Ball }
				)
				flame:SetAttribute("WorkColor", Color3.fromRGB(255, 170, 70))
				local fire = Instance.new("ParticleEmitter")
				fire.Name = "Jet"
				fire.Texture = "rbxasset://textures/particles/fire_main.dds"
				fire.Color = ColorSequence.new(Color3.fromRGB(255, 210, 120), Color3.fromRGB(255, 80, 30))
				fire.LightEmission = 1
				fire.LightInfluence = 0
				fire.Size = NumberSequence.new(0.5, 1.5)
				fire.Transparency = NumberSequence.new(0.2, 1)
				fire.Lifetime = NumberRange.new(0.16, 0.24)
				fire.Rate = 26
				fire.Speed = NumberRange.new(12, 15)
				fire.EmissionDirection = Enum.NormalId.Front
				fire.SpreadAngle = Vector2.new(5, 5)
				fire.Enabled = false
				fire:SetAttribute("WhileWorking", true)
				fire.Parent = flame
			end
		end
		burst(parent, at * CFrame.new(0, BELT + 0.8, 0), "Smelter", {
			Texture = SPARKS,
			Color = Color3.fromRGB(255, 170, 70),
			Count = 12,
			Size = 0.45,
			Speed = 11,
			Spread = 60,
			Fall = -18,
			Life = 0.8,
			Glow = true,
		})
		-- The gate on the furnace's mouth.
		local mouth = Layout.SmelterZ + 6.5
		local gate = at * CFrame.new(0, 0, mouth - z)
		place(parent, "GateFrame", gate, STEEL, METAL, BIG)
		local shut = gate * CFrame.new(0, BELT + 0.75, 0)
		local plate = place(
			parent,
			"FurnaceGate",
			shut,
			DARK:Lerp(COPPER, 0.25),
			Enum.Material.CorrodedMetal,
			{ Shadow = true, Scale = Vector3.new(0.95, 1, 1) }
		)
		if plate then
			work(plate, { Kind = "Gate", Home = shut, Z = mouth })
		end
	end,

	OverdriveEngine = function(parent, at, z, color)
		for _, side in { -1, 1 } do
			local foot = at * CFrame.new(side * 5.3, 0, 0)
			place(parent, "CoilTower", foot, COPPER, METAL, BIG)
			post(parent, foot, Vector3.new(1.8, 7, 1.8))
			local tip = foot * CFrame.new(0, 7.1, 0)
			local ball =
				add(parent, "CoilBall", Vector3.new(1.6, 1.6, 1.6), tip, WORK_OFF, NEON, { Shape = Enum.PartType.Ball })
			ball:SetAttribute("WorkColor", color:Lerp(Color3.new(1, 1, 1), 0.3))
			work(ball, { Kind = "Coil", Home = tip, Z = z, Side = side })
		end
		burst(parent, at * CFrame.new(0, BELT + 0.8, 0), "OverdriveEngine", {
			Texture = GLITTER,
			Color = color,
			Count = 10,
			Size = 0.6,
			Speed = 9,
			Spread = 80,
			Fall = 0,
			Life = 0.6,
			Glow = true,
		})
	end,

	Polisher = function(parent, at, z, color)
		place(parent, "BuffFrame", at, STAINLESS, METAL, BIG)
		for _, side in { -1, 1 } do
			post(parent, at * CFrame.new(side * 4.9, 0, 0), Vector3.new(0.9, 9, 7.4))
		end
		for k, along in { 1.7, -1.7 } do
			-- Down, the wheel rests on the metal.
			local down = at * CFrame.new(0, BELT + 1.95, along)
			local arm = place(parent, "BuffArm", down * turned(if k == 1 then 0 else 180), STEEL, METAL, BIG)
			if arm then
				work(arm, { Kind = "Buff", Home = down, Z = z + along })
			end
			local wheel = place(parent, "BuffWheel", down, color:Lerp(PALE, 0.25), Enum.Material.Fabric, BIG)
			if wheel then
				work(wheel, { Kind = "Buff", Home = down, Z = z + along, Spin = 16 })
			end
		end
		burst(parent, at * CFrame.new(0, BELT + 0.8, 0.6), "Polisher", {
			Texture = SPARKS,
			Color = Color3.fromRGB(255, 240, 190),
			Count = 14,
			Size = 0.4,
			Speed = 18,
			Spread = 35,
			Fall = -30,
			Life = 0.6,
			Glow = true,
		})
		burst(parent, at * CFrame.new(0, BELT + 0.9, -2), "Polisher", {
			Texture = GLITTER,
			Color = color,
			Count = 7,
			Size = 0.8,
			Speed = 4,
			Spread = 80,
			Fall = 0,
			Life = 0.9,
			Glow = true,
		})
	end,

	Press = function(parent, at, z, color)
		place(parent, "StampFrame", at, color:Lerp(DARK, 0.5), METAL, BIG)
		for _, side in { -1, 1 } do
			post(parent, at * CFrame.new(side * 5.5, 0, 0), Vector3.new(1.8, 9.4, 6.4))
		end
		-- Down, it has squeezed the metal into a flat bar.
		local down = at * CFrame.new(0, BELT + 0.95, 0)
		local head = place(parent, "StampHead", down, STAINLESS, METAL, BIG)
		if head then
			work(head, { Kind = "Stamp", Home = down, Z = z })
		end
		local point = burst(parent, at * CFrame.new(0, BELT + 0.6, 0), "Press", {
			Texture = SPARKS,
			Color = Color3.fromRGB(255, 205, 90),
			Count = 22,
			Size = 0.5,
			Speed = 22,
			Spread = 85,
			Fall = -35,
			Life = 0.55,
			Glow = true,
		})
		sound(point, "Press", Config.Sounds.BuildThud, 1.7, 0.8)
	end,

	BeltMotor = function(parent, at, z, color)
		place(parent, "GripStand", at, color:Lerp(DARK, 0.4), METAL, BIG)
		for _, side in { -1, 1 } do
			post(parent, at * CFrame.new(side * 5.5, 0, 0), Vector3.new(1.8, 7, 6))
			for _, along in { -1.75, 1.75 } do
				local home = at * CFrame.new(side * 2.95, BELT + 1.55, along)
				local wheel =
					place(parent, "GripWheel", home * UPRIGHT, Color3.fromRGB(34, 34, 37), Enum.Material.Rubber, BIG)
				if wheel then
					-- The sides that touch the bar run the same way as the belt.
					work(
						wheel,
						{ Kind = "Grip", Home = home, Z = z + along, Side = side, Turn = UPRIGHT, Spin = side * -9 }
					)
				end
			end
		end
		burst(parent, at * CFrame.new(0, BELT + 0.7, -2.6), "BeltMotor", {
			Texture = SMOKE,
			Color = Color3.fromRGB(210, 212, 216),
			Count = 4,
			Size = 2.4,
			Speed = 5,
			Spread = 50,
			Fall = 1,
			Life = 0.6,
			Glow = false,
		})
	end,
}

-- Builds what works on the ore for one machine, if it has any.
function WorkBuilder.build(parent: Instance, base: CFrame, id: string)
	local make = MACHINES[id]
	local z = Layout.WorkZ[id]
	local upgrade = (Config.Upgrades :: any)[id]
	if make and z and upgrade then
		make(parent, base * CFrame.new(0, 0.1, z), z, upgrade.Color)
	end
end

return WorkBuilder
