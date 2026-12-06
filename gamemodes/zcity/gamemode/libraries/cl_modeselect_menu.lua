if CLIENT then
    -- ============================================================
    -- Admin panel / game mode queue / player stats
    -- Same look as the ESC menu pages: blurred black & white game behind, top bar with a
    -- typed-in title and RETURN, rounded grey cards with a light strip on the left when lit.
    -- Network messages are unchanged.
    -- ============================================================
    zb.availableModes = zb.availableModes or {}
    zb.RoundList = zb.RoundList or {}
    zb.nextround = zb.nextround or nil

    local queueView = nil       -- the open queue list (refreshed when the server sends the list)
    local statsPage = nil
    local currentPage = nil
    local selectedModes = {}

    net.Receive("ZB_SendModesInfo", function()
        zb.availableModes = net.ReadTable()
    end)

    net.Receive("ZB_SendRoundList", function()
        zb.RoundList = net.ReadTable()
        zb.nextround = net.ReadString()
        table.insert(zb.RoundList, 1, zb.nextround)
        zb.nextround = nil
        if IsValid(queueView) then
            queueView:QueueUpdate()
        end
    end)

    net.Receive("ZB_NotifyRoundListChange", function()
        local playerName = net.ReadString()

        chat.AddText(Color(180, 180, 255), playerName, Color(255, 255, 255), " has modified the game mode queue")

        net.Start("ZB_RequestRoundList")
        net.SendToServer()
    end)

    -- ---------- look ----------
    local ADM = {
        bar      = Color(28, 28, 28, 180),
        panel    = Color(28, 28, 28, 180),
        border   = Color(180, 180, 180),
        btn      = Color(31, 31, 31, 205),
        btnHover = Color(48, 48, 48, 235),
        accent   = Color(225, 225, 225),
        white    = Color(240, 240, 240),
        text     = Color(220, 220, 220),
        textIdle = Color(188, 188, 188),
        textDim  = Color(140, 140, 140),
        label    = Color(132, 132, 132),
        danger   = Color(205, 70, 70),
        good     = Color(110, 200, 95),
        warn     = Color(232, 160, 60),
    }
    local SOUND_HOVER = "ui/rem_hover.wav"
    local SOUND_SELECT = "ui/rem_select.wav"

    local function AU(n)
        return math.floor(n * math.min(ScrW(), ScrH()) / 1000)
    end

    local function CreateAdminFonts()
        local scale = math.min(ScrW(), ScrH()) / 1000
        local mono = "IBM Plex Mono"
        surface.CreateFont("ZB_Adm_Title", { font = mono, size = math.max(18, math.floor(38 * scale)), weight = 400, antialias = true })
        surface.CreateFont("ZB_Adm_Big", { font = mono, size = math.max(16, math.floor(30 * scale)), weight = 400, antialias = true })
        surface.CreateFont("ZB_Adm_Button", { font = mono, size = math.max(14, math.floor(21 * scale)), weight = 400, antialias = true })
        surface.CreateFont("ZB_Adm_Row", { font = mono, size = math.max(13, math.floor(19 * scale)), weight = 400, antialias = true })
        surface.CreateFont("ZB_Adm_Small", { font = mono, size = math.max(11, math.floor(15 * scale)), weight = 400, antialias = true })
        surface.CreateFont("ZB_Adm_Tiny", { font = mono, size = math.max(10, math.floor(13 * scale)), weight = 400, antialias = true })
    end
    hook.Add("OnScreenSizeChanged", "ZB_Admin_Fonts", CreateAdminFonts)
    CreateAdminFonts()

    local function Reveal(text, openTime)
        local chars = math.Clamp(math.floor((CurTime() - (openTime or 0)) * 22), 0, #text)
        return text:sub(1, chars) .. string.rep("#", #text - chars)
    end

    -- card like the menu buttons
    local function Box(w, h, hl, active, accentCol)
        local lit = math.max(hl or 0, active and 1 or 0)
        draw.RoundedBox(3, 0, 0, w, h, lit > 0.5 and ADM.btnHover or ADM.btn)
        local a = accentCol or ADM.accent
        surface.SetDrawColor(accentCol and a.r or ADM.border.r, accentCol and a.g or ADM.border.g, accentCol and a.b or ADM.border.b, 45 + 100 * lit)
        surface.DrawOutlinedRect(0, 0, w, h, 1)
        if lit > 0.01 then
            surface.SetDrawColor(a.r, a.g, a.b, 210 * lit)
            surface.DrawRect(0, 0, AU(3), h)
        end
    end

    local function PanelPaint(_, w, h)
        draw.RoundedBox(3, 0, 0, w, h, ADM.panel)
        surface.SetDrawColor(ADM.border.r, ADM.border.g, ADM.border.b, 50)
        surface.DrawOutlinedRect(0, 0, w, h, 1)
    end

    local function SectionLine(title, x, y, w)
        surface.SetFont("ZB_Adm_Small")
        draw.SimpleText(title, "ZB_Adm_Small", x, y, ADM.label, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
        local tw = surface.GetTextSize(title)
        surface.SetDrawColor(255, 255, 255, 24)
        surface.DrawLine(x + tw + AU(8), math.floor(y), x + w, math.floor(y))
    end

    -- menu-style button. opts: font, danger, alignLeft, isActive(fn), noReveal
    local function Button(parent, label, onClick, opts)
        opts = opts or {}
        local btn = vgui.Create("DButton", parent)
        btn:SetText("")
        btn.HoverLerp = 0
        btn.OpenTime = CurTime()
        btn.Label = label
        function btn:Think()
            local hovered = self:IsHovered() and self:IsEnabled()
            if hovered and not self.WasHovered then surface.PlaySound(SOUND_HOVER) end
            self.WasHovered = hovered
            self.HoverLerp = LerpFT(0.2, self.HoverLerp or 0, hovered and 1 or 0)
        end
        function btn:Paint(w, h)
            local active = opts.isActive and opts.isActive() or false
            Box(w, h, self.HoverLerp, active, opts.danger and ADM.danger or nil)
            local text = isfunction(self.Label) and self.Label() or self.Label
            if not opts.noReveal then text = Reveal(text, self.OpenTime) end
            local lit = self:IsHovered() or active
            local col = opts.danger and ADM.danger or (lit and ADM.text or ADM.textIdle)
            if not self:IsEnabled() then col = ADM.textDim end
            local font = opts.font or "ZB_Adm_Button"
            if opts.alignLeft then
                draw.SimpleText(text, font, AU(16), h / 2, col, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            else
                draw.SimpleText(text, font, w / 2, h / 2, col, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
            end
            return true
        end
        function btn:DoClick()
            surface.PlaySound(SOUND_SELECT)
            if onClick then onClick(self) end
        end
        return btn
    end

    local function StyleScroll(scroll)
        local sbar = scroll:GetVBar()
        sbar:SetWide(AU(4))
        sbar:SetHideButtons(true)
        function sbar:Paint(w, h)
            surface.SetDrawColor(0, 0, 0, 80)
            surface.DrawRect(0, 0, w, h)
        end
        function sbar.btnGrip:Paint(w, h)
            surface.SetDrawColor(ADM.accent.r, ADM.accent.g, ADM.accent.b, self:IsHovered() and 200 or 90)
            surface.DrawRect(0, 0, w, h)
        end
    end

    local function StyleEntry(entry, placeholder)
        entry:SetFont("ZB_Adm_Row")
        entry:SetPaintBackground(false)
        entry.Placeholder = placeholder
        entry.Paint = function(self, w, h)
            Box(w, h, self:HasFocus() and 1 or (self:IsHovered() and 0.4 or 0))
            if self:GetText() == "" and not self:HasFocus() and self.Placeholder then
                draw.SimpleText(self.Placeholder, "ZB_Adm_Row", AU(12), h / 2, ADM.textDim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            end
            self:DrawTextEntryText(ADM.text, Color(120, 120, 120), ADM.accent)
        end
        entry:SetTextInset(AU(12), 0)
    end

    -- small on/off switch
    local function Toggle(parent, getOn, onToggle)
        local t = vgui.Create("DButton", parent)
        t:SetText("")
        t.Lerp = getOn() and 1 or 0
        function t:Paint(w, h)
            local on = getOn()
            self.Lerp = LerpFT(0.25, self.Lerp, on and 1 or 0)
            draw.RoundedBox(h / 2, 0, 0, w, h, Color(18, 18, 18, 230))
            surface.SetDrawColor(ADM.border.r, ADM.border.g, ADM.border.b, self:IsHovered() and 140 or 60)
            surface.DrawOutlinedRect(0, 0, w, h, 1)
            if self.Lerp > 0.01 then
                draw.RoundedBox(h / 2, 0, 0, w * (0.35 + 0.65 * self.Lerp), h, Color(ADM.accent.r, ADM.accent.g, ADM.accent.b, 55 * self.Lerp))
            end
            local k = h - AU(6)
            local kx = AU(3) + (w - k - AU(6)) * self.Lerp
            draw.RoundedBox(2, kx, AU(3), k, k, on and ADM.accent or Color(110, 110, 110))
            return true
        end
        function t:DoClick()
            surface.PlaySound(SOUND_SELECT)
            onToggle()
        end
        return t
    end

    -- ---------- window shell ----------
    -- Each admin screen is its own box in the middle of the screen, with the game blurred
    -- and drained of colour behind it.
    local pages = {}

    local function ClosePage(page, onDone)
        if not IsValid(page) or page.Closing then return end
        page.Closing = true
        page:SetMouseInputEnabled(false)
        page:SetKeyboardInputEnabled(false)
        page:AlphaTo(0, 0.18, 0, function()
            if IsValid(page) then page:Remove() end
            if onDone then onDone() end
        end)
        if page.OnPageClose then page:OnPageClose() end
    end

    -- boxW / boxH: size of the window (defaults to most of the screen)
    local function CreatePage(title, subtitle, onBack, boxW, boxH)
        if IsValid(currentPage) then
            currentPage:Remove()
        end

        local page = vgui.Create("EditablePanel")
        currentPage = page
        pages[page] = true
        page:SetSize(ScrW(), ScrH())
        page:SetPos(0, 0)
        page:MakePopup()
        page:SetAlpha(0)
        page:AlphaTo(255, 0.15, 0)
        page.Paint = function() end
        page.OnRemove = function(self)
            pages[self] = nil
            if currentPage == self then currentPage = nil end
        end
        -- click outside the box closes it
        page.OnMousePressed = function(self, code)
            if code == MOUSE_LEFT and not self.Closing then ClosePage(self, onBack) end
        end

        boxW = math.min(boxW or (ScrW() - AU(120)), ScrW() - AU(40))
        boxH = math.min(boxH or (ScrH() - AU(120)), ScrH() - AU(40))

        local box = vgui.Create("DPanel", page)
        page.box = box
        box:SetSize(boxW, boxH)
        box:SetPos(math.floor((ScrW() - boxW) / 2), math.floor((ScrH() - boxH) / 2) + AU(18))
        box:MoveTo(math.floor((ScrW() - boxW) / 2), math.floor((ScrH() - boxH) / 2), 0.3, 0, 0.3)
        box.Paint = function(self, w, h)
            draw.RoundedBox(4, 0, 0, w, h, Color(20, 20, 20, 235))
            surface.SetDrawColor(ADM.border.r, ADM.border.g, ADM.border.b, 60)
            surface.DrawOutlinedRect(0, 0, w, h, 1)
        end
        box.OnMousePressed = function() end -- don't let clicks inside fall through to "close"

        -- header strip inside the box
        local headH = AU(64)
        local top = vgui.Create("DPanel", box)
        page.topBar = top
        top:Dock(TOP)
        top:SetTall(headH)
        top.OpenTime = CurTime()
        top.Paint = function(self, w, h)
            draw.RoundedBoxEx(4, 0, 0, w, h, ADM.bar, true, true, false, false)
            surface.SetDrawColor(ADM.border.r, ADM.border.g, ADM.border.b, 50)
            surface.DrawRect(0, h - 1, w, 1)
            draw.SimpleText(Reveal(title, self.OpenTime), "ZB_Adm_Title", AU(16), subtitle and h * 0.4 or h / 2, ADM.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            if subtitle then
                draw.SimpleText(subtitle, "ZB_Adm_Tiny", AU(18), h * 0.78, ADM.textDim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            end
        end
        local back = Button(top, onBack and "RETURN" or "CLOSE", function()
            ClosePage(page, onBack)
        end)
        top.PerformLayout = function(self, w, h)
            local pad = AU(6)
            local bw = AU(150)
            local bh = AU(40)
            back:SetSize(bw, bh)
            back:SetPos(w - pad - bw, AU(4))
        end

        local body = vgui.Create("DPanel", box)
        page.body = body
        body:Dock(FILL)
        body.Paint = function() end

        return page, body
    end

    hook.Add("PostDrawHUD", "ZB_AdminBackdrop", function()
        for page in pairs(pages) do
            if not IsValid(page) then pages[page] = nil continue end
            local mul = page:GetAlpha() / 255
            if mul <= 0 then continue end
            cam.Start2D()
                if hg and hg.PaintMenuBackgroundMono then
                    hg.PaintMenuBackgroundMono(ScrW(), ScrH(), mul)
                else
                    surface.SetDrawColor(8, 8, 8, 225 * mul)
                    surface.DrawRect(0, 0, ScrW(), ScrH())
                end
            cam.End2D()
            break
        end
    end)

    local function ModeInfo(key)
        for _, m in ipairs(zb.availableModes) do
            if m.key == key then return m end
        end
        return { key = key, name = key }
    end

    local function SendRoundList(apply)
        net.Start("ZB_UpdateRoundList")
            net.WriteTable(zb.RoundList)
            net.WriteBool(apply and true or false)
        net.SendToServer()
    end

    local OpenAdminMenu -- forward

    -- ---------- round queue (right column) ----------
    local function BuildQueueColumn(parent)
        local col = vgui.Create("DPanel", parent)
        col.Paint = function(self, w, h)
            SectionLine("ROUND QUEUE", 0, AU(10), w)
        end
        queueView = col

        local buttons = vgui.Create("DPanel", col)
        buttons:Dock(BOTTOM)
        buttons:SetTall(AU(48))
        buttons:DockMargin(0, AU(10), 0, 0)
        buttons.Paint = function() end

        local apply = Button(buttons, "APPLY QUEUE", function()
            SendRoundList(true)
            chat.AddText(Color(0, 255, 0), "Game mode queue has been set!")
        end)
        local clear = Button(buttons, "CLEAR QUEUE", function()
            zb.RoundList = {}
            col:QueueUpdate()
            SendRoundList(false)
            chat.AddText(Color(255, 165, 0), "Game mode queue cleared!")
        end, { danger = true })
        buttons.PerformLayout = function(self, w, h)
            local gap = AU(10)
            local bw = math.floor((w - gap) / 2)
            apply:SetPos(0, 0)
            apply:SetSize(bw, h)
            clear:SetPos(bw + gap, 0)
            clear:SetSize(w - bw - gap, h)
        end

        local scroll = vgui.Create("DScrollPanel", col)
        scroll:Dock(FILL)
        scroll:DockMargin(0, AU(26), 0, 0)
        scroll.Paint = function() end
        StyleScroll(scroll)

        local rowH = AU(44)
        local gap = AU(6)
        local drag = nil -- {index, startY, active}

        local function DropIndex()
            local canvas = scroll:GetCanvas()
            local _, cy = canvas:ScreenToLocal(gui.MouseX(), gui.MouseY())
            local n = #zb.RoundList
            return math.Clamp(math.floor((cy + gap / 2) / (rowH + gap)) + 1, 1, math.max(n, 1))
        end

        local function FinishDrag()
            if not drag then return end
            local from = drag.index
            local wasActive = drag.active
            drag = nil
            if not wasActive then return end
            local to = DropIndex()
            if to ~= from and zb.RoundList[from] then
                local item = table.remove(zb.RoundList, from)
                table.insert(zb.RoundList, to, item)
                surface.PlaySound(SOUND_SELECT)
                SendRoundList(false)
            end
            col:QueueUpdate()
        end

        -- drop marker + the dragged row following the cursor
        scroll:GetCanvas().PaintOver = function(self, w, h)
            if not drag or not drag.active then return end
            local to = DropIndex()
            local y = (to - 1) * (rowH + gap)
            if to > drag.index then y = y + rowH + gap end
            if to == drag.index then return end
            surface.SetDrawColor(ADM.accent.r, ADM.accent.g, ADM.accent.b, 200)
            surface.DrawRect(0, math.max(0, y - math.ceil(gap / 2) - 1), w, 2)
        end

        function col:QueueUpdate()
            scroll:Clear()
            for idx, modeKey in ipairs(zb.RoundList) do
                local mode = ModeInfo(modeKey)
                local row = vgui.Create("DPanel", scroll)
                row:Dock(TOP)
                row:DockMargin(0, 0, AU(6), gap)
                row:SetTall(rowH)
                row:SetCursor("sizens")
                row.HoverLerp = 0
                row.Paint = function(self, w, h)
                    local dragging = drag and drag.active and drag.index == idx
                    self.HoverLerp = LerpFT(0.2, self.HoverLerp, (self:IsHovered() or self:IsChildHovered() or dragging) and 1 or 0)
                    if dragging then surface.SetAlphaMultiplier(0.45) end
                    Box(w, h, self.HoverLerp, idx == 1)
                    -- grip dots
                    for gy = 0, 2 do
                        for gx = 0, 1 do
                            surface.SetDrawColor(150, 150, 150, 200)
                            surface.DrawRect(AU(14) + gx * AU(5), h / 2 - AU(6) + gy * AU(5), AU(2), AU(2))
                        end
                    end
                    draw.SimpleText(idx == 1 and "NEXT" or ("#" .. idx), "ZB_Adm_Small", AU(34), h / 2, idx == 1 and ADM.white or ADM.textDim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
                    draw.SimpleText(mode.name, "ZB_Adm_Row", AU(96), h / 2, ADM.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
                    if dragging then surface.SetAlphaMultiplier(1) end
                end
                row.OnMousePressed = function(self, code)
                    if code ~= MOUSE_LEFT then return end
                    drag = { index = idx, startY = gui.MouseY(), active = false }
                    self:MouseCapture(true)
                end
                row.OnMouseReleased = function(self, code)
                    if code ~= MOUSE_LEFT then return end
                    self:MouseCapture(false)
                    FinishDrag()
                end
                row.Think = function(self)
                    if drag and drag.index == idx and not drag.active and math.abs(gui.MouseY() - drag.startY) > AU(4) then
                        drag.active = true
                    end
                    if drag and drag.index == idx and not input.IsMouseDown(MOUSE_LEFT) then
                        self:MouseCapture(false)
                        FinishDrag()
                    end
                end

                local remove = vgui.Create("DButton", row)
                remove:Dock(RIGHT)
                remove:SetWide(rowH)
                remove:SetText("")
                remove.Paint = function(self, w, h)
                    draw.SimpleText("x", "ZB_Adm_Row", w / 2, h / 2 - 1, self:IsHovered() and ADM.danger or ADM.textDim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                    return true
                end
                remove.DoClick = function()
                    surface.PlaySound(SOUND_SELECT)
                    table.remove(zb.RoundList, idx)
                    col:QueueUpdate()
                    SendRoundList(false)
                end
            end

            if #zb.RoundList == 0 then
                local empty = vgui.Create("DPanel", scroll)
                empty:Dock(TOP)
                empty:SetTall(rowH)
                empty.Paint = function(self, w, h)
                    draw.SimpleText("QUEUE IS EMPTY", "ZB_Adm_Small", w / 2, h / 2, ADM.textDim, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
                end
            end
        end

        col:QueueUpdate()
        return col
    end

    -- ---------- mode list (left column) + page ----------
    local allowedModes = {
        ["vip"] = true,
        ["cstrike"] = true,
        ["hmcd"] = true,
        ["standard"] = true,
        ["soe"] = true,
        ["improvision"] = true,
        ["suicidelunatic"] = true,
        ["active_shooter"] = true,
        ["hl2dm"] = true,
        ["riot"] = true,
        ["gwars"] = true,
        ["criresp"] = true,
        ["realish"] = true,
    }

    -- one page for everything: queue modes, or set the next / auto next mode straight from a row
    local function OpenModeSelection()
        local page, body = CreatePage("GAME MODE QUEUE", "DRAG TO REORDER  /  TOP ROW PLAYS NEXT  /  SET NEXT OR SET AUTO FROM ANY MODE", function() OpenAdminMenu() end, math.min(AU(1500), ScrW() - AU(120)), ScrH() - AU(120))
        selectedModes = {}
        page.OnPageClose = function()
            queueView = nil
        end

        local left = vgui.Create("DPanel", body)
        left.Paint = function(self, w, h)
            SectionLine("AVAILABLE GAME MODES", 0, AU(10), w)
        end
        local right = BuildQueueColumn(body)

        body.PerformLayout = function(self, w, h)
            local m = AU(16)
            local gap = AU(24)
            local lw = math.floor((w - m * 2 - gap) * 0.56)
            left:SetPos(m, m)
            left:SetSize(lw, h - m * 2)
            right:SetPos(m + lw + gap, m)
            right:SetSize(w - m * 2 - lw - gap, h - m * 2)
        end

        local search = vgui.Create("DTextEntry", left)
        search:Dock(TOP)
        search:DockMargin(0, AU(26), 0, AU(10))
        search:SetTall(AU(38))
        StyleEntry(search, "Search game modes...")
        search:SetUpdateOnType(true)

        -- batch row: add every toggled mode at once
        do
            local batch = vgui.Create("DPanel", left)
            batch:Dock(BOTTOM)
            batch:SetTall(AU(48))
            batch:DockMargin(0, AU(10), 0, 0)
            batch.Paint = function() end

            local function Selected()
                local keys = {}
                for key, on in pairs(selectedModes) do
                    if on then keys[#keys + 1] = key end
                end
                return keys
            end

            local first = Button(batch, "QUEUE SELECTED FIRST", function()
                local keys = Selected()
                if #keys == 0 then chat.AddText(Color(255, 0, 0), "No modes selected!") return end
                for i = #keys, 1, -1 do table.insert(zb.RoundList, 1, keys[i]) end
                selectedModes = {}
                right:QueueUpdate()
                SendRoundList(false)
                chat.AddText(Color(0, 255, 0), "Added " .. #keys .. " modes to beginning of queue!")
            end)
            local last = Button(batch, "QUEUE SELECTED LAST", function()
                local keys = Selected()
                if #keys == 0 then chat.AddText(Color(255, 0, 0), "No modes selected!") return end
                for _, key in ipairs(keys) do table.insert(zb.RoundList, key) end
                selectedModes = {}
                right:QueueUpdate()
                SendRoundList(false)
                chat.AddText(Color(0, 255, 0), "Added " .. #keys .. " modes to end of queue!")
            end)
            batch.PerformLayout = function(self, w, h)
                local gap = AU(10)
                local bw = math.floor((w - gap) / 2)
                first:SetPos(0, 0)
                first:SetSize(bw, h)
                last:SetPos(bw + gap, 0)
                last:SetSize(w - bw - gap, h)
            end
        end

        local scroll = vgui.Create("DScrollPanel", left)
        scroll:Dock(FILL)
        scroll.Paint = function() end
        StyleScroll(scroll)

        local items = {}
        for _, mode in SortedPairsByMemberValue(zb.availableModes, "canlaunch", true) do
            if not LocalPlayer():IsSuperAdmin() and not allowedModes[mode.key] then continue end

            local row = vgui.Create("DPanel", scroll)
            row:Dock(TOP)
            row:DockMargin(0, 0, AU(6), AU(6))
            row:SetTall(AU(48))
            row.Mode = mode
            row.HoverLerp = 0
            row.Paint = function(self, w, h)
                self.HoverLerp = LerpFT(0.2, self.HoverLerp, (self:IsHovered() or self:IsChildHovered()) and 1 or 0)
                Box(w, h, self.HoverLerp, selectedModes[mode.key])
                -- status square: can launch / can't / already queued
                local inQueue = table.HasValue(zb.RoundList, mode.key)
                local sq = mode.canlaunch == 0 and ADM.danger or (inQueue and ADM.warn or (mode.canlaunch == 1 and ADM.good or ADM.textDim))
                surface.SetDrawColor(sq.r, sq.g, sq.b, 220)
                surface.DrawRect(AU(16), h / 2 - AU(3), AU(6), AU(6))
                draw.SimpleText(mode.name, "ZB_Adm_Row", AU(34), h / 2, ADM.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            end
            row:SetTooltip(mode.canlaunch == 0 and "This mode can't launch" or (mode.canlaunch == 1 and "This mode can launch" or false))

            local function SetMode(cmd)
                net.Start("AdminSetGameMode")
                    net.WriteString(cmd)
                    net.WriteString(mode.key)
                    net.WriteBool(false)
                net.SendToServer()
                chat.AddText(Color(0, 255, 0), (cmd == "setmode" and "Next mode set to " or "Auto next mode set to ") .. mode.name)
                timer.Simple(0.3, function()
                    net.Start("ZB_RequestRoundList")
                    net.SendToServer()
                end)
            end

            local tog = Toggle(row, function() return selectedModes[mode.key] and true or false end, function()
                selectedModes[mode.key] = not selectedModes[mode.key]
            end)
            local add = Button(row, "+ QUEUE", function()
                table.insert(zb.RoundList, mode.key)
                right:QueueUpdate()
                SendRoundList(false)
            end, { font = "ZB_Adm_Small" })
            local setNext = Button(row, "SET NEXT", function() SetMode("setmode") end, { font = "ZB_Adm_Small" })
            setNext:SetTooltip("Play this mode next round")
            local setAuto = Button(row, "SET AUTO", function() SetMode("setforcemode") end, { font = "ZB_Adm_Small" })
            setAuto:SetTooltip("Set this as the auto next mode")
            row.PerformLayout = function(self, w, h)
                local tw, th = AU(46), AU(22)
                tog:SetSize(tw, th)
                tog:SetPos(w - AU(12) - tw, math.floor((h - th) / 2))
                local bh = h - AU(14)
                local x = w - AU(12) - tw - AU(10)
                for _, b in ipairs({ add, setAuto, setNext }) do
                    local bw = AU(100)
                    x = x - bw
                    b:SetSize(bw, bh)
                    b:SetPos(x, AU(7))
                    x = x - AU(6)
                end
            end

            items[#items + 1] = row
        end

        search.OnValueChange = function(self, value)
            local filter = string.lower(value or "")
            for _, row in ipairs(items) do
                row:SetVisible(filter == "" or string.find(string.lower(row.Mode.name), filter, 1, true) ~= nil)
            end
            scroll:InvalidateLayout()
        end

        net.Start("ZB_RequestRoundList")
        net.SendToServer()
    end

    -- ---------- player SQL stats ----------
    local adminStatsRows = {}

    net.Receive("ZB_AdminStatsSend", function()
        adminStatsRows = net.ReadTable() or {}

        if IsValid(statsPage) and statsPage.RefreshRows then
            statsPage:RefreshRows()
        end
    end)

    net.Receive("ZB_AdminStatsSaveResult", function()
        local ok = net.ReadBool()
        local message = net.ReadString()

        chat.AddText(ok and Color(0, 255, 0) or Color(255, 80, 80), message)
    end)

    local function OpenPlayerStatsMenu()
        if not LocalPlayer():IsSuperAdmin() then return end

        local page, body = CreatePage("PLAYER SQL STATS", "PICK A PLAYER, EDIT, SAVE", function() OpenAdminMenu() end, math.min(AU(1400), ScrW() - AU(120)), ScrH() - AU(120))
        statsPage = page

        local left = vgui.Create("DPanel", body)
        left.Paint = function(self, w, h) SectionLine("PLAYERS", 0, AU(10), w) end
        local right = vgui.Create("DPanel", body)
        right.Paint = function(self, w, h) SectionLine("STATS", 0, AU(10), w) end

        body.PerformLayout = function(self, w, h)
            local m = AU(16)
            local gap = AU(24)
            local lw = math.floor((w - m * 2 - gap) * 0.42)
            left:SetPos(m, m)
            left:SetSize(lw, h - m * 2)
            right:SetPos(m + lw + gap, m)
            right:SetSize(w - m * 2 - lw - gap, h - m * 2)
        end

        local topRow = vgui.Create("DPanel", left)
        topRow:Dock(TOP)
        topRow:DockMargin(0, AU(26), 0, AU(10))
        topRow:SetTall(AU(38))
        topRow.Paint = function() end

        local search = vgui.Create("DTextEntry", topRow)
        search:Dock(FILL)
        search:DockMargin(0, 0, AU(10), 0)
        StyleEntry(search, "Search name or SteamID64")
        search:SetUpdateOnType(true)

        local refresh = Button(topRow, "REFRESH", function()
            net.Start("ZB_AdminStatsRequest")
            net.SendToServer()
        end, { font = "ZB_Adm_Small" })
        refresh:Dock(RIGHT)
        refresh:SetWide(AU(110))

        local list = vgui.Create("DScrollPanel", left)
        list:Dock(FILL)
        list.Paint = function() end
        StyleScroll(list)

        local editor = vgui.Create("DScrollPanel", right)
        editor:Dock(FILL)
        editor:DockMargin(0, AU(26), 0, 0)
        editor.Paint = function() end
        StyleScroll(editor)

        local selectedRow
        local entries = {}
        local achievementEntries = {}

        local function AddField(parent, label, key, value, store)
            local row = vgui.Create("DPanel", parent)
            row:Dock(TOP)
            row:SetTall(AU(38))
            row:DockMargin(0, 0, AU(6), AU(6))
            row.Paint = function(self, w, h)
                draw.SimpleText(label, "ZB_Adm_Small", 0, h / 2, ADM.textIdle, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            end
            local entry = vgui.Create("DTextEntry", row)
            entry:Dock(FILL)
            entry:DockMargin(AU(160), 0, 0, 0)
            StyleEntry(entry)
            entry:SetText(tostring(value or 0))
            store[key] = entry
        end

        local function ShowPlayer(row)
            selectedRow = row
            entries = {}
            achievementEntries = {}
            editor:Clear()
            if not row then return end

            local head = vgui.Create("DPanel", editor)
            head:Dock(TOP)
            head:SetTall(AU(44))
            head:DockMargin(0, 0, AU(6), AU(8))
            head.Paint = function(self, w, h)
                draw.SimpleText(row.name, "ZB_Adm_Big", 0, h * 0.4, ADM.white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
                draw.SimpleText(row.steamid .. (row.active and "  /  ONLINE" or "  /  OFFLINE"), "ZB_Adm_Tiny", 0, h * 0.86, ADM.textDim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            end

            AddField(editor, "XP", "experience", row.experience, entries)
            AddField(editor, "SKILL", "skill", row.skill, entries)
            AddField(editor, "DEATHS", "deaths", row.deaths, entries)
            AddField(editor, "KILLS", "kills", row.kills, entries)
            AddField(editor, "SUICIDES", "suicides", row.suicides, entries)
            AddField(editor, "HEADSHOTS", "headshots", row.headshots, entries)
            AddField(editor, "KARMA", "karma", row.karma, entries)

            local achHead = vgui.Create("DPanel", editor)
            achHead:Dock(TOP)
            achHead:SetTall(AU(30))
            achHead:DockMargin(0, AU(8), AU(6), AU(4))
            achHead.Paint = function(self, w, h) SectionLine("ACHIEVEMENTS", 0, h / 2, w) end

            for key, value in SortedPairs(row.achievements or {}) do
                AddField(editor, string.upper(key), key, value, achievementEntries)
            end

            local save = Button(editor, "SAVE STATS", function()
                if not selectedRow then return end
                local data = { name = selectedRow.name }
                for key, entry in pairs(entries) do
                    data[key] = entry:GetText()
                end
                data.achievements = {}
                for key, entry in pairs(achievementEntries) do
                    data.achievements[key] = entry:GetText()
                end
                net.Start("ZB_AdminStatsSave")
                    net.WriteString(selectedRow.steamid)
                    net.WriteTable(data)
                net.SendToServer()
            end)
            save:Dock(TOP)
            save:SetTall(AU(46))
            save:DockMargin(0, AU(10), AU(6), AU(10))
        end

        function page:RefreshRows()
            local needle = string.lower(search:GetText() or "")
            list:Clear()
            for _, row in ipairs(adminStatsRows) do
                local name = tostring(row.name or "Unknown")
                local steamID64 = tostring(row.steamid or "")
                if needle == "" or string.find(string.lower(name), needle, 1, true) or string.find(steamID64, needle, 1, true) then
                    local line = vgui.Create("DButton", list)
                    line:Dock(TOP)
                    line:SetTall(AU(46))
                    line:DockMargin(0, 0, AU(6), AU(6))
                    line:SetText("")
                    line.HoverLerp = 0
                    line.Paint = function(self, w, h)
                        self.HoverLerp = LerpFT(0.2, self.HoverLerp, self:IsHovered() and 1 or 0)
                        Box(w, h, self.HoverLerp, selectedRow == row)
                        draw.SimpleText(name, "ZB_Adm_Row", AU(16), h * 0.38, ADM.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
                        draw.SimpleText(steamID64, "ZB_Adm_Tiny", AU(16), h * 0.74, ADM.textDim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
                        draw.SimpleText(row.active and "ONLINE" or "OFFLINE", "ZB_Adm_Tiny", w - AU(14), h / 2, row.active and ADM.good or ADM.textDim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
                        return true
                    end
                    line.DoClick = function()
                        surface.PlaySound(SOUND_SELECT)
                        ShowPlayer(row)
                    end
                end
            end
        end

        search.OnValueChange = function() page:RefreshRows() end
        page.OnPageClose = function() statsPage = nil end

        page:RefreshRows()
        net.Start("ZB_AdminStatsRequest")
        net.SendToServer()
    end

    -- ---------- admin panel ----------
    function OpenAdminMenu()
        local buttonCount = LocalPlayer():IsSuperAdmin() and 3 or 2
        local boxH = AU(64) + AU(24) + AU(94) + buttonCount * AU(72) + AU(14) + AU(24)
        local page, body = CreatePage("ADMIN PANEL", "F6  /  " .. string.upper(LocalPlayer():Nick()), nil, AU(600), boxH)

        local col = vgui.Create("DPanel", body)
        col.Paint = function() end

        -- status card: what's playing and what's next
        local status = vgui.Create("DPanel", col)
        status:Dock(TOP)
        status:SetTall(AU(78))
        status:DockMargin(0, 0, 0, AU(16))
        status.Paint = function(self, w, h)
            PanelPaint(self, w, h)
            local rnd = CurrentRound and CurrentRound()
            local cur = rnd and (rnd.PrintName or rnd.name) or "NONE"
            local nxt = zb.RoundList[1] and ModeInfo(zb.RoundList[1]).name or "RANDOM"
            local half = w / 2
            draw.SimpleText("CURRENT", "ZB_Adm_Tiny", AU(16), h * 0.32, ADM.label, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            draw.SimpleText(string.upper(cur), "ZB_Adm_Row", AU(16), h * 0.64, ADM.white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            draw.SimpleText("NEXT UP", "ZB_Adm_Tiny", half + AU(16), h * 0.32, ADM.label, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            draw.SimpleText(string.upper(nxt), "ZB_Adm_Row", half + AU(16), h * 0.64, ADM.white, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
            surface.SetDrawColor(255, 255, 255, 24)
            surface.DrawRect(half, AU(14), 1, h - AU(28))
        end

        local function Big(label, fn, opts)
            opts = opts or {}
            opts.font = "ZB_Adm_Big"
            opts.alignLeft = true
            local b = Button(col, label, fn, opts)
            b:Dock(TOP)
            b:SetTall(AU(62))
            b:DockMargin(0, 0, 0, AU(10))
            return b
        end

        Big("GAME MODE QUEUE", function() OpenModeSelection() end)
        if LocalPlayer():IsSuperAdmin() then
            Big("PLAYER SQL STATS", function() OpenPlayerStatsMenu() end)
        end
        local endRound = Big("END ROUND", function()
            net.Start("AdminEndRound")
            net.SendToServer()
            ClosePage(page)
        end, { danger = true })
        endRound:DockMargin(0, AU(14), 0, 0)

        body.PerformLayout = function(self, w, h)
            local m = AU(24)
            col:SetSize(w - m * 2, h - m * 2)
            col:SetPos(m, m)
        end

        net.Start("ZB_RequestRoundList")
        net.SendToServer()
    end

    hook.Add("InitPostEntity", "RequestModeData", function()
        if LocalPlayer():IsAdmin() then
            timer.Simple(2, function()
                net.Start("ZB_RequestRoundList")
                net.SendToServer()
            end)
        end
    end)

    hook.Add("PlayerButtonDown", "OpenAdminMenuF6", function(ply, key)
        if key == KEY_F6 and LocalPlayer():IsAdmin() and not IsValid(currentPage) then
            OpenAdminMenu()
        end
    end)
end
