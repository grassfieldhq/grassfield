#version 440
// The In Progress capsule on its way from the menu bar (DropMist, ADR-0126): the tint of Highland Mist in one shape, the capsule, its
// foot under the bar, the neck between them and a second small drop beside it, melted together.
// Build: scripts/dev/build-shaders.sh (qsb) -> drop.frag.qsb. docs/specs/ui.md "Drop".

layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;

layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 color;       // the tint (premultiplied by Qt)
    vec4 edge;        // its matt edge (premultiplied by Qt)
    vec2 boxSize;     // the effect item's size
    vec4 body;        // the capsule: x, y, width, height
    vec4 side;        // the small drop beside it, no width: none
    vec3 foot;        // the drop's foot under the bar: x, y, radius
    vec4 neckA;       // a neck's two ends
    vec3 neckARadii;  // its radius at each, and how much thinner in its middle
    vec4 neckB;
    vec3 neckBRadii;
    vec4 neckC;
    vec3 neckCRadii;
    float bodyRadius;
    float sideRadius;
    float melt;       // how far two parts reach to melt into each other
    float ceiling;    // the bar's lower edge: nothing is drawn above
    float hairline;   // the edge's width
};

float roundedBox(vec2 p, vec4 r, float radius)
{
    vec2 q = abs(p - (r.xy + 0.5 * r.zw)) - 0.5 * r.zw + radius;
    return length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - radius;
}

float neck(vec2 p, vec4 ends, vec3 radii)
{
    vec2 a = p - ends.xy;
    vec2 way = ends.zw - ends.xy;
    float h = clamp(dot(a, way) / max(dot(way, way), 0.01), 0.0, 1.0);
    return length(a - way * h) - max(0.0, mix(radii.x, radii.y, h) - radii.z * 4.0 * h * (1.0 - h));
}

float melted(float a, float b)
{
    float h = max(melt - abs(a - b), 0.0) / max(melt, 0.01);
    return min(a, b) - h * h * melt * 0.25;
}

void main()
{
    vec2 p = qt_TexCoord0 * boxSize;
    float d = roundedBox(p, body, bodyRadius);
    if (side.z > 0.0)
        d = melted(d, roundedBox(p, side, sideRadius));
    if (foot.z > 0.0)
        d = melted(d, length(p - foot.xy) - foot.z);
    // The two ends of a neck that has let go do not melt into each other: a bead would show between them at once.
    float necks = 1e6;
    if (neckARadii.x > 0.0)
        necks = min(necks, neck(p, neckA, neckARadii));
    if (neckBRadii.x > 0.0)
        necks = min(necks, neck(p, neckB, neckBRadii));
    if (neckCRadii.x > 0.0)
        necks = min(necks, neck(p, neckC, neckCRadii));
    if (necks < 1e6)
        d = melted(d, necks);
    float pixel = max(fwidth(p.y), 1e-4);
    float inside = clamp(0.5 - d / pixel, 0.0, 1.0) * clamp(0.5 + (p.y - ceiling) / pixel, 0.0, 1.0);
    float rim = clamp(0.5 + (d + hairline) / pixel, 0.0, 1.0);
    fragColor = (color * (1.0 - edge.a * rim) + edge * rim) * (inside * qt_Opacity);
}
