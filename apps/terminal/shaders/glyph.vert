#version 440
// The grid's rectangles (apps/terminal/src/gridnode.cpp). `source` is in pixels of the atlas, so a taller atlas changes a uniform and
// no geometry: x below 0 for a plain rectangle, from 4096 on in the picture of the coloured glyphs.
layout(location = 0) in vec4 position;
layout(location = 1) in vec2 source;
layout(location = 2) in vec4 color;
layout(location = 0) out vec2 vSource;
layout(location = 1) out vec4 vColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    vec2 maskSize;
    vec2 colorSize;
    float qt_Opacity;
};

void main()
{
    gl_Position = qt_Matrix * position;
    vSource = source;
    vColor = color;
}
