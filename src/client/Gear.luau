--!strict
--[[
	Gear: 3D copies of the pickaxes and backpacks, for the main menu.

	The real ones are on display in the village shops, so the menu copies those.
	They can be missing for a moment while their meshes load.
]]

local CollectionService = game:GetService("CollectionService")

local Gear = {}

local SPIN = math.rad(18) -- how far a picture turns to each side
local LENS = 28 -- degrees

-- Something from the shops, by the name ShopItems uses: "PickaxeIron", "Backpack3".
local function onDisplay(key: string): Model?
	for _, spot in CollectionService:GetTagged("DisplaySpot") do
		if spot:GetAttribute("ShopItem") == key and spot.Parent then
			for _, item in spot.Parent:GetChildren() do
				if item:IsA("Model") and item:GetAttribute("ShopItem") == key then
					-- While you join, the model can arrive before any of its parts.
					return if item:FindFirstChildWhichIsA("BasePart", true) then item else nil
				end
			end
		end
	end
	return nil
end

-- Leaves only what can be seen, and lets go of the shop.
local function tidy(model: Model)
	model:SetAttribute("ShopItem", nil)
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			item.CanCollide = false
			item.CanTouch = false
			item.CanQuery = false
			item.Massless = true
		end
	end
end

local function freeze(model: Model)
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") then
			item.Anchored = true
		elseif item:IsA("JointInstance") or item:IsA("WeldConstraint") or item:IsA("ParticleEmitter") then
			item:Destroy()
		end
	end
end

-- The size players hold.
function Gear.pickaxe(id: string): Model?
	local original = onDisplay("Pickaxe" .. id)
	if original == nil then
		return nil
	end
	local copy = original:Clone()
	tidy(copy)
	local scale = original:GetAttribute("DisplayScale")
	if typeof(scale) == "number" and scale > 0 then
		copy:ScaleTo(copy:GetScale() / scale)
	end
	return copy
end

-- The size players wear, still on its stand: a part named UpperTorso.
function Gear.backpack(level: number): Model?
	local original = onDisplay("Backpack" .. level)
	if original == nil then
		return nil
	end
	local copy = original:Clone()
	tidy(copy)
	copy:ScaleTo(1)
	return copy
end

export type Picture = { show: (string, number) -> boolean, clear: () -> (), turn: (number) -> () }

-- A frame showing a pickaxe with a backpack behind it.
function Gear.picture(parent: Instance, size: UDim2, position: UDim2): Picture
	local view = Instance.new("ViewportFrame")
	view.Name = "Gear"
	view.Size = size
	view.Position = position
	view.BackgroundTransparency = 1
	view.Ambient = Color3.fromRGB(170, 170, 190)
	view.LightColor = Color3.fromRGB(255, 250, 235)
	view.LightDirection = Vector3.new(-1, -1.3, -1)
	view.Parent = parent
	local camera = Instance.new("Camera")
	camera.FieldOfView = LENS
	camera.Parent = view
	view.CurrentCamera = camera

	local distance = 10
	local middle = Vector3.zero
	local shown: { Model } = {}
	local shownKey = ""

	local picture = {}
	function picture.clear()
		for _, model in shown do
			model:Destroy()
		end
		table.clear(shown)
		shownKey = ""
	end
	-- False while the shops don't have the items ready yet.
	function picture.show(pickaxeId: string, level: number): boolean
		local key = pickaxeId .. level
		if key == shownKey then
			return true
		end
		local pickaxe, backpack = Gear.pickaxe(pickaxeId), Gear.backpack(level)
		if pickaxe == nil or backpack == nil then
			if pickaxe then
				pickaxe:Destroy()
			end
			if backpack then
				backpack:Destroy()
			end
			return false
		end
		picture.clear()
		freeze(pickaxe)
		freeze(backpack)
		local stand = backpack:FindFirstChild("UpperTorso")
		if stand and stand:IsA("BasePart") then
			stand.Transparency = 1
		end
		-- Each one is turned to face the camera, which looks from +Z.
		local function place(model: Model, height: number, at: CFrame)
			local _, bounds = model:GetBoundingBox()
			model:ScaleTo(model:GetScale() * height / math.max(bounds.X, bounds.Y, bounds.Z))
			local box = model:GetBoundingBox()
			model:PivotTo(at * box:ToObjectSpace(model:GetPivot()))
			model.Parent = view
			table.insert(shown, model)
		end
		place(backpack, 3, CFrame.new(0.75, -0.15, -0.8) * CFrame.Angles(0, math.rad(-14), 0))
		place(
			pickaxe,
			3.9,
			CFrame.new(-0.7, 0, 0.9) * CFrame.Angles(0, 0, math.rad(14)) * CFrame.Angles(0, math.rad(90), 0)
		)
		shownKey = key
		return true
	end
	-- Swings the camera gently from side to side.
	function picture.turn(time: number)
		local angle = SPIN * math.sin(time * 0.9)
		local from = middle + Vector3.new(math.sin(angle) * distance, 1.1, math.cos(angle) * distance)
		camera.CFrame = CFrame.lookAt(from, middle)
	end
	picture.turn(0)
	return picture
end

return Gear
