-- Unit test of lua/neumorphism.lua and of the two themes' hyprland.lua, against a mock of Hyprland's `hl`.
-- Run: lua tests/neumorphism_test.lua (scripts/check does). Prints a line per failure; exits 1 on any.
package.path = "./lua/?.lua;" .. package.path

local failures = 0
local function expect(what, condition)
  if not condition then failures = failures + 1; print("FAIL: " .. what) end
end

package.preload["omarchy.current.theme.neumorphism"] = function() return require("neumorphism") end

local function load_theme(name)
  local configs = {}
  _G.hl = { config = function(t) configs[#configs + 1] = t end }
  local ok, err = pcall(dofile, "themes/" .. name .. "/hyprland.lua")
  expect(name .. ": hyprland.lua runs against the module (" .. tostring(err) .. ")", ok)
  expect(name .. ": one hl.config call", #configs == 1)
  return configs[1] or {}
end

local function is_colour(c) return type(c) == "string" and c:match("^rgba%(%x%x%x%x%x%x%x%x%)$") ~= nil end

for _, name in ipairs({ "neumorphism", "neumorphism-light" }) do
  local c = load_theme(name)
  local g, d = c.general or {}, c.decoration or {}
  local shadow = d.shadow or {}
  expect(name .. ": rounded windows", (d.rounding or 0) >= 16)
  expect(name .. ": circular corners (the mockup's border-radius)", d.rounding_power == 2.0)
  expect(name .. ": thin edge", g.border_size == 1)
  expect(name .. ": shadow on", shadow.enabled == true)
  expect(name .. ": shadow falls down and right", shadow.offset and shadow.offset[1] > 0 and shadow.offset[2] > 0)
  expect(name .. ": shadow is soft (a wide range)", (shadow.range or 0) >= 30)
  expect(name .. ": gaps leave room for the shadow", (g.gaps_out or 0) > (shadow.offset or { 99 })[2] and g.gaps_in >= 8)
  expect(name .. ": colours are rgba(rrggbbaa)", is_colour(shadow.color) and is_colour(shadow.color_inactive)
    and is_colour(g.col.active_border) and is_colour(g.col.inactive_border))
  expect(name .. ": the focused window casts the deeper shadow",
    tonumber(shadow.color:match("(%x%x)%)$"), 16) > tonumber(shadow.color_inactive:match("(%x%x)%)$"), 16))
  expect(name .. ": groups share the borders", c.group and c.group.col.border_active == g.col.active_border)
end

if failures > 0 then os.exit(1) end
print("neumorphism_test: ok")
