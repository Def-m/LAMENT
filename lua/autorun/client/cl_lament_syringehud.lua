-- LAMENT: syringe dose HUD. Draws the pixel syringe sprite on its side with the liquid inside it
-- showing how much is left. Used by the syringe weapons (morphine, fentanyl, desomorphine).
--   LAMENT_DrawSyringeHUD(weapon, fraction, label)
-- A weapon can set SWEP.SyringeColor = Color(...) to change the liquid colour.

local SPRITE = Material("lament/hud/syringe_hud.png", "noclamp")
local SPRITE_W, SPRITE_H = 164, 30
-- inside of the barrel on the sprite, in pixels (the needle is on the right)
local BARREL_X0, BARREL_X1 = 32, 109
local BARREL_Y0, BARREL_Y1 = 5, 25

local DEFAULT_LIQUID = Color(200, 45, 45)
local colShadow = Color(0, 0, 0, 200)

local function Fonts()
	surface.CreateFont("LAMENT_SyringeHUD", {font = "Bahnschrift", size = math.max(12, math.Round(ScreenScale(7))), weight = 500, antialias = true})
end
Fonts()
hook.Add("OnScreenSizeChanged", "LAMENT_SyringeHUDFonts", Fonts)

function LAMENT_DrawSyringeHUD(weapon, fraction, label)
	fraction = math.Clamp(fraction or 0, 0, 1)

	-- ease the level so it drains smoothly while injecting
	local shown = IsValid(weapon) and weapon.LAMENT_SyringeShown or fraction
	shown = Lerp(math.Clamp(FrameTime() * 10, 0, 1), shown, fraction)
	if IsValid(weapon) then weapon.LAMENT_SyringeShown = shown end

	local w = math.Round(ScreenScale(110))
	local scale = w / SPRITE_W
	local h = math.Round(SPRITE_H * scale)
	local x = math.Round(ScrW() * 0.5 - w * 0.5)
	local y = math.Round(ScrH() * 0.5 + ScreenScaleH(110))

	-- dark inside of the barrel
	local bx0, bx1 = x + BARREL_X0 * scale, x + BARREL_X1 * scale
	local by0, by1 = y + BARREL_Y0 * scale, y + BARREL_Y1 * scale
	surface.SetDrawColor(0, 0, 0, 150)
	surface.DrawRect(bx0, by0, bx1 - bx0, by1 - by0)

	-- the liquid sits against the needle end and pulls back toward it as it's used
	local liquid = IsValid(weapon) and weapon.SyringeColor or DEFAULT_LIQUID
	local fillW = (bx1 - bx0) * shown
	if fillW > 0 then
		surface.SetDrawColor(liquid.r, liquid.g, liquid.b, 230)
		surface.DrawRect(bx1 - fillW, by0, fillW, by1 - by0)
		-- a thin lighter line along the top so it reads as liquid
		surface.SetDrawColor(math.min(liquid.r + 60, 255), math.min(liquid.g + 60, 255), math.min(liquid.b + 60, 255), 200)
		surface.DrawRect(bx1 - fillW, by0, fillW, math.max(1, scale))
	end

	-- the sprite itself, kept crisp: shadow first, then the white outline
	render.PushFilterMag(TEXFILTER.POINT)
	render.PushFilterMin(TEXFILTER.POINT)
		surface.SetMaterial(SPRITE)
		surface.SetDrawColor(colShadow)
		surface.DrawTexturedRect(x + math.max(1, scale), y + math.max(1, scale), w, h)
		surface.SetDrawColor(255, 255, 255, 255)
		surface.DrawTexturedRect(x, y, w, h)
	render.PopFilterMin()
	render.PopFilterMag()

	if label and label ~= "" then
		draw.SimpleTextOutlined(label, "LAMENT_SyringeHUD", x + w * 0.5, y - ScreenScale(2), color_white, TEXT_ALIGN_CENTER, TEXT_ALIGN_BOTTOM, 1, colShadow)
	end
end
