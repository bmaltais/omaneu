#version 440
// Paired soft shadows for one rounded box: raised out of the surface (mode 0), sunk into it
// (mode 1), or on its way between the two.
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
  float curve;
  float power;
};
float box(vec2 p, vec2 h, float r) {
  vec2 q = abs(p) - h + r;
  vec2 c = max(q, 0.0);
  float len = power == 2.0 ? length(c) : pow(pow(c.x, power) + pow(c.y, power), 1.0 / power);
  return len + min(max(q.x, q.y), 0.0) - r;
}
vec4 over(vec4 top, vec4 under) { return top + under * (1.0 - top.a); }
float shade(float d, float b) { return 1.0 - smoothstep(-b, b, d); }
void main() {
  vec2 h = area * 0.5 - pad;
  vec2 p = qt_TexCoord0 * area - area * 0.5;
  float r = min(radius, min(h.x, h.y));
  float d = box(p, h, r);
  float aa = max(fwidth(d), 0.001);
  float inside = 1.0 - smoothstep(-aa * 0.5, aa * 0.5, d);
  float nearDark = box(p - offset, h, r);
  float nearLight = box(p + offset, h, r);
  // Raised: a wide soft shadow, and a tight one where the shape meets the panel.
  float contact = shade(box(p - offset * 0.3, h, r), blur * 0.35);
  vec4 shadow = over(dark * 0.55 * contact, dark * 0.8 * shade(nearDark, blur));
  shadow = over(light * shade(nearLight, blur), shadow) * (1.0 - inside);
  // Its face bulges a little toward the light, and its top edge catches it.
  vec2 n = p / max(h, vec2(1.0));
  float t = clamp(0.25 * (n.x + n.y), -0.5, 0.5) * curve;
  vec4 face = over(light * max(-t, 0.0) * 0.9, over(dark * max(t, 0.0) * 0.3, fill));
  float rim = (1.0 - smoothstep(0.5, 2.0, -d - aa)) * clamp(-n.y, 0.0, 1.0) * curve;
  face = over(light * min(2.0, 1.0 / max(light.a, 0.001)) * rim, face);
  vec4 raised = over(face * inside, shadow);
  vec4 sunk = over(dark * smoothstep(-blur, blur, nearDark), fill);
  sunk = over(light * smoothstep(-blur, blur, nearLight), sunk) * inside;
  vec4 c = mix(raised, sunk, mode);
  float ring = (1.0 - smoothstep(0.0, aa, abs(d + 0.5 * aa)));
  c = over(edge * ring, c);
  fragColor = c * qt_Opacity;
}
