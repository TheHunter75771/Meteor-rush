--!strict
--[[
	SkinFinish: puts a skin on a pickaxe model.

	It works on every pickaxe, 3D mesh or built from parts, because they all have the
	same invisible "Handle" (3.2 studs before scaling, along Y) with the head at the
	top along Z. `apply` recolors the parts and `decorate` welds ornaments to the handle.

	The server only calls `apply`, on the pickaxes players hold and the ones on show.
	Each client adds the ornaments itself. The Skin Stall screen uses both on a copy, so
	putting a second skin over the first one has to work too.
]]

local Cosmetics = require(script.Parent.Cosmetics)
local SkinDecor = require(script.Parent.SkinDecor)

local SkinFinish = {}

local HANDLE_LENGTH = 3.2
local EXTRA = "SkinExtra"

type Role = "Body" | "Grip" | "Glow"

local GRIP_NAMES = { Handle = true, MeshGrip = true, Wrap = true, Rope = true, Crack = true, Pommel = true }

-- What a part is, remembered on the part so a later skin still knows.
local function roleOf(part: BasePart): Role
	local known = part:GetAttribute("SkinRole")
	if typeof(known) == "string" then
		return known :: any
	end
	local role: Role = if GRIP_NAMES[part.Name]
		then "Grip"
		elseif part.Name == "MeshGlow" or part.Material == Enum.Material.Neon then "Glow"
		else "Body"
	part:SetAttribute("SkinRole", role)
	return role
end

local function clearTexture(part: BasePart)
	if part:IsA("MeshPart") then
		part.TextureID = ""
		for _, item in part:GetChildren() do
			if item:IsA("SurfaceAppearance") then
				item:Destroy()
			end
		end
	end
end

function SkinFinish.apply(model: Model, skin: Cosmetics.Skin)
	local handle = model.PrimaryPart
	local head = model:FindFirstChild("PickHead")
	if handle == nil or head == nil or not head:IsA("BasePart") then
		return
	end
	local scale = handle.Size.Y / HANDLE_LENGTH

	for _, item in model:GetDescendants() do
		if item.Name == EXTRA or item:IsA("ParticleEmitter") or item:IsA("PointLight") then
			item:Destroy()
		elseif item:IsA("BasePart") and item.Transparency < 1 then
			local role = roleOf(item)
			clearTexture(item)
			item.Reflectance = 0
			item.Transparency = 0
			item.Color = if role == "Grip" then skin.Grip elseif role == "Glow" then skin.Glow else skin.Body
			item.Material = if role == "Grip"
				then (if item.Name == "MeshGrip" then Enum.Material.Metal else Enum.Material.Wood)
				elseif role == "Glow" then skin.GlowMaterial
				else skin.BodyMaterial
		end
	end

	if skin.Light then
		local light = Instance.new("PointLight")
		light.Color = skin.Glow
		light.Range = skin.Light * scale
		light.Brightness = 1.6
		light.Parent = head
	end
	if skin.Sparks then
		local sparks = Instance.new("ParticleEmitter")
		sparks.Name = "Sparks"
		sparks.Texture = "rbxasset://textures/particles/fire_sparks_main.dds"
		sparks.Color = ColorSequence.new(skin.Glow, skin.Body)
		sparks.LightEmission = 1
		sparks.Size = NumberSequence.new(0.24, 0)
		sparks.Lifetime = NumberRange.new(0.3, 0.7)
		sparks.Rate = skin.Sparks
		sparks.Speed = NumberRange.new(1 * scale, 3 * scale)
		sparks.SpreadAngle = Vector2.new(180, 180)
		sparks.Parent = head
	end
end

-- Takes the ornaments off again.
function SkinFinish.strip(model: Model)
	for _, item in model:GetChildren() do
		if item.Name == EXTRA then
			item:Destroy()
		end
	end
end

-- Adds the ornaments, about 60 to 160 small parts. Only clients call this, for the
-- pickaxes they see up close (see SkinController), so the server never has to send or
-- move them. Returns false if the pickaxe isn't all there yet.
function SkinFinish.decorate(model: Model, skin: Cosmetics.Skin): boolean
	local handle = model.PrimaryPart
	if handle == nil or model:FindFirstChild("PickHead") == nil then
		return false
	end
	SkinFinish.strip(model)
	local scale = handle.Size.Y / HANDLE_LENGTH

	-- `offset` and `size` are in the pickaxe's own size, before scaling.
	local function add(
		size: Vector3,
		offset: CFrame,
		color: Color3,
		material: Enum.Material,
		shape: Enum.PartType?
	): Part
		local part = Instance.new("Part")
		part.Name = EXTRA
		part.Shape = shape or Enum.PartType.Block
		part.Size = size * scale
		part.Color = color
		part.Material = material
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Massless = true
		part.Anchored = false
		local weld = Instance.new("Weld")
		weld.Part0 = handle
		weld.Part1 = part
		weld.C0 = CFrame.new(offset.Position * scale) * offset.Rotation
		weld.Parent = part
		part.CFrame = handle.CFrame * weld.C0
		part.Parent = model
		return part
	end
	local onSide = CFrame.Angles(0, 0, math.rad(90)) -- a cylinder is long along X; this stands it up

	-- How high the head reaches above the middle of the handle, and how far to the sides.
	local top, reach = 1.75, 1.3
	for _, name in { "Mesh", "MeshHead" } do
		local mesh = model:FindFirstChild(name)
		local hold = mesh and mesh:FindFirstChildOfClass("Weld")
		if mesh and mesh:IsA("BasePart") and hold then
			top = (hold.C0.Y + mesh.Size.Y / 2) / scale
			reach = math.max(mesh.Size.X, mesh.Size.Z) / 2 / scale
		end
	end

	-- Bands on the grip, a collar under the head and a gem at the end. A mesh cut into
	-- pieces has its own.
	local plain = model:FindFirstChild("MeshGrip") == nil
	local decorated = SkinDecor.build({
		Add = add,
		Top = top,
		Reach = reach,
		Grip = if plain then 0.22 else 0.16,
		Skin = skin,
	})
	for i = 0, if plain and not decorated then 3 else -1 do
		add(
			Vector3.new(0.14, 0.52, 0.52),
			CFrame.new(0, -0.45 - i * 0.28, 0) * CFrame.Angles(math.rad(8), 0, 0) * onSide,
			if i % 2 == 0 then skin.Grip else skin.Glow,
			if i % 2 == 0 then Enum.Material.Leather else skin.GlowMaterial,
			Enum.PartType.Cylinder
		)
	end
	if plain then
		local collar = CFrame.new(0, 0.86, 0) * onSide
		add(Vector3.new(0.16, 0.52, 0.52), collar, skin.Glow, skin.GlowMaterial, Enum.PartType.Cylinder)
		add(Vector3.one * 0.5, CFrame.new(0, -1.66, 0), skin.Glow, skin.GlowMaterial, Enum.PartType.Ball)
	end

	-- A gem on both sides of the head's middle.
	for _, side in if decorated then {} else { -1, 1 } do
		add(
			Vector3.new(0.12, 0.36, 0.36),
			CFrame.new(side * 0.3, top - 0.48, 0) * CFrame.Angles(math.rad(45), 0, 0),
			skin.Glow,
			skin.GlowMaterial
		)
	end

	-- Crystals along the top of the head, tallest in the middle. Each is a pointed blade
	-- made of two wedges back to back, with a second, thinner blade across it.
	local spikes = skin.Spikes or 0
	for i = 1, spikes do
		local side = i - (spikes + 1) / 2
		local tall = 0.58 - math.abs(side) * 0.1
		local foot = CFrame.new(0, top - 0.2 - side * side * 0.05, side * 0.22)
			* CFrame.Angles(side * 0.26, 0, 0)
			* CFrame.new(0, tall / 2, 0)
		for _, turn in { 0, 90, 180, 270 } do
			add(
				Vector3.new(0.07, tall, 0.11),
				foot * CFrame.Angles(0, math.rad(turn), 0) * CFrame.new(0, 0, -0.055),
				if turn < 180 then skin.Glow else skin.Glow:Lerp(skin.Body, 0.3),
				skin.GlowMaterial,
				Enum.PartType.Wedge
			)
		end
	end

	-- Gems floating in a ring: a crown over the head, or around the neck below it.
	if skin.Halo then
		local radius = if skin.Halo == "Crown" then 0.62 else 0.5
		local height = if skin.Halo == "Crown" then top + 0.28 else top - 1.35
		for i = 1, 6 do
			local turn = CFrame.Angles(0, i * math.pi / 3, 0)
			add(
				Vector3.one * (if i % 2 == 0 then 0.15 else 0.09),
				CFrame.new(0, height, 0) * turn * CFrame.new(0, 0, radius) * CFrame.Angles(0.615, 0, math.rad(45)),
				skin.Glow,
				skin.GlowMaterial
			)
		end
	end
	return true
end

return SkinFinish
