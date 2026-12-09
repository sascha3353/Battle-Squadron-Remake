extends Node

## Centralized helper for managing hit flash effects on sprites.
## Supports both color-modulation flashing and visibility blinking.
## This is an autoload singleton - access via HitFlashHelper global variable.

# Default flash configuration
const DEFAULT_FLASH_DURATION := 0.06
const DEFAULT_FLASH_FADE_DURATION := 0.0
const DEFAULT_FLASH_MODULATE_COLOR := Color(0.15, 1.0, 0.2)
const DEFAULT_FLASH_SELF_MODULATE_COLOR := Color(1.8, 2.6, 1.2, 1.0)
const DEFAULT_BLINK_DURATION := 0.06

# Active flash instances managed by this helper
var _active_flashes: Dictionary = {}

# Tween handles for the toggle-style flashes (flash_visible / flash_texture),
# keyed by sprite instance id, so a restart kills the previous flash tween.
var _toggle_tweens: Dictionary = {}


## Starts a color-modulation flash effect on a sprite.
## @param sprite: The Sprite2D to flash
## @param duration: How long the flash should last (seconds)
## @param modulate_color: The modulate color to flash to
## @param self_modulate_color: The self_modulate color to flash to
## @param fade_duration: How long the fade transition takes
## @param preserve_alpha: Whether to preserve the sprite's current alpha
## @param flash_count: Number of times to flash (1 = single, 2 = double flash)
## @return: A FlashInstance handle that can be used to stop the flash early
func start_color_flash(
	sprite: Sprite2D,
	duration: float = DEFAULT_FLASH_DURATION,
	modulate_color: Color = DEFAULT_FLASH_MODULATE_COLOR,
	self_modulate_color: Color = DEFAULT_FLASH_SELF_MODULATE_COLOR,
	fade_duration: float = DEFAULT_FLASH_FADE_DURATION,
	preserve_alpha: bool = false,
	flash_count: int = 2
) -> FlashInstance:
	if sprite == null:
		return null
	
	var instance := FlashInstance.new(sprite)
	instance.color_flash_duration = duration
	instance.color_flash_modulate = modulate_color
	instance.color_flash_self_modulate = self_modulate_color
	instance.color_flash_fade_duration = fade_duration
	instance.color_flash_preserve_alpha = preserve_alpha
	instance.color_flash_count = flash_count
	instance.color_flash_current = 0
	instance.helper = self
	
	# Start the flash cycle
	instance.start_color_flash()
	_active_flashes[instance.get_id()] = instance
	return instance


## Starts a visibility blink effect on a sprite (for shader-based visibility).
## @param sprite: The Sprite2D whose material will be controlled
## @param blinks: Number of on/off cycles (total phases = blinks * 2)
## @param blink_duration: Duration of each on/off phase (seconds)
## @param shader_parameter: The shader parameter name to control (default: "visibility")
## @return: A FlashInstance handle
func start_visibility_blink(
	sprite: Sprite2D,
	blinks: int = 4,
	blink_duration: float = DEFAULT_BLINK_DURATION,
	shader_parameter: String = "visibility"
) -> FlashInstance:
	if sprite == null or sprite.material == null:
		return null
	
	var instance := FlashInstance.new(sprite)
	instance.visibility_blink_count = blinks
	instance.visibility_blink_duration = blink_duration
	instance.visibility_shader_param = shader_parameter
	instance.helper = self
	
	# Start the visibility blink cycle
	instance.start_visibility_blink()
	_active_flashes[instance.get_id()] = instance
	return instance


func _process(delta: float) -> void:
	# Early-out when no flashes are active so no per-frame
	# arrays are allocated during normal gameplay.
	if _active_flashes.is_empty():
		return
	
	var to_remove: Array[int] = []
	for id in _active_flashes:
		var instance: FlashInstance = _active_flashes[id]
		if instance.update(delta):
			to_remove.append(id)
	
	for id in to_remove:
		_active_flashes.erase(id)


## Triggers a default double green tint flash on all Sprite2D children of a Node (or the node itself if it's a Sprite2D).
## Automatically detects Sprite2D children and handles preserve_alpha for overlay/front sprites.
func flash(node: Node, flash_count: int = 2) -> void:
	if node == null:
		return
	
	var sprites: Array[Sprite2D] = []
	if node is Sprite2D:
		sprites.append(node)
	else:
		for child in node.get_children():
			if child is Sprite2D:
				sprites.append(child)
				
	for sprite in sprites:
		stop_all_flashes_on(sprite)
		var preserve_alpha := sprite.name.to_lower().contains("front") or sprite.name.to_lower().contains("overlay")
		start_color_flash(
			sprite,
			DEFAULT_FLASH_DURATION,
			DEFAULT_FLASH_MODULATE_COLOR,
			DEFAULT_FLASH_SELF_MODULATE_COLOR,
			DEFAULT_FLASH_FADE_DURATION,
			preserve_alpha,
			flash_count
		)


## Stops a specific flash instance immediately.
## @param instance: The FlashInstance to stop
func stop_flash(instance: FlashInstance) -> void:
	if instance == null:
		return
	instance.stop()
	_active_flashes.erase(instance.get_id())


## Stops all flashes on a specific sprite.
## @param sprite: The Sprite2D to clear flashes for
func stop_all_flashes_on(sprite: Sprite2D) -> void:
	if sprite == null:
		return
	var to_remove: Array = []
	for id in _active_flashes:
		var instance: FlashInstance = _active_flashes[id]
		if instance.sprite == sprite:
			instance.stop()
			to_remove.append(id)
	for id in to_remove:
		_active_flashes.erase(id)


## Standard green flash on ONE specific sprite (unlike flash(), which tints
## every direct Sprite2D child of a node). Kills any flash already running on
## the sprite. Used where the flash must target an individual sprite, e.g. the
## turret's rotating inner part.
func flash_sprite(sprite: Sprite2D, flash_count: int = 2) -> FlashInstance:
	if sprite == null:
		return null
	stop_all_flashes_on(sprite)
	return start_color_flash(
		sprite,
		DEFAULT_FLASH_DURATION,
		DEFAULT_FLASH_MODULATE_COLOR,
		DEFAULT_FLASH_SELF_MODULATE_COLOR,
		DEFAULT_FLASH_FADE_DURATION,
		false,
		flash_count
	)


## Blinks a sprite's visibility N times (one toggle every `interval` seconds),
## ending hidden. Tween-driven — no per-frame state, pauses with the tree.
## Used for hit overlays (garage zones). A restart kills the previous flash.
func flash_visible(overlay: Sprite2D, toggles: int, interval: float) -> void:
	if overlay == null:
		return
	_kill_toggle_tween(overlay)
	overlay.visible = true
	var tween := overlay.create_tween()
	for i in toggles:
		tween.tween_interval(interval)
		tween.tween_callback(func() -> void:
			if is_instance_valid(overlay):
				overlay.visible = not overlay.visible)
	tween.tween_callback(func() -> void:
		if is_instance_valid(overlay):
			overlay.visible = false)
	_track_toggle_tween(overlay, tween)


## Alternates a sprite's texture between hit and normal N times (one toggle
## every `interval` seconds), ending on the normal texture. Tween-driven.
## Used for hit-texture swaps (shed). A restart kills the previous flash.
func flash_texture(sprite: Sprite2D, hit_texture: Texture2D, normal_texture: Texture2D, toggles: int, interval: float) -> void:
	if sprite == null or hit_texture == null or normal_texture == null:
		return
	_kill_toggle_tween(sprite)
	sprite.texture = hit_texture
	var tween := sprite.create_tween()
	for i in toggles:
		tween.tween_interval(interval)
		tween.tween_callback(func() -> void:
			if is_instance_valid(sprite):
				sprite.texture = normal_texture if i % 2 == 0 else hit_texture)
	tween.tween_callback(func() -> void:
		if is_instance_valid(sprite):
			sprite.texture = normal_texture)
	_track_toggle_tween(sprite, tween)


## Cancels a running toggle flash (flash_visible / flash_texture) on a sprite,
## leaving its visibility/texture at the current state.
func stop_toggle_flash(sprite: Sprite2D) -> void:
	_kill_toggle_tween(sprite)


func _kill_toggle_tween(sprite: Sprite2D) -> void:
	var id := sprite.get_instance_id()
	if _toggle_tweens.has(id):
		var tween: Tween = _toggle_tweens[id]
		if tween != null and tween.is_valid():
			tween.kill()
		_toggle_tweens.erase(id)


func _track_toggle_tween(sprite: Sprite2D, tween: Tween) -> void:
	var id := sprite.get_instance_id()
	_toggle_tweens[id] = tween
	tween.finished.connect(func() -> void:
		if _toggle_tweens.get(id) == tween:
			_toggle_tweens.erase(id))


## Applies the color flash tween to a sprite.
## @param instance: The FlashInstance being flashed
## @param flash_on: True to flash to the flash color, false to reset
func _apply_color_flash(instance: FlashInstance, flash_on: bool) -> void:
	var sprite: Sprite2D = instance.sprite
	if sprite == null:
		return
	
	# Kill any existing tween on this sprite
	if instance.tween != null:
		instance.tween.kill()
		instance.tween = null
	
	var alpha := sprite.modulate.a if instance.color_flash_preserve_alpha else 1.0
	
	if instance.color_flash_fade_duration <= 0.0:
		if flash_on:
			sprite.modulate = Color(instance.color_flash_modulate.r, instance.color_flash_modulate.g, instance.color_flash_modulate.b, alpha)
			sprite.self_modulate = instance.color_flash_self_modulate
		else:
			sprite.modulate = Color(1.0, 1.0, 1.0, alpha)
			sprite.self_modulate = Color.WHITE
	else:
		var tween := sprite.create_tween()
		instance.tween = tween
		if flash_on:
			tween.tween_property(sprite, "modulate", 
				Color(instance.color_flash_modulate.r, instance.color_flash_modulate.g, instance.color_flash_modulate.b, alpha), 
				instance.color_flash_fade_duration)
			tween.parallel().tween_property(sprite, "self_modulate", 
				instance.color_flash_self_modulate, 
				instance.color_flash_fade_duration)
		else:
			tween.tween_property(sprite, "modulate", 
				Color(1.0, 1.0, 1.0, alpha), 
				instance.color_flash_fade_duration)
			tween.parallel().tween_property(sprite, "self_modulate", 
				Color.WHITE, 
				instance.color_flash_fade_duration)


## Applies visibility blink state to a shader material.
## @param instance: The FlashInstance being updated
## @param visible: True to make visible, false to hide
func _apply_visibility_state(instance: FlashInstance, visible: bool) -> void:
	var mat := instance.sprite.material as ShaderMaterial
	if mat:
		mat.set_shader_parameter(instance.visibility_shader_param, 1.0 if visible else 0.0)


## Represents a single active flash instance.
class FlashInstance extends RefCounted:
	var sprite: Sprite2D
	var tween: Tween = null
	var helper: Object = null  # Reference to HitFlashHelper instance
	
	# Color flash properties
	var color_flash_duration: float = DEFAULT_FLASH_DURATION
	var color_flash_modulate: Color = DEFAULT_FLASH_MODULATE_COLOR
	var color_flash_self_modulate: Color = DEFAULT_FLASH_SELF_MODULATE_COLOR
	var color_flash_fade_duration: float = DEFAULT_FLASH_FADE_DURATION
	var color_flash_preserve_alpha: bool = false
	var color_flash_count: int = 2  # Number of flash cycles
	var color_flash_current: int = 0  # Current flash cycle
	var _color_flash_timer: float = 0.0
	var _color_flash_active: bool = false
	var _color_flash_is_on: bool = false
	
	# Visibility blink properties
	var visibility_blink_count: int = 4
	var visibility_blink_duration: float = DEFAULT_BLINK_DURATION
	var visibility_shader_param: String = "visibility"
	var _visibility_timer: float = 0.0
	var _visibility_active: bool = false
	
	# Unique ID for this instance
	var _id: int = -1
	static var _next_id: int = 0
	
	func _init(p_sprite: Sprite2D) -> void:
		sprite = p_sprite
		_id = _next_id
		_next_id += 1
	
	func get_id() -> int:
		return _id
	
	## Updates this flash instance. Returns true if the flash is complete and should be removed.
	func update(delta: float) -> bool:
		# Handle color flash
		if _color_flash_active:
			_color_flash_timer -= delta
			if _color_flash_timer <= 0.0:
				if _color_flash_is_on:
					# Turn off, fade back to normal color
					_color_flash_is_on = false
					# Snappy off-state duration: 0.06s
					_color_flash_timer = 0.06
					(helper as HitFlashHelper)._apply_color_flash(self, false)
				else:
					# Next cycle
					color_flash_current += 1
					if color_flash_current < color_flash_count:
						_color_flash_is_on = true
						_color_flash_timer = color_flash_duration
						(helper as HitFlashHelper)._apply_color_flash(self, true)
					else:
						# All flashes complete
						_color_flash_active = false
		
		# Handle visibility blink
		if _visibility_active:
			_visibility_timer += delta
			var total_phases := visibility_blink_count * 2
			var phase := int(_visibility_timer / visibility_blink_duration)
			
			if phase >= total_phases:
				_visibility_active = false
				(helper as HitFlashHelper)._apply_visibility_state(self, false)
				return true  # Visibility blinks are complete
			else:
				var visible := phase % 2 == 0
				(helper as HitFlashHelper)._apply_visibility_state(self, visible)
		
		return not _color_flash_active and not _visibility_active
	
	## Starts the color flash effect.
	func start_color_flash() -> void:
		_color_flash_timer = color_flash_duration
		_color_flash_active = true
		_color_flash_is_on = true
		(helper as HitFlashHelper)._apply_color_flash(self, true)
	
	## Starts the visibility blink effect.
	func start_visibility_blink() -> void:
		_visibility_timer = 0.0
		_visibility_active = true
	
	## Stops this flash instance and resets the sprite.
	func stop() -> void:
		if tween != null:
			tween.kill()
			tween = null
		
		if _color_flash_active:
			_color_flash_active = false
			_color_flash_is_on = false
			(helper as HitFlashHelper)._apply_color_flash(self, false)
		
		if _visibility_active:
			_visibility_active = false
			(helper as HitFlashHelper)._apply_visibility_state(self, false)