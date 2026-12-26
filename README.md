# omaneu

Neumorphism (soft UI) for [Omarchy](https://omarchy.org): a look for [omalook](https://github.com/bmaltais/omalook), next to
omadows (Windows), omatosh (macOS) and stock. Also called "recessed".

Surfaces are the same pale colour as the background. Depth comes only from paired light and dark soft shadows: what you press
is raised, what holds content or state is sunk into the surface. One accent colour (orange). A light theme and a dark one.

```bash
omalook set neumorphism --yes     # installs the look's themes, then switches to the dark or light one for your current theme
omalook set stock                 # back to your earlier theme
```

Or by hand: `./install.sh`, then `omarchy theme set neumorphism` (dark) or `neumorphism-light`. `./uninstall.sh` switches back to
the theme you had and removes the two themes, nothing else.

## What it does, and what it cannot

| | Does | Why |
| --- | --- | --- |
| Windows | 24 px circular corners, a 1 px light edge (the highlight), one wide soft shadow cast down and to the right, gaps wide enough to show it | Hyprland draws one outer shadow per window. It has no inset shadow and no highlight on the opposite edge. |
| Bar | A soft opaque bar, a touch lighter than the desktop | Depth by tone, no glass. |
| Terminals, apps | Omarchy colours foot, Ghostty, and the rest from the palette (the look ships no terminal files) | |
| Raised buttons, sunk wells | **No.** Not on windows, not inside other apps | They need a shell plugin that draws its own controls. That is a follow-up, not part of this repo yet. |
| Focus | A brighter edge and a deeper shadow on the focused window | The cue is subtle on purpose; there is no accent border. |

The look declares no omalook extras (the bar, borders and shadows are in the themes), and no `dress` or `accent` command yet.

## Title bars

Floating windows get Omarchy's title bars in this look: a 38 px bar in the card tone and round soft-UI buttons, raised on the
focused window, sunk under the pointer, flat with a muted glyph on the others. The close glyph is in the accent. The four
buttons, their order, their right-hand side and what they do stay Omarchy's.

The titlebars plugin cannot draw a shadow itself, but it draws a button from an SVG: the theme writes them from its own colours
into its folder when Hyprland loads. If the plugin has no image buttons, the files cannot be written, or Omarchy's
`workspace-modes` has changed, you get Omarchy's own title bars. The plugin has no inset shadow for the bar itself and no
pressed state (hover shows the sunk button instead).

## Colours

| | Light (`neumorphism-light`) | Dark (`neumorphism`) |
| --- | --- | --- |
| Desktop | `#e3e7ed` | `#1f2329` |
| Card, bar | `#eceff3` | `#282c34` |
| Ink | `#1f242b` | `#eceff4` |
| Muted ink | `#566070` | `#9aa3b2` |
| Accent as a fill | `#ff6a2b` | `#ff7a3d` |
| Accent as text (`accent` in colors.toml) | `#a93a0a` | `#ff9a66` |

Every colour drawn as text passes WCAG AA (4.5:1) on the desktop and on the card tone, and `scripts/check` proves it. The orange
fill does not read as text, so Omarchy's `accent` is the text variant, and **text on the orange fill is ink, never white** (white on
`#ff6a2b` is 2.9:1).

## Checks

`scripts/check` (no compositor, nothing outside a scratch folder): Lua syntax and a unit test of the window values against a mock of
Hyprland, the contrast of every palette pair, the terminal files Omarchy renders from the palettes, the manifest, and install,
reinstall, refuse-a-foreign-folder and uninstall in a scratch HOME with a stub `omarchy`. What it cannot check is how Hyprland and the
shell draw it: that needs a session.
