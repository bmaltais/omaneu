-- Neumorphism (light). The window logic is in neumorphism.lua beside this file; this passes the light colours.
-- Edge: white, the highlight of the soft-UI light source. Shadow: the cool grey of the mockup, deeper on the focused window.
require("omarchy.current.theme.neumorphism").apply({
  border = { focus = "rgba(fffffff2)", rest = "rgba(ffffff80)" },
  shadow = { color = "rgba(8c9bb2a6)", inactive = "rgba(8c9bb259)" },
  -- Title bars: the colours of colors.toml (surface, well, ink, muted, accent as text) and the mockup's shadow pair.
  bar = {
    surface = "#eceff3", well = "#e3e7ed", ink = "#1f242b", muted = "#566070", accent = "#a93a0a",
    dark = { "#8c9bb2", 0.65 }, light = { "#ffffff", 0.95 }, edge = { "#5a6982", 0.22 },
  },
})
