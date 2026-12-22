--!strict
--[[
	LaunchScreen: what lies over the picture during the trip to Vesper: black bars, the
	cover for cuts, the mission panel (countdown, liftoff, where we are going) and SKIP.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Launch = require(ReplicatedStorage.Shared.Launch)
local Ui = require(script.Parent.Ui)

local LaunchScreen = {}

local BAR = 0.09 -- how much of the screen each black bar takes

export type Screen = {
	Gui: ScreenGui,
	Cover: Frame,
	Bars: { Frame },
	Panel: Frame,
	Title: TextLabel,
	Value: TextLabel,
	Pop: UIScale,
	Skip: TextButton,
}

function LaunchScreen.build(onSkip: () -> ()): Screen
	local gui = Instance.new("ScreenGui")
	gui.Name = "RocketFilm"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 4
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	local scale = Instance.new("UIScale")
	scale.Scale = Ui.getScale()
	scale.Parent = gui

	local function frame(name: string, parent: Instance, size: UDim2, position: UDim2, color: Color3): Frame
		local made = Instance.new("Frame")
		made.Name = name
		made.Size = size
		made.Position = position
		made.BackgroundColor3 = color
		made.BorderSizePixel = 0
		made.Parent = parent
		return made
	end
	local cover = frame("Cover", gui, UDim2.fromScale(1, 1), UDim2.new(), Color3.new())
	cover.BackgroundTransparency = 1
	local bars = {
		frame("TopBar", gui, UDim2.fromScale(1, BAR), UDim2.new(), Color3.new()),
		frame("BottomBar", gui, UDim2.fromScale(1, BAR), UDim2.fromScale(0, 1 - BAR), Color3.new()),
	}

	-- In the corner, so it never covers the rocket.
	local panel = frame("Panel", gui, UDim2.fromOffset(250, 142), UDim2.new(0, 24, 1 - BAR, -16), Ui.Colors.Panel)
	panel.AnchorPoint = Vector2.new(0, 1)
	panel.Visible = false
	Ui.chunky(panel, 18, 4)
	local title = Ui.label({
		Name = "Title",
		Text = "",
		Size = UDim2.new(1, -40, 0, 26),
		Position = UDim2.fromOffset(20, 13),
		Color = Ui.Colors.Soft,
		Parent = panel,
	})
	local well = frame("Well", panel, UDim2.new(1, -36, 0, 68), UDim2.fromOffset(18, 44), Ui.Colors.Well)
	Ui.well(well)
	local value = Ui.label({
		Name = "Value",
		Text = "",
		Size = UDim2.new(1, -20, 0, 54),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = well,
	})
	local pop = Instance.new("UIScale")
	pop.Parent = value
	Ui.hazard(panel, UDim2.new(1, -36, 0, 9), UDim2.fromOffset(18, 119))

	local skip = Ui.button({
		Name = "Skip",
		Text = "SKIP",
		Size = UDim2.fromOffset(124, 54),
		Position = UDim2.new(1, -24, 1 - BAR, -16),
		AnchorPoint = Vector2.new(1, 1),
		Color = Ui.Colors.Card,
		Parent = gui,
	})
	skip.Activated:Connect(function()
		onSkip()
	end)
	gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return {
		Gui = gui,
		Cover = cover,
		Bars = bars,
		Panel = panel,
		Title = title,
		Value = value,
		Pop = pop,
		Skip = skip,
	}
end

-- `lost` = there is nothing to show, so the screen stays black.
function LaunchScreen.update(screen: Screen, t: number, lost: boolean)
	local count = Launch.count(t)
	local s = t - Launch.Space
	local title: string, value: string, color = "", "", Ui.Colors.Text
	local age = 1 -- since the words changed; new ones pop in big and settle
	if count then
		title, value = "LAUNCH IN", tostring(count)
		age = 1 - ((Launch.Lift - t) % 1)
	elseif t >= Launch.Lift and t < Launch.Lift + 2 then
		title, value, color = "WE HAVE", "LIFTOFF!", Ui.Colors.Gold
		age = t - Launch.Lift
	elseif s > Launch.Jump and s < Launch.Arrive - 0.4 then
		title, value = "CROSSING TO", Config.Planet.Name:upper()
	else
		-- What the pilot feels, a few times a second so it can be read.
		local force = Launch.force(math.floor(t * 6) / 6)
		if force then
			title = Launch.phase(t)
			value = string.format("%.1f", force) .. " G"
		end
	end
	screen.Panel.Visible = value ~= "" and not lost
	screen.Title.Text = title
	screen.Value.Text = value
	screen.Value.TextColor3 = color
	screen.Pop.Scale = 1 + 0.35 * math.max(0, 1 - age * 5)

	local much, shade = Launch.cover(t)
	if lost then
		much, shade = 1, Color3.new()
	end
	screen.Cover.BackgroundColor3 = shade
	screen.Cover.BackgroundTransparency = 1 - much
	-- The bars slide away as the player takes over.
	local bar = BAR * (1 - Launch.ease(t, Launch.Finish - 1.1, Launch.Finish - 0.1))
	screen.Bars[1].Size = UDim2.fromScale(1, bar)
	screen.Bars[2].Size = UDim2.fromScale(1, bar)
	screen.Bars[2].Position = UDim2.fromScale(0, 1 - bar)
	screen.Skip.Visible = t < Launch.Finish - 1.2
end

function LaunchScreen.destroy(screen: Screen)
	screen.Gui:Destroy()
end

return LaunchScreen
