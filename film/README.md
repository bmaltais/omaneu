# The film

A 28 second fly-over of the look: a mixer, a climate dial, a tape deck, a calculator, a trajectory plot and a habitat panel, in
white plastic and orange, from day to night. **The apps are made up.** omaneu styles Omarchy's shell, windows and title bars, not
the inside of apps.

`film/build.sh` makes it from nothing but this folder. One still per shot, in seconds, to try a change:

```bash
blender -b -P film/scene.py -- all still 50 48      # in film/out
```

- `scene.py`: the sheet, the apps, the light, the cameras (`SH`) and what moves when, in frames (24 a second).
- `sound.py`: the soundtrack. Its clicks use the same frame numbers, so change both together.
- `Michroma.ttf`: the font, by Vernon Adams, under the SIL Open Font License (`Michroma-OFL.txt`).
