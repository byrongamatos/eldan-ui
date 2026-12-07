-- Eldan UI group interrupts: each group member's interrupts with the time until each is ready, from
-- EldanUI/Cooldowns.lua (spells we saw take interrupt armor, guessed from their base cooldown, or exact times an
-- Eldan UI user sent on the addon channel). A member shows once we know one of their interrupts.

local GF = EldanUI_Group
local K = {}
GF.kicks = K
local E, G, L

local STRINGS = { GroupInterrupts = "Group interrupts" }
local ROWS, ICONS, ROW_H, W = 10, 3, 26, 190

function K:Build()
	if self.wnd and self.wnd:IsValid() then self.wnd:Destroy() end
	local theme = E:Theme()
	local rows = {}
	for r = 1, ROWS do
		local y = (r - 1) * (ROW_H + 2)
		local kids = { G.Text("Name", { 0, 0, 1, 1, 4, 0, -ICONS * ROW_H - 4, 0 }, "", { color = theme.text }) }
		for i = 1, ICONS do
			local x = -i * ROW_H
			kids[#kids + 1] = G.Flat("Kick" .. i, { 1, 0, 1, 1, x, 1, x + ROW_H - 2, -1 }, theme.edge, {
				-- The shade is the icon's child: a sibling drawn after an icon picture still shows under it.
				{ name = "Icon", anchor = G.Fill(1), attrs = { Picture = true, IgnoreMouse = true, BGColor = "ffffffff" },
					children = { G.Flat("Shade", G.Fill(0), "88000000") } },
				G.Text("Time", G.Fill(0), "", { center = true, font = E.Media.fontBold }),
			})
		end
		rows[r] = G.Window("Row" .. r, { 0, 0, 1, 0, 0, y, 0, y + ROW_H }, theme, kids, nil, { small = true })
	end
	local h = ROWS * (ROW_H + 2)
	self.wnd = G.Create({ name = "EldanInterrupts", anchor = G.Box(0, 0, W, h), attrs = { IgnoreMouse = true }, children = rows }, nil)
	self.rows = {}
	for r = 1, ROWS do
		local wnd = G.Find(self.wnd, "Row" .. r)
		local row = { wnd = wnd, name = G.Find(wnd, "Name"), kicks = {} }
		for i = 1, ICONS do
			local k = G.Find(wnd, "Kick" .. i)
			row.kicks[i] = { wnd = k, icon = k:FindChild("Icon"), shade = G.Find(k, "Shade"), time = G.Find(k, "Time") }
		end
		self.rows[r] = row
	end
	-- Above the group frames (Group.lua puts them at 30 percent down the left edge).
	E:RegisterMover("interrupts", self.wnd, L.GroupInterrupts, { 0, 0.3, 0, 0.3, 24, -h - 16, 24 + W, -16 })
end

function K:Update()
	if not (self.wnd and self.wnd:IsValid()) then return end
	local members = {}
	for i = 1, GroupLib.InGroup() and GroupLib.GetMemberCount() or 0 do
		local m = GroupLib.GetGroupMember(i)
		local list = m and E:CooldownsOf(m.strCharacterName, true, true)
		if list and #list > 0 then members[#members + 1] = { m = m, list = list } end
	end
	local now = GameLib.GetGameTime()
	for r, row in ipairs(self.rows) do
		local d = members[r]
		row.wnd:Show(d ~= nil)
		if d then
			row.name:SetText(d.m.strCharacterName)
			row.name:SetTextColor(E:ClassColor(d.m.eClassId))
			for i, k in ipairs(row.kicks) do
				local c = d.list[i]
				k.wnd:Show(c ~= nil)
				if c then
					local left = c.ends - now
					k.icon:SetSprite(c.spl:GetIcon())
					k.shade:Show(left > 0)
					k.time:SetText(left > 0 and tostring(math.ceil(left)) or "")
				end
			end
		end
	end
	self.wnd:Show(#members > 0 or E:IsMoveMode())
end

function K:OnLoad(e)
	E, G, L = e, e.Gui, e.L
	for k, v in pairs(STRINGS) do rawset(L, k, v) end
	self:Build()
end
