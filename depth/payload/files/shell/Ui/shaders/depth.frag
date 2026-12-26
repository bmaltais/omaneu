#version 440
// Paired soft shadows for one rounded box: raised out of the surface (mode 0) or sunk into it (mode 1).
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
  mat4 qt_Matrix;
  float qt_Opacity;
  vec2 area;
  float pad;
  float radius;
  float offset;
  float blur;
  float mode;
  vec4 fill;
  vec4 dark;
  vec4 light;
  vec4 edge;
};
float box(vec2 p, vec2 h, float r) {
  vec2 q = abs(p) - h + r;
  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}
vec4 over(vec4 top, vec4 under) { return top + under * (1.0 - top.a); }
void main() {
  vec2 h = area * 0.5 - pad;
  vec2 p = qt_TexCoord0 * area - area * 0.5;
  float r = min(radius, min(h.x, h.y));
  float d = box(p, h, r);
  float aa = max(fwidth(d), 0.001);
  float inside = 1.0 - smoothstep(-aa * 0.5, aa * 0.5, d);
  float nearDark = box(p - offset, h, r);
  float nearLight = box(p + offset, h, r);
  vec4 c;
  if (mode < 0.5) {
    c = over(light * (1.0 - smoothstep(-blur, blur, nearLight)), dark * (1.0 - smoothstep(-blur, blur, nearDark)));
    c = over(fill * inside, c * (1.0 - inside));
  } else {
    c = over(dark * smoothstep(-blur, blur, nearDark), fill);
    c = over(light * smoothstep(-blur, blur, nearLight), c) * inside;
  }
  float ring = (1.0 - smoothstep(0.0, aa, abs(d + 0.5 * aa)));
  c = over(edge * ring, c);
  fragColor = c * qt_Opacity;
}
