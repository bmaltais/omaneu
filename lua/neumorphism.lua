-- Neumorphism: the window look of omaneu, shared by both themes.
--
-- A theme's hyprland.lua calls M.apply(tokens) with its colours. The rest is here, once.
--
-- What Hyprland can draw is one outer shadow per window, a border, and rounding: no inset, and no highlight on the opposite
-- edge. So a window is a raised slab: large rounding, a thin light edge (the highlight), and one big soft shadow cast
-- down and to the right. Inset wells are not drawn on windows (that is for a shell plugin, not Hyprland).
--
-- Title bars are Omarchy's (the omarchy-hyprland-titlebars plugin). That plugin draws a button from an SVG when given one,
-- so the buttons are real soft-UI discs with paired shadows. Omarchy sets the bars up after the theme loads
-- (default.hypr.workspace-modes, M.apply), so that function is wrapped: its buttons are set aside as it adds them, then
-- added again with this look's colours and images, each keeping Omarchy's order, shape and action. Anything missing or
-- renamed leaves Omarchy's own title bars. The wrapping comes from omatosh (and before it omarchy-macos, MIT).
--
-- Omarchy's defaults have the shadow off and no rounding; this turns them on. Its toggles and the software-rendering
-- fallback load after the theme and switch the shadow off again when asked to, and that is left alone on purpose.

local M = {}

-- Mockup values (workbench omalook/mockups/recessed.html): windows are 24 px round, circular corners (power 2).
local ROUNDING = 24
local ROUNDING_POWER = 2.0
-- A browser draws its scrollbar right into the corner, and 24 px cuts into the arrow at its end.
local BROWSER_ROUNDING = 14
-- The shadow falls down and right. A larger offset shows the shadow's solid middle as a hard grey slab beside the window.
local SHADOW = { range = 28, render_power = 2, offset = { 4, 5 } }
local GAPS = { inner = 10, outer = 20 }

-- ---- title bars
local BAR = { height = 38, padding = 14, button_padding = 0 }
-- A button's image is a box this wide holding a smaller disc, so the disc's shadows have room around it.
local BOX, DISC = 32, 24
local GLYPHS = {
  close = "M12 12L20 20M20 12L12 20",
  minimize = "M11 16H21",
  maximize = "M11.75 11.75H20.25V20.25H11.75Z",
  tile = "M11.75 11.75H20.25V20.25H11.75ZM16 11.75V20.25M16 16H20.25",
}
-- The theme's folder, where this file sits: the button images are written beside it.
local DIR = debug and debug.getinfo(1, "S").source:match("^@(.*)/")

local function rgb(hex) return "rgb(" .. hex:sub(2) .. ")" end

local function circle(x, y, r, paint) return string.format('<circle cx="%g" cy="%g" r="%g" %s/>', x, y, r, paint) end

local function fill(c) return string.format('fill="%s" fill-opacity="%g"', c[1], c[2] or 1) end

local function stroke(c, width)
  return string.format('fill="none" stroke="%s" stroke-opacity="%g" stroke-width="%g"', c[1], c[2] or 1, width)
end

-- One button face. "raised" casts a dark shadow down and right and a light one up and left, "sunk" (under the pointer)
-- has them inside the disc, "flat" (a window without focus) has neither.
local function face(bar, state, glyph, colour)
  local r = DISC / 2
  local blur = ' filter="url(#blur)"'
  local svg = {
    string.format('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">', BOX, BOX, BOX, BOX),
    '<filter id="blur" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="1.2"/></filter>',
  }
  local function add(part) svg[#svg + 1] = part end
  if state == "raised" then
    add(circle(17.75, 17.75, r, fill(bar.dark) .. blur))
    add(circle(14.25, 14.25, r, fill(bar.light) .. blur))
  end
  add(circle(16, 16, r, fill({ state == "sunk" and bar.well or bar.surface })))
  if state == "sunk" then
    add('<clipPath id="disc">' .. circle(16, 16, r, "") .. '</clipPath><g clip-path="url(#disc)">')
    add(circle(17.75, 17.75, r + 2, stroke(bar.dark, 4) .. blur))
    add(circle(14.25, 14.25, r + 2, stroke(bar.light, 4) .. blur))
    add("</g>")
  end
  add(circle(16, 16, r - 0.5, stroke(bar.edge, 1)))
  add(string.format('<path d="%s" %s stroke-linecap="round" stroke-linejoin="round"/></svg>', glyph, stroke({ colour }, 1.5)))
  return table.concat(svg)
end

local function write(path, text)
  local file = assert(io.open(path, "w"))
  assert(file:write(text))
  assert(file:close())
end

-- Omarchy's button in this look: the same shape and action, drawn from three images. A shape this look has no glyph for
-- stays as Omarchy made it. An image that cannot be written is an error, and then every button stays Omarchy's.
local function restyle(bar, button)
  local glyph = GLYPHS[button.shape]
  if not glyph then return button end
  local out = {}
  for k, v in pairs(button) do out[k] = v end
  local colour = button.shape == "close" and bar.accent or bar.muted
  -- The colours are what the plugin draws should it fail to load an image: a disc with its own glyph.
  out.bg_color, out.fg_color, out.size = rgb(bar.surface), rgb(colour), BOX
  for _, image in ipairs({
    { "image", "raised", colour }, { "image_hover", "sunk", colour }, { "image_inactive", "flat", bar.muted },
  }) do
    local key, state, paint = image[1], image[2], image[3]
    out[key] = DIR .. "/titlebar-" .. button.shape .. "-" .. state .. ".svg"
    write(out[key], face(bar, state, glyph, paint))
  end
  return out
end

-- Only the options this plugin build knows: an unknown one is a config error.
local function bar_options(bar)
  local function known(name) return hl.get_config("plugin.hyprbars." .. name) ~= nil end
  local options = {}
  for name, value in pairs({
    bar_height = BAR.height, bar_color = rgb(bar.surface), bar_padding = BAR.padding,
    bar_button_padding = BAR.button_padding, bar_text_font = "sans-serif", button_rounding = -1,
  }) do
    if known(name) then options[name] = value end
  end
  options.col = {
    text = known("col.text") and rgb(bar.ink) or nil,
    text_inactive = known("col.text_inactive") and rgb(bar.muted) or nil,
  }
  return options
end

-- Every button Omarchy asked for is added once: restyled, or as Omarchy made it when anything here fails.
local function lay_on_top(bar, buttons, add_button)
  local styled = {}
  local ready = pcall(function()
    -- Button images came to the plugin together with bar_image: a build without them keeps Omarchy's title bars.
    assert(hl.get_config("plugin.hyprbars.bar_image") ~= nil)
    for i, button in ipairs(buttons) do styled[i] = restyle(bar, button) end
    hl.config({ plugin = { hyprbars = bar_options(bar) } })
  end)
  for i, button in ipairs(buttons) do
    if not (ready and pcall(add_button, styled[i])) then pcall(add_button, button) end
  end
end

local function wrap_titlebars(bar)
  local found, modes = pcall(require, "default.hypr.workspace-modes")
  if not found or type(modes) ~= "table" or type(modes.apply) ~= "function" then return end
  local apply = modes.apply
  modes.apply = function(...)
    local bars = hl.plugin and hl.plugin.hyprbars
    -- No plugin yet: Omarchy loads it in this very call and reloads the config, and that load finds it.
    if not bars or type(bars.add_button) ~= "function" then return apply(...) end
    local add_button, buttons = bars.add_button, {}
    bars.add_button = function(button) buttons[#buttons + 1] = button end
    local done, err = pcall(apply, ...)
    bars.add_button = add_button
    if not done then
      for _, button in ipairs(buttons) do pcall(add_button, button) end
      error(err, 0)
    end
    -- No buttons means Omarchy set no title bars up (the package is not installed): leave everything alone.
    if #buttons > 0 then lay_on_top(bar, buttons, add_button) end
  end
end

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
  hl.window_rule({ match = { tag = "chromium-based-browser" }, rounding = BROWSER_ROUNDING })
  wrap_titlebars(t.bar)
end

return M
