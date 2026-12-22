--!strict
-- The METEOR RUSH logo: the uploaded picture (meshes/pictures/Logo.png), or plain
-- shapes and text until there is one. The loading screen uses it, so it can't use
-- anything outside ReplicatedFirst.

local ContentProvider = game:GetService("ContentProvider")

local Pictures = require(script.Parent.Pictures)

local Logo = {}

Logo.Font = Enum.Font.FredokaOne
Logo.Outline = Color3.fromRGB(12, 13, 20)
Logo.Face = Font.new("rbxasset://fonts/families/Oswald.json", Enum.FontWeight.Bold) -- as Ui.Face

local WIDTH, HEIGHT = 460, 220

local function round(parent: Instance)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = parent
end

local function outline(parent: Instance, thickness: number, mode: Enum.ApplyStrokeMode)
	local stroke = Instance.new("UIStroke")
	stroke.Color = Logo.Outline
	stroke.Thickness = math.max(1, thickness)
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.ApplyStrokeMode = mode
	stroke.Parent = parent
end

-- An uploaded picture that shows once it has arrived. Nil if it isn't uploaded.
function Logo.picture(name: string, parent: Instance): ImageLabel?
	local id = Pictures[name]
	if id == nil then
		return nil
	end
	local image = Instance.new("ImageLabel")
	image.Name = name
	image.Size = UDim2.fromScale(1, 1)
	image.BackgroundTransparency = 1
	image.Image = "rbxassetid://" .. id
	image.Parent = parent
	return image
end

local function hasArrived(image: ImageLabel): boolean
	return image.IsLoaded or ContentProvider:GetAssetFetchStatus(image.Image) == Enum.AssetFetchStatus.Success
end

-- Runs `done` when the picture has arrived, now or later. It looks again and again,
-- because Roblox doesn't reliably send a signal when IsLoaded changes.
local function whenLoaded(image: ImageLabel, done: () -> ())
	if hasArrived(image) then
		done()
		return
	end
	task.spawn(function()
		while image.Parent do
			task.wait(0.1)
			if hasArrived(image) then
				done()
				return
			end
		end
	end)
end

-- A meteor `size` units across, flying toward the lower left with fire behind it.
-- `scale` is how many pixels one unit is, so its outline fits. `turn` is where the
-- fire points, in degrees (0 = right).
function Logo.meteor(parent: Instance, size: number, position: UDim2, scale: number, turn: number?): Frame
	local box = Instance.new("Frame")
	box.Name = "Meteor"
	box.AnchorPoint = Vector2.new(0.5, 0.5)
	box.Position = position
	box.Size = UDim2.fromOffset(size * 3.4, size)
	box.Rotation = turn or -34
	box.BackgroundTransparency = 1
	box.Parent = parent

	-- The rock sits at the left end and the fire streams off to the right.
	for i, flame in
		{
			{ Width = 3.2, Height = 1.16, Color = Color3.fromRGB(255, 92, 40), Fade = 0.35 },
			{ Width = 2.5, Height = 0.86, Color = Color3.fromRGB(255, 160, 44), Fade = 0.15 },
			{ Width = 1.8, Height = 0.52, Color = Color3.fromRGB(255, 232, 130), Fade = 0 },
		}
	do
		local f = Instance.new("Frame")
		f.Name = "Flame" .. i
		f.AnchorPoint = Vector2.new(0, 0.5)
		f.Position = UDim2.fromOffset(size * (0.5 - flame.Height / 2), size / 2)
		f.Size = UDim2.fromOffset(size * flame.Width, size * flame.Height)
		f.BackgroundColor3 = flame.Color
		f.BorderSizePixel = 0
		f.Parent = box
		round(f)
		local fade = Instance.new("UIGradient")
		fade.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, flame.Fade),
			NumberSequenceKeypoint.new(0.3, flame.Fade),
			NumberSequenceKeypoint.new(1, 1),
		})
		fade.Parent = f
	end

	local rock = Instance.new("Frame")
	rock.Name = "Rock"
	rock.Size = UDim2.fromOffset(size, size)
	rock.BackgroundColor3 = Color3.fromRGB(132, 98, 104)
	rock.Parent = box
	round(rock)
	outline(rock, size / 16 * scale, Enum.ApplyStrokeMode.Border)
	for i, spot in { Vector3.new(0.3, 0.3, 0.3), Vector3.new(0.66, 0.42, 0.2), Vector3.new(0.42, 0.7, 0.23) } do
		local crater = Instance.new("Frame") -- X and Y are its middle, Z its width
		crater.Name = "Crater" .. i
		crater.AnchorPoint = Vector2.new(0.5, 0.5)
		crater.Position = UDim2.fromOffset(size * spot.X, size * spot.Y)
		crater.Size = UDim2.fromOffset(size * spot.Z, size * spot.Z)
		crater.BackgroundColor3 = Color3.fromRGB(94, 66, 82)
		crater.BorderSizePixel = 0
		crater.Parent = box
		round(crater)
	end
	-- The real rock, once its picture is there. It stays upright in a turned box.
	local real = Logo.picture("Meteor", box)
	if real then
		real.AnchorPoint = Vector2.new(0.5, 0.5)
		real.Position = UDim2.fromOffset(size / 2, size / 2)
		real.Size = UDim2.fromOffset(size * 1.3, size * 1.3)
		real.Rotation = -box.Rotation
		whenLoaded(real, function()
			for _, part in box:GetChildren() do
				if part:IsA("Frame") and (part.Name == "Rock" or part.Name:match("^Crater")) then
					part.Visible = false
				end
			end
		end)
	end
	return box
end

local function word(parent: Instance, text: string, y: number, top: Color3, bottom: Color3, scale: number)
	local label = Instance.new("TextLabel")
	label.Name = text
	label.Size = UDim2.new(1, 0, 0, 112)
	label.Position = UDim2.fromOffset(0, y)
	label.BackgroundTransparency = 1
	label.Font = Logo.Font
	label.Text = text
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Parent = parent
	outline(label, 7 * scale, Enum.ApplyStrokeMode.Contextual)
	local shine = Instance.new("UIGradient")
	shine.Rotation = 90
	shine.Color = ColorSequence.new(top, bottom)
	shine.Parent = label
end

function Logo.create(parent: Instance, position: UDim2, anchor: Vector2, scale: number): Frame
	local box = Instance.new("Frame")
	box.Name = "Logo"
	box.AnchorPoint = anchor
	box.Position = position
	box.Size = UDim2.fromOffset(WIDTH, HEIGHT)
	box.BackgroundTransparency = 1
	box.Parent = parent
	local drawn = Instance.new("Frame")
	drawn.Name = "Drawn"
	drawn.Size = UDim2.fromScale(1, 1)
	drawn.BackgroundTransparency = 1
	drawn.Parent = box
	local image = Logo.picture("Logo", box)
	if image then
		image.ScaleType = Enum.ScaleType.Fit
		whenLoaded(image, function()
			drawn.Visible = false
		end)
	end
	Logo.meteor(drawn, 70, UDim2.fromOffset(WIDTH - 50, 150), scale)
	word(drawn, "METEOR", 4, Color3.fromRGB(255, 244, 170), Color3.fromRGB(255, 160, 36), scale)
	word(drawn, "RUSH", 100, Color3.fromRGB(255, 196, 92), Color3.fromRGB(255, 84, 62), scale)
	return box
end

return Logo
