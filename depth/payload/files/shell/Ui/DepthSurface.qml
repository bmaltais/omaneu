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
  // The distance of the shadows; small controls take a smaller one.
  property real offset: Style.depth.distance

  readonly property real blur: offset * 1.25
  readonly property real pad: sunk ? 1 : Math.ceil(offset + blur) + 1
  readonly property real mode: sunk ? 1 : 0
  readonly property size area: Qt.size(width, height)
  readonly property color dark: flat ? "transparent" : Style.depth.dark
  readonly property color light: flat ? "transparent" : Style.depth.light
  readonly property color edge: Style.depth.edge

  anchors.fill: parent
  anchors.margins: -pad
  z: -1
  // Qt resolves a bare path against whatever file uses this one.
  fragmentShader: Qt.resolvedUrl("shaders/depth.frag.qsb")
}
