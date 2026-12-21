--!strict
--[[
	CommunityScreen: what is painted on the community board in the village square.

	The boost in big gold letters, then a card for likes, favorites and group
	members with an icon, the count, a progress bar to the next step and how many
	more it takes. The icons are drawn from plain shapes, so no pictures are needed.

	Everything is in pixels: the board is WIDTH x HEIGHT of them.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Community = require(ReplicatedStorage.Shared.Community)
local Config = require(ReplicatedStorage.Shared.Config)
local WorldParts = require(script.Parent.WorldParts)

local CommunityScreen = {}

type Card = { count: TextLabel, boost: TextLabel, fill: Frame, progress: TextLabel, more: TextLabel }
export type Screen = { total: TextLabel, cards: { [string]: Card } }

local PIXELS = 80 -- per stud
CommunityScreen.WIDTH = 9.6 -- studs
CommunityScreen.HEIGHT = 8 -- studs
local WIDTH = CommunityScreen.WIDTH * PIXELS

local FONT = Enum.Font.FredokaOne
local WHITE = Color3.new(1, 1, 1)
local GOLD = Color3.fromRGB(255, 214, 74)
local SOFT = Color3.fromRGB(205, 212, 255)
local OUTLINE = Color3.fromRGB(26, 20, 58)
local BACK = Color3.fromRGB(62, 58, 168)
local CARD = Color3.fromRGB(92, 104, 226)
local WELL = Color3.fromRGB(42, 38, 116)

local LOOKS: { [string]: { Color: Color3, One: string, Many: string } } = {
	Likes = { Color = Color3.fromRGB(70, 200, 110), One = "like", Many = "likes" },
	Favorites = { Color = Color3.fromRGB(255, 166, 40), One = "favorite", Many = "favorites" },
	Members = { Color = Color3.fromRGB(64, 170, 255), One = "member", Many = "members" },
}

-- 12345 -> "12,345"
local function commas(n: number): string
	local text = string.format("%.0f", n)
	while true do
		local longer, changed = text:gsub("^(%d+)(%d%d%d)", "%1,%2")
		text = longer
		if changed == 0 then
			return text
		end
	end
end

local function round(parent: Instance, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
end

local function outline(parent: Instance, thickness: number)
	local stroke = Instance.new("UIStroke")
	stroke.Color = OUTLINE
	stroke.Thickness = thickness
	stroke.LineJoinMode = Enum.LineJoinMode.Round
	stroke.Parent = parent
end

-- Lighter at the top and darker at the bottom, so a box looks thick.
local function shade(parent: Instance, darkest: number)
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new(WHITE, Color3.new(darkest, darkest, darkest))
	gradient.Rotation = 90
	gradient.Parent = parent
end

local function box(
	parent: Instance,
	name: string,
	x: number,
	y: number,
	width: number,
	height: number,
	color: Color3,
	radius: number
): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.Position = UDim2.fromOffset(x, y)
	frame.Size = UDim2.fromOffset(width, height)
	frame.BackgroundColor3 = color
	frame.BorderSizePixel = 0
	frame.Parent = parent
	round(frame, radius)
	return frame
end

local function text(
	parent: Instance,
	name: string,
	x: number,
	y: number,
	width: number,
	height: number,
	color: Color3,
	align: Enum.TextXAlignment
): TextLabel
	local label =
		WorldParts.screenText(parent, name, "", UDim2.fromOffset(x, y), UDim2.fromOffset(width, height), color, FONT)
	label.TextXAlignment = align
	outline(label, math.max(2, height / 16))
	return label
end

-- Icons ----------------------------------------------------------------------------
-- Each is drawn in white on a 96 x 96 tile.

local function thumb(tile: Frame)
	local up = box(tile, "Thumb", 43, 15, 18, 42, WHITE, 9)
	up.Rotation = 16
	box(tile, "Cuff", 17, 43, 14, 36, WHITE, 5)
	box(tile, "Hand", 35, 41, 34, 38, WHITE, 8)
	for i = 0, 3 do
		box(tile, "Finger", 50, 41 + i * 9.5, 29 - math.abs(i - 1) * 2, 8.5, WHITE, 4)
	end
end

local function star(tile: Frame)
	-- Five points: two thin bars lean together to make each one.
	for i = 0, 4 do
		local angle = i * 72
		local out = math.rad(angle)
		for _, side in { -1, 1 } do
			local lean = out + math.rad(side * 21)
			local x, y = 48 + math.sin(lean) * 15, 50 - math.cos(lean) * 15
			local tipX, tipY = 48 + math.sin(out) * 36, 50 - math.cos(out) * 36
			local length = math.sqrt((tipX - x) ^ 2 + (tipY - y) ^ 2) + 9
			local point = box(tile, "Point", (x + tipX) / 2 - 6.5, (y + tipY) / 2 - length / 2, 13, length, WHITE, 7)
			point.Rotation = math.deg(math.atan2(tipX - x, y - tipY))
		end
	end
	box(tile, "Middle", 29, 31, 38, 38, WHITE, 19)
end

local function people(tile: Frame)
	for _, side in { -1, 1 } do
		box(tile, "Head", 48 + side * 25 - 9, 27, 18, 18, SOFT, 9)
		box(tile, "Body", 48 + side * 25 - 14, 49, 28, 26, SOFT, 12)
	end
	local color = (tile :: Frame).BackgroundColor3
	box(tile, "Gap", 48 - 23, 43, 46, 40, color, 20) -- keeps the front one apart from the others
	box(tile, "Head", 48 - 13, 15, 26, 26, WHITE, 13)
	box(tile, "Body", 48 - 19, 46, 38, 33, WHITE, 16)
end

local ICONS: { [string]: (Frame) -> () } = { Likes = thumb, Favorites = star, Members = people }

-- The screen -------------------------------------------------------------------------

local function buildCard(parent: Instance, kind: Community.Kind, y: number): Card
	local look = LOOKS[kind.Key]
	local width = WIDTH - 40
	local card = box(parent, kind.Key, 20, y, width, 134, CARD, 24)
	outline(card, 5)
	shade(card, 0.8)

	local tile = box(card, "Icon", 18, 19, 96, 96, look.Color, 22)
	outline(tile, 4)
	ICONS[kind.Key](tile)

	local left, right = Enum.TextXAlignment.Left, Enum.TextXAlignment.Right
	local name = text(card, "Name", 134, 10, 250, 36, WHITE, left)
	name.Text = kind.Name
	local count = text(card, "Count", 372, 6, 190, 44, WHITE, right)
	local pill = box(card, "Pill", width - 146, 11, 130, 36, WELL, 18)
	outline(pill, 3)
	local boost = text(pill, "Boost", 10, 4, 110, 28, GOLD, Enum.TextXAlignment.Center)

	local barWidth = width - 134 - 18
	local bar = box(card, "Bar", 134, 56, barWidth, 38, WELL, 19)
	outline(bar, 4)
	local fill = box(bar, "Fill", 0, 0, 0, 38, look.Color, 19)
	shade(fill, 0.72)
	local progress = text(bar, "Progress", 10, 5, barWidth - 20, 28, WHITE, Enum.TextXAlignment.Center)
	local more = text(card, "More", 138, 101, barWidth - 8, 25, SOFT, left)
	return { count = count, boost = boost, fill = fill, progress = progress, more = more }
end

function CommunityScreen.build(panel: BasePart, face: Enum.NormalId): Screen
	local gui = WorldParts.surfaceScreen(panel, "Community" .. face.Name, face)
	gui.PixelsPerStud = PIXELS
	gui.LightInfluence = 0.15
	gui.MaxDistance = 120
	local back = box(gui, "Back", 0, 0, WIDTH, CommunityScreen.HEIGHT * PIXELS, BACK, 0)
	shade(back, 0.7)

	local center = Enum.TextXAlignment.Center
	local title = text(back, "Title", 40, 14, WIDTH - 80, 40, SOFT, center)
	title.Text = "COMMUNITY BOOST"
	local total = text(back, "Total", 30, 54, WIDTH - 60, 82, GOLD, center)
	local sub = text(back, "Sub", 40, 138, WIDTH - 80, 28, WHITE, center)
	sub.Text = "for every player, on every server"

	local cards: { [string]: Card } = {}
	for i, kind in Community.Kinds do
		cards[kind.Key] = buildCard(back, kind, 180 + (i - 1) * 150)
	end
	return { total = total, cards = cards }
end

-- Writes the counts that are on Workspace right now.
function CommunityScreen.draw(screen: Screen)
	screen.total.Text = `{Community.format(Community.multiplier())} COINS`
	for _, kind in Community.Kinds do
		local card, look = screen.cards[kind.Key], LOOKS[kind.Key]
		local count = Community.count(kind.Key)
		local reached, from, goal = Community.steps(count)
		card.count.Text = commas(count)
		card.boost.Text = "+" .. Community.format(reached * Config.Community.PerStep)

		local done, size = count - from, goal - from
		card.progress.Text = `{commas(done)} / {commas(size)}`
		-- A sliver narrower than its round ends would look broken.
		card.fill.Visible = done > 0
		card.fill.Size = UDim2.new(done / size, math.floor(38 * (1 - done / size)), 1, 0)

		local left = goal - count
		local step = Community.format(Config.Community.PerStep)
		card.more.Text = `{commas(left)} more {if left == 1 then look.One else look.Many} to the next +{step}`
	end
end

return CommunityScreen
