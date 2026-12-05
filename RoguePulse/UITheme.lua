local addonName, ns = ...

-- RoguePulse UI theme tokens for WoW: Forever (16001 / Mainline 12.x).
-- Palette: Shadow Obsidian + Rogue Yellow (#fff569) + Crimson accents.

ns.UITheme = ns.UITheme or {}
local T = ns.UITheme

T.MEDIA = "Interface\\AddOns\\RoguePulse\\Media\\"
T.SOLID = "Interface\\Buttons\\WHITE8X8"

T.ACCENT     = { 1.00, 0.96, 0.41 } -- Rogue class yellow (#fff569)
T.ACCENT_DIM = { 1.00, 0.96, 0.41, 0.34 }
T.GOLD       = T.ACCENT
T.GOLD_DIM   = T.ACCENT_DIM
T.CRIMSON    = { 0.92, 0.22, 0.28 }
T.IVORY      = { 0.96, 0.95, 0.91 }
T.MUTED      = { 0.72, 0.70, 0.65 }
T.READY      = { 0.62, 1.00, 0.32 }
T.WARN       = { 1.00, 0.52, 0.18 }
T.OOR        = { 1.00, 0.40, 0.36 }
T.OOE        = { 0.95, 0.78, 0.22 }
T.ENERGY     = { 1.00, 0.86, 0.24 }
T.PLATE_BG   = { 0.05, 0.05, 0.07, 0.90 }
T.TRACK      = { 1, 1, 1, 0.08 }

T.PANEL_W = 268
T.PANEL_H = 96
T.MAIN_SIZE = 44
T.NEXT_SIZE = 30
T.PIP_SIZE = 8
T.BORDER_PX = 1
T.ENERGY_H = 3
T.INSET = 8
T.GAP = 10

T.FADE_SPEED = 8.0
T.IDLE_ALPHA = 0.38
T.POP_DURATION = 0.16
T.FLASH_DURATION = 0.20

T.BACKDROP = {
	bgFile = T.SOLID,
	edgeFile = T.SOLID,
	tile = false,
	edgeSize = T.BORDER_PX,
}

local PUI = ns.PulseUI
T.SetPixelSize = PUI.SetPixelSize
T.SetPixelHeight = PUI.SetPixelHeight
T.SetPixelWidth = PUI.SetPixelWidth
T.ColorBorder = PUI.ColorBorder
T.SetSolid = PUI.SetSolid

function T.ApplyPlateBackdrop(frame)
	frame:SetBackdrop(T.BACKDROP)
	frame:SetBackdropColor(T.PLATE_BG[1], T.PLATE_BG[2], T.PLATE_BG[3], T.PLATE_BG[4])
	frame:SetBackdropBorderColor(T.ACCENT_DIM[1], T.ACCENT_DIM[2], T.ACCENT_DIM[3], T.ACCENT_DIM[4])
end
