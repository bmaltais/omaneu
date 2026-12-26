-- Unit test of lua/neumorphism.lua and of the two themes' hyprland.lua, against a mock of Hyprland's `hl`, the titlebars
-- plugin and Omarchy's workspace-modes. The only files written are in a scratch folder of its own.
-- Run: lua tests/neumorphism_test.lua (scripts/check does). Prints a line per failure; exits 1 on any.
package.path = "./lua/?.lua;" .. package.path

local failures = 0
local function expect(what, condition)
  if not condition then failures = failures + 1; print("FAIL: " .. what) end
end

package.preload["omarchy.current.theme.neumorphism"] = function() return require("neumorphism") end

local function load_theme(name)
  local configs, rules = {}, {}
  _G.hl = { config = function(t) configs[#configs + 1] = t end, window_rule = function(r) rules[#rules + 1] = r end }
  local ok, err = pcall(dofile, "themes/" .. name .. "/hyprland.lua")
  expect(name .. ": hyprland.lua runs against the module (" .. tostring(err) .. ")", ok)
  expect(name .. ": one hl.config call", #configs == 1)
  return configs[1] or {}, rules
end

local function is_colour(c) return type(c) == "string" and c:match("^rgba%(%x%x%x%x%x%x%x%x%)$") ~= nil end

for _, name in ipairs({ "neumorphism", "neumorphism-light" }) do
  local c, rules = load_theme(name)
  local g, d = c.general or {}, c.decoration or {}
  local shadow = d.shadow or {}
  expect(name .. ": rounded windows", (d.rounding or 0) >= 16)
  local browser = rules[1] or {}
  expect(name .. ": browsers are rounded less, so the corner clears their scrollbar",
    #rules == 1 and browser.match.tag == "chromium-based-browser" and browser.rounding > 0 and browser.rounding <= 16)
  expect(name .. ": circular corners (the mockup's border-radius)", d.rounding_power == 2.0)
  expect(name .. ": thin edge", g.border_size == 1)
  expect(name .. ": shadow on", shadow.enabled == true)
  expect(name .. ": shadow falls down and right", shadow.offset and shadow.offset[1] > 0 and shadow.offset[2] > 0)
  expect(name .. ": shadow is soft (it fades over much more than its offset, or a hard slab shows)", (shadow.range or 0) >= 5 * (shadow.offset or { 0, 99 })[2])
  expect(name .. ": gaps leave room for the shadow", (g.gaps_out or 0) > (shadow.offset or { 99 })[2] and g.gaps_in >= 8)
  expect(name .. ": colours are rgba(rrggbbaa)", is_colour(shadow.color) and is_colour(shadow.color_inactive)
    and is_colour(g.col.active_border) and is_colour(g.col.inactive_border))
  expect(name .. ": the focused window casts the deeper shadow",
    tonumber(shadow.color:match("(%x%x)%)$"), 16) > tonumber(shadow.color_inactive:match("(%x%x)%)$"), 16))
  expect(name .. ": groups share the borders", c.group and c.group.col.border_active == g.col.active_border)
end

-- ---- title bars
-- The module writes its button images beside itself, so it runs from a copy in a scratch folder.
local scratch = io.popen("mktemp -d"):read("l")
local function read(path)
  local file = io.open(path, "r")
  if not file then return nil end
  local text = file:read("a")
  file:close()
  return text
end
local copy = assert(io.open(scratch .. "/neumorphism.lua", "w"))
copy:write(read("lua/neumorphism.lua"))
copy:close()

-- Omarchy's buttons, in the order workspace-modes adds them (rightmost first).
local SHAPES = { "close", "tile", "maximize", "minimize" }
local function stock_button(shape)
  return { bg_color = "rgba(00000000)", fg_color = "rgb(111111)", size = 20, icon = shape, shape = shape, action = "do-" .. shape }
end

-- One config load: the theme's M.apply, then Omarchy's (wrapped) apply. `o` changes what is there.
local function session(theme, o)
  o = o or {}
  local s = { added = {}, configs = {}, applied = 0 }
  local bars = { add_button = function(b)
    if o.reject and o.reject(b) then error("rejected") end
    s.added[#s.added + 1] = b
  end }
  _G.hl = {
    window_rule = function() end,
    config = function(t) if t.plugin then s.configs[#s.configs + 1] = t.plugin.hyprbars end end,
    get_config = function(name) if name ~= o.unknown then return 0 end end,
    plugin = o.no_plugin and {} or { hyprbars = bars },
  }
  local modes = {}
  if not o.no_apply then
    modes.apply = function()
      s.applied = s.applied + 1
      if o.no_plugin or o.not_installed then return end
      hl.config({ plugin = { hyprbars = { bar_height = 30 } } })
      for i, shape in ipairs(o.shapes or SHAPES) do
        if o.apply_fails_at == i then error("omarchy broke") end
        hl.plugin.hyprbars.add_button(stock_button(shape))
      end
    end
  end
  package.loaded["default.hypr.workspace-modes"] = modes
  local tokens
  package.loaded["omarchy.current.theme.neumorphism"] = { apply = function(t) tokens = t end }
  dofile("themes/" .. theme .. "/hyprland.lua")
  s.tokens = tokens
  dofile(scratch .. "/neumorphism.lua").apply(tokens)
  s.ok = not modes.apply or pcall(modes.apply)
  s.add_restored = o.no_plugin or bars.add_button ~= nil and hl.plugin.hyprbars.add_button == bars.add_button
  return s
end

local function is_stock(b) return b.image == nil and b.bg_color == "rgba(00000000)" and b.size == 20 end

local function all_stock(s, what)
  expect(what .. ": Omarchy's four buttons", #s.added == 4)
  for i, b in ipairs(s.added) do expect(what .. ": button " .. i .. " is Omarchy's", is_stock(b) and b.shape == SHAPES[i]) end
end

local function luminance(hex)
  local total = 0
  for i, weight in ipairs({ 0.2126, 0.7152, 0.0722 }) do
    local c = tonumber(hex:sub(i * 2, i * 2 + 1), 16) / 255
    total = total + weight * (c <= 0.03928 and c / 12.92 or ((c + 0.055) / 1.055) ^ 2.4)
  end
  return total
end
local function contrast(a, b)
  local x, y = luminance(a), luminance(b)
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05)
end

for _, name in ipairs({ "neumorphism", "neumorphism-light" }) do
  local s = session(name)
  local t = s.tokens.bar
  local palette = read("themes/" .. name .. "/colors.toml")
  for token, key in pairs({ surface = "lighter_background", well = "background", ink = "foreground", muted = "muted", accent = "accent" }) do
    expect(name .. ": bar." .. token .. " is colors.toml's " .. key, t[token] == palette:match("\n" .. key .. ' = "(#%x+)"'))
  end
  for _, c in ipairs({ "ink", "muted" }) do expect(name .. ": title in " .. c .. " reads (4.5:1)", contrast(t[c], t.surface) >= 4.5) end
  for _, c in ipairs({ "muted", "accent" }) do
    expect(name .. ": " .. c .. " glyph reads on its disc (3:1)", contrast(t[c], t.surface) >= 3 and contrast(t[c], t.well) >= 3)
  end

  local options = s.configs[#s.configs]
  expect(name .. ": bar in the surface tone", options.bar_color == "rgb(" .. t.surface:sub(2) .. ")")
  expect(name .. ": title colours, muted without focus",
    options.col.text == "rgb(" .. t.ink:sub(2) .. ")" and options.col.text_inactive == "rgb(" .. t.muted:sub(2) .. ")")
  expect(name .. ": round buttons", options.button_rounding == -1)
  expect(name .. ": Omarchy's side, title and double click left alone",
    options.bar_buttons_alignment == nil and options.bar_title_enabled == nil and options.on_double_click == nil)
  expect(name .. ": four buttons", #s.added == 4 and s.add_restored)
  for i, b in ipairs(s.added) do
    local shape = SHAPES[i]
    expect(name .. ": " .. shape .. " keeps its place, icon and action", b.shape == shape and b.icon == shape and b.action == "do-" .. shape)
    local glyph = shape == "close" and t.accent or t.muted
    local raised, sunk, flat = read(b.image or ""), read(b.image_hover or ""), read(b.image_inactive or "")
    expect(name .. ": " .. shape .. " has three images", raised and sunk and flat)
    if raised and sunk and flat then
      expect(name .. ": " .. shape .. " focused casts two shadows", select(2, raised:gsub('filter="url', "")) == 2)
      expect(name .. ": " .. shape .. " under the pointer is sunk", sunk:find("clip%-path=") ~= nil)
      expect(name .. ": " .. shape .. " without focus is flat and muted",
        not flat:find("filter=\"url") and flat:find('stroke="' .. t.muted .. '"', 1, true) ~= nil)
      expect(name .. ": " .. shape .. " glyph colour", raised:find('stroke="' .. glyph .. '"', 1, true) ~= nil)
      if os.execute("command -v rsvg-convert >/dev/null") then
        for _, path in ipairs({ b.image, b.image_hover, b.image_inactive }) do
          expect(path .. " is a valid SVG", os.execute("rsvg-convert '" .. path .. "' >/dev/null"))
        end
      end
    end
  end
end

-- Fallbacks: whatever is missing or fails, every Omarchy button is there once, and nothing errors that Omarchy did not.
local theme = "neumorphism"
local s = session(theme, { no_plugin = true })
expect("no plugin: Omarchy's apply runs, nothing of ours", s.ok and s.applied == 1 and #s.configs == 0)
s = session(theme, { no_apply = true })
expect("apply missing: the theme still loads, nothing of ours", #s.configs == 0 and #s.added == 0)
package.loaded["default.hypr.workspace-modes"] = nil
_G.hl = { config = function() end, window_rule = function() end }
expect("workspace-modes missing: the theme still loads", pcall(dofile(scratch .. "/neumorphism.lua").apply, s.tokens))
s = session(theme, { not_installed = true })
expect("no title bars installed: nothing of ours", s.ok and #s.configs == 0 and #s.added == 0)

s = session(theme, { unknown = "plugin.hyprbars.bar_image" })
all_stock(s, "a plugin without images")
expect("a plugin without images: Omarchy's bar", #s.configs == 1)
s = session(theme, { unknown = "plugin.hyprbars.col.text_inactive" })
expect("an unknown option is not set", s.configs[2] and s.configs[2].col.text_inactive == nil and #s.added == 4)

os.execute("rm '" .. scratch .. "'/*.svg && mkdir '" .. scratch .. "/titlebar-maximize-sunk.svg'")
s = session(theme)
all_stock(s, "an image that cannot be written, half way")
expect("an image that cannot be written: Omarchy's bar", #s.configs == 1)
os.execute("rmdir '" .. scratch .. "/titlebar-maximize-sunk.svg'")

local rejected = 0
s = session(theme, { reject = function(b)
  if b.image and b.shape == "maximize" then rejected = rejected + 1; return true end
end })
expect("the plugin refuses a button half way: all four, in order", rejected == 1 and #s.added == 4 and is_stock(s.added[3]))
for i, b in ipairs(s.added) do expect("refused button: order " .. i, b.shape == SHAPES[i]) end

s = session(theme, { apply_fails_at = 3 })
expect("Omarchy's apply fails half way: its error stands", not s.ok and s.add_restored)
expect("Omarchy's apply fails half way: the buttons it asked for are added as they were",
  #s.added == 2 and is_stock(s.added[1]) and is_stock(s.added[2]))

s = session(theme, { shapes = { "close", "shade" } })
expect("a button this look has no glyph for stays Omarchy's", #s.added == 2 and s.added[1].image and is_stock(s.added[2]))

os.execute("rm -rf '" .. scratch .. "'")

if failures > 0 then os.exit(1) end
print("neumorphism_test: ok")
