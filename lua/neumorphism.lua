-- Neumorphism: the window look of omaneu, shared by both themes.
--
-- A theme's hyprland.lua calls M.apply(tokens) with its colours. The rest is here, once.
--
-- What Hyprland can draw is one outer shadow per window, a border, and rounding: no inset, and no highlight on the opposite
-- edge. So a window is a raised slab: large rounding, a thin light edge (the highlight), and one big soft shadow cast
-- down and to the right. Inset wells and raised buttons are not drawn here (that is for a shell plugin, not Hyprland).
--
-- Omarchy's defaults have the shadow off and no rounding; this turns them on. Its toggles and the software-rendering
-- fallback load after the theme and switch the shadow off again when asked to, and that is left alone on purpose.

local M = {}

-- Mockup values (workbench omalook/mockups/recessed.html): windows are 24 px round, circular corners (power 2).
local ROUNDING = 24
local ROUNDING_POWER = 2.0
-- The shadow falls down and right; it needs room, so the gaps are wider than Omarchy's 5 and 10.
local SHADOW = { range = 40, render_power = 3, offset = { 10, 12 } }
local GAPS = { inner = 10, outer = 20 }

function M.apply(t)
  hl.config({
    general = {
      gaps_in = GAPS.inner, gaps_out = GAPS.outer, border_size = 1,
      col = { active_border = t.border.focus, inactive_border = t.border.rest },
    },
    group = { col = { border_active = t.border.focus, border_inactive = t.border.rest } },
    decoration = {
      rounding = ROUNDING, rounding_power = ROUNDING_POWER,
      shadow = {
        enabled = true, range = SHADOW.range, render_power = SHADOW.render_power, offset = SHADOW.offset,
        color = t.shadow.color, color_inactive = t.shadow.inactive,
      },
    },
  })
end

return M
