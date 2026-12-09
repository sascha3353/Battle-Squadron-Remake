shader_type canvas_item;

uniform vec2 sprite_size = vec2(238.0, 224.0);
uniform float move_offset_x = 0.0;
uniform float move_offset_y = 0.0;
uniform bool clip_enabled = true;
uniform bool clip_at_dest = false;
uniform float dest_offset_x = 0.0;
uniform float dest_offset_y = 0.0;

// The vertex COLOR carries the full modulate chain (modulate * self_modulate
// * inherited). Captured here so the fragment stage can re-apply it after
// rebuilding COLOR — without this, hit-flash tints (modulate) are discarded.
varying vec4 v_modulate;

void vertex() {
	v_modulate = COLOR;
}

void fragment() {
	vec4 col = texture(TEXTURE, UV) * v_modulate;
	if (col.a > 0.001) {
		// Pixel position relative to the sprite's ORIGINAL footprint (the
		// spawn window), including the current move offset on both axes.
		vec2 parent_pos = UV * sprite_size + vec2(move_offset_x, move_offset_y);
		bool inside_start = parent_pos.x >= 0.0
			&& parent_pos.x <= sprite_size.x
			&& parent_pos.y >= 0.0
			&& parent_pos.y <= sprite_size.y;
		// Destination footprint (where the tracker ends up), offset on both axes.
		bool inside_dest = parent_pos.x >= dest_offset_x
			&& parent_pos.x <= dest_offset_x + sprite_size.x
			&& parent_pos.y >= dest_offset_y
			&& parent_pos.y <= dest_offset_y + sprite_size.y;
		if ((clip_enabled && inside_start) || (clip_at_dest && inside_dest)) {
			col.a = 0.0;
		}
	}
	COLOR = col;
}
