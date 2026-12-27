import QtQuick
import qs.Commons

// The chosen row of a clipped list, raised in a theme with [depth]. Inset from
// its row, so the list's clip leaves its shadow whole. Nothing without depth.
BorderSurface {
  property bool shown: false

  visible: Style.depth.enabled && shown
  anchors.fill: parent
  anchors.margins: Style.space(4)
  z: -1
  radius: Style.cornerRadius
  color: "transparent"
  depth: visible ? "raised" : ""
  depthDistance: Style.depth.distance * 0.75
}
