extends Area2D

## Stationary building placed on the worldmap. Scrolls with the worldmap.
## Two-step damage system with separate hitboxes:
##   Step 1 — Lower zone: 4 hits → explosion. Shows garage_hit1.png overlay.
##   Step 2 — Upper zone: 4 hits → explosion. Shows garage_hit2.png overlay.
## The sprite variant (e.g. "garage1", "garage2") is set via metadata.
## Composed of a shared garage_body.png at the bottom and a variant-specific
## garage_way#.png on top, seamlessly joined.
## A garage_roof.png is placed above the way, bottom edge aligned with the
## way's bottom edge, to give the appearance of a roof covering the way.
## The roof sits directly above the body; its bottom edge aligns exactly with
## the body's top edge (no overlap). When the body's bottom edge reaches a
## certain screen fraction ("rooftime" from positions.json), the roof slides
## down by its full height. A clip shader (same technique as the tracker) culls
## the part of the roof below the body's top edge, so the roof truly disappears
## at the clip point instead of merely sliding behind the body. After the roof
## finishes sliding (with a short 250ms pause), the tank rises up and becomes
## a hittable enemy (5 hits).

const BODY_TEXTURE := preload("res://sprites/garage/garage_body.png")
const ROOF_TEXTURE := preload("res://sprites/garage/garage_roof.png")

const HITS_PER_ZONE := 4
const HIT_TEXTURE_1 := preload("res://sprites/garage/garage_hit1.png")
const HIT_TEXTURE_2 := preload("res://sprites/garage/garage_hit2.png")
const HIT_FLASH_INTERVAL := 0.06  # seconds per toggle
const HIT_FLASH_TOGGLES := 4  # 4 toggles = 2 full on/off cycles

const DESTROY_TEXTURE := preload("res://sprites/garage/garage_destroy.png")
const DESTROY_FADE_DURATION := 0.5

## All known way variants are preloaded once at script load.  The variant
## (garage1..garage5) is decided at spawn time from metadata, but the full
## set is fixed at compile time, so a runtime load() in _ready() would stall
## the main thread exactly when a garage enters the worldmap.
static var _way_textures: Dictionary = {
	"1": preload("res://sprites/garage/garage_way1.png"),
	"2": preload("res://sprites/garage/garage_way2.png"),
	"3": preload("res://sprites/garage/garage_way3.png"),
	"4": preload("res://sprites/garage/garage_way4.png"),
	"5": preload("res://sprites/garage/garage_way5.png"),
}

const CLIP_SHADER := preload("res://shaders/tracker_clip.gdshader")
const TANK_SCENE := preload("res://scenes/tank.tscn")
const ROOF_SLIDE_DURATION := 1.0
const EXPLOSION_2 := preload("res://audio/explosion_2.wav")
const HIT_1 := preload("res://audio/enemy_hit_1.wav")
const ROOF_TO_TANK_DELAY := 0.25  # seconds waiting after the roof slide before the tank rises

# The tank itself lives in tank.gd/tank.tscn (deployed after the roof slide).
# Horizontal offset of the tank relative to the garage's left edge
const TANK_X_OFFSET := 142.0

# Shared static shapes to avoid allocating at runtime
static var _shared_lower_shape: RectangleShape2D = null
static var _shared_upper_shape: RectangleShape2D = null

# Internal z-ordering within the garage group — all at z=0 so they render at the
# same level as the Garage node itself (z_index=3 in garage.tscn). Sibling order
# in the scene tree determines draw order: first added = bottom, last added = top.
# This keeps the entire garage at z=3 globally, below enemies at z=5, while still
# having the correct internal layering (way → tank → roof → body bottom to top).
enum ZOrder { WAY = 0, TANK = 0, ROOF = 0, BODY = 0 }

# Offset of the hit overlays from the top of the garage body (in unscaled px, positive = downward)
const HIT1_OFFSET_FROM_TOP := 219.0
const HIT2_OFFSET_FROM_TOP := -2.0

@onready var sprite: Sprite2D = $Sprite2D

@onready var lower_zone: Area2D = $LowerZone
@onready var lower_hitbox: CollisionShape2D = $LowerZone/LowerHitbox

@onready var upper_zone: Area2D = $UpperZone
@onready var upper_hitbox: CollisionShape2D = $UpperZone/UpperHitbox

var _hit_sprite_1: Sprite2D = null
var _hit_sprite_2: Sprite2D = null

var _destroy_overlay_1: Sprite2D = null
var _destroy_overlay_2: Sprite2D = null

var _way_sprite: Sprite2D = null
var _roof_sprite: Sprite2D = null
var _roof_clip_material: ShaderMaterial = null
var _tank: Area2D = null
var _body_offset_y: float = 0.0  # way sprite height in scaled pixels; body is shifted down by this

# Roof slide state
var _actionpos: float = 1.0  # default: never trigger (1.0 = off screen bottom)
var _roof_initial_y: float = 0.0
var _roof_triggered: bool = false
var _last_roof_offset: float = -INF  # last written move_offset_y; skips redundant shader updates

# Tank deployment state (the tank itself lives in tank.gd)
var _tank_initial_y: float = 0.0
var _tank_triggered: bool = false

# Hit counters
var _lower_hits: int = 0
var _upper_hits: int = 0
var _lower_destroyed: bool = false
var _upper_destroyed: bool = false

# Vulnerability flags
var _lower_vulnerable: bool = false
var _upper_vulnerable: bool = false

# Cached hitbox geometry (invariant after _setup_hitboxes) so
# _update_vulnerability() only does the per-frame global_position math.
var _lower_top_offset: float = 0.0
var _lower_shape_height: float = 0.0
var _upper_top_offset: float = 0.0
var _upper_shape_height: float = 0.0


func _ready() -> void:
	add_to_group("garage")

	var variant: String = get_meta("sprite_variant", "garage1")

	# "garage0" is a decorative-only variant: body sprite, no way, no roof, no tank, no hitboxes.
	if variant == "garage0":
		sprite.texture = BODY_TEXTURE
		sprite.z_index = ZOrder.BODY
		# Disable all collision
		collision_layer = 0
		collision_mask = 0
		lower_zone.set_deferred("monitoring", false)
		lower_zone.set_deferred("monitorable", false)
		upper_zone.set_deferred("monitoring", false)
		upper_zone.set_deferred("monitorable", false)
		_body_offset_y = 0.0
		return

	var way_num := variant.trim_prefix("garage")

	# Read rooftime from metadata (set from positions.json)
	_actionpos = get_meta("actionpos", 1.0)

	# Set body texture (shared across all variants)
	sprite.texture = BODY_TEXTURE
	sprite.z_index = ZOrder.BODY

	# Add way sprite (variant-specific top part, seamlessly above body)
	var way_tex: Texture2D = _way_textures.get(way_num)
	if way_tex != null:
		_way_sprite = Sprite2D.new()
		_way_sprite.texture = way_tex
		_way_sprite.centered = false
		_way_sprite.scale = sprite.scale
		_way_sprite.position = Vector2.ZERO  # top-left at Garage's position (same as old combined image)
		_way_sprite.z_index = ZOrder.WAY

		# Shift body down by way height so it sits seamlessly below the way
		_body_offset_y = way_tex.get_size().y * sprite.scale.y
		sprite.position.y = _body_offset_y
	else:
		push_warning("Garage: unknown way texture variant '%s'" % variant)

	# Create the tank scene and position it; it joins the tree further down
	# in draw order (way → tank → roof), hiding behind roof and body until
	# it rises.
	_tank_initial_y = _body_offset_y
	_tank = TANK_SCENE.instantiate()
	_tank.position = Vector2(TANK_X_OFFSET, _tank_initial_y)

	# Add roof sprite directly above the way, its bottom edge aligned exactly
	# with the body's top edge (no overlap).
	_roof_sprite = Sprite2D.new()
	_roof_sprite.texture = ROOF_TEXTURE
	_roof_sprite.centered = false
	_roof_sprite.scale = sprite.scale
	_roof_initial_y = _body_offset_y - ROOF_TEXTURE.get_size().y * sprite.scale.y
	_roof_sprite.position.y = _roof_initial_y
	_roof_sprite.z_index = ZOrder.ROOF

	# Apply the tracker-style clip shader so the roof disappears at the body's
	# top edge (the clip point) as it slides down, instead of being hidden by
	# draw order. clip_at_dest hides every pixel whose parent position is below
	# dest_offset_y — the roof's own bottom edge, which is exactly the body's
	# top edge (no overlap).
	_roof_clip_material = ShaderMaterial.new()
	_roof_clip_material.shader = CLIP_SHADER
	_roof_clip_material.set_shader_parameter("sprite_size", ROOF_TEXTURE.get_size() * sprite.scale)
	_roof_clip_material.set_shader_parameter("move_offset_y", 0.0)
	_roof_clip_material.set_shader_parameter("clip_enabled", false)
	_roof_clip_material.set_shader_parameter("clip_at_dest", true)
	_roof_clip_material.set_shader_parameter("dest_offset_y", ROOF_TEXTURE.get_size().y * sprite.scale.y)
	_roof_sprite.material = _roof_clip_material

	# Add all sprites as children of the Garage node in draw order (bottom to top):
	# way → tank → roof → body. With all z_index=0, scene tree order determines rendering.
	if _way_sprite != null:
		add_child(_way_sprite)
	add_child(_tank)
	add_child(_roof_sprite)
	# Move body (Sprite2D) to be the last child so it renders on top
	move_child(sprite, get_child_count() - 1)

	_setup_hitboxes()
	# Cache the invariant hitbox geometry so _update_vulnerability() avoids
	# re-reading hitbox positions / shape sizes every frame.
	_lower_top_offset = lower_hitbox.position.y - lower_hitbox.shape.size.y * 0.5
	_lower_shape_height = lower_hitbox.shape.size.y
	_upper_top_offset = upper_hitbox.position.y - upper_hitbox.shape.size.y * 0.5
	_upper_shape_height = upper_hitbox.shape.size.y
	_add_hit_sprites()
	_add_destroy_overlays()

	lower_zone.area_entered.connect(_on_lower_zone_hit)
	upper_zone.area_entered.connect(_on_upper_zone_hit)

	# Both zones monitor from the start; each becomes hittable once its own
	# visibility-based vulnerability flag is set in _update_vulnerability().


func _add_destroy_overlays() -> void:
	# Destroy overlay for lower zone — hit1 flash position, shifted 10px down (matching the explosion offset)
	_destroy_overlay_1 = Sprite2D.new()
	_destroy_overlay_1.texture = DESTROY_TEXTURE
	_destroy_overlay_1.centered = false
	_destroy_overlay_1.scale = sprite.scale
	_destroy_overlay_1.modulate.a = 0.0
	_destroy_overlay_1.z_index = 0
	_destroy_overlay_1.position.y = _body_offset_y + (HIT1_OFFSET_FROM_TOP + 10.0) * sprite.scale.y
	sprite.add_sibling(_destroy_overlay_1)

	# Destroy overlay for upper zone — same position as the hit2 flash overlay
	_destroy_overlay_2 = Sprite2D.new()
	_destroy_overlay_2.texture = DESTROY_TEXTURE
	_destroy_overlay_2.centered = false
	_destroy_overlay_2.scale = sprite.scale
	_destroy_overlay_2.modulate.a = 0.0
	_destroy_overlay_2.z_index = 0
	_destroy_overlay_2.position.y = _body_offset_y + HIT2_OFFSET_FROM_TOP * sprite.scale.y
	sprite.add_sibling(_destroy_overlay_2)


func _setup_hitboxes() -> void:
	# Hitboxes are derived from the hit overlay rectangles:
	#   hit1 = 290 x 250
	#   hit2 = 290 x 220
	# They are centered on the hit overlays (which are left-aligned at x=0
	# with `centered = false`), so the hitbox top-left corners match the
	# overlay top edges and the hitboxes are horizontally centered.
	var hit1_size := Vector2(290.0, 250.0) * sprite.scale
	var hit2_size := Vector2(290.0, 220.0) * sprite.scale

	if _shared_lower_shape == null:
		_shared_lower_shape = RectangleShape2D.new()
		_shared_upper_shape = RectangleShape2D.new()
	lower_hitbox.shape = _shared_lower_shape
	lower_hitbox.shape.size = hit1_size
	# Center on the hit1 overlay: overlay left edge is at garage x=0, so
	# its center x = HIT_TEXTURE_1 width * 0.5 = 240. The hit1 overlay top
	# edge is HIT1_OFFSET_FROM_TOP below the body top.
	lower_hitbox.position = Vector2(
		HIT_TEXTURE_1.get_size().x * sprite.scale.x * 0.5,
		_body_offset_y + (HIT1_OFFSET_FROM_TOP + hit1_size.y * 0.5) * sprite.scale.y
	)

	upper_hitbox.shape = _shared_upper_shape
	upper_hitbox.shape.size = hit2_size
	# Center on the hit2 overlay: overlay left edge is at garage x=0, so
	# its center x = HIT_TEXTURE_2 width * 0.5 = 240. The hit2 overlay top
	# edge is HIT2_OFFSET_FROM_TOP above/below the body top (negative = up).
	upper_hitbox.position = Vector2(
		HIT_TEXTURE_2.get_size().x * sprite.scale.x * 0.5,
		_body_offset_y + (HIT2_OFFSET_FROM_TOP + hit2_size.y * 0.5) * sprite.scale.y
	)


func _add_hit_sprites() -> void:
	_hit_sprite_1 = Sprite2D.new()
	_hit_sprite_1.texture = HIT_TEXTURE_1
	_hit_sprite_1.centered = false
	_hit_sprite_1.scale = sprite.scale
	_hit_sprite_1.visible = false
	_hit_sprite_1.z_index = 0
	# Top-left at 219px below the body's top edge
	_hit_sprite_1.position.y = _body_offset_y + HIT1_OFFSET_FROM_TOP * sprite.scale.y
	sprite.add_sibling(_hit_sprite_1)

	_hit_sprite_2 = Sprite2D.new()
	_hit_sprite_2.texture = HIT_TEXTURE_2
	_hit_sprite_2.centered = false
	_hit_sprite_2.scale = sprite.scale
	_hit_sprite_2.visible = false
	_hit_sprite_2.z_index = 0
	# Top-left at 2px above the body's top edge (extends up into the way)
	_hit_sprite_2.position.y = _body_offset_y + HIT2_OFFSET_FROM_TOP * sprite.scale.y
	sprite.add_sibling(_hit_sprite_2)


func _process(delta: float) -> void:
	var screen_size := ScreenBounds.size
	if position.y > screen_size.y + 200 or position.y < -200:
		if not has_meta("worldmap_garage"):
			queue_free()

	# "garage0" is decorative only — no roof, tank, hitboxes, or vulnerability updates
	if get_meta("sprite_variant", "garage1") == "garage0":
		return

	# Roof slide: when the body's bottom edge reaches rooftime fraction of the screen
	if not _roof_triggered and _roof_sprite != null:
		var body_bottom_edge: float = global_position.y + _body_offset_y + sprite.texture.get_size().y * sprite.scale.y
		var trigger_y: float = _actionpos * screen_size.y
		if body_bottom_edge >= trigger_y:
			_roof_triggered = true
			# Animate roof sliding down by its full height. The clip shader culls
			# the part below the body's top edge so it disappears at the clip point.
			var roof_tween := create_tween()
			roof_tween.tween_property(_roof_sprite, "position:y", _roof_initial_y + ROOF_TEXTURE.get_size().y, ROOF_SLIDE_DURATION)
			# After roof finishes, start the tank rising
			roof_tween.finished.connect(_on_roof_slide_finished)

	# Sync the roof clip offset with the sliding roof sprite so the portion
	# below the body's top edge is culled (disappears at the clip point).
	if _roof_sprite != null and _roof_clip_material != null:
		var new_offset := _roof_sprite.position.y - _roof_initial_y
		if new_offset != _last_roof_offset:
			_last_roof_offset = new_offset
			_roof_clip_material.set_shader_parameter("move_offset_y", new_offset)

	# Update vulnerability for both zones
	_update_vulnerability()


func _on_roof_slide_finished() -> void:
	if _tank_triggered or _tank == null:
		return
	_tank_triggered = true

	# Small pause after the roof finishes sliding before the tank starts
	# rising. A bound tween chain (interval + callback) instead of an await —
	# the tween dies with the garage, so no is_instance_valid guard is needed.
	var deploy_tween := create_tween()
	deploy_tween.tween_interval(ROOF_TO_TANK_DELAY)
	deploy_tween.tween_callback(_deploy_tank)


func _deploy_tank() -> void:
	# Short garage way (garage1) uses 6px stop offset, otherwise 20px
	var variant: String = get_meta("sprite_variant", "garage1")
	var stop_offset := 20.0
	if variant == "garage1":
		stop_offset = 6.0

	# Tank rises until its top edge is stop_offset px below the top of the
	# garage way; tank.gd owns the rise, hitbox and firing from here on.
	_tank.deploy(stop_offset, sprite.scale, get_parent())




func _update_vulnerability() -> void:
	# Once both zones are vulnerable, nothing more to compute — skip entirely.
	if _lower_vulnerable and _upper_vulnerable:
		return

	var screen_size := ScreenBounds.size

	# Each zone becomes vulnerable once a third of its hitbox is on screen
	if not _lower_vulnerable and EnemyBase.visible_height_ratio(
			global_position.y + _lower_top_offset, _lower_shape_height, screen_size.y
	) >= EnemyBase.VISIBILITY_VULNERABLE_RATIO:
		_lower_vulnerable = true

	if not _upper_vulnerable and EnemyBase.visible_height_ratio(
			global_position.y + _upper_top_offset, _upper_shape_height, screen_size.y
	) >= EnemyBase.VISIBILITY_VULNERABLE_RATIO:
		_upper_vulnerable = true


func _on_lower_zone_hit(area: Area2D) -> void:
	_apply_zone_hit(area, 1)


func _on_upper_zone_hit(area: Area2D) -> void:
	_apply_zone_hit(area, 2)


## Shared two-zone damage pipeline: bullet group guard, pre-vulnerability
## pass-through, flat 1 count per hit, zone hit-flash overlay, and the
## per-zone destroy sequence. zone is 1 (lower) or 2 (upper).
func _apply_zone_hit(area: Area2D, zone: int) -> void:
	if not area.is_in_group("bullet"):
		return

	var zone_destroyed := _lower_destroyed if zone == 1 else _upper_destroyed
	var zone_vulnerable := _lower_vulnerable if zone == 1 else _upper_vulnerable
	if zone_destroyed:
		return
	if not zone_vulnerable:
		ObjectPool.release_player_bullet(area)
		return

	ObjectPool.release_player_bullet(area)

	# Double hit flash: 2 full on/off cycles
	var hit_sprite := _hit_sprite_1 if zone == 1 else _hit_sprite_2
	HitFlashHelper.flash_visible(hit_sprite, HIT_FLASH_TOGGLES, HIT_FLASH_INTERVAL)
	Sfx.play(HIT_1)

	var hits := _lower_hits if zone == 1 else _upper_hits
	hits += 1
	if zone == 1:
		_lower_hits = hits
	else:
		_upper_hits = hits

	if hits >= HITS_PER_ZONE:
		var zone_area: Area2D = lower_zone if zone == 1 else upper_zone
		if zone == 1:
			_lower_destroyed = true
		else:
			_upper_destroyed = true
		zone_area.set_deferred("monitoring", false)
		zone_area.set_deferred("monitorable", false)
		_spawn_explosion_at_zone("lower" if zone == 1 else "upper")
		_fade_in_destroy_overlay(zone)
		# The other zone stays active independently — both zones are hittable equally.
		_check_destroyed()


func _fade_in_destroy_overlay(index: int) -> void:
	var overlay: Sprite2D = _destroy_overlay_1 if index == 1 else _destroy_overlay_2
	if overlay == null:
		return
	overlay.modulate.a = 0.0
	var tween := create_tween()
	tween.tween_property(overlay, "modulate:a", 1.0, DESTROY_FADE_DURATION)


func _spawn_explosion_at_zone(zone: String) -> void:
	# Center the explosion on the hit flash sprite position, then offset vertically
	var body_size := sprite.texture.get_size() * sprite.scale
	var local_pos := Vector2(body_size.x * 0.5, 0.0)

	if zone == "lower":
		local_pos.y = _body_offset_y + (HIT1_OFFSET_FROM_TOP + HIT_TEXTURE_1.get_size().y * 0.5 + 10.0) * sprite.scale.y
	else:
		local_pos.y = _body_offset_y + (HIT2_OFFSET_FROM_TOP + HIT_TEXTURE_2.get_size().y * 0.5 - 10.0) * sprite.scale.y

	Sfx.play(EXPLOSION_2)
	ObjectPool.spawn_explosion(self, local_pos, 1.0)


func _check_destroyed() -> void:
	if not is_destroyed():
		return

	var worldmap := get_parent()
	if worldmap != null and worldmap.has_method("mark_garage_slot_killed"):
		worldmap.mark_garage_slot_killed(get_meta("slot_key", ""))

	set_deferred("monitorable", false)
	set_deferred("monitoring", false)


func is_destroyed() -> bool:
	return _lower_destroyed and _upper_destroyed