shader_type canvas_item;

// Second texture to crossfade INTO (the "from" texture is the sprite's own TEXTURE).
uniform sampler2D texture_to;
// 0.0 = showing the sprite's own texture, 1.0 = fully showing texture_to.
uniform float blend_weight : hint_range(0.0, 1.0) = 0.0;

void fragment() {
	vec4 c_from = texture(TEXTURE, UV);
	vec4 c_to = texture(texture_to, UV);
	// Linear mix of both color and alpha — avoids the alpha-compositing shadow
	// doubling that occurs when two overlapping sprites fade simultaneously.
	COLOR = mix(c_from, c_to, blend_weight);
}