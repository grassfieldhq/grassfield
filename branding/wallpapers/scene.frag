#version 300 es
// The Grassfield hills, put together and moved (plates.py writes the layers). Three things move, each by the distance the render
// measured: the clouds slide, the mist flows between the hills, the near grass bends. Kept to texture reads: no ray is traced here.
precision highp float;
in vec2 uv;                       // the picture, from its top left corner
out vec4 colour;
uniform sampler2D land, sky, clouds, mist, depth, noise;
uniform float time, wind, shadows, opacity;
uniform vec4 fog;                 // density, top, relief, lid
uniform vec2 dark;                // what is left of the light, of the colour
const float FOCAL = 1.728, HORIZON = 0.70, ASPECT = 16.0 / 9.0, SPAN = 1.5, LAP = 320.0;

float value(vec2 p) {
    vec2 i = floor(p), f = p - i;
    return texture(noise, (i + f * f * (3.0 - 2.0 * f) + 0.5) / 256.0).r;
}
float fbm(vec2 p, int octaves, float seed) {
    float sum = 0.0, amp = 1.0, total = 0.0, f = 1.0;
    for (int k = 0; k < octaves; k++) {
        sum += amp * value(p * f + vec2(17.3, 9.1) * float(k) + vec2(37.1, 17.7) * seed);
        total += amp;
        amp *= 0.5;
        f *= 2.03;
    }
    return sum / total;
}
vec4 cloudsAt(vec2 p, float shift) {
    vec2 at = vec2((p.x - 0.5) / SPAN + 0.5 - shift, p.y / HORIZON);
    at += (vec2(fbm(at * vec2(34.0, 15.0) + time * 0.012, 2, 2.0), fbm(at * vec2(34.0, 15.0) - time * 0.010, 2, 5.0)) - 0.5) * vec2(0.0016, 0.0034);
    return at.y < 1.0 ? texture(clouds, at) : vec4(0.0);
}
float far(vec2 p) {
    vec3 c = texelFetch(depth, ivec2(clamp(p, 0.0, 0.9999) * vec2(textureSize(depth, 0))), 0).rgb * 255.0;
    return exp2((c.r * 256.0 + c.g) / 65535.0 * 14.0);
}

void main() {
    // The sky: two laps of the same clouds, the one fading into the other, so that they never run out.
    vec3 c = texture(sky, uv).rgb;
    float lap = mod(time, LAP), shift = (lap - LAP * 0.5) * wind, next = smoothstep(LAP - 45.0, LAP, lap);
    vec4 a = cloudsAt(uv, shift), b = next > 0.0 ? cloudsAt(uv, shift - LAP * wind) : vec4(0.0);
    c = mix(mix(c, a.rgb, a.a * (1.0 - next)), b.rgb, b.a * next);

    // The near grass: gusts cross the field, each blade trembles in them.
    float d = far(uv);
    vec2 g = vec2((uv.x - 0.5) * ASPECT / FOCAL * d, d);
    float bend = 0.0;
    if (d < 90.0) {
        float gust = fbm(vec2(g.x * 0.16 - time * 0.42, g.y * 0.10), 3, 13.0);
        float blade = value(vec2(g.x * 3.4 - time * 1.5, g.y * 1.7)) - 0.5 + 0.6 * (value(vec2(g.x * 9.0 - time * 2.6, g.y * 4.0 + 7.0)) - 0.5);
        bend = blade * smoothstep(0.34, 0.66, gust) * min(0.0042, 0.021 / d);
    }
    vec2 q = uv + vec2(bend, abs(bend) * 0.25);
    vec4 l = texture(land, q);
    if (l.a > 0.0) {
        d = far(q);
        vec2 ray = vec2((q.x - 0.5) * ASPECT, HORIZON - q.y) / FOCAL;
        vec3 at = vec3(ray.x * d, d, ray.y * d);
        if (shadows > 0.0 && d > 60.0) {
            vec2 s = vec2(at.x - 9.0 * time, at.y);
            float n = 0.62 * fbm(s / vec2(1500.0, 2100.0), 4, 23.0) + 0.38 * fbm(s / vec2(520.0, 760.0) + vec2(5.0, 0.0), 4, 29.0);
            l.rgb *= mix(1.0, texture(depth, q).b, smoothstep(0.50, 0.60, n) * smoothstep(60.0, 260.0, d));
        }
        float drift = time * 2.2;
        float billow = 0.62 * fbm(vec2(at.x - drift, at.y) / vec2(560.0, 900.0), 5, 3.0) + 0.38 * fbm(vec2(at.x - drift * 1.4, at.y) / vec2(150.0, 260.0), 4, 7.0);
        float top = fog.y + fog.z * (billow - 0.5) * 2.0;
        float under = log(1.0 + exp(clamp(-(at.z - top) / fog.w, -30.0, 30.0))) * fog.w;
        float through = d * clamp(under / (max(-at.z, 1.0) + under + 30.0), 0.0, 1.0);
        float wisps = 0.30 + 1.4 * fbm(vec2((at.x - drift * 1.7) / 210.0, at.y / 340.0 + at.z / 60.0), 5, 11.0);
        float thick = (1.0 - exp(-through * fog.x * wisps)) * smoothstep(120.0, 800.0, d);
        c = mix(c, mix(l.rgb, texture(mist, q).rgb, thick), l.a);
    }

    // The dark appearance: the same hour, less of its light.
    vec3 light = pow(c, vec3(2.2)) * dark.x;
    light = mix(vec3(dot(light, vec3(0.2126, 0.7152, 0.0722))), light, dark.y);
    c = pow(max(light, 0.0), vec3(1.0 / 2.2));
    c += (fract(sin(dot(gl_FragCoord.xy, vec2(12.9898, 78.233)) + time) * 43758.5453) - 0.5) * 0.012;
    colour = vec4(c, 1.0) * opacity;
}
