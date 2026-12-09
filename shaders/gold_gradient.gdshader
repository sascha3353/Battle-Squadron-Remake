shader_type canvas_item;

uniform sampler2D gradient : source_color;
uniform float gradient_offset : hint_range(-1.0, 1.0) = 0.0;
uniform float gradient_scale : hint_range(0.0, 2.0) = 1.0;

void fragment() {
    vec4 tex = texture(TEXTURE, UV);
    // Remap UV.y so text that only occupies part of the viewport
    // still cycles through the full gradient range.
    float uv_y = clamp(UV.y * gradient_scale + gradient_offset, 0.0, 1.0);
    vec4 grad = texture(gradient, vec2(uv_y, 0.5));

    // white pixels (the fill) get recolored with the gradient,
    // black pixels (the outline) are left alone
    vec3 final_color = mix(vec3(0.0), grad.rgb, tex.r);

    COLOR = vec4(final_color, tex.a);
}
