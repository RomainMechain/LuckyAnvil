--!strict
-- Ids des piles avec variante : « Copper » (normale), « Copper_Pure », « CopperIngot_Ancient »...
-- Ce module ne connaît que les ressources (Config/Resources). Les intermédiaires à variante sont validés
-- côté serveur, car leurs recettes (dont l'Acier léger, cachée) ne doivent pas être envoyées au client.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = ReplicatedStorage:WaitForChild("Config")
local Resources = require(Config:WaitForChild("Resources"))
local NodeVariants = require(Config:WaitForChild("NodeVariants"))

local SEPARATOR = "_"

local StackId = {}

function StackId.make(baseId: string, variantId: string): string
	return if variantId == "Normal" then baseId else baseId .. SEPARATOR .. variantId
end

-- Découpe un id sans rien valider : « CopperIngot_Pure » → « CopperIngot », « Pure » ; « Wood » → « Wood », « Normal ».
function StackId.split(id: string): (string, string)
	local baseId, variantId = string.match(id, "^(%w+)" .. SEPARATOR .. "(%w+)$")
	if baseId and variantId then
		return baseId, variantId
	end
	return id, "Normal"
end

-- Décompose un id de RESSOURCE. Renvoie nil si ce n'est pas une ressource valide (ex. un objet crafté).
-- Seules les ressources récoltables sur un nœud (harvestXp > 0) ont des variantes.
function StackId.parseResource(id: string): (Resources.ResourceDef?, NodeVariants.VariantDef?)
	local baseId, variantId = StackId.split(id)
	local resource, variant = Resources[baseId], NodeVariants[variantId]
	if not resource or not variant or id ~= StackId.make(baseId, variantId) then
		return nil, nil -- inconnu, ou forme non canonique comme « Copper_Normal »
	end
	if variant.id ~= "Normal" and resource.harvestXp <= 0 then
		return nil, nil -- pas de Débris Purs : seules les ressources de nœud ont des variantes
	end
	return resource, variant
end

function StackId.displayName(id: string): string?
	local resource, variant = StackId.parseResource(id)
	if not resource or not variant then
		return nil
	end
	return if variant.name == "" then resource.name else `{variant.name} {resource.name}`
end

return StackId
