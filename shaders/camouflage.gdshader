shader_type canvas_item;

uniform sampler2D SCREEN_TEXTURE : hint_screen_texture, filter_linear_mipmap;

uniform float distortion_strength : hint_range(0.0, 0.05) = 0.025; // (mine: 0.0015)
uniform float visibility : hint_range(0.0, 1.0) = 0.0;   // how much true sprite color leaks through
uniform float rim_strength : hint_range(0.0, 2.0) = 2.0;   // faint edge highlight (best: 0.5)
uniform float shimmer_speed : hint_range(0.0, 5.0) = 2.5;

void fragment() {
	vec4 sprite_color = texture(TEXTURE, UV);

	// gentle wobble so the refraction isn't static — reads as "heat shimmer" cloaking
	vec2 distort = vec2(
		sin(UV.y * 18.0 + TIME * shimmer_speed),
		cos(UV.x * 18.0 + TIME * shimmer_speed)
	) * distortion_strength;

	vec4 background = texture(SCREEN_TEXTURE, SCREEN_UV + distort);

	// faint rim near the edges of the sprite's alpha, to hint at the silhouette
	float edge = smoothstep(0.0, 0.15, sprite_color.a) * (1.0 - smoothstep(0.55, 1.0, sprite_color.a));

	vec3 final_color = mix(background.rgb, sprite_color.rgb, visibility);
	final_color += edge * rim_strength;

	COLOR = vec4(final_color, sprite_color.a);
}
