#version 440
// The grain of Highland Mist (cahier des charges § 5.2, docs/design-system.md section 4): one 140 px tile of fractal noise
// (textures/mist-grain.png, ui/tools/gen-mist-grain.py), repeated in WINDOW coordinates (gl_FragCoord, the fragment's own
// position in the window's frame), so it is fixed to the screen and never moves with the content, nor with a surface that
// slides; the grain colour at the strength the tokens give, times the tile's value, inside the surface's
// rounded shape. One texture sample per pixel, no offscreen layer.
// Build: scripts/dev/build-shaders.sh (qsb) -> grain.frag.qsb. docs/specs/ui.md "Highland Mist".

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 grainColor;     // mist.grainLight / mist.grainDark (premultiplied by Qt)
    float strength;      // mist.grainStrengthLight / Dark: the mean alpha of the grain
    vec2 itemSize;       // the surface, in item pixels
    float dpr;           // device pixels per logical pixel (gl_FragCoord counts device pixels)
    float tile;          // mist.grainTile
    float radius;        // the surface's corner radius
};

layout(binding = 1) uniform sampler2D grain;

// Coverage of the rounded shape at p (item pixels), antialiased over one pixel.
float coverage(vec2 p)
{
    vec2 h = itemSize * 0.5;
    float r = min(radius, min(h.x, h.y));
    vec2 q = abs(p - h) - (h - vec2(r));
    float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
    return clamp(0.5 - d, 0.0, 1.0);
}

void main()
{
    vec2 p = qt_TexCoord0 * itemSize;
    float n = texture(grain, fract(gl_FragCoord.xy / (max(dpr, 1.0) * tile))).r;
    // The tile's values spread over 0..1 with a mean near one half: twice the strength gives that mean alpha.
    fragColor = grainColor * (2.0 * strength * n * coverage(p) * qt_Opacity);
}
