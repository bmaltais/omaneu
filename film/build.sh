#!/bin/bash
# Builds the omaneu film: $OUT/omaneu.mp4 (default film/out). Needs Blender 5 with an NVIDIA (OptiX) GPU, ffmpeg and
# python with numpy. About 16 minutes on an RTX 3090. A stopped run goes on where it was; delete $OUT/fr after a change.
set -euo pipefail
here=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
export OUT=${OUT:-$here/out}
mkdir -p "$OUT"
python3 "$here/sound.py" "$OUT/sound.wav"
blender -b --python-exit-code 1 -P "$here/scene.py" -- all anim 100 32
ffmpeg -y -loglevel error -framerate 24 -i "$OUT/fr/%04d.png" -i "$OUT/sound.wav" -c:v libx264 -crf 16 -preset slow \
  -pix_fmt yuv420p -c:a aac -b:a 192k -shortest -movflags +faststart "$OUT/omaneu.mp4"
echo "$OUT/omaneu.mp4"
