--!strict
-- Ids des ressources avec variante : « Copper » (normale), « Copper_Pure », « Copper_Ancient ».
-- Seules les ressources récoltables sur un nœud (harvestXp > 0) ont des variantes.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Config")
local Resources = require(Config:WaitForChild("Resources"))
local NodeVariants = require(Config:WaitForChild("NodeVariants"))

local SEPARATOR = "_"

local ResourceId = {}

function ResourceId.make(baseId: string, variantId: string): string
	return if variantId == "Normal" then baseId else baseId .. SEPARATOR .. variantId
end

-- Décompose un id de ressource. Renvoie nil si ce n'est pas une ressource (ex. un objet crafté).
function ResourceId.parse(id: string): (Resources.ResourceDef?, NodeVariants.VariantDef?)
	local resource = Resources[id]
	if resource then
		return resource, NodeVariants.Normal
	end
	local baseId, variantId = string.match(id, "^(%w+)" .. SEPARATOR .. "(%w+)$")
	if not baseId or not variantId or variantId == "Normal" then
		return nil, nil
	end
	local base, variant = Resources[baseId], NodeVariants[variantId]
	if not base or not variant or base.harvestXp <= 0 then
		return nil, nil
	end
	return base, variant
end

function ResourceId.displayName(id: string): string?
	local resource, variant = ResourceId.parse(id)
	if not resource or not variant then
		return nil
	end
	return if variant.name == "" then resource.name else `{variant.name} {resource.name}`
end

return ResourceId
