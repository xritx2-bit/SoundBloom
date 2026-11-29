#version 460 core
#include <flutter/runtime_effect.glsl>

uniform vec2 uResolution;
uniform float uTime;
uniform vec4 uColorA;
uniform vec4 uColorB;
uniform vec4 uColorC;
uniform float uIntensity;
uniform float uEdgeThickness;
uniform float uBassEnergy;
uniform float uBeatPulse;
uniform float uCornerOnly;

out vec4 fragColor;

void main() {
  vec2 uv = FlutterFragCoord().xy / max(uResolution, vec2(1.0));
  vec2 centered = uv - 0.5;

  float wave1 = 0.5 + 0.5 * sin(uv.x * 3.2 + uTime * 0.65 + sin(uv.y * 2.4 - uTime * 0.4));
  float wave2 = 0.5 + 0.5 * cos(uv.y * 2.8 - uTime * 0.55 + cos(uv.x * 2.1 + uTime * 0.35));

  vec3 col = mix(uColorA.rgb, uColorB.rgb, wave1);
  col = mix(col, uColorC.rgb, wave2 * 0.55);

  float edgeDist = min(min(uv.x, 1.0 - uv.x), min(uv.y, 1.0 - uv.y));
  float edgeMask = 1.0 - smoothstep(0.0, max(0.04, uEdgeThickness), edgeDist);

  float cornerDist = length(abs(centered) - vec2(0.5));
  float cornerMask = 1.0 - smoothstep(0.0, 0.55, cornerDist);

  float mask = mix(max(edgeMask, cornerMask * 0.65), cornerMask, clamp(uCornerOnly, 0.0, 1.0));
  float energyGain = 1.0 + clamp(uBassEnergy * 0.45 + uBeatPulse * 0.25, 0.0, 0.75);
  float alpha = clamp(mask * uIntensity * energyGain, 0.0, 0.85);

  fragColor = vec4(col * alpha, alpha);
}
