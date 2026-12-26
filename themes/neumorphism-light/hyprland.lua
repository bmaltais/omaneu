-- Neumorphism (light). The window logic is in neumorphism.lua beside this file; this passes the light colours.
-- Edge: white, the highlight of the soft-UI light source. Shadow: black, faint, deeper on the focused window. It has to be
-- black: Hyprland (0.57) adds a shadow's colour in full while only its alpha fades, so the mockup's cool grey glows white.
require("omarchy.current.theme.neumorphism").apply({
  border = { focus = "rgba(fffffff2)", rest = "rgba(ffffff80)" },
  shadow = { color = "rgba(00000038)", inactive = "rgba(00000020)" },
  -- Title bars: the colours of colors.toml (surface, well, ink, muted, accent as text) and the mockup's shadow pair.
  bar = {
    surface = "#eceff3", well = "#e3e7ed", ink = "#1f242b", muted = "#566070", accent = "#a93a0a",
    dark = { "#8c9bb2", 0.65 }, light = { "#ffffff", 0.95 }, edge = { "#5a6982", 0.22 },
  },
})
