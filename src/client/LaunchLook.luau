--!strict
--[[
	LaunchLook: how the launch film is lit and graded: more contrast, brighter glow,
	and a soft background in the close shots. Slow devices do without the blur.
]]

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Launch = require(ReplicatedStorage.Shared.Launch)
local NatureController = require(script.Parent.Controllers.NatureController)

local LaunchLook = {}

local HIGH_AIR = Color3.fromRGB(255, 226, 238)
local BLUR_QUALITY = 0.6 -- devices slower than this get no blur

export type Look = { Grade: ColorCorrectionEffect, Bloom: BloomEffect?, Blur: DepthOfFieldEffect? }

function LaunchLook.build(): Look
	local grade = Instance.new("ColorCorrectionEffect")
	grade.Name = "LaunchGrade"
	grade.Saturation = 0.06
	grade.Parent = Lighting
	local look: Look = { Grade = grade }
	if NatureController.quality() >= BLUR_QUALITY then
		local bloom = Instance.new("BloomEffect")
		bloom.Name = "LaunchBloom"
		bloom.Intensity = 0.3
		bloom.Size = 26
		bloom.Threshold = 1.9 -- only fire and lamps glow, not white paint in the sun
		bloom.Parent = Lighting
		local blur = Instance.new("DepthOfFieldEffect")
		blur.Name = "LaunchBlur"
		blur.FarIntensity = 0
		blur.NearIntensity = 0
		blur.Parent = Lighting
		look.Bloom, look.Blur = bloom, blur
	end
	return look
end

function LaunchLook.update(look: Look, shot: Launch.Shot)
	-- Vesper's night is too dark for a film, so it gets lifted there.
	local night = shot.Place == "Land"
	look.Grade.Contrast = if night then -0.04 else 0.08
	look.Grade.Brightness = if night then 0.07 else 0
	-- High up, Vesper's air turns a plain bright blue. This keeps it violet.
	look.Grade.TintColor = if night and shot.Eye.Y > 60 then HIGH_AIR else Color3.new(1, 1, 1)
	if look.Bloom then
		look.Bloom.Intensity = if shot.Place == "Cabin" then 0.1 else 0.3
	end
	local blur = look.Blur
	if blur then
		local far = (shot.Look - shot.Eye).Magnitude
		-- Only where something is close to the camera.
		blur.Enabled = far < 24
		blur.FocusDistance = far
		blur.InFocusRadius = far * 0.7
		blur.FarIntensity = 0.35
	end
end

function LaunchLook.destroy(look: Look)
	look.Grade:Destroy()
	if look.Bloom then
		look.Bloom:Destroy()
	end
	if look.Blur then
		look.Blur:Destroy()
	end
end

return LaunchLook
