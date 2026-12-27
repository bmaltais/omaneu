import QtQuick
import qs.Commons

// A surface with depth, for themes that set [depth] in shell.toml: raised out
// of the panel, or sunk into it, by a dark and a light soft shadow. Fills its
// parent and draws its shadows outside it, so give it room to do so.
ShaderEffect {
  id: root

  property bool sunk: false
  property bool flat: false
  property color fill: sunk ? Style.depth.well : Style.depth.surface
  property real radius: 0
  property real roundingPower: 2
  // The distance of the shadows; small controls take a smaller one.
  property real offset: Style.depth.distance
  property color edge: Style.depth.edge
  // A control's face bulges toward the light; a card's is flat.
  property bool curved: true

  readonly property real blur: offset * 1.25
  readonly property real pad: mode === 1 ? 1 : Math.ceil(offset + blur) + 1
  property real mode: sunk ? 1 : 0
  readonly property real curve: curved && !flat ? 1 : 0
  readonly property real power: roundingPower
  readonly property size area: Qt.size(width, height)
  readonly property color dark: flat ? "transparent" : Style.depth.dark
  readonly property color light: flat ? "transparent" : Style.depth.light

  anchors.fill: parent
  anchors.margins: -pad
  z: -1
  // Qt resolves a bare path against whatever file uses this one.
  fragmentShader: Qt.resolvedUrl("shaders/depth.frag.qsb")

  // A press sinks and comes back up.
  Behavior on mode { NumberAnimation { duration: Style.duration(110); easing.type: Easing.OutCubic } }
  Behavior on fill { ColorAnimation { duration: Style.duration(110) } }
}
