--!strict
--[[
	CrateShow: opening a Star Crate, over the whole Skin Stall window.

	The crate is shut. Knock, knock, then its lid won't stop rattling, and light breaks out of it in the color
	of what is inside. It goes dark and silent for a breath (longer for a Legendary),
	then the skin bursts out and stays a while. A tap skips to the end.

	The server has already decided and paid out. This is only for show.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Cosmetics = require(ReplicatedStorage.Shared.Cosmetics)
local CosmeticPicture = require(script.Parent.CosmeticPicture)
local Cutscene = require(script.Parent.Cutscene)
local Look = require(script.Parent.Look)
local SoundMix = require(script.Parent.SoundMix)
local Ui = require(script.Parent.Ui)

local CrateShow = {}

local ease = Cutscene.ease

local WHITE = Color3.new(1, 1, 1)
local WARM = Color3.fromRGB(255, 226, 150) -- the light in the crate, before it has a color
local BEAMS = 9
local STARS = 26

-- When things happen, in seconds. The gaps are uneven on purpose.
local KNOCKS = { 0.45, 1.15 }
local KNOCK_TIME = 0.26
local SHAKE_AT = 1.6 -- from here on it doesn't stop
local COLOR_AT = 1.9 -- the light takes the color of the rarity
local DARK_AT = 2.55
local BREATH = { Common = 0.35, Rare = 0.4, Epic = 0.55, Legendary = 0.8 }
local STAY = 1.4 -- how long the skin stays after it burst out

local playing = false

-- How hard the crate shakes, 0 to 1.
local function shaking(t: number): number
	for i, at in KNOCKS do
		if t >= at and t < at + KNOCK_TIME then
			return (0.4 + 0.2 * i) * (1 - (t - at) / KNOCK_TIME)
		end
	end
	return if t >= SHAKE_AT and t < DARK_AT then 0.25 + 0.75 * (t - SHAKE_AT) / (DARK_AT - SHAKE_AT) else 0
end

-- A picture in the middle of the show that can grow and shrink.
local function stagePicture(parent: Instance, name: string): (CosmeticPicture.Picture, Frame, UIScale)
	local holder = Look.box(name, UDim2.fromOffset(420, 330), UDim2.fromScale(0.5, 0.45), nil, parent)
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.ZIndex = 4
	local scale = Instance.new("UIScale")
	scale.Parent = holder
	return CosmeticPicture.new(holder), holder, scale
end

-- `ready` is called while the screen is dark, to put the skin in the window behind.
-- Returns when the show is over.
function CrateShow.play(window: Frame, skin: Cosmetics.Skin, color: Color3, shardsBack: number, ready: () -> ())
	if playing then
		ready()
		return
	end
	playing = true
	local began = os.clock()
	local revealAt = DARK_AT + ((BREATH :: any)[skin.Rarity] or BREATH.Common)
	local total = math.min(revealAt + STAY, Config.Cosmetics.CrateOpenTime)

	local overlay = Instance.new("TextButton") -- a button, so it can be tapped and nothing below it can
	overlay.Name = "CrateShow"
	overlay.Text = ""
	overlay.AutoButtonColor = false
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.BackgroundColor3 = Look.Night
	overlay.BackgroundTransparency = 1
	overlay.BorderSizePixel = 0
	overlay.ClipsDescendants = true
	overlay.ZIndex = 20
	overlay.Parent = window
	Ui.corner(overlay, 8)

	local size = window.Size
	local scene = Look.scene(
		overlay,
		Vector2.new(size.X.Offset, size.Y.Offset),
		Vector2.zero,
		{ Color = Look.Night, Rays = true, Stars = 34 }
	)
	scene.setRays(false)
	local veil = Look.box("Veil", UDim2.fromScale(1, 1), UDim2.new(), Color3.new(0, 0, 0), overlay)
	veil.ZIndex = 2

	-- Light that breaks out of the crate, longer and longer.
	local beams: { Frame } = {}
	for i = 1, BEAMS do
		local beam = Look.box("Beam", UDim2.fromOffset(10, 10), UDim2.fromScale(0.5, 0.42), WARM, overlay)
		beam.AnchorPoint = Vector2.new(0.5, 0.5)
		beam.Rotation = i * 180 / BEAMS + (i % 3) * 7
		beam.ZIndex = 3
		local fade = Instance.new("UIGradient")
		fade.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.42, 0.15),
			NumberSequenceKeypoint.new(0.58, 0.15),
			NumberSequenceKeypoint.new(1, 1),
		})
		fade.Parent = beam
		table.insert(beams, beam)
	end

	local crate, crateBox, crateScale = stagePicture(overlay, "Crate")
	crate.show("Crate")
	local prize, prizeBox, prizeScale = stagePicture(overlay, "Prize")
	prize.show(skin) -- it loads while the crate shakes
	prizeBox.Visible = false

	local stars: { { Frame: Frame, Out: Vector2, Turn: number } } = {}
	local random = Random.new()
	for i = 1, STARS do
		local wide = random:NextNumber(5, 13)
		local star = Look.box("Star", UDim2.fromOffset(wide, wide), UDim2.fromScale(0.5, 0.45), color, overlay)
		star.BackgroundColor3 = if i % 3 == 0 then WHITE else color:Lerp(WHITE, random:NextNumber(0, 0.5))
		star.AnchorPoint = Vector2.new(0.5, 0.5)
		star.ZIndex = 5
		star.Visible = false
		local angle = i / STARS * math.pi * 2 + random:NextNumber(-0.1, 0.1)
		local far = random:NextNumber(150, 330)
		table.insert(stars, {
			Frame = star,
			Out = Vector2.new(math.cos(angle) * far, math.sin(angle) * far * 0.7),
			Turn = random:NextNumber(-300, 300),
		})
	end

	local name = Ui.label({
		Name = "Name",
		Text = skin.DisplayName,
		Size = UDim2.fromOffset(620, 58),
		Position = UDim2.new(0.5, 0, 1, -104),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = overlay,
	})
	local kind = Ui.label({
		Name = "Kind",
		Text = if shardsBack > 0
			then `{skin.Rarity}. You own this: {shardsBack} shards back`
			else `NEW {skin.Rarity} skin!`,
		Size = UDim2.fromOffset(620, 30),
		Position = UDim2.new(0.5, 0, 1, -56),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Color = color:Lerp(WHITE, 0.2),
		Parent = overlay,
	})
	local hint = Ui.label({
		Name = "Hint",
		Text = "Tap to skip",
		Size = UDim2.fromOffset(300, 22),
		Position = UDim2.new(0.5, 0, 1, -26),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Color = Ui.Colors.Soft,
		Parent = overlay,
	})
	for _, label in { name, kind, hint } do
		label.ZIndex = 6
	end
	name.Visible, kind.Visible = false, false
	local flash = Look.box("Flash", UDim2.fromScale(1, 1), UDim2.new(), color:Lerp(WHITE, 0.7), overlay)
	flash.BackgroundTransparency = 1
	flash.ZIndex = 7

	local skipped = false
	overlay.Activated:Connect(function()
		skipped = true
	end)

	local function draw(t: number)
		local clock = os.clock()
		crate.turn(clock)
		prize.turn(clock)
		local open = t - revealAt
		local dark = t >= DARK_AT and open < 0
		overlay.BackgroundTransparency = 1 - ease(t, 0, 0.3)
		scene.Frame.Visible = t > 0.15

		-- The crate: close at first, then the camera backs off as it gets wilder.
		crateBox.Visible = open < 0
		if open < 0 then
			local hard = shaking(t)
			crateBox.Position = UDim2.new(0.5, math.sin(clock * 61) * 13 * hard, 0.45, math.cos(clock * 47) * 6 * hard)
			crateBox.Rotation = math.sin(clock * 53) * 4 * hard
			crate.setLid(0.3 * hard * (0.6 + 0.4 * math.sin(clock * 38))) -- something wants out
			crateScale.Scale = 1.5 - 0.5 * ease(t, 0.2, SHAKE_AT) + 0.12 * ease(t, SHAKE_AT, DARK_AT)
			local view = crate.Frame:FindFirstChild("View")
			if view and view:IsA("ViewportFrame") then
				view.ImageColor3 = if dark then Color3.fromRGB(30, 26, 40) else WHITE
			end
		end
		veil.BackgroundTransparency = if dark then 0.05 elseif open < 0 then 0.35 else 1
		local glow = if dark then 0.2 else shaking(t) -- in the dark, only a rim of light is left
		local tint = WARM:Lerp(color, ease(t, COLOR_AT, DARK_AT))
		for i, beam in beams do
			local long = 640 * glow * (0.6 + 0.4 * math.sin(clock * 9 + i * 2.1))
			beam.Visible = glow > 0
			beam.Size = UDim2.fromOffset(math.max(long, 1), 7 + 15 * glow)
			beam.BackgroundColor3 = tint
		end

		-- The skin, and everything that flies off with it.
		prizeBox.Visible = open >= 0
		name.Visible, kind.Visible = open >= 0.12, open >= 0.3
		hint.Visible = open < 0
		if open >= 0 then
			local x = math.min(open / 0.4, 1) - 1
			prizeScale.Scale = 1 + 2.4 * x ^ 3 + 1.4 * x ^ 2 -- jumps a little past its size
			flash.BackgroundTransparency = math.min(open / 0.55, 1)
			for _, star in stars do
				local out = 1 - (1 - math.min(open / 0.9, 1)) ^ 3
				star.Frame.Visible = open < 0.9
				star.Frame.Position = UDim2.new(0.5, star.Out.X * out, 0.45, star.Out.Y * out + 90 * open * open)
				star.Frame.Rotation = star.Turn * open
				star.Frame.BackgroundTransparency = ease(open, 0.4, 0.9)
			end
		end
		SoundMix.hush(if dark then 1 else 0.6 * ease(t, 0, 0.5) * (1 - ease(open, 0.2, 1)))
	end

	local rumble: Sound? = nil
	local function quiet()
		if rumble then
			rumble:Stop()
		end
		rumble = nil
	end
	local function goesOn(): boolean
		return not skipped and window.Visible -- walking away closes the window
	end
	local said = 0 -- how many of the sounds below have played
	local cues: { { any } } = {
		{ KNOCKS[1], "Clunk", 0.5, 1.3 },
		{ KNOCKS[2], "Clunk", 0.7, 1.15 },
		{ SHAKE_AT, "Rush", 0.7, 1.2 },
	}
	local ok, problem = pcall(function()
		while goesOn() and os.clock() - began < revealAt do
			local t = os.clock() - began
			local cue = cues[said + 1]
			if cue and t >= cue[1] then
				said += 1
				rumble = Cutscene.sound(cue[2], cue[3], cue[4])
			end
			if t >= DARK_AT then
				quiet()
			end
			draw(t)
			RunService.RenderStepped:Wait()
		end
		quiet()
		ready()
		scene.setColor(color)
		scene.setRays(true)
		Cutscene.sound("ThunderNear", if skin.Rarity == "Legendary" then 0.8 else 0.45, 1.7)
		Cutscene.sound(if skin.Rarity == "Legendary" then "Win" else "Find", 0.6, 1)
		-- A skip also ends here: the skin still bursts out, just without the wait.
		skipped = false
		local burst = os.clock()
		while goesOn() and os.clock() - burst < total - revealAt do
			draw(revealAt + os.clock() - burst)
			RunService.RenderStepped:Wait()
		end
	end)
	SoundMix.hush(0)
	overlay:Destroy()
	playing = false
	if not ok then
		warn(`[CrateShow] {problem}`)
	end
end

return CrateShow
