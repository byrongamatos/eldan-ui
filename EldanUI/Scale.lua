-- Eldan UI: UI scale. "Auto" picks a whole-number scale for the screen, so 1-pixel borders stay sharp
-- (1 up to 1080p-1440p screens, 2 on 4K); otherwise the profile's own value is used.

EldanUI_Shared = EldanUI_Shared or {}
local E = EldanUI_Shared

function E:AutoScale()
	local d = Apollo.GetDisplaySize()
	local nRaw = d.nRawHeight or d.nHeight
	return math.max(1, math.floor(nRaw / 1080 + 0.25))
end

function E:WantedScale()
	local g = self.db.profile.general
	if g.autoScale then return self:AutoScale() end
	return g.uiScale
end

function E:ApplyScale()
	local nWant = self:WantedScale()
	if math.abs((Apollo.GetConsoleVariable("ui.Scale") or 1) - nWant) > 0.001 then
		Apollo.SetConsoleVariable("ui.Scale", nWant)
	end
end

E:On("ProfileChanged", function() E:ApplyScale() end)
