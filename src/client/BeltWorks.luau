--!strict
--[[
	BeltWorks: moves the parts that work on the ore along a refinery belt.

	The server builds them (WorkBuilder) and says what kind of movement each
	one makes and where on the belt it touches the ore. BeltController asks
	this module every frame where they should be. It all follows from where the
	ore is, so a hammer lands exactly when there is something under it.

	Everything here is for show.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Layout = require(ReplicatedStorage.Shared.RefineryLayout)

local BeltWorks = {}

-- What a gap says when there is no ore on that side.
BeltWorks.FAR = 99

-- How far away the next piece of ore is, and how far the last one has gone.
export type Gap = { ahead: number, since: number }

-- The magnet of a Sorter. `t` counts seconds since it took a nugget.
export type Magnet = { t: number, busy: boolean, side: number, x: number, y: number, nugget: Part? }

type Worker = {
	kind: string,
	home: CFrame,
	turn: CFrame,
	offset: CFrame,
	z: number,
	side: number,
	spin: number,
	plot: Model?,
}
local workers: { [BasePart]: Worker } = {}

type Hit = { id: string, count: number, plot: Model? }
local hits: { [Instance]: Hit } = {}

-- Easing -------------------------------------------------------------------------

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- 1 while ore is right there, falling to 0 when it is `before` studs away or has
-- been gone for `after` studs.
local function near(gap: Gap, before: number, after: number): number
	return math.max(smooth(1 - gap.ahead / before), smooth(1 - gap.since / after))
end

-- Movements ------------------------------------------------------------------------

local MAGNET_UP = 3.2 -- how high the magnet carries a nugget
local MAGNET_REACH = 9.8 -- where the bins are
local TAKE, CARRY, DROP, BACK = 0.3, 0.95, 1.2, 1.9 -- when each step of its trip ends

type Move = (gap: Gap, side: number, magnet: Magnet) -> Vector3
local MOVES: { [string]: Move } = {
	-- Snaps shut on the rock and opens slowly.
	Jaw = function(gap, side)
		local shut = math.max(smooth(1 - gap.ahead / 1.6), smooth(1 - (gap.since - 0.5) / 2))
		return Vector3.new(side * 1.9 * (1 - shut), 0, 0)
	end,
	Brush = function(gap, side)
		return Vector3.new(side * 0.85 * (1 - near(gap, 2.5, 2.5)), 0, 0)
	end,
	Trolley = function(_, _, magnet)
		return Vector3.new(magnet.x, 0, 0)
	end,
	Magnet = function(_, _, magnet)
		return Vector3.new(magnet.x, magnet.y, 0)
	end,
	Gate = function(gap)
		return Vector3.new(0, 3.5 * near(gap, 3.2, 2.4), 0)
	end,
	Buff = function(gap)
		return Vector3.new(0, 1.5 * (1 - near(gap, 1.7, 1.7)), 0)
	end,
	-- Falls in the last stud, stays a moment, then rises.
	Stamp = function(gap)
		local fall = 1 - math.clamp(gap.ahead / 0.9, 0, 1) ^ 0.6
		local rise = 1 - smooth((gap.since - 0.6) / 2)
		return Vector3.new(0, 3 * (1 - math.max(fall, rise)), 0)
	end,
	Grip = function(gap, side)
		return Vector3.new(side * 0.4 * (1 - near(gap, 2, 2)), 0, 0)
	end,
}

function BeltWorks.newMagnet(): Magnet
	return { t = 0, busy = false, side = 1, x = 0, y = MAGNET_UP, nugget = nil }
end

-- Moves the magnet on by `dt`. It dips toward the next ore when it is free.
function BeltWorks.stepMagnet(magnet: Magnet, dt: number, gap: Gap)
	local wantedY = MAGNET_UP
	if magnet.busy then
		magnet.t += dt
		local t = magnet.t
		if t < TAKE then
			magnet.x = 0
		elseif t < CARRY then
			magnet.x = magnet.side * MAGNET_REACH * smooth((t - TAKE) / (CARRY - TAKE))
		elseif t < DROP then
			magnet.x = magnet.side * MAGNET_REACH
		elseif t < BACK then
			magnet.x = magnet.side * MAGNET_REACH * (1 - smooth((t - DROP) / (BACK - DROP)))
		else
			magnet.x = 0
			magnet.busy = false
			magnet.side = -magnet.side
		end
	elseif gap.ahead < 3.2 then
		wantedY = 0
	end
	local step = 14 * dt
	magnet.y += math.clamp(wantedY - magnet.y, -step, step)
end

-- Whether the magnet is down and free to take the ore that is passing.
function BeltWorks.canTake(magnet: Magnet): boolean
	return not magnet.busy and magnet.y < 0.6
end

function BeltWorks.take(magnet: Magnet, nugget: Part)
	magnet.busy = true
	magnet.t = 0
	magnet.nugget = nugget
end

-- Where the nugget is, from the point where it was taken. Nil once it lies in
-- the bin.
function BeltWorks.nuggetAt(magnet: Magnet): Vector3?
	if not magnet.busy or magnet.t >= DROP + 0.25 then
		return nil
	end
	-- Let go over the bin, it falls faster and faster.
	local fallen = math.max(0, magnet.t - CARRY)
	return Vector3.new(magnet.x, magnet.y - 32 * fallen * fallen, 0)
end

-- Adds where every working part of `plot` should be to `parts` and `cframes`.
function BeltWorks.step(
	plot: Model,
	turned: number,
	magnet: Magnet,
	gapAt: (z: number) -> Gap,
	parts: { BasePart },
	cframes: { CFrame }
)
	for part, worker in workers do
		if worker.plot ~= plot then
			continue
		end
		local move = MOVES[worker.kind]
		if move == nil then
			continue
		end
		local shift = move(gapAt(worker.z), worker.side, magnet)
		table.insert(parts, part)
		table.insert(
			cframes,
			worker.home * CFrame.new(shift) * worker.turn * CFrame.Angles(turned * worker.spin, 0, 0) * worker.offset
		)
	end
end

-- Sets off the sparks and the sound of machine `id`.
function BeltWorks.hit(plot: Model, id: string)
	for effect, hit in hits do
		if hit.plot == plot and hit.id == id then
			if effect:IsA("ParticleEmitter") then
				effect:Emit(hit.count)
			elseif effect:IsA("Sound") then
				effect:Play()
			end
		end
	end
end

-- Lightning -------------------------------------------------------------------------

local JOINTS = 5 -- pieces in each bolt
local STORE = CFrame.new(0, -500, 0)

export type Bolts = { parts: { Part }, untilNext: number, shown: boolean }

function BeltWorks.newBolts(folder: Instance): Bolts
	local parts: { Part } = {}
	for _ = 1, JOINTS * 2 do
		local p = Instance.new("Part")
		p.Name = "Bolt"
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		p.Material = Enum.Material.Neon
		p.CFrame = STORE
		p.Parent = folder
		table.insert(parts, p)
	end
	return { parts = parts, untilNext = 0, shown = false }
end

-- Draws a jagged bolt from each coil to `target`, or hides them when it is nil.
function BeltWorks.stepBolts(bolts: Bolts, base: CFrame, target: Vector3?, boosted: boolean, dt: number)
	if target == nil then
		if bolts.shown then
			bolts.shown = false
			for _, p in bolts.parts do
				p.CFrame = STORE
			end
		end
		return
	end
	-- A new shape some 20 times a second is enough.
	bolts.untilNext -= dt
	if bolts.shown and bolts.untilNext > 0 then
		return
	end
	bolts.untilNext = 0.05
	bolts.shown = true
	local color = if boosted then Config.Overdrive.Color else Color3.fromRGB(150, 205, 255)
	for k, side in { -1, 1 } do
		local from = Vector3.new(side * 5.3, 7.2, Layout.WorkZ.OverdriveEngine)
		local a = from
		for i = 1, JOINTS do
			local b = from:Lerp(target, i / JOINTS)
			if i < JOINTS then
				b += Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 1.7
			end
			local p = bolts.parts[(k - 1) * JOINTS + i]
			local width = if boosted then 0.26 else 0.17
			p.Size = Vector3.new(width, width, (b - a).Magnitude + 0.08)
			p.Color = color
			p.CFrame = base * CFrame.lookAt((a + b) / 2, b)
			a = b
		end
	end
end

-- Setup ---------------------------------------------------------------------------------

local function numberOf(instance: Instance, name: string): number
	local value = instance:GetAttribute(name)
	return if typeof(value) == "number" then value else 0
end

local function addWorker(instance: Instance)
	local kind = instance:GetAttribute("WorkKind")
	local home = instance:GetAttribute("WorkHome")
	local turn = instance:GetAttribute("WorkTurn")
	local offset = instance:GetAttribute("WorkOffset")
	if
		not instance:IsA("BasePart")
		or typeof(kind) ~= "string"
		or typeof(home) ~= "CFrame"
		or typeof(turn) ~= "CFrame"
		or typeof(offset) ~= "CFrame"
	then
		return
	end
	workers[instance] = {
		kind = kind,
		home = home,
		turn = turn,
		offset = offset,
		z = numberOf(instance, "WorkZ"),
		side = numberOf(instance, "WorkSide"),
		spin = numberOf(instance, "WorkSpin"),
		plot = instance:FindFirstAncestorOfClass("Model"),
	}
end

local function addHit(instance: Instance)
	local id = instance:GetAttribute("HitId")
	if typeof(id) == "string" then
		hits[instance] = {
			id = id,
			count = numberOf(instance, "HitCount"),
			plot = instance:FindFirstAncestorOfClass("Model"),
		}
	end
end

function BeltWorks.init()
	for tag, make in { RefineryWork = addWorker, RefineryHit = addHit } :: { [string]: (Instance) -> () } do
		for _, instance in CollectionService:GetTagged(tag) do
			make(instance)
		end
		CollectionService:GetInstanceAddedSignal(tag):Connect(make)
	end
	CollectionService:GetInstanceRemovedSignal("RefineryWork"):Connect(function(instance)
		workers[instance :: BasePart] = nil
	end)
	CollectionService:GetInstanceRemovedSignal("RefineryHit"):Connect(function(instance)
		hits[instance] = nil
	end)
end

return BeltWorks
