--!strict
-- Test des ids de piles à variante (Copper_Pure, CopperIngot_Ancient).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StackId = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("StackId"))

type Check = (ok: boolean, message: string) -> ()

return function(check: Check)
	check(StackId.make("Copper", "Normal") == "Copper", "make(Copper, Normal) = Copper")
	check(StackId.make("Copper", "Pure") == "Copper_Pure", "make(Copper, Pure) = Copper_Pure")

	local resource, variant = StackId.parseResource("Copper_Ancient")
	check(resource ~= nil and resource.id == "Copper", "parse(Copper_Ancient) → Copper")
	check(variant ~= nil and variant.id == "Ancient", "parse(Copper_Ancient) → Ancient")

	resource, variant = StackId.parseResource("Wood")
	check(resource ~= nil and variant ~= nil and variant.id == "Normal", "parse(Wood) → Wood normal")

	check(StackId.parseResource("Copper_Normal") == nil, "Copper_Normal refusé (la version normale s'écrit Copper)")
	check(StackId.parseResource("Debris_Pure") == nil, "Debris_Pure refusé (pas de nœud de Débris)")
	check(StackId.parseResource("Copper_Gold") == nil, "variante inconnue refusée")
	check(StackId.parseResource("CopperIngot") == nil, "un objet crafté n'est pas une ressource")
	check(StackId.displayName("Silver_Pure") == "Pure Silver", "displayName(Silver_Pure) = Pure Silver")

	local base, variantId = StackId.split("CopperIngot_Pure")
	check(base == "CopperIngot" and variantId == "Pure", "split(CopperIngot_Pure) = CopperIngot, Pure")
	base, variantId = StackId.split("Wood")
	check(base == "Wood" and variantId == "Normal", "split(Wood) = Wood, Normal")
end
