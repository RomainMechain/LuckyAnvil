--!strict
-- Lance les tests (ServerStorage/Tests/*.spec) au Play, uniquement dans Studio.
-- Passe RUN_ON_PLAY à false pour ne plus les lancer à chaque Play.

local RUN_ON_PLAY = true

local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

if not RUN_ON_PLAY or not RunService:IsStudio() then
	return
end

type Spec = (check: (ok: boolean, message: string) -> ()) -> ()

local passed, failed = 0, 0

for _, module in ServerStorage:WaitForChild("Tests"):GetDescendants() do
	if module:IsA("ModuleScript") and module.Name:match("%.spec$") then
		print(`[Tests] {module.Name}`)
		local spec = (require :: any)(module) :: Spec
		local ok, err = pcall(spec, function(condition: boolean, message: string)
			if condition then
				passed += 1
			else
				failed += 1
				warn(`[Tests] ÉCHEC : {message}`)
			end
		end)
		if not ok then
			failed += 1
			warn(`[Tests] ERREUR dans {module.Name} : {err}`)
		end
	end
end

local summary = `[Tests] {passed} réussi(s), {failed} échoué(s)`
if failed > 0 then
	warn(summary)
else
	print(summary)
end
