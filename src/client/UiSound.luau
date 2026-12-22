--!strict
--[[
	UiSound: everything the buttons, windows and messages say. With your eyes closed
	you should still know what happened.

	UiSound.play(name) is all a script needs. Ui plays most of it by itself: buttons
	(hover and press), windows (Ui.setOpen) and messages (HudController.notify).

	What the names mean:
	- By hand: Hover, Press, Pick (one out of several: tabs, cards, choices), Step
	  (louder, quieter), SwitchOn, SwitchOff, Open, Close.
	- What came of it: Info, Good, Bad, Equip, Deposit, Buy, Collect, Find, Win, Rebirth.
	  Only play these once the server has said yes or no, never when a button is pressed.

	Sounds never pile up:
	- Of everything that happens in one frame, only the most important is heard. A
	  button that opens a window is the window opening, not a click as well.
	- There is one sound by hand and one result at a time. A new one fades the old one
	  out, and a lesser one can't cut off a greater one that has just begun.
	- While a result is heard, what your hands do is softer.

	The sounds are in World.ogg (see WorldSound). Until the newest file is uploaded, a
	built-in tick at different heights stands in. They follow the "Sound effects" volume
	like every sound (see SoundMix). Loudness is in Config.UiSounds.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local WorldSound = require(script.Parent.WorldSound)

local UiSound = {}

type Rule = {
	Result: boolean?, -- what came of it; the others are done by hand
	Rank: number, -- the higher one wins
	Hold: number, -- seconds in which a lesser sound can't cut it off
	Ticks: { number }, -- the stand-in: how high each tick is
}

local RULES: { [string]: Rule } = {
	Hover = { Rank = 1, Hold = 0.04, Ticks = { 2.6 } },
	Press = { Rank = 2, Hold = 0.05, Ticks = { 1.7 } },
	Pick = { Rank = 3, Hold = 0.05, Ticks = { 2.1 } },
	Step = { Rank = 4, Hold = 0.05, Ticks = { 1.5 } },
	Close = { Rank = 5, Hold = 0.15, Ticks = { 1.5, 1.1 } },
	SwitchOff = { Rank = 6, Hold = 0.15, Ticks = { 1.9, 1.2 } },
	SwitchOn = { Rank = 7, Hold = 0.15, Ticks = { 1.2, 1.9 } },
	Open = { Rank = 8, Hold = 0.25, Ticks = { 1.2, 1.6 } },

	Info = { Result = true, Rank = 10, Hold = 0.2, Ticks = { 2 } },
	Good = { Result = true, Rank = 11, Hold = 0.3, Ticks = { 1.4, 2 } },
	Equip = { Result = true, Rank = 12, Hold = 0.3, Ticks = { 1.9, 2.3 } },
	Bad = { Result = true, Rank = 13, Hold = 0.25, Ticks = { 0.9, 0.65 } },
	Deposit = { Result = true, Rank = 14, Hold = 0.5, Ticks = { 1.2, 1, 1.2 } },
	Buy = { Result = true, Rank = 15, Hold = 0.5, Ticks = { 1.3, 1.75 } },
	Collect = { Result = true, Rank = 16, Hold = 0.7, Ticks = { 1.3, 1.5, 1.75, 2.1 } },
	Find = { Result = true, Rank = 17, Hold = 0.8, Ticks = { 1.2, 1.5, 1.8, 2.4 } },
	Win = { Result = true, Rank = 18, Hold = 1.2, Ticks = { 1.2, 1.5, 1.8, 2.4 } },
	Rebirth = { Result = true, Rank = 19, Hold = 2, Ticks = { 0.8, 1.2, 1.6, 2, 2.4 } },
}
local TICK_GAP = 0.09 -- seconds between the ticks of a stand-in

export type Name =
	"Hover"
	| "Press"
	| "Pick"
	| "Step"
	| "Close"
	| "SwitchOff"
	| "SwitchOn"
	| "Open"
	| "Info"
	| "Good"
	| "Equip"
	| "Bad"
	| "Deposit"
	| "Buy"
	| "Collect"
	| "Find"
	| "Win"
	| "Rebirth"

-- One lane for the hands and one for results. Each has two players, so the old sound
-- can fade while the new one starts.
type Lane = {
	Players: { Sound },
	Now: number, -- which of the two played last
	Turn: number, -- goes up with every sound
	Rank: number,
	HoldsUntil: number,
	RingsUntil: number,
	Fade: Tween?,
}

local function newLane(): Lane
	return { Players = {}, Now = 1, Turn = 0, Rank = 0, HoldsUntil = 0, RingsUntil = 0, Fade = nil }
end

local hands, results = newLane(), newLane()

local function hush(lane: Lane)
	lane.Turn += 1 -- stops the ticks of a stand-in
	local sound = lane.Players[lane.Now]
	if sound == nil or not sound.IsPlaying then
		return
	end
	if lane.Fade then
		lane.Fade:Cancel()
		local older = lane.Players[3 - lane.Now]
		if older then
			older:Stop() -- its fade was cut short
		end
	end
	local fade = TweenService:Create(sound, TweenInfo.new(Config.UiSounds.FadeTime), { Volume = 0 })
	lane.Fade = fade
	fade.Completed:Once(function(state)
		if state == Enum.PlaybackState.Completed then
			sound:Stop()
		end
	end)
	fade:Play()
end

local function start(lane: Lane, name: string, rule: Rule, volume: number, speed: number)
	hush(lane)
	lane.Now = 3 - lane.Now
	local sound = lane.Players[lane.Now]
	if sound == nil then
		sound = WorldSound.create(SoundService, 10, 100)
		sound.Name = "UiSound"
		lane.Players[lane.Now] = sound
	end
	local now = os.clock()
	lane.Rank = rule.Rank
	lane.HoldsUntil = now + rule.Hold
	if WorldSound.has(name) then
		WorldSound.play(sound, name, volume, speed)
		lane.RingsUntil = now + (sound.PlaybackRegion.Max - sound.PlaybackRegion.Min) / speed
		return
	end
	lane.RingsUntil = now + #rule.Ticks * TICK_GAP
	local turn = lane.Turn
	for i, height in rule.Ticks do
		task.delay((i - 1) * TICK_GAP, function()
			-- The real sound may have loaded in between; the other player then has it.
			if lane.Turn == turn then
				WorldSound.playPlain(sound, Config.Sounds.Click, volume, height * speed)
			end
		end)
	end
end

type Wish = { Name: string, Rule: Rule, Speed: number }
local wish: Wish? = nil

local function grant()
	local chosen = wish
	wish = nil
	if chosen == nil then
		return
	end
	local name, rule = chosen.Name, chosen.Rule
	local now = os.clock()
	local lane = if rule.Result then results else hands
	if rule.Rank < lane.Rank and now < lane.HoldsUntil then
		return
	end
	local volume = Config.UiSounds.Volume * Config.UiSounds.Each[name]
	if rule.Result then
		hush(hands)
	elseif now < results.RingsUntil then
		if name == "Hover" then
			return
		end
		volume *= Config.UiSounds.UnderResult
	end
	start(lane, name, rule, volume, chosen.Speed)
end

-- `speed` also makes it higher (above 1) or lower.
function UiSound.play(name: Name, speed: number?)
	local rule = RULES[name]
	local waiting = wish
	if waiting == nil then
		-- The end of the frame, when everything that belongs to one press has happened.
		RunService.Heartbeat:Once(grant)
	elseif rule.Rank < waiting.Rule.Rank then
		return
	end
	wish = { Name = name, Rule = rule, Speed = speed or 1 }
end

-- For the server, which sends the name of a sound along with a message.
function UiSound.isName(name: unknown): boolean
	return typeof(name) == "string" and RULES[name] ~= nil
end

-- Gives a button its hover and press sounds. Ui.button does this by itself; use it for
-- cards and other buttons that are made by hand. Touch screens have no hover.
function UiSound.button(button: GuiButton, name: Name?)
	button.InputBegan:Connect(function(input)
		if
			input.UserInputType == Enum.UserInputType.MouseMovement
			and UserInputService:GetLastInputType() ~= Enum.UserInputType.Touch
		then
			UiSound.play("Hover")
		end
	end)
	button.SelectionGained:Connect(function() -- a controller moves from button to button
		UiSound.play("Hover")
	end)
	button.Activated:Connect(function()
		UiSound.play(name or "Press")
	end)
end

return UiSound
