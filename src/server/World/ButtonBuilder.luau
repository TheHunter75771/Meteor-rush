--!strict
--[[
	ButtonBuilder: step-on buttons and the displays that stand behind them.

	A button is a steel plate set in the floor. TycoonService checks who is
	standing on the "Button" part and does the buying. These attributes on it
	tell clients how to color it (see TycoonController):
	  Price   what it costs (missing when there is nothing left to buy)

	The big display behind a machine's button shows its level, what it gives
	now and what the next level gives. Building pieces get a smaller one.
]]

local CollectionService = game:GetService("CollectionService")

local MeshKit = require(script.Parent.MeshKit)
local WorldParts = require(script.Parent.WorldParts)

local ButtonBuilder = {}

local add = WorldParts.detail
local place = MeshKit.place

local METAL = Enum.Material.Metal
local PAINT = Enum.Material.SmoothPlastic
local NEON = Enum.Material.Neon

local HOUSING = Color3.fromRGB(62, 66, 74)
local SCREEN = Color3.fromRGB(14, 16, 22)
local PANEL = Color3.fromRGB(34, 38, 48)
local GRAY = Color3.fromRGB(168, 174, 188)
local WHITE = Color3.new(1, 1, 1)
local GOLD = Color3.fromRGB(255, 205, 80)
local GREEN = Color3.fromRGB(120, 230, 130)
local OFF = Color3.fromRGB(92, 96, 106)

export type MachineInfo = {
	Title: string,
	Color: Color3,
	Level: number,
	MaxLevel: number,
	Now: string, -- what this level gives
	Next: string?, -- what the next level gives (nil = maxed)
	Price: number?,
	Scale: number?, -- size of the display (1 = full size)
}

-- 12500 -> "12,500"
local function commas(n: number): string
	local text = tostring(math.floor(n))
	while true do
		local changed, count = text:gsub("^(%d+)(%d%d%d)", "%1,%2")
		text = changed
		if count == 0 then
			return text
		end
	end
end

local function text(
	parent: Instance,
	name: string,
	words: string,
	x: number,
	y: number,
	width: number,
	height: number,
	color: Color3,
	font: Enum.Font?
): TextLabel
	return WorldParts.screenText(
		parent,
		name,
		words,
		UDim2.fromScale(x, y),
		UDim2.fromScale(width, height),
		color,
		font or Enum.Font.GothamBold
	)
end

local function box(parent: Instance, x: number, y: number, width: number, height: number, color: Color3): Frame
	local frame = Instance.new("Frame")
	frame.Position = UDim2.fromScale(x, y)
	frame.Size = UDim2.fromScale(width, height)
	frame.BackgroundColor3 = color
	frame.BorderSizePixel = 0
	frame.Parent = parent
	return frame
end

-- The plate in the floor. Words on it read right for someone facing +Z of `at`.
local function plate(parent: Instance, at: CFrame, price: number?)
	place(parent, "ButtonPad", at, HOUSING, METAL)
	local button = add(parent, "Button", Vector3.new(4.3, 0.24, 4.3), at * CFrame.new(0, 0.16, 0), OFF, NEON)
	button.Transparency = 0.15
	CollectionService:AddTag(button, "TycoonButton")
	if price then
		button:SetAttribute("Price", price)
	end
	local gui = WorldParts.surfaceScreen(button, "Paint", Enum.NormalId.Top)
	gui.MaxDistance = 70
	local dark = Color3.fromRGB(18, 22, 24)
	if price == 0 then
		text(gui, "Price", "FREE", 0.05, 0.2, 0.9, 0.36, dark, Enum.Font.FredokaOne)
		text(gui, "Coins", "IN STUDIO", 0.15, 0.58, 0.7, 0.2, dark, Enum.Font.FredokaOne)
	elseif price then
		text(gui, "Price", commas(price), 0.05, 0.2, 0.9, 0.36, dark, Enum.Font.FredokaOne)
		text(gui, "Coins", "COINS", 0.2, 0.58, 0.6, 0.2, dark, Enum.Font.FredokaOne)
	else
		text(gui, "Price", "MAX", 0.1, 0.3, 0.8, 0.4, dark, Enum.Font.FredokaOne)
	end
end

local function screen(parent: Instance, at: CFrame, size: Vector3, color: Color3, face: Enum.NormalId): SurfaceGui
	local glass = add(parent, "BoardScreen", size, at, SCREEN, PAINT)
	add(
		parent,
		"BoardTrim",
		Vector3.new(size.X, size.Y * 0.03, size.Z + 0.06),
		at * CFrame.new(0, size.Y * 0.485, 0),
		color,
		NEON
	)
	local gui = WorldParts.surfaceScreen(glass, "Display", face)
	gui.PixelsPerStud = 60
	gui.MaxDistance = 130
	return gui
end

-- A machine's display with its button in front. `at` is on the floor under the
-- display, which looks toward -Z. `reach` is how far in front the button is.
function ButtonBuilder.machine(parent: Instance, at: CFrame, reach: number, info: MachineInfo)
	local scale = info.Scale or 1
	place(parent, "LevelBoard", at, HOUSING, METAL, { Shadow = true, Scale = Vector3.one * scale })
	MeshKit.stopper(
		parent,
		"LevelBoard",
		HOUSING,
		Vector3.new(8.2 * scale, 3.4, 0.6),
		at * CFrame.new(0, 1.7, 0.4 * scale)
	)
	local gui = screen(
		parent,
		at * CFrame.new(0, 6.2 * scale, 0.04 * scale),
		Vector3.new(7.8 * scale, 4.8 * scale, 0.12),
		info.Color,
		Enum.NormalId.Front
	)
	local built = info.Level > 1 or info.Price == nil
	text(gui, "Title", info.Title:upper(), 0.04, 0.05, 0.92, 0.2, info.Color, Enum.Font.FredokaOne)
	-- One light per level.
	local gap = 0.92 / info.MaxLevel
	for i = 1, info.MaxLevel do
		box(gui, 0.04 + (i - 1) * gap, 0.4, gap * 0.82, 0.05, if i <= info.Level then info.Color else PANEL)
	end
	text(
		gui,
		"Level",
		if info.Next == nil then `LEVEL {info.Level} (MAX)` else `LEVEL {info.Level} OF {info.MaxLevel}`,
		0.04,
		0.27,
		0.92,
		0.11,
		GRAY
	)

	local function panel(x: number, width: number, head: string, value: string, color: Color3)
		local back = box(gui, x, 0.49, width, 0.27, PANEL)
		text(back, "Head", head, 0.05, 0.06, 0.9, 0.3, GRAY)
		text(back, "Value", value, 0.05, 0.38, 0.9, 0.54, color)
	end
	if info.Next then
		panel(0.04, 0.45, "NOW", info.Now, WHITE)
		panel(0.51, 0.45, "NEXT LEVEL", info.Next, GREEN)
		local verb = if built then "UPGRADE" else "BUILD"
		text(gui, "Price", `{verb}: {commas(info.Price or 0)} COINS`, 0.04, 0.8, 0.92, 0.15, GOLD, Enum.Font.FredokaOne)
	else
		panel(0.04, 0.92, "NOW", info.Now, WHITE)
		text(gui, "Price", "FULLY UPGRADED", 0.04, 0.8, 0.92, 0.15, GOLD, Enum.Font.FredokaOne)
	end
	plate(parent, at * CFrame.new(0, 0, -reach), info.Price)
end

-- A building piece's button, with a small sign behind it that reads from both
-- sides. `at` is the middle of the button on the floor. `gives` is what you get.
function ButtonBuilder.piece(parent: Instance, at: CFrame, title: string, price: number, gives: string)
	plate(parent, at, price)
	local post = at * CFrame.new(0, 0, 3)
	for _, x in { -2.2, 2.2 } do
		add(parent, "SignPost", Vector3.new(0.24, 5.4, 0.24), post * CFrame.new(x, 2.7, 0.14), HOUSING, METAL)
	end
	add(parent, "SignBack", Vector3.new(5.6, 2.9, 0.14), post * CFrame.new(0, 4.3, 0), HOUSING, METAL)
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local out = if face == Enum.NormalId.Front then -0.1 else 0.1
		local gui = screen(parent, post * CFrame.new(0, 4.3, out), Vector3.new(5.3, 2.6, 0.08), GOLD, face)
		text(gui, "Title", title:upper(), 0.04, 0.08, 0.92, 0.36, WHITE, Enum.Font.FredokaOne)
		text(gui, "Bonus", gives, 0.04, 0.47, 0.92, 0.17, GREEN)
		text(gui, "Price", `{commas(price)} COINS`, 0.04, 0.68, 0.92, 0.24, GOLD, Enum.Font.FredokaOne)
	end
end

-- The same, with a low sign that leans back, for places where a tall one would hide
-- what is behind it.
function ButtonBuilder.low(parent: Instance, at: CFrame, title: string, price: number, gives: string)
	plate(parent, at, price)
	local sign = at * CFrame.new(0, 1.35, 2.75) * CFrame.Angles(math.rad(20), 0, 0)
	for _, x in { -1.7, 1.7 } do
		add(parent, "SignPost", Vector3.new(0.24, 0.9, 0.24), at * CFrame.new(x, 0.45, 2.85), HOUSING, METAL)
	end
	add(parent, "SignBack", Vector3.new(4.7, 1.9, 0.14), sign, HOUSING, METAL)
	local gui = screen(parent, sign * CFrame.new(0, 0, -0.1), Vector3.new(4.5, 1.7, 0.08), GOLD, Enum.NormalId.Front)
	text(gui, "Title", title:upper(), 0.04, 0.08, 0.92, 0.36, WHITE, Enum.Font.FredokaOne)
	text(gui, "Bonus", gives, 0.04, 0.47, 0.92, 0.17, GREEN)
	text(gui, "Price", `{commas(price)} COINS`, 0.04, 0.68, 0.92, 0.24, GOLD, Enum.Font.FredokaOne)
end

return ButtonBuilder
