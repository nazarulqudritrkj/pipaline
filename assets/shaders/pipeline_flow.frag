#version 460 core

#include <flutter/runtime_effect.glsl>

uniform vec2 uResolution;
uniform float uTime;
uniform float uFlowSpeed;     // Signed speed (+ forward, - reversed, 0 stopped)
uniform float uAlarmIntensity; // 0.0 normal .. 1.0 alarm
uniform vec4 uBaseColor;
uniform vec4 uPulseColor;

out vec4 fragColor;

void main() {
    vec2 uv = FlutterFragCoord().xy / max(uResolution, vec2(1.0));
    float dir = uFlowSpeed >= 0.0 ? 1.0 : -1.0;
    float speed = abs(uFlowSpeed);

    // Directional travelling wave packets along u-axis
    float phase = fract(uv.x * 14.0 - uTime * speed * dir);
    float packet = smoothstep(0.0, 0.18, phase) * (1.0 - smoothstep(0.22, 0.55, phase));

    // Subtle core glow across pipe cross-section
    float core = 1.0 - abs(uv.y - 0.5) * 1.4;
    core = clamp(core, 0.25, 1.0);

    vec3 color = mix(uBaseColor.rgb, uPulseColor.rgb, packet * (speed > 0.01 ? 0.9 : 0.0));
    vec3 alarmTint = vec3(1.0, 0.25, 0.22);
    float alarmPulse = 0.5 + 0.5 * sin(uTime * 8.0);
    color = mix(color, alarmTint, uAlarmIntensity * alarmPulse * 0.65);

    fragColor = vec4(color * core, uBaseColor.a);
}
