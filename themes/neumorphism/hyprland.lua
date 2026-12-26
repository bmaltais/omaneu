-- Neumorphism (dark). The window logic is in neumorphism.lua beside this file; this passes the dark colours.
-- Edge: the light of the soft-UI highlight, faint on dark. Shadow: black, deeper on the focused window.
require("omarchy.current.theme.neumorphism").apply({
  border = { focus = "rgba(ffffff1f)", rest = "rgba(ffffff0d)" },
  shadow = { color = "rgba(00000099)", inactive = "rgba(00000066)" },
})
