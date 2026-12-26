-- Neumorphism (dark). The window logic is in neumorphism.lua beside this file; this passes the dark colours.
-- Edge: the light of the soft-UI highlight, faint on dark. Shadow: black, deeper on the focused window.
require("omarchy.current.theme.neumorphism").apply({
  border = { focus = "rgba(ffffff1f)", rest = "rgba(ffffff0d)" },
  shadow = { color = "rgba(00000099)", inactive = "rgba(00000066)" },
  -- Title bars: the colours of colors.toml (surface, well, ink, muted, accent as text) and the mockup's shadow pair.
  bar = {
    surface = "#282c34", well = "#1f2329", ink = "#eceff4", muted = "#9aa3b2", accent = "#ff9a66",
    dark = { "#000000", 0.6 }, light = { "#ffffff", 0.075 }, edge = { "#ffffff", 0.09 },
  },
})
