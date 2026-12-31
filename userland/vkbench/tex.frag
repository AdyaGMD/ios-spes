#version 450
layout(location = 0) in vec2 uv;
layout(set = 0, binding = 0) uniform sampler2D t;
layout(location = 0) out vec4 c;
void main() { c = texture(t, uv); }
