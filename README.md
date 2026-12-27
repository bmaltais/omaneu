# omaneu

[![Six made-up apps in the look, at night: a mixer, a climate dial, a tape deck, a calculator, a trajectory plot and switches](docs/images/film-night.jpg)](https://github.com/bmaltais/omaneu/releases/download/v0.2.0/omaneu.mp4)

*A frame of [the film](https://github.com/bmaltais/omaneu/releases/download/v0.2.0/omaneu.mp4) (28 seconds, with sound; [how it is made](film/README.md)). Its apps are made up: omaneu
styles Omarchy's shell, windows and title bars, not the inside of apps.*

Neumorphism (soft UI) for [Omarchy](https://omarchy.org): a look for [omalook](https://github.com/bmaltais/omalook), next to
omadows (Windows), omatosh (macOS) and stock. Also called "recessed".

Surfaces are the same pale colour as the background. Depth comes only from paired light and dark soft shadows: what you press
is raised, what holds content or state is sunk into the surface. One accent colour (orange). A light theme and a dark one.

```bash
omalook set neumorphism --yes     # installs the look's themes, then switches to the dark or light one for your current theme
omalook set stock                 # back to your earlier theme
```

![A panel, the menu and notifications with the depth extra, light and dark](docs/images/depth-shell.png)

Or by hand: `./install.sh`, then `omarchy theme set neumorphism` (dark) or `neumorphism-light`, and `./extras on depth` if you
want the raised and sunk controls. `./uninstall.sh` turns depth off, switches back to the theme you had and removes the two
themes, nothing else.

## What it does, and what it cannot

| | Does | Why |
| --- | --- | --- |
| Windows | 14 px circular corners (the mockup has 24, which cuts into what apps draw in the corner, such as a scrollbar arrow), a 1 px light edge (the highlight), one wide soft shadow cast down and to the right, gaps wide enough to show it | Hyprland draws one outer shadow per window. It has no inset shadow and no highlight on the opposite edge. |
| Bar | A soft opaque bar, a touch lighter than the desktop | Depth by tone, no glass. |
| Terminals, apps | Omarchy colours foot, Ghostty, and the rest from the palette (the look ships no terminal files) | |
| Raised buttons, sunk wells | In the Omarchy shell's shared controls, with the `depth` extra (below). **Not** on windows or inside other apps | The shell's own controls draw only flat fills and borders, so the extra patches them. |
| Contrast | Fields, sliders, meters and switches have a thin, soft outline (about 1.8:1 against the panel) that helps the shadows; cards and buttons have none. A stronger one is a setting (below). Hints and captions are quieter than the text in the light theme too | Soft shadows alone are about 1.3:1. Omarchy darkens secondary text, which makes it stronger on a light surface; the extra dims it toward the background instead. |
| Focus | A brighter edge and a deeper shadow on the focused window | The cue is subtle on purpose; there is no accent border. |

The look declares one omalook extra, `depth` (the bar, borders and shadows are in the themes), and no `dress` or `accent`
command yet.

## The `depth` extra

On by default in `omalook set neumorphism`. It changes the source of your shell, so it only works when Omarchy runs from a git
checkout (`OMARCHY_PATH`, as after `omarchy dev link`). On the packaged `/usr/share/omarchy`,
which a normal install has, it says so and changes nothing: you get the themes, the bar, the window shadows and the title bars, and
the shell's controls stay flat. `omarchy dev link` (see its `--help`) is Omarchy's own way to run from a checkout; it is meant for
developers, needs a reboot, and `omarchy dev unlink` goes back.

```bash
./extras on depth      # or omalook extras on depth; then omarchy-restart-shell to see it
./extras off depth     # or omalook extras off depth; then omarchy-restart-shell
./extras status
```

**Which Omarchy it needs.** Version 0.2.0 is made for Omarchy's `quattro` branch from 2026-12-27 on, which draws its own card
shadows. An Omarchy update across that date turns the depth of 0.1.0 off, and one from before it cannot take this version (an
older depth that is on stays on). So run `omarchy update` first, then update omalook and run `omalook set neumorphism` and
`omarchy-restart-shell`.

**A stronger outline.** The soft one is under the 3:1 that accessibility guidelines ask of controls. For that, put this in
`~/.config/omarchy/shell.toml` (it wins over the theme, so change the colour when you switch between light and dark):

```toml
[depth]
outline = "#75849a"   # light theme; "#6e7685" for the dark one
```

**What it does to the checkout**

- Patches tracked files under `shell/` and adds a few files there (listed in `.git/info/exclude` while on). The payload is in
  `depth/payload`.
- Sets these in that checkout's `.git/config`:
  - `pull.rebase=false`, the same for every `branch.*.rebase` there, and `merge.autoStash=true`, so `omarchy update`
    (`git pull --ff-only`) still works with changed files;
  - `pull.ff=only`, so a plain `git pull` of a diverged branch refuses instead of merging (`git pull --rebase` still rebases).
- Installs a `.git/hooks/post-merge`. It never overwrites a hook of yours, and refuses when `core.hooksPath` is set.
- Keeps a copy of the patch and of the hook's script in `~/.local/state/omaneu/depth`, so moving this repo or updating omalook
  cannot break an update.

Config and hooks belong to the repository, so they also apply to its linked worktrees. The hook does nothing there, but
`merge.autoStash` does: a pull that clashes with uncommitted changes in a linked worktree may now leave conflict markers there.

`off` takes out exactly these changes and keeps your own edits; the config values go back to what they were. It changes nothing
and says why if you edited the same lines or one of the added files, or committed depth's changes (`git revert` that commit
first).

**It puts itself back in order**

- `on` and `off` work in a checkout that has depth's changes but no record of them (deleted state folder, moved checkout,
  `git stash` + `off` + `git stash pop`): `on` completes it, `off` removes it. If the old config values are lost, it says so.
- A run that was killed half way is undone first, from copies it made of the files. Whatever was in them just before that goes
  into `git stash list` too.
- A `git pull` that was killed can leave your edits in an autostash, and every later pull then fails with `cannot lock ref`.
  Run `./extras on depth` or `./extras off depth`: the edits move to `git stash list`.

**When an update clashes**

- The patch no longer applies as it is (the update edited lines near depth's): git merges depth's change, made on the
  payload's base commit, with the new code, always starting from the patch as shipped. If the merge is clean and everything
  still loads, that refitted patch is applied and depth stays on; `off` takes it out as usual. `on` does the same on a newer
  Omarchy than the look was made for. In a blobless clone `on` may fetch the base's files from the network; the hook never
  does.
- Otherwise (a real conflict, a renamed file, a base commit the checkout does not have, no `quickshell`, or an error in the
  result): the pull goes through, depth is left off (the shell is Omarchy's again), and you get one notification.
  `extras status` says `depth off (left off: ...)`. A newer version of this look may fit again: turn it on.
- Your own edits clash with the update: they are not merged, they are kept in `git stash list` of the checkout, and you are told.
- No conflict markers are written in any of these cases.

**The load check.** A refitted patch is code nobody has read, the lock screen and the password prompt included. After `on` and
after each update a second, invisible Quickshell (no display, no Hyprland, no message bus) creates the shell's main controls
and compiles every QML file depth changes or adds, without creating any plugin, and `qmllint` looks in them for properties
that do not exist (without it, one in a file that opens a window is not seen). An error the same tree does not have without
depth leaves depth off. It is skipped without `quickshell`. What it does not see:

- errors that only show when code runs (a binding or function naming something that no longer exists, layout);
- files depth does not touch that use what it changes.

So an update can still spoil the look or break a panel. `./extras off depth` and `omarchy-restart-shell` undo it.

**What it does not cover**

- Your edits to a file depth **added** are lost if Omarchy starts shipping a file of that name.
- A `git merge` or `git pull --rebase` you run yourself: turn depth off first.
- `git reset --hard` (or `git checkout -- shell`) takes depth's changes out: `status` says off, and the next update puts them
  back. Use `off` to keep it off.
- All of it rests on the hook: if you later set `core.hooksPath` (also globally), git no longer runs it and a clashing update
  can leave conflict markers, so turn depth off first.

`scripts/refresh-patch SOURCE-WORKTREE BASE` rewrites the payload from a worktree of the Omarchy shell.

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
| Outline of fields, sliders, switches | `#a9b4c4` | `#4a515e` |
| Accent as a fill | `#ff6a2b` | `#ff7a3d` |
| Accent as text (`accent` in colors.toml) | `#a93a0a` | `#ff9a66` |

Every colour drawn as text passes WCAG AA (4.5:1) on the desktop and on the card tone, and `scripts/check` proves it. The orange
fill does not read as text, so Omarchy's `accent` is the text variant, and **text on the orange fill is ink, never white** (white on
`#ff6a2b` is 2.9:1).

## Checks

`scripts/check` (no compositor, nothing outside a scratch folder): Lua syntax and a unit test of the window values against a mock of
Hyprland, the contrast of every palette pair, the terminal files Omarchy renders from the palettes, the manifest, install,
reinstall, refuse-a-foreign-folder and uninstall in a scratch HOME with a stub `omarchy`, and the depth extra on scratch git
checkouts, updates and killed runs included (`tests/depth_test.sh`, with a stand-in for `quickshell`, and one case with the
real one when it is installed). What it cannot check is
how Hyprland and the shell draw it: that needs a session.
