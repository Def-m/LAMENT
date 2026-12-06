--;; ===================================
--;; Map vote menu (client)
--;; MAPVOTE header with a countdown bar, a row of map tiles (featured maps included) and
--;; random / reroll / extend underneath. The game behind it is blurred and drained of colour
--;; and a quiet track plays while it is open.
--;; F3 hides/shows it, 1-5 vote maps, 6 extend, 7 reroll, 8 random, 9 and 0 vote FEATURED maps.
--;; ===================================
zb = zb or {}

local MV = {
    data = nil,          -- payload from ZB_RockTheVote_start
    voters = {},         -- [option] = {entindex, ...}
    players = 0,
    myVote = nil,
    result = nil,        -- {opt, map}
    frame = nil,
    hidden = false,
    cards = {},
}

local C = {
    tile      = Color(31, 31, 31, 205),
    tileHover = Color(48, 48, 48, 235),
    border    = Color(180, 180, 180),
    accent    = Color(225, 225, 225),
    white     = Color(240, 240, 240),
    text      = Color(220, 220, 220),
    textIdle  = Color(188, 188, 188),
    dim       = Color(140, 140, 140),
    label     = Color(132, 132, 132),
    red       = Color(205, 70, 70),
}

local SOUND_HOVER = "ui/rem_hover.wav"
local SOUND_SELECT = "ui/rem_select.wav"
local MUSIC_PATH = "sound/rem_track1.mp3"   -- quiet track while the vote is open
local MUSIC_VOLUME = 0.22

local OPTION_SLOT = {extend = 6, reroll = 7, random = 8}
local SLOT_OPTION = {[6] = "extend", [7] = "reroll", [8] = "random"}

local gradDown = Material("gui/gradient_down")
local gradUp = Material("gui/gradient_up")

local function U(n)
    return math.floor(n * math.min(ScrW(), ScrH()) / 1000)
end

-- voter avatar size on the map tiles
local function AV_SIZE() return U(30) end

local function CreateFonts()
    local scale = math.min(ScrW(), ScrH()) / 1000
    local sans = "Roboto"
    local cond = "Roboto" -- ships with gmod; bold Roboto matches the example
    surface.CreateFont("LAMENT_MV_Title", {font = cond, size = math.max(26, math.floor(56 * scale)), weight = 800, antialias = true})
    surface.CreateFont("LAMENT_MV_Timer", {font = sans, size = math.max(12, math.floor(16 * scale)), weight = 500, italic = true, antialias = true})
    surface.CreateFont("LAMENT_MV_Name",  {font = cond, size = math.max(12, math.floor(17 * scale)), weight = 800, antialias = true})
    surface.CreateFont("LAMENT_MV_Tiny",  {font = sans, size = math.max(10, math.floor(11 * scale)), weight = 700, antialias = true})
    surface.CreateFont("LAMENT_MV_Tag",   {font = cond, size = math.max(14, math.floor(19 * scale)), weight = 800, antialias = true})
    surface.CreateFont("LAMENT_MV_Small", {font = sans, size = math.max(11, math.floor(13 * scale)), weight = 500, antialias = true})
    surface.CreateFont("LAMENT_MV_Pct",   {font = cond, size = math.max(20, math.floor(40 * scale)), weight = 800, antialias = true})
    surface.CreateFont("LAMENT_MV_PctSm", {font = cond, size = math.max(14, math.floor(26 * scale)), weight = 800, antialias = true})
    surface.CreateFont("LAMENT_MV_Glyph", {font = sans, size = math.max(18, math.floor(34 * scale)), weight = 500, antialias = true})
end
hook.Add("OnScreenSizeChanged", "LAMENT_MV_Fonts", CreateFonts)
CreateFonts()

--;; ---------- data helpers ----------
local function FeaturedList()
    return MV.data and MV.data.featured or {}
end

local function FeaturedEntry(opt)
    if not opt then return end
    for _, f in ipairs(FeaturedList()) do
        if f.map == opt then return f end
    end
end

local function FeaturedColor(f)
    local c = f and f.color
    return c and Color(c[1] or 235, c[2] or 235, c[3] or 235) or C.accent
end

local thumbs = {}
local function Thumb(map)
    if not map or map == "" then return nil end
    if thumbs[map] ~= nil then return thumbs[map] or nil end
    for _, path in ipairs({"maps/thumb/" .. map .. ".png", "maps/" .. map .. ".png"}) do
        local mat = Material(path, "smooth")
        if not mat:IsError() then
            thumbs[map] = mat
            return mat
        end
    end
    thumbs[map] = false
    return nil
end

local function PrettyName(map)
    if not map or map == "" then return "?" end
    local parts = string.Explode("_", map)
    if #parts > 1 then table.remove(parts, 1) end
    for i, p in ipairs(parts) do
        parts[i] = string.upper(string.Left(p, 1)) .. string.sub(p, 2)
    end
    return table.concat(parts, " ")
end

local function Fit(text, font, maxw)
    surface.SetFont(font)
    if surface.GetTextSize(text) <= maxw then return text end
    while #text > 1 and surface.GetTextSize(text .. "...") > maxw do
        text = text:sub(1, -2)
    end
    return text .. "..."
end

local function Count(opt)
    local v = opt and MV.voters[opt]
    return v and #v or 0
end

local function TotalVotes()
    local n = 0
    for _, v in pairs(MV.voters) do n = n + #v end
    return n
end

local function Pct(opt)
    local total = TotalVotes()
    if total <= 0 then return 0 end
    return math.floor(Count(opt) / total * 100 + 0.5)
end

local function Offered(opt)
    local d = MV.data
    if not d or not opt then return false end
    if OPTION_SLOT[opt] then return table.HasValue(d.options or {}, opt) end
    if FeaturedEntry(opt) then return true end
    return table.HasValue(d.maps or {}, opt)
end

local function IsOut(opt)
    local d = MV.data
    return d and d.phase == 2 and d.runoff and opt ~= d.runoff[1] and opt ~= d.runoff[2]
end

local function Votable(opt)
    return MV.data and not MV.result and Offered(opt) and not IsOut(opt)
end

local function SlotOption(i)
    if SLOT_OPTION[i] then return SLOT_OPTION[i] end
    if i == 9 or i == 10 then
        local f = FeaturedList()[i - 8]
        return f and f.map
    end
    return MV.data and MV.data.maps and MV.data.maps[i]
end

local function SlotKey(slot)
    return slot == 10 and "0" or tostring(slot)
end

local function OptionLabel(opt)
    if opt == "extend" then return "Extend map" end
    if opt == "reroll" then return "None of these" end
    if opt == "random" then return "Random map" end
    local f = FeaturedEntry(opt)
    if f then return f.name end
    return PrettyName(opt)
end

local function MapTitle(map)
    local f = FeaturedEntry(map)
    return f and f.name or PrettyName(map)
end

local function Plays(map)
    local p = MV.data and MV.data.plays
    return p and tonumber(p[map]) or 0
end

-- card squash on click / key press
local function Punch(card)
    if not IsValid(card) then return end
    card.punch = 0.9
end

local voteCD = 0
local function CastVote(opt)
    if not Votable(opt) or voteCD > CurTime() or MV.myVote == opt then return end
    voteCD = CurTime() + 0.4
    MV.myVote = opt
    net.Start("ZB_RockTheVote_vote")
        net.WriteString(opt)
    net.SendToServer()
    surface.PlaySound(SOUND_SELECT)
    return true
end

--;; ---------- ambient music ----------
local music = {station = nil, loading = false, vol = 0}

local function MusicTarget()
    return (MV.data and IsValid(MV.frame) and not MV.hidden) and MUSIC_VOLUME or 0
end

local function MusicThink()
    local target = MusicTarget()
    if target > 0 and not IsValid(music.station) and not music.loading then
        music.loading = true
        sound.PlayFile(MUSIC_PATH, "noplay noblock", function(station)
            music.loading = false
            if not IsValid(station) then return end
            if MusicTarget() <= 0 then station:Stop() return end
            music.station = station
            station:EnableLooping(true)
            station:SetVolume(0)
            station:Play()
        end)
    end
    music.vol = math.Approach(music.vol, target, FrameTime() * 0.35)
    if IsValid(music.station) then
        music.station:SetVolume(music.vol)
        if music.vol <= 0 and target <= 0 then
            music.station:Stop()
            music.station = nil
        end
    end
end
hook.Add("Think", "LAMENT_MV_Music", MusicThink)

--;; ---------- backdrop: blurred, black & white game ----------
hook.Add("PostDrawHUD", "LAMENT_MV_Backdrop", function()
    local f = MV.frame
    if not IsValid(f) or MV.hidden or not f:IsVisible() then return end
    local mul = f:GetAlpha() / 255
    if mul <= 0 then return end
    cam.Start2D()
        if hg and hg.PaintMenuBackgroundMono then
            hg.PaintMenuBackgroundMono(ScrW(), ScrH(), mul)
        else
            surface.SetDrawColor(6, 6, 6, 220 * mul)
            surface.DrawRect(0, 0, ScrW(), ScrH())
        end
    cam.End2D()
end)

--;; ---------- drawing ----------
local function DrawCover(mat, x, y, w, h, alpha)
    local mw, mh = mat:Width(), mat:Height()
    if mw <= 0 or mh <= 0 then return end
    -- crop to fill
    local ra, ta = mw / mh, w / h
    local u0, v0, u1, v1 = 0, 0, 1, 1
    if ra > ta then
        local cut = (1 - ta / ra) / 2
        u0, u1 = cut, 1 - cut
    else
        local cut = (1 - ra / ta) / 2
        v0, v1 = cut, 1 - cut
    end
    surface.SetMaterial(mat)
    surface.SetDrawColor(255, 255, 255, alpha)
    surface.DrawTexturedRectUV(x, y, w, h, u0, v0, u1, v1)
end

local function Border(w, h, col, t)
    surface.SetDrawColor(col)
    for i = 0, (t or 1) - 1 do
        surface.DrawOutlinedRect(i, i, w - i * 2, h - i * 2, 1)
    end
end

local function TileState(opt)
    local out = IsOut(opt)
    local winner = MV.result and MV.result.opt == opt
    local loser = MV.result and not winner
    local disabled = not Offered(opt)
    return out, winner, loser, disabled
end

-- map / featured tile
local function PaintMapTile(s, w, h)
    local opt = s.opt
    if not opt then return end
    local out, winner, loser, disabled = TileState(opt)
    local fe = FeaturedEntry(opt)
    local fc = fe and FeaturedColor(fe)
    local mine = MV.myVote == opt
    local hl = s.HoverLerp or 0
    local dimmed = out or loser or disabled

    -- cover
    surface.SetDrawColor(18, 18, 18, 240)
    surface.DrawRect(0, 0, w, h)
    local mat = Thumb(opt)
    if mat then
        DrawCover(mat, 0, 0, w, h, dimmed and 70 or (200 + 55 * hl))
    else
        draw.SimpleText(string.upper(string.Left(PrettyName(opt), 2)), "LAMENT_MV_Pct", w / 2, h / 2, Color(255, 255, 255, 18), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
    end
    -- readable top
    surface.SetMaterial(gradDown)
    surface.SetDrawColor(0, 0, 0, 230)
    surface.DrawTexturedRect(0, 0, w, h * 0.6)
    surface.SetMaterial(gradUp)
    surface.SetDrawColor(0, 0, 0, 170)
    surface.DrawTexturedRect(0, h * 0.7, w, h * 0.3)

    local pad = U(8)
    draw.SimpleText(Fit(string.upper(MapTitle(opt)), "LAMENT_MV_Name", w - pad * 2), "LAMENT_MV_Name", pad, pad, C.white, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    local sub
    if fe then
        sub = "FEATURED" .. (fe.sub and ("  /  " .. string.upper(fe.sub)) or "")
    else
        local n = Plays(opt)
        sub = "PLAYED " .. n .. (n == 1 and " TIME" or " TIMES")
    end
    draw.SimpleText(Fit(sub, "LAMENT_MV_Tiny", w - pad * 2), "LAMENT_MV_Tiny", pad, pad + U(20), fc or C.textIdle, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    draw.SimpleText(Pct(opt) .. "%", "LAMENT_MV_Pct", pad, pad + U(34), C.white, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

    -- bottom: key badge, votes, tags
    local by = h - pad - U(3) - AV_SIZE() / 2 - U(9)
    if (s.extraVoters or 0) > 0 then
        draw.SimpleText("+" .. s.extraVoters, "LAMENT_MV_Tag", w - pad, by + U(9), C.textIdle, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    end
    local tag = winner and (opt == "extend" and "STAYING" or "NEXT MAP") or (out and "OUT") or nil
    if tag then
        -- its own line above the voter avatars, so a full row of avatars never covers it
        draw.SimpleText(tag, "LAMENT_MV_Tag", pad, by + U(9) - AV_SIZE() / 2 - U(14), winner and C.white or (out and C.dim or C.accent), TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)
    end

    -- vote share bar along the bottom edge
    local share = Pct(opt) / 100
    s.shareLerp = Lerp(math.min(FrameTime() * 8, 1), s.shareLerp or 0, share)
    if s.shareLerp > 0.002 then
        surface.SetDrawColor(C.accent.r, C.accent.g, C.accent.b, 200)
        surface.DrawRect(0, h - U(3), w * s.shareLerp, U(3))
    end

    if dimmed then
        surface.SetDrawColor(0, 0, 0, 120)
        surface.DrawRect(0, 0, w, h)
    end

    -- border: featured colour, white when voted / winner, brighter on hover
    if fc then
        surface.SetDrawColor(fc.r, fc.g, fc.b, 230)
        surface.DrawRect(0, 0, w, U(3))
    end
    if winner or mine then
        Border(w, h, Color(255, 255, 255, 230), 2)
    else
        local base = fc or C.border
        Border(w, h, Color(base.r, base.g, base.b, 60 + 120 * hl), hl > 0.5 and 2 or 1)
    end
end

-- featured map: shorter tile in the bottom-right row
local function PaintFeaturedTile(s, w, h)
    local opt = s.opt
    if not opt then return end
    local out, winner, loser, disabled = TileState(opt)
    local fe = FeaturedEntry(opt)
    local fc = FeaturedColor(fe)
    local mine = MV.myVote == opt
    local hl = s.HoverLerp or 0
    local dimmed = out or loser or disabled

    surface.SetDrawColor(18, 18, 18, 240)
    surface.DrawRect(0, 0, w, h)
    local mat = Thumb(opt)
    if mat then DrawCover(mat, 0, 0, w, h, dimmed and 60 or (150 + 60 * hl)) end
    surface.SetMaterial(gradDown)
    surface.SetDrawColor(0, 0, 0, 230)
    surface.DrawTexturedRect(0, 0, w, h)

    local pad = U(8)
    -- labels sit at the bottom-left: map name, with the FEATURED line (or the end-of-vote tag) under it
    local subY = h - pad - U(3)
    draw.SimpleText(Fit(string.upper(MapTitle(opt)), "LAMENT_MV_Name", w * 0.62), "LAMENT_MV_Name", pad, subY - U(13), C.white, TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
    local tag = winner and "NEXT MAP" or (out and "OUT") or nil
    if tag then
        draw.SimpleText(tag, "LAMENT_MV_Tiny", pad, subY, winner and C.white or (out and C.dim or C.accent), TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
    else
        local sub = "FEATURED" .. (fe and fe.sub and ("  /  " .. string.upper(fe.sub)) or "")
        draw.SimpleText(Fit(sub, "LAMENT_MV_Tiny", w * 0.62), "LAMENT_MV_Tiny", pad, subY, fc, TEXT_ALIGN_LEFT, TEXT_ALIGN_BOTTOM)
    end
    draw.SimpleText(Pct(opt) .. "%", "LAMENT_MV_PctSm", w - pad, pad - U(2), C.white, TEXT_ALIGN_RIGHT, TEXT_ALIGN_TOP)

    local by = h - pad - U(3) - (s.avSize or AV_SIZE()) / 2 - U(9)
    if (s.extraVoters or 0) > 0 then
        draw.SimpleText("+" .. s.extraVoters, "LAMENT_MV_Tag", w - pad, by + U(9), C.textIdle, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    end

    local share = Pct(opt) / 100
    s.shareLerp = Lerp(math.min(FrameTime() * 8, 1), s.shareLerp or 0, share)
    if s.shareLerp > 0.002 then
        surface.SetDrawColor(C.accent.r, C.accent.g, C.accent.b, 200)
        surface.DrawRect(0, h - U(3), w * s.shareLerp, U(3))
    end
    if dimmed then
        surface.SetDrawColor(0, 0, 0, 120)
        surface.DrawRect(0, 0, w, h)
    end
    surface.SetDrawColor(fc.r, fc.g, fc.b, 230)
    surface.DrawRect(0, 0, U(3), h)
    if winner or mine then
        Border(w, h, Color(255, 255, 255, 230), 2)
    else
        Border(w, h, Color(fc.r, fc.g, fc.b, 60 + 120 * hl), hl > 0.5 and 2 or 1)
    end
end

-- small hand-drawn "refresh" arrow (fonts don't reliably have one)
local function DrawRerollGlyph(cx, cy, r, col)
    draw.NoTexture()
    surface.SetDrawColor(col)
    local thick = math.max(2, math.floor(r * 0.22))
    local steps = 18
    for i = 0, steps - 1 do
        local a1 = math.rad(40 + (i / steps) * 270)
        local a2 = math.rad(40 + ((i + 1) / steps) * 270)
        local o1x, o1y = cx + math.cos(a1) * r, cy + math.sin(a1) * r
        local o2x, o2y = cx + math.cos(a2) * r, cy + math.sin(a2) * r
        local i2x, i2y = cx + math.cos(a2) * (r - thick), cy + math.sin(a2) * (r - thick)
        local i1x, i1y = cx + math.cos(a1) * (r - thick), cy + math.sin(a1) * (r - thick)
        surface.DrawPoly({{x = o1x, y = o1y}, {x = o2x, y = o2y}, {x = i2x, y = i2y}, {x = i1x, y = i1y}})
    end
    -- arrow head at the end of the arc
    local ae = math.rad(40 + 270)
    local mr = r - thick / 2
    local hx, hy = cx + math.cos(ae) * mr, cy + math.sin(ae) * mr
    local tx, ty = -math.sin(ae), math.cos(ae)      -- tangent (direction of travel)
    local nx, ny = math.cos(ae), math.sin(ae)       -- outward
    local hs = thick * 1.8
    surface.DrawPoly({
        {x = hx + tx * hs, y = hy + ty * hs},
        {x = hx - nx * hs, y = hy - ny * hs},
        {x = hx + nx * hs, y = hy + ny * hs},
    })
end

-- random / reroll / extend tile
local function PaintOptionTile(s, w, h)
    local opt = s.opt
    local out, winner, loser, disabled = TileState(opt)
    local mine = MV.myVote == opt
    local hl = s.HoverLerp or 0
    local dimmed = out or loser or disabled

    draw.RoundedBox(3, 0, 0, w, h, hl > 0.5 and C.tileHover or C.tile)
    if hl > 0.01 and not dimmed then
        surface.SetDrawColor(C.accent.r, C.accent.g, C.accent.b, 210 * hl)
        surface.DrawRect(0, 0, U(3), h)
    end

    local pad = U(10)
    local label = string.upper(OptionLabel(opt))
    local d = MV.data
    local sub
    if disabled then
        sub = opt == "extend" and "LIMIT REACHED" or (opt == "reroll" and "ALREADY REROLLED" or "UNAVAILABLE")
    elseif opt == "extend" then
        sub = "+" .. ((d and d.extendRounds) or 8) .. " ROUNDS"
    elseif opt == "reroll" then
        sub = "NEW SET OF MAPS"
    else
        sub = "ANY MAP"
    end
    draw.SimpleText(label, "LAMENT_MV_Tiny", pad, U(7), dimmed and C.dim or C.white, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
    draw.SimpleText(dimmed and sub or (Pct(opt) .. "%"), dimmed and "LAMENT_MV_Tiny" or "LAMENT_MV_PctSm", pad, U(20), dimmed and C.dim or C.text, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

    local glyphCol = dimmed and C.dim or C.white
    if opt == "reroll" then
        DrawRerollGlyph(w - pad - U(14), h / 2, U(11), glyphCol)
    else
        draw.SimpleText(opt == "extend" and "+" or "?", "LAMENT_MV_Glyph", w - pad - U(4), h / 2, glyphCol, TEXT_ALIGN_RIGHT, TEXT_ALIGN_CENTER)
    end

    if dimmed then
        surface.SetDrawColor(0, 0, 0, 90)
        surface.DrawRect(0, 0, w, h)
    end
    if winner or mine then
        Border(w, h, Color(255, 255, 255, 230), 2)
    else
        Border(w, h, Color(C.border.r, C.border.g, C.border.b, 45 + 100 * hl), 1)
    end
end

local AV_MAX = 4

local function SyncAvatars(s)
    if (s.nextAvSync or 0) > CurTime() then return end
    s.nextAvSync = CurTime() + 0.25
    s.avatars = s.avatars or {}
    local want = {}
    for _, idx in ipairs(MV.voters[s.opt] or {}) do want[idx] = true end
    for idx, av in pairs(s.avatars) do
        if not want[idx] or not IsValid(av) then
            if IsValid(av) then av:Remove() end
            s.avatars[idx] = nil
        end
    end
    for idx in pairs(want) do
        if not s.avatars[idx] then
            local ply = Entity(idx)
            if IsValid(ply) and ply:IsPlayer() then
                local av = vgui.Create("AvatarImage", s)
                av:SetMouseInputEnabled(false)
                av:SetPlayer(ply, 32)
                av.PaintOver = function(self, w, h)
                    surface.SetDrawColor(0, 0, 0, 200)
                    surface.DrawOutlinedRect(0, 0, w, h, 1)
                end
                s.avatars[idx] = av
            end
        end
    end
    s:InvalidateLayout()
end

-- avatars sit in a row at the bottom right of the tile
local function LayoutAvatars(s, w, h)
    if not s.avatars then return end
    local size = s.avSize or AV_SIZE()
    local gap = U(3)
    local pad = U(8)
    local list = {}
    for idx, av in SortedPairs(s.avatars) do
        if IsValid(av) then list[#list + 1] = av end
    end
    local maxShown = s.avMax or AV_MAX
    s.extraVoters = math.max(0, #list - maxShown)
    for i, av in ipairs(list) do
        if i > maxShown then
            av:SetVisible(false)
        else
            av:SetVisible(true)
            av:SetSize(size, size)
            av:SetPos(w - pad - i * size - (i - 1) * gap - (s.extraVoters > 0 and U(30) or 0), h - pad - size - U(3))
        end
    end
end

local function TileThink(s)
    local hovered = s:IsHovered() and Votable(s.opt)
    if hovered and not s.WasHovered then surface.PlaySound(SOUND_HOVER) end
    s.WasHovered = hovered
    s.HoverLerp = LerpFT(0.2, s.HoverLerp or 0, hovered and 1 or 0)
    s.punch = Lerp(math.min(FrameTime() * 14, 1), s.punch or 1, 1)

    -- lift on hover + squash on click
    local scale = (s.punch or 1) * (1 + 0.03 * s.HoverLerp)
    local bw, bh = s.baseW, s.baseH
    if bw then
        local nw, nh = math.floor(bw * scale), math.floor(bh * scale)
        s:SetSize(nw, nh)
        s:SetPos(s.baseX - (nw - bw) / 2, s.baseY - (nh - bh) / 2 - math.floor(U(4) * s.HoverLerp))
    end
end

local function MakeTile(parent, slot, opt, painter, noAvatars)
    local t = vgui.Create("DButton", parent)
    t:SetText("")
    t.slot = slot
    t.opt = opt
    t.noAvatars = noAvatars
    t.PerformLayout = LayoutAvatars
    t.Paint = function(s, w, h)
        painter(s, w, h)
        return true
    end
    t.Think = function(s)
        TileThink(s)
        if not s.noAvatars then SyncAvatars(s) end
    end
    t.DoClick = function(s)
        if CastVote(s.opt) then Punch(s) end
    end
    MV.cards[slot] = t
    return t
end

local function SetHidden(hidden)
    MV.hidden = hidden
    if not IsValid(MV.frame) then return end
    MV.frame:SetVisible(not hidden)
    if not hidden then
        MV.frame:MakePopup()
        MV.frame:SetKeyboardInputEnabled(false)
    end
end

--;; ---------- frame ----------
function zb.BuildMapVote()
    if IsValid(MV.frame) then MV.frame:Remove() end
    if not MV.data then return end
    local d = MV.data

    local f = vgui.Create("EditablePanel")
    f:SetSize(ScrW(), ScrH())
    f:SetPos(0, 0)
    f:MakePopup()
    f:SetKeyboardInputEnabled(false)
    f:SetAlpha(0)
    f:AlphaTo(255, 0.25, 0)
    f.OpenTime = CurTime()
    MV.frame = f
    MV.cards = {}

    -- regular maps along the row (keys 1-5)
    local tiles = {}
    for i = 1, 5 do
        local m = d.maps and d.maps[i]
        if m then tiles[#tiles + 1] = {slot = i, opt = m} end
    end
    -- featured maps go bottom right (keys 9 / 0)
    local featured = {}
    for i, fe in ipairs(FeaturedList()) do
        if i > 2 then break end
        featured[#featured + 1] = {slot = 8 + i, opt = fe.map}
    end

    local n = math.max(#tiles, 1)
    local gap = U(12)
    local maxRowW = ScrW() - U(160)
    local tileW = math.min(U(200), math.floor((maxRowW - gap * (n - 1)) / n))
    local tileH = tileW
    local rowW = tileW * n + gap * (n - 1)
    local featH = math.floor(tileW * 0.42)
    -- bottom row (3 options + featured) shares the row width; never wider than a map tile
    local bottomCount = 3 + #featured
    local bottomW = math.min(tileW, math.floor((rowW - gap * (bottomCount - 1)) / bottomCount))
    local featW = bottomW
    local optW = bottomW
    local optH = math.min(U(58), featH)
    local headerH = U(70)
    -- bottom row: random / reroll / extend at the far right; the featured map(s) fill the rest of the row on the left (top-aligned)
    -- featured tiles are the same height as the option tiles next to them
    featH = optH
    local bottomH = optH
    local blockH = headerH + U(16) + tileH + U(16) + bottomH
    local x0 = math.floor((ScrW() - rowW) / 2)
    local y0 = math.floor((ScrH() - blockH) / 2) - U(10)

    f.x0, f.y0, f.rowW, f.headerH, f.blockH = x0, y0, rowW, headerH, blockH

    for i, t in ipairs(tiles) do
        local tile = MakeTile(f, t.slot, t.opt, PaintMapTile)
        tile.baseX = x0 + (i - 1) * (tileW + gap)
        tile.baseY = y0 + headerH + U(16)
        tile.baseW, tile.baseH = tileW, tileH
        tile:SetPos(tile.baseX, tile.baseY)
        tile:SetSize(tileW, tileH)
    end

    local opts = {"random", "reroll", "extend"}
    for i, opt in ipairs(opts) do
        local tile = MakeTile(f, OPTION_SLOT[opt], opt, PaintOptionTile, true)
        tile.baseX = x0 + rowW - (#opts - i + 1) * optW - (#opts - i) * gap
        tile.baseY = y0 + headerH + U(16) + tileH + U(16)
        tile.baseW, tile.baseH = optW, optH
        tile:SetPos(tile.baseX, tile.baseY)
        tile:SetSize(optW, optH)
    end

    for i, t in ipairs(featured) do
        local tile = MakeTile(f, t.slot, t.opt, PaintFeaturedTile)
        tile.avMax = 4
        tile.avSize = U(14)
        -- stretch across everything left of the options, starting at the frame's left edge
        local rightEdge = x0 + rowW - #opts * optW - #opts * gap
        featW = math.floor((rightEdge - x0 - gap * (#featured - 1)) / #featured)
        tile.baseX = x0 + (i - 1) * (featW + gap)
        if i == #featured then featW = rightEdge - tile.baseX end
        tile.baseY = y0 + headerH + U(16) + tileH + U(16)
        tile.baseW, tile.baseH = featW, featH
        tile:SetPos(tile.baseX, tile.baseY)
        tile:SetSize(featW, featH)
    end

    f.Paint = function(s, w, h)
        local dd = MV.data
        if not dd then return end
        local x, y = s.x0, s.y0

        -- framed box around the vote
        local bp = U(24)
        local bxx, byy, bww, bhh = x - bp, y - bp, s.rowW + bp * 2, s.blockH + bp * 2
        draw.RoundedBox(4, bxx, byy, bww, bhh, Color(14, 14, 14, 215))
        surface.SetDrawColor(C.border.r, C.border.g, C.border.b, 60)
        surface.DrawOutlinedRect(bxx, byy, bww, bhh, 1)

        -- title
        draw.SimpleText("MAPVOTE", "LAMENT_MV_Title", x, y + U(4), C.white, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        surface.SetFont("LAMENT_MV_Title")
        local tw = surface.GetTextSize("MAPVOTE")

        -- timer + countdown bar
        local left = MV.result and 0 or math.max(0, (dd.endTime or 0) - CurTime())
        local frac = MV.result and 0 or math.Clamp(left / math.max(dd.duration or 1, 1), 0, 1)
        local mins = math.floor(left / 60)
        local secs = math.floor(left % 60)
        local cs = math.floor((left * 100) % 100)
        local bx = x + tw + U(18)
        local bw = s.rowW - (tw + U(18))
        draw.SimpleText(string.format("%02d:%02d:%02d", mins, secs, cs), "LAMENT_MV_Timer", bx, y + U(10), left <= 5 and not MV.result and C.red or C.textIdle, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
        local barY = y + U(32)
        local barH = U(12)
        surface.SetDrawColor(255, 255, 255, 30)
        surface.DrawRect(bx, barY, bw, barH)
        surface.SetDrawColor(C.white.r, C.white.g, C.white.b, 235)
        surface.DrawRect(bx, barY, bw * frac, barH)

        -- status line
        local status
        if MV.result then
            status = MV.result.opt == "extend" and ("STAYING ON " .. string.upper(PrettyName(dd.current)))
                or (string.upper(MapTitle(MV.result.map)) .. " IS NEXT")
        elseif dd.phase == 2 and dd.runoff then
            status = "RUNOFF  /  " .. string.upper(OptionLabel(dd.runoff[1])) .. "  VS  " .. string.upper(OptionLabel(dd.runoff[2])) .. "  /  MOST VOTES WINS"
        else
            local voted = TotalVotes()
            status = voted .. "/" .. math.max(MV.players, voted) .. " VOTED  /  CLICK OR PRESS " .. (#FeaturedList() > 0 and "1-0" or "1-8") .. "  /  50%+ WINS, ELSE TOP TWO FACE OFF"
        end
        draw.SimpleText(Fit(status, "LAMENT_MV_Small", bw), "LAMENT_MV_Small", bx, barY + barH + U(14), C.dim, TEXT_ALIGN_LEFT, TEXT_ALIGN_CENTER)

        -- urgency blip in the last seconds
        local whole = math.ceil(left)
        if whole ~= s.lastWhole then
            if whole > 0 and whole <= 5 and s.lastWhole and not MV.result then surface.PlaySound("buttons/blip1.wav") end
            s.lastWhole = whole
        end

        draw.SimpleText("F3  HIDE", "LAMENT_MV_Tiny", w - U(20), h - U(20), C.dim, TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM)
    end

    SetHidden(MV.hidden)
end

local function ShowMenu()
    if not MV.data then return end
    if not IsValid(MV.frame) then zb.BuildMapVote() end
    SetHidden(false)
end

local function CloseMenu()
    if IsValid(MV.frame) then MV.frame:Remove() end
    MV.data, MV.result, MV.myVote, MV.voters = nil, nil, nil, {}
    MV.hidden = false
end

--;; ---------- input: F3 toggles, number keys vote ----------
local chatOpen = false
hook.Add("StartChat", "ChudMV_Chat", function() chatOpen = true end)
hook.Add("FinishChat", "ChudMV_Chat", function() chatOpen = false end)

local keyWas = {}
local function JustPressed(key)
    local down = input.IsKeyDown(key)
    local was = keyWas[key]
    keyWas[key] = down
    return down and not was
end

hook.Add("Think", "ChudMV_Keys", function()
    if not MV.data then return end

    local f3 = JustPressed(KEY_F3)
    local nums = {}
    for i = 1, 8 do nums[i] = JustPressed(KEY_1 + i - 1) end
    nums[9] = JustPressed(KEY_9)
    nums[10] = JustPressed(KEY_0)

    if chatOpen or gui.IsGameUIVisible() or gui.IsConsoleVisible() or IsValid(vgui.GetKeyboardFocus()) then return end

    if f3 then
        if MV.hidden or not IsValid(MV.frame) then ShowMenu() else SetHidden(true) end
    end

    if MV.hidden or not IsValid(MV.frame) then return end
    for i = 1, 10 do
        if nums[i] and CastVote(SlotOption(i)) then Punch(MV.cards[i]) end
    end
end)

hook.Add("PlayerBindPress", "ChudMV_Binds", function(ply, bind, pressed)
    if not MV.data then return end
    if bind:find("gm_showspare1", 1, true) then return true end
    if not MV.hidden and IsValid(MV.frame) and bind:find("^slot%d") then return true end
end)

--;; ---------- networking ----------
local function MapVoteChat(...)
    chat.AddText(color_white, ...)
end

net.Receive("ZB_RockTheVote_start", function()
    local d = net.ReadTable()
    local wasPhase = MV.data and MV.data.phase

    MV.data = d
    MV.result = nil
    MV.myVote = d.myVote

    MV.hidden = false
    zb.BuildMapVote()
    system.FlashWindow()

    if d.phase == 2 then
        MapVoteChat("No map got 50%+. Head to head: ", C.accent, OptionLabel(d.runoff[1]), color_white, " vs ", C.accent, OptionLabel(d.runoff[2]))
        surface.PlaySound("buttons/blip1.wav")
    elseif wasPhase then
        MapVoteChat("Rerolled! Vote for one of the new maps. (press [F3] if the vote is hidden)")
    else
        MapVoteChat("Vote for the next map! (press [F3] if the vote is hidden)")
    end
end)

net.Receive("ZB_RockTheVote_voteCLreg", function()
    MV.voters = net.ReadTable() or {}
    MV.players = net.ReadUInt(8)
end)

net.Receive("ZB_RockTheVote_end", function()
    local opt = net.ReadString()
    local map = net.ReadString()
    if not MV.data then return end

    MV.result = {opt = opt, map = map}
    surface.PlaySound("buttons/blip1.wav")

    if opt == "extend" then
        MapVoteChat("Staying on ", C.accent, PrettyName(MV.data.current), color_white, " for " .. (MV.data.extendRounds or 8) .. " more rounds.")
        timer.Create("ChudMV_Close", 4, 1, CloseMenu)
    elseif opt == "random" then
        MapVoteChat("Random map won. Next map: ", C.accent, PrettyName(map))
    else
        MapVoteChat("Next map: ", C.accent, MapTitle(map))
    end
end)

-- map rating was removed from the vote menu; the server may still send this, so swallow it
net.Receive("ZB_MapVote_Rating", function() end)

net.Receive("RTVMenu", ShowMenu)

-- kept for anything that still calls the old API
function zb.IsRTVActive()
    return MV.data ~= nil
end

function zb.RTVMenu()
    ShowMenu()
end

concommand.Add("chud_mapvote", function()
    if MV.hidden or not IsValid(MV.frame) then ShowMenu() else SetHidden(true) end
end)
