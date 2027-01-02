#version 440
// The Grassfield hills, put together and moved (ADR-0129; GrassfieldHills.qml, docs/specs/desktop.md "The hills"). The layers of hills/
// were rendered once (branding/wallpapers): land, sky, clouds, mist, and the distance of every pixel. Three things move, each by that
// distance: the clouds slide, the mist flows between the hills, the near grass bends. Kept to texture reads: no ray is traced here.
// At time 0 it is the still picture. Build: scripts/dev/build-shaders.sh (qsb) -> hills.frag.qsb.

layout(location = 0) in vec2 qt_TexCoord0;       // the picture, from its top left corner
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;          // seconds
    float wind;          // laps of the clouds a second
    float shadows;       // 1 where the clouds' shadows cross the hills (the day)
    vec4 fog;            // density, top, relief, lid
    vec2 dark;           // what the dark appearance leaves of the light, of the colour
};

layout(binding = 1) uniform sampler2D land;
layout(binding = 2) uniform sampler2D sky;
layout(binding = 3) uniform sampler2D clouds;
layout(binding = 4) uniform sampler2D mist;
layout(binding = 5) uniform sampler2D depth;
// (Never `noise`: GLSL has functions of that name, so qsb writes `_noise`, which Qt does not find: the texture is never bound.)
layout(binding = 6) uniform sampler2D grain;

const float FOCAL = 1.728, HORIZON = 0.70, ASPECT = 16.0 / 9.0, LAP = 1.23;          // plates.py

// The layers are kept as the screen shows them, and mixed as the light there was before the film (film and unfilm in develop.py):
// a fifth of bright mist over dark trees is a lot of light.
vec3 light(vec3 c) {
    vec3 y = pow(c, vec3(2.2)), q = 2.51 - 2.43 * y, r = 0.03 - 0.59 * y;
    return (sqrt(r * r + 0.56 * q * y) - r) / (2.0 * q);
}
vec3 film(vec3 x) {
    return x * (2.51 * x + 0.03) / (x * (2.43 * x + 0.59) + 0.14);
}
float value(vec2 p) {
    vec2 i = floor(p), f = p - i;
    return texture(grain, fract((i + f * f * (3.0 - 2.0 * f) + 0.5) / 256.0)).r;
}
float fbm(vec2 p, int octaves, float seed) {
    float sum = 0.0, amp = 1.0, total = 0.0, f = 1.0;
    for (int k = 0; k < 5; k++) {
        if (k >= octaves)
            break;
        sum += amp * value(p * f + vec2(17.3, 9.1) * float(k) + vec2(37.1, 17.7) * seed);
        total += amp;
        amp *= 0.5;
        f *= 2.03;
    }
    return sum / total;
}
vec4 cloudsAt(vec2 p) {
    vec2 at = vec2((p.x - 0.5) / LAP + 0.61 - time * wind, p.y / HORIZON);      // the band repeats: its edges meet
    at += (vec2(fbm(at * vec2(34.0, 15.0) + time * 0.012, 2, 2.0), fbm(at * vec2(34.0, 15.0) - time * 0.010, 2, 5.0)) - 0.5) * vec2(0.0016, 0.0034);
    if (at.y >= 1.0)
        return vec4(0.0);
    vec4 c = texture(clouds, vec2(fract(at.x), at.y));
    return vec4(c.rgb / max(c.a, 0.004), c.a);                                  // Qt hands its pictures over premultiplied
}
float far(vec2 p) {
    vec3 c = floor(texture(depth, p).rgb * 255.0 + 0.5);          // read without a filter: two bytes of one number do not mix
    return exp2((c.r * 256.0 + c.g) / 65535.0 * 14.0);
}

void main() {
    vec2 uv = qt_TexCoord0;
    vec3 c = light(texture(sky, uv).rgb);
    vec4 above = cloudsAt(uv);
    c = mix(c, light(above.rgb), above.a);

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
        l.rgb /= max(l.a, 0.004);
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
        c = mix(c, mix(light(l.rgb), light(texture(mist, q).rgb), thick), l.a);
    }

    // The dark appearance: the same hour, less of its light on the film.
    c = film(c * dark.x);
    c = mix(vec3(dot(c, vec3(0.2126, 0.7152, 0.0722))), c, dark.y);
    c = pow(max(c, 0.0), vec3(1.0 / 2.2));
    c += (fract(sin(dot(gl_FragCoord.xy, vec2(12.9898, 78.233)) + time) * 43758.5453) - 0.5) * 0.012;
    fragColor = vec4(c, 1.0) * qt_Opacity;
}
