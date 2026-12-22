--!strict
-- Sons du jeu (Config/Sounds). play(nom) : son d'interface ; play(nom, position) : son dans le monde,
-- qui s'atténue avec la distance. Les sons sont joués côté client seulement (rien à répliquer).

local ContentProvider = game:GetService("ContentProvider")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Sounds = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Sounds"))

local SoundController = {}

local templates: { [string]: Sound } = {}

-- Deux groupes, réglables par le joueur (ToolsController) : bruitages et ambiances
local function newGroup(name: string): SoundGroup
	local group = Instance.new("SoundGroup")
	group.Name = name
	group.Volume = 1
	group.Parent = SoundService
	return group
end
SoundController.Sfx = newGroup("LuckySfx")
SoundController.Ambience = newGroup("LuckyAmbience")

local function template(name: string): Sound?
	local existing = templates[name]
	if existing then
		return existing
	end
	local def = (Sounds :: any)[name] :: Sounds.SoundDef?
	if not def then
		warn(`[Sound] Son inconnu : {name}`)
		return nil
	end
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = `rbxassetid://{def.id}`
	sound.Volume = def.volume
	sound.PlaybackSpeed = def.pitch or 1
	sound.SoundGroup = SoundController.Sfx
	sound.RollOffMinDistance = 10
	sound.RollOffMaxDistance = 80
	templates[name] = sound
	return sound
end

-- Joue un son ; `pitch` change sa hauteur ; `pitchJitter` varie légèrement la hauteur (des coups répétés sonnent moins mécaniques).
function SoundController.play(name: string, position: Vector3?, pitchJitter: number?, pitch: number?)
	local base = template(name)
	if not base then
		return
	end
	if not position then
		base.PlaybackSpeed = ((Sounds :: any)[name].pitch or 1) * (pitch or 1)
		SoundService:PlayLocalSound(base)
		return
	end
	local attachment = Instance.new("Attachment")
	attachment.WorldPosition = position
	attachment.Parent = workspace.Terrain
	local sound = base:Clone()
	if pitch then
		sound.PlaybackSpeed *= pitch
	end
	if pitchJitter then
		sound.PlaybackSpeed *= 1 + (math.random() * 2 - 1) * pitchJitter
	end
	sound.Parent = attachment
	sound:Play()
	Debris:AddItem(attachment, 5)
end

function SoundController:Start()
	local list = {}
	for name in Sounds do
		local sound = template(name)
		if sound then
			table.insert(list, sound)
		end
	end
	ContentProvider:PreloadAsync(list)
end

return SoundController
