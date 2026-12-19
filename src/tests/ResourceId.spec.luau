--!strict
-- Test des ids de variantes (Copper_Pure, Copper_Ancient).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ResourceId = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ResourceId"))

type Check = (ok: boolean, message: string) -> ()

return function(check: Check)
	check(ResourceId.make("Copper", "Normal") == "Copper", "make(Copper, Normal) = Copper")
	check(ResourceId.make("Copper", "Pure") == "Copper_Pure", "make(Copper, Pure) = Copper_Pure")

	local resource, variant = ResourceId.parse("Copper_Ancient")
	check(resource ~= nil and resource.id == "Copper", "parse(Copper_Ancient) → Copper")
	check(variant ~= nil and variant.id == "Ancient", "parse(Copper_Ancient) → Ancient")

	resource, variant = ResourceId.parse("Wood")
	check(resource ~= nil and variant ~= nil and variant.id == "Normal", "parse(Wood) → Wood normal")

	check(ResourceId.parse("Copper_Normal") == nil, "Copper_Normal refusé (la version normale s'écrit Copper)")
	check(ResourceId.parse("Debris_Pure") == nil, "Debris_Pure refusé (pas de nœud de Débris)")
	check(ResourceId.parse("Copper_Gold") == nil, "variante inconnue refusée")
	check(ResourceId.parse("CopperIngot") == nil, "un objet crafté n'est pas une ressource")
	check(ResourceId.displayName("Silver_Pure") == "Pure Silver", "displayName(Silver_Pure) = Pure Silver")
end
