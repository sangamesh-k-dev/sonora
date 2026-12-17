#include <flutter/runtime_effect.glsl>

uniform vec2 uSize;
uniform float uTime;
uniform float uBass;
uniform float uMid;
uniform float uTreble;
uniform float uDrop;
uniform float uIntensity;
uniform vec3 uColor0;
uniform vec3 uColor1;
uniform vec3 uColor2;

out vec4 fragColor;

void main() {
  vec2 fragCoord = FlutterFragCoord().xy;
  vec2 uv = fragCoord / max(uSize, vec2(1.0));
  float aspect = uSize.x / max(uSize.y, 1.0);

  vec2 p = vec2((uv.x - 0.5) * aspect, uv.y - 0.42);

  // Fluid domain-warped movement synced to mid & treble
  float warpA = sin(p.y * 3.0 - uTime * 0.65 + cos(p.x * 2.4 + uTime * 0.45));
  float warpB = cos(p.x * 2.7 + uTime * 0.55 - sin(p.y * 2.8 - uTime * 0.40));
  vec2 q = p + vec2(warpA, warpB) * (0.14 + uMid * 0.16 + uTreble * 0.10);

  // Distinct multi-region song color anchors so multiple colors stay visible
  vec2 pos0 = vec2(-0.28 * aspect + 0.14 * sin(uTime * 0.5), -0.20 + 0.10 * cos(uTime * 0.4));
  vec2 pos1 = vec2(0.30 * aspect + 0.14 * cos(uTime * 0.45), -0.06 + 0.12 * sin(uTime * 0.55));
  vec2 pos2 = vec2(0.0 + 0.16 * sin(uTime * 0.6), 0.18 + 0.10 * cos(uTime * 0.5));

  float d0 = length(q - pos0);
  float d1 = length(q - pos1);
  float d2 = length(q - pos2);

  float w0 = exp(-d0 * d0 * (2.1 - uBass * 0.65));
  float w1 = exp(-d1 * d1 * (2.0 - uMid * 0.60));
  float w2 = exp(-d2 * d2 * (1.9 - uTreble * 0.55));

  float wSum = max(w0 + w1 + w2, 0.001);
  vec3 regionColor = (uColor0 * w0 + uColor1 * w1 + uColor2 * w2) / wSum;

  // Add gentle wave interference highlight
  float shimmer = 0.5 + 0.5 * sin((q.x - q.y) * 4.5 + uTime * 1.2);
  vec3 litColor = regionColor * (0.95 + shimmer * (0.12 + uTreble * 0.25));

  // Full-screen energy field
  float field = clamp(w0 * 0.85 + w1 * 0.80 + w2 * 0.72, 0.0, 1.35);
  float energyGain = (0.22 + uBass * 0.42 + uMid * 0.26 + uDrop * 0.48) * uIntensity;

  vec3 baseBg = vec3(0.035, 0.035, 0.044);
  vec3 finalRgb = baseBg + litColor * field * energyGain;

  float controlScrim = smoothstep(0.68, 0.98, uv.y) * 0.34;
  finalRgb = mix(finalRgb, baseBg, controlScrim);
  finalRgb = clamp(finalRgb, 0.0, 1.0);

  fragColor = vec4(finalRgb, 1.0);
}
