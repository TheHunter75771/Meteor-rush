--!strict
--[[
	MeteorFallController: draws every meteor's fall on this device.

	1. One of the bright stars in the sky flares up (you see it by day too).
	2. It drops out of the sky towards its landing spot, faster and faster,
	   with a glowing trail.
	3. As it hits thicker air the "burning layer" lights up around it: a white
	   hot nose, a fiery shell and a thin blue-green ozone glow outside that,
	   with a shock ring where it breaks through.
	4. It keeps burning until it lands, then the layer bursts outwards.

	The server only decides which star, where and when. The real meteor (its
	rock and hitbox) is moved here for show, and the server puts it in place
	when it lands.
]]

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Planet = require(ReplicatedStorage.Shared.Planet)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Stars = require(ReplicatedStorage.Shared.Stars)

local MeteorFallController = {}

type Colors = { Core: Color3, Fire: Color3, Ozone: Color3 }

local COLORS: { [string]: Colors } = {
	Normal = {
		Core = Color3.fromRGB(255, 240, 205),
		Fire = Color3.fromRGB(255, 132, 46),
		Ozone = Color3.fromRGB(90, 225, 235),
	},
	Shower = {
		Core = Color3.fromRGB(225, 242, 255),
		Fire = Color3.fromRGB(84, 150, 255),
		Ozone = Color3.fromRGB(150, 110, 255),
	},
	Golden = {
		Core = Color3.fromRGB(255, 250, 215),
		Fire = Color3.fromRGB(255, 196, 56),
		Ozone = Color3.fromRGB(120, 255, 190),
	},
	Giant = {
		Core = Color3.fromRGB(255, 232, 200),
		Fire = Color3.fromRGB(255, 84, 40),
		Ozone = Color3.fromRGB(255, 70, 150),
	},
	Moonlit = {
		Core = Color3.fromRGB(255, 255, 255),
		Fire = Color3.fromRGB(190, 206, 255),
		Ozone = Color3.fromRGB(150, 140, 255),
	},
	Frozen = {
		Core = Color3.fromRGB(240, 253, 255),
		Fire = Color3.fromRGB(110, 220, 255),
		Ozone = Color3.fromRGB(60, 130, 255),
	},
	Prism = {
		Core = Color3.fromRGB(255, 255, 255),
		Fire = Color3.fromRGB(255, 110, 220),
		Ozone = Color3.fromRGB(110, 255, 200),
	},
}

for _, ore in Config.Planet.Ores do
	COLORS[ore.Id] = {
		Core = ore.Color:Lerp(Color3.new(1, 1, 1), 0.8),
		Fire = ore.Color,
		Ozone = Color3.fromRGB(120, 90, 255),
	}
end

type Shell = { Part: Part, Mesh: SpecialMesh, Width: number, Length: number, Alpha: number }

type Fall = {
	Id: string,
	From: Vector3,
	To: Vector3,
	Heading: Vector3,
	Size: number,
	FallsAt: number,
	Colors: Colors,
	Head: Part, -- the star, then the glowing nose
	Shells: { Shell },
	Trail: Trail,
	Flames: ParticleEmitter,
	Sparks: ParticleEmitter,
	Light: PointLight,
	Real: BasePart?,
	Burning: boolean,
}

local falls: { Fall } = {}
local folder: Folder

local function glowPart(name: string, color: Color3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Shape = Enum.PartType.Ball
	p.Color = color
	p.Material = Enum.Material.Neon
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	return p
end

-- A see-through egg around the meteor, stretched along the way it falls.
local function makeShell(
	parent: Instance,
	name: string,
	color: Color3,
	width: number,
	length: number,
	alpha: number
): Shell
	local p = glowPart(name, color)
	p.Shape = Enum.PartType.Block
	p.Transparency = 1
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = p
	p.Parent = parent
	return { Part = p, Mesh = mesh, Width = width, Length = length, Alpha = alpha }
end

local function findReal(id: string): BasePart?
	local map = Workspace:FindFirstChild("Map")
	local meteors = map and map:FindFirstChild("Meteors")
	if meteors then
		for _, child in meteors:GetChildren() do
			if child:IsA("BasePart") and child:GetAttribute("MeteorId") == id then
				return child
			end
		end
	end
	return nil
end

local function ring(position: Vector3, normal: Vector3, color: Color3, from: number, to: number, seconds: number)
	local p = glowPart("ShockRing", color)
	p.Shape = Enum.PartType.Cylinder
	p.Transparency = 0.45
	p.Size = Vector3.new(0.6, from, from)
	-- A cylinder's flat side faces along X, so turn X to the normal.
	p.CFrame = CFrame.lookAt(position, position + normal) * CFrame.Angles(0, math.rad(90), 0)
	p.Parent = folder
	TweenService:Create(p, TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.1, to, to),
		Transparency = 1,
	}):Play()
	Debris:AddItem(p, seconds + 0.1)
end

local function startFall(id: string, starIndex: number, landing: Vector3, size: number, kind: string, fallsAt: number)
	local camera = Workspace.CurrentCamera
	if camera == nil or not Planet.sameWorld(camera.CFrame.Position, landing) then
		return
	end
	local star = Stars.get(starIndex)
	-- Exactly where this player sees that star right now.
	local from = camera.CFrame.Position + star.Direction * Config.Stars.Distance
	local colors = COLORS[kind] or COLORS.Normal
	local heading = (landing - from).Unit

	local head = glowPart("FallingStar", star.Color)
	head.Size = Vector3.one * star.Size
	head.CFrame = CFrame.lookAt(from, landing)

	-- Shells from the inside out: hot gas, fire, ozone.
	local shells = {
		makeShell(head, "HotShell", colors.Core, 1.25, 1.35, 0.45),
		makeShell(head, "FireShell", colors.Fire, 1.6, 2.1, 0.62),
		makeShell(head, "OzoneShell", colors.Ozone, 2.15, 2.7, 0.8),
	}

	local top, bottom = Instance.new("Attachment"), Instance.new("Attachment")
	top.Position = Vector3.new(0, size * 0.45, 0)
	bottom.Position = Vector3.new(0, -size * 0.45, 0)
	top.Parent = head
	bottom.Parent = head
	local trail = Instance.new("Trail")
	trail.Attachment0 = top
	trail.Attachment1 = bottom
	trail.FaceCamera = true
	trail.Lifetime = 0.9
	trail.LightEmission = 1
	trail.LightInfluence = 0
	trail.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, colors.Core),
		ColorSequenceKeypoint.new(0.25, colors.Fire),
		ColorSequenceKeypoint.new(1, colors.Ozone),
	})
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(0.4, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.WidthScale = NumberSequence.new(1, 0.1)
	trail.Enabled = false
	trail.Parent = head

	-- Flames peel off the shell and stream back up the way it came.
	local flames = Instance.new("ParticleEmitter")
	flames.Texture = "rbxasset://textures/particles/fire_main.dds"
	flames.Color = ColorSequence.new(colors.Fire, colors.Ozone)
	flames.LightEmission = 1
	flames.Size = NumberSequence.new(size * 0.95, size * 0.2)
	flames.Transparency = NumberSequence.new(0.35, 1)
	flames.Lifetime = NumberRange.new(0.25, 0.5)
	flames.Rate = 55
	flames.Speed = NumberRange.new(20, 40)
	flames.SpreadAngle = Vector2.new(28, 28)
	flames.EmissionDirection = Enum.NormalId.Back
	flames.RotSpeed = NumberRange.new(-120, 120)
	flames.Enabled = false
	flames.Parent = head
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = "rbxasset://textures/particles/fire_sparks_main.dds"
	sparks.Color = ColorSequence.new(colors.Core, colors.Fire)
	sparks.LightEmission = 1
	sparks.Size = NumberSequence.new(size * 0.35, 0)
	sparks.Lifetime = NumberRange.new(0.5, 1.1)
	sparks.Rate = 28
	sparks.Speed = NumberRange.new(15, 45)
	sparks.SpreadAngle = Vector2.new(50, 50)
	sparks.EmissionDirection = Enum.NormalId.Back
	sparks.Enabled = false
	sparks.Parent = head

	local light = Instance.new("PointLight")
	light.Color = colors.Fire
	light.Range = 60
	light.Brightness = 0
	light.Parent = head
	head.Parent = folder

	table.insert(falls, {
		Id = id,
		From = from,
		To = landing,
		Heading = heading,
		Size = size,
		FallsAt = fallsAt,
		Colors = colors,
		Head = head,
		Shells = shells,
		Trail = trail,
		Flames = flames,
		Sparks = sparks,
		Light = light,
		Real = nil,
		Burning = false,
	})
end

-- The burning layer bursts outwards and fades where the meteor hits.
local function finish(fall: Fall)
	fall.Trail.Enabled = false
	fall.Flames.Enabled = false
	fall.Sparks.Enabled = false
	fall.Head.CFrame = CFrame.lookAt(fall.To, fall.To + fall.Heading)
	TweenService:Create(fall.Head, TweenInfo.new(0.35), { Transparency = 1 }):Play()
	TweenService:Create(fall.Light, TweenInfo.new(0.8), { Brightness = 0 }):Play()
	for i, shell in fall.Shells do
		shell.Part.CFrame = CFrame.new(fall.To)
		local info = TweenInfo.new(0.5 + i * 0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
		TweenService:Create(shell.Mesh, info, { Scale = Vector3.one * fall.Size * (2 + i * 1.2) }):Play()
		TweenService:Create(shell.Part, info, { Transparency = 1 }):Play()
	end
	Debris:AddItem(fall.Head, 1.6)
end

local function updateFall(fall: Fall, now: number): boolean
	local head = fall.Head
	local size = fall.Size
	if now < fall.FallsAt then
		-- The star swells and flickers before it lets go.
		local t = 1 - math.clamp((fall.FallsAt - now) / Config.Meteor.FlareTime, 0, 1)
		local flicker = 1 + math.sin(now * 38) * 0.18 * t
		head.Size = Vector3.one * (2 + 7 * t * t) * flicker
		return false
	end

	local t = math.clamp((now - fall.FallsAt) / Config.Meteor.FallTime, 0, 1)
	-- Slow at first (it is still far away in space), then faster and faster.
	local position = fall.From:Lerp(fall.To, t ^ 1.8)
	local facing = CFrame.lookAt(position, position + fall.Heading)
	head.CFrame = facing
	fall.Trail.Enabled = true

	if fall.Real == nil then
		fall.Real = findReal(fall.Id)
	end
	local real = fall.Real
	if real and real.Parent then
		real.CFrame = CFrame.new(position) * CFrame.Angles(now * 3, now * 2, 0)
	end

	-- How strongly the layer burns: nothing in space, full in thick air.
	local burn = math.clamp((t - Config.Meteor.BurnFrom) / 0.3, 0, 1)
	if burn > 0 and not fall.Burning then
		fall.Burning = true
		fall.Flames.Enabled = true
		fall.Sparks.Enabled = true
		ring(position, fall.Heading, fall.Colors.Ozone, size, size * 9, 0.9)
		ring(position, fall.Heading, fall.Colors.Core, size * 0.5, size * 5, 0.6)
	end
	-- The star shrinks into a white-hot nose in front of the rock.
	head.Size = Vector3.one * math.max(size * 0.7, 9 * (1 - t * 3))
	head.Color = fall.Colors.Core
	head.Transparency = 0.15 + burn * 0.35
	for i, shell in fall.Shells do
		local flutter = 1 + math.sin(now * (31 + i * 9) + i) * 0.06
		-- The egg trails behind, so the nose sits near the front of it.
		shell.Mesh.Scale = Vector3.new(shell.Width * flutter, shell.Width * flutter, shell.Length) * size
		shell.Part.Size = Vector3.one
		shell.Part.CFrame = facing * CFrame.new(0, 0, size * (shell.Length - shell.Width) * 0.42)
		shell.Part.Transparency = 1 - (1 - shell.Alpha) * burn
	end
	fall.Light.Brightness = 4 * burn
	return t >= 1
end

function MeteorFallController.init()
	folder = Instance.new("Folder")
	folder.Name = "FallingMeteors"
	folder.Parent = Workspace

	Remotes.get().MeteorFalling.OnClientEvent
		:Connect(function(id: unknown, star: unknown, landing: unknown, size: unknown, kind: unknown, fallsAt: unknown)
			if
				typeof(id) == "string"
				and typeof(star) == "number"
				and typeof(landing) == "Vector3"
				and typeof(size) == "number"
				and typeof(kind) == "string"
				and typeof(fallsAt) == "number"
			then
				startFall(id, star, landing, size, kind, fallsAt)
			end
		end)

	RunService.RenderStepped:Connect(function()
		if #falls == 0 then
			return
		end
		local now = Workspace:GetServerTimeNow()
		for i = #falls, 1, -1 do
			if updateFall(falls[i], now) then
				finish(falls[i])
				table.remove(falls, i)
			end
		end
	end)
end

return MeteorFallController
