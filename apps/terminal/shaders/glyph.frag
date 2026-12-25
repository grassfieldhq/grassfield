#version 440
// See glyph.vert. Both pictures are read whatever the rectangle (a texture may not be read in a branch without its derivatives);
// the ink is premultiplied, and so are the coloured glyphs.
layout(location = 0) in vec2 vSource;
layout(location = 1) in vec4 vColor;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    vec2 maskSize;
    vec2 colorSize;
    float qt_Opacity;
};
layout(binding = 1) uniform sampler2D masks;
layout(binding = 2) uniform sampler2D colors;

void main()
{
    float mask = texture(masks, vSource / maskSize).r;
    vec4 color = texture(colors, (vSource - vec2(4096.0, 0.0)) / colorSize);
    vec4 texel = vSource.x < 0.0 ? vec4(1.0) : vSource.x < 4096.0 ? vec4(mask) : color;
    fragColor = texel * vColor * qt_Opacity;
}
