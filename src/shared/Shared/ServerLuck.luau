--!strict
-- Chance offerte à tout le serveur (dev product ServerLuck). L'état tient dans des attributs de Workspace, posés par
-- ServerLuckService et répliqués à tous : le serveur les lit pour le tirage, les clients pour l'affichage.

local ServerLuck = {}

-- Bonus de chance en cours, secondes restantes et nom de l'acheteur (0, 0, "" sans boost)
function ServerLuck.current(): (number, number, string)
	local ends = (workspace:GetAttribute("ServerLuckUntil") :: number?) or 0
	local remaining = ends - workspace:GetServerTimeNow()
	if remaining <= 0 then
		return 0, 0, ""
	end
	local bonus = (workspace:GetAttribute("ServerLuckBonus") :: number?) or 0
	return bonus, remaining, (workspace:GetAttribute("ServerLuckBy") :: string?) or ""
end

return ServerLuck
