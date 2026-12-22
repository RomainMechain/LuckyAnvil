--!strict
-- Pouvoir « ore sense » (objet caché) : les nœuds Purs et Anciens proches brillent à travers le décor.
-- Leur variante est déjà visible de tous de près (attribut du nœud) : aucune information secrète ici.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local Theme = require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("Theme"))
local ClientState = require(script.Parent.Parent:WaitForChild("ClientState"))

local RANGE = 120
local MAX = 6 -- un Highlight coûte cher sur mobile

local OreSenseController = {}

local pool: { Highlight } = {}

function OreSenseController:Start()
	local holder = Instance.new("Folder")
	holder.Name = "OreSense"
	holder.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	while true do
		task.wait(1)
		local state = ClientState.current
		local character = Players.LocalPlayer.Character
		local found: { { node: Instance, distance: number } } = {}
		if state and state.effects.oreSense and character then
			local from = character:GetPivot().Position
			for _, node in CollectionService:GetTagged("HarvestNode") do
				local variant = node:GetAttribute("Variant")
				if
					(variant == "Pure" or variant == "Ancient")
					and node:GetAttribute("Alive") == true
					and node:IsA("PVInstance")
				then
					local distance = (node:GetPivot().Position - from).Magnitude
					if distance <= RANGE then
						table.insert(found, { node = node, distance = distance })
					end
				end
			end
			table.sort(found, function(a, b)
				return a.distance < b.distance
			end)
		end
		for i = 1, MAX do
			local entry = found[i]
			local highlight = pool[i]
			if entry and not highlight then
				highlight = Instance.new("Highlight")
				highlight.FillTransparency = 0.6
				highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
				highlight.Parent = holder
				pool[i] = highlight
			end
			if highlight then
				highlight.Enabled = entry ~= nil
				if entry then
					local ancient = entry.node:GetAttribute("Variant") == "Ancient"
					local color = if ancient then Theme.Colors.Ancient else Theme.Colors.Pure
					highlight.Adornee = entry.node
					highlight.FillColor = color
					highlight.OutlineColor = color
				end
			end
		end
	end
end

return OreSenseController
