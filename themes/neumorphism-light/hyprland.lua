-- Neumorphism (light). The window logic is in neumorphism.lua beside this file; this passes the light colours.
-- Edge: white, the highlight of the soft-UI light source. Shadow: the cool grey of the mockup, deeper on the focused window.
require("omarchy.current.theme.neumorphism").apply({
  border = { focus = "rgba(fffffff2)", rest = "rgba(ffffff80)" },
  shadow = { color = "rgba(8c9bb2a6)", inactive = "rgba(8c9bb259)" },
})
