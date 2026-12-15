extends Area2D
class_name Player

static var instance: Player = null

const SPEED_X := 1500.0
const INTRO_SPEED_Y := 600.0
const INTRO_TARGET_Y := 1200.0
const SPEED_Y := 1125.0
const ACCEL_X := 20000.0
const PAUSE_KEY := KEY_P
# Fire interval per weapon grade (0=base, 1, 2, 3, 4, 5=max)
const FIRE_INTERVALS: Array[float] = [0.1, 0.15, 0.2, 0.25, 0.3, 0.35]

# Player explosion sheet: 2350x480, 11 stages of 235x480 each
const PLAYER_EXPLOSION_SHEET := preload("res://sprites/explosion/player_explosion_sheet.png")
const PLAYER_EXPLOSION_FRAMES := 11
const PLAYER_EXPLOSION_STAGE_W := 235.0
const PLAYER_EXPLOSION_STAGE_H := 480.0
const PLAYER_EXPLOSION_FPS := 14.0  # slightly faster than the standard 14.0 fps enemy explosion

# Texture shown on the player sprite while it is fading out/exploding.
const PLAYER_EXPLODES_TEXTURE := preload("res://sprites/player/player_explodes.png")
const PLAYER_DEATH := preload("res://audio/player_death.wav")

# Tilt animation — sprite sheet regions (player_sheet.png, 235×214 per frame)
# Layout: [neutral][left1][left2][left3][right1][right2][right3]
const FRAME_SIZE := Vector2(235, 214)
const REGION_NEUTRAL := Rect2(0, 0, 235, 214)
const REGION_LEFT: Array[Rect2] = [
	Rect2(235, 0, 235, 214),
	Rect2(470, 0, 235, 214),
	Rect2(705, 0, 235, 214),
]
const REGION_RIGHT: Array[Rect2] = [
	Rect2(940, 0, 235, 214),
	Rect2(1175, 0, 235, 214),
	Rect2(1410, 0, 235, 214),
]
const TILT_TIME_1 := 0.04
const TILT_TIME_2 := 0.12

@onready var sprite_2d: Sprite2D = $Sprite2D



var last_input_x: float = 0.0
var last_input_y: float = 0.0

var _velocity_x: float = 0.0
var _fire_cooldown: float = 0.0
var _sprite_height: float = 0.0
var _sprite_width: float = 0.0
var _tilt_time: float = 0.0
var _tilt_direction: float = 0.0
var _current_pair_index: int = 0
var _weapon_grades: Array[int] = [0, 0, 0, 0]

var _intro_active := false
var _intro_target_y: float = 0.0

# Fade-out state used by the debug E-key explosion.
var _fading_out: bool = false
var _fade_tween: Tween = null

# Original sprite state saved when fading out, restored on respawn.
var _original_texture: Texture2D = null
var _original_region_rect: Rect2 = Rect2()


func _ready() -> void:
	instance = self
	add_to_group("player")
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 20

	var tex_size := FRAME_SIZE * sprite_2d.scale
	_sprite_height = tex_size.y
	_sprite_width = tex_size.x

	_current_pair_index = 0
	call_deferred("_start_intro")
	call_deferred(&"_show_collision_status")
	area_entered.connect(_on_area_entered)
	


func _start_intro() -> void:
	_intro_active = true
	var screen_size := ScreenBounds.size
	# Start below the visible screen
	position = Vector2(
		ScreenBounds.visible_center_x(),
		screen_size.y + _sprite_height
	)
	_intro_target_y = INTRO_TARGET_Y


func _exit_tree() -> void:
	if instance == self:
		instance = null


func _process(delta: float) -> void:
	if get_tree().paused:
		return

	# Block all movement while the player is fading out / respawning.
	if _fading_out:
		return

	var screen_size := ScreenBounds.size

	# Intro sequence: auto-move upward before player takes control
	if _intro_active:
		position.y -= INTRO_SPEED_Y * delta
		if position.y <= _intro_target_y:
			position.y = _intro_target_y
			_intro_active = false
		return

	var input_x := Input.get_axis("left", "right")
	var input_y := Input.get_axis("up", "down")
	last_input_x = input_x
	last_input_y = input_y

	# Horizontal movement with acceleration; stops instantly on release
	if input_x != 0:
		var target_vx := input_x * SPEED_X
		_velocity_x = move_toward(_velocity_x, target_vx, ACCEL_X * delta)
	else:
		_velocity_x = 0.0

	position.x += _velocity_x * delta


	position.y += input_y * SPEED_Y * delta

	# Clamp to visible area (screen space) so player never leaves the viewport
	position.x = clamp(position.x, ScreenBounds.visible_left() + _sprite_width / 2.0, ScreenBounds.visible_right() - _sprite_width / 2.0)
	position.y = clamp(position.y, _sprite_height / 2.0, screen_size.y - _sprite_height / 2.0)

	# Skew disabled – sprite stays upright (keep this line if re-enabling skew tilt)
	# sprite_2d.skew = 0.0

	# Track how long the player has been moving in the same direction
	if input_x != 0:
		if input_x == _tilt_direction:
			_tilt_time += delta
		else:
			_tilt_time = 0.0
			_tilt_direction = input_x
	else:
		_tilt_time = 0.0
		_tilt_direction = 0.0

	# Tilt animation based on duration in same direction
	_update_tilt_sprite()

	if _fire_cooldown > 0.0:
		_fire_cooldown -= delta




func _update_tilt_sprite() -> void:
	if _tilt_direction == 0:
		sprite_2d.region_rect = REGION_NEUTRAL
	elif _tilt_direction < 0:
		# Moving left
		if _tilt_time > TILT_TIME_2:
			sprite_2d.region_rect = REGION_LEFT[2]
		elif _tilt_time > TILT_TIME_1:
			sprite_2d.region_rect = REGION_LEFT[1]
		else:
			sprite_2d.region_rect = REGION_LEFT[0]
	else:
		# Moving right
		if _tilt_time > TILT_TIME_2:
			sprite_2d.region_rect = REGION_RIGHT[2]
		elif _tilt_time > TILT_TIME_1:
			sprite_2d.region_rect = REGION_RIGHT[1]
		else:
			sprite_2d.region_rect = REGION_RIGHT[0]


func get_sprite_half_width() -> float:
	return _sprite_width / 2.0


## Centralized flash trigger using the helper (double flash for player)
func trigger_hit_flash() -> void:
	HitFlashHelper.flash(self, 2)


func _input(event: InputEvent) -> void:
	if _intro_active:
		return

	if event is InputEventKey and event.pressed and not event.echo and event.keycode == PAUSE_KEY:
		get_tree().paused = not get_tree().paused
		return

	if get_tree().paused:
		return

	# Block input while the player is fading out / respawning.
	if _fading_out:
		return

	if event.is_action_pressed("shoot") and _fire_cooldown <= 0.0:
		_fire_bullet()
		_fire_cooldown = _get_fire_interval()
	elif event.is_action_pressed("quit"):
		get_tree().quit()

	# Debug weapon selection via number keys
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1:
				_debug_select_weapon(0)
			KEY_2:
				_debug_select_weapon(1)
			KEY_3:
				_debug_select_weapon(2)
			KEY_4:
				_debug_select_weapon(3)
			KEY_C:
				EnemyBase.collision_explosions_disabled = not EnemyBase.collision_explosions_disabled
				var state := "ENEMY COLLISION: OFF" if EnemyBase.collision_explosions_disabled else "ENEMY COLLISION: ON"
				InfoLabel.show_info(state)
			KEY_M:
				Sfx.set_muted(not Sfx.is_muted())
				InfoLabel.show_info("AUDIO MUTED" if Sfx.is_muted() else "AUDIO UNMUTED")
			KEY_S:
				_take_screenshot()
			KEY_X:
				# Debug: trigger a player-sheet explosion on the player sprite, then fade out.
				Sfx.play(PLAYER_DEATH)
				var explosion := ObjectPool.spawn_explosion(
					get_parent(), position, 1.0,
					PLAYER_EXPLOSION_SHEET, PLAYER_EXPLOSION_FRAMES,
					PLAYER_EXPLOSION_STAGE_W, PLAYER_EXPLOSION_STAGE_H,
					PLAYER_EXPLOSION_FPS
				)
				explosion.z_index = 11  # draw in front of the player (z_index 10)
				InfoLabel.show_info("PLAYER EXPLOSION")
				_fade_out_player()


func _fire_bullet() -> void:
	var w := _current_pair_index
	var def := WeaponLibrary.grade_def(w, _weapon_grades[w])
	if def.is_empty():
		push_error("Player: missing weapon def for pair %d grade %d" % [w, _weapon_grades[w]])
		return
	WeaponFiring.fire(def, self)


# Returns the fire interval based on the current weapon's grade.
# Higher grade = bigger bullets = slower fire rate.
func _get_fire_interval() -> float:
	var grade := _weapon_grades[_current_pair_index]
	return FIRE_INTERVALS[grade]


func _get_max_weapon_grade() -> int:
	var max_grade := 0
	for grade in _weapon_grades:
		if grade > max_grade:
			max_grade = grade
	return max_grade


func _activate_weapon(pair_index: int) -> void:
	_current_pair_index = pair_index
	var grade_str := ": GRADE " + str(_weapon_grades[pair_index] + 1) if _weapon_grades[pair_index] >= 1 else ""
	InfoLabel.show_info(WeaponLibrary.weapon_name(pair_index) + grade_str)


func _debug_select_weapon(pair_index: int) -> void:
	if _current_pair_index == pair_index:
		# Same weapon — cycle grade 0→1→2→3→4→0
		_weapon_grades[pair_index] = (_weapon_grades[pair_index] + 1) % 6
	else:
		# New weapon — carry over the highest grade already earned
		if _weapon_grades[pair_index] < 1:
			_weapon_grades[pair_index] = _get_max_weapon_grade()
	_activate_weapon(pair_index)


func apply_bullet_color(pair_index: int) -> void:
	# Called from vault_item.gd on pickup.
	# Same color → upgrade grade (max 6). Different color → switch, carrying max grade, then upgrade.
	if _current_pair_index == pair_index:
		if _weapon_grades[pair_index] < 5:
			_weapon_grades[pair_index] += 1
	else:
		if _weapon_grades[pair_index] < 1:
			_weapon_grades[pair_index] = _get_max_weapon_grade()
		if _weapon_grades[pair_index] < 5:
			_weapon_grades[pair_index] += 1
	_activate_weapon(pair_index)


func _show_collision_status() -> void:
	var state := "ENEMY COLLISION: OFF" if EnemyBase.collision_explosions_disabled else "ENEMY COLLISION: ON"
	InfoLabel.show_info(state)


func _take_screenshot() -> void:
	var image := get_viewport().get_texture().get_image()
	var dir := OS.get_system_dir(OS.SystemDir.SYSTEM_DIR_DOWNLOADS)
	DirAccess.make_dir_recursive_absolute(dir)
	var index := 1
	var path := dir + "/Screenshot_%02d.png" % index
	while FileAccess.file_exists(path):
		index += 1
		path = dir + "/Screenshot_%02d.png" % index
	image.save_png(path)
	InfoLabel.show_info("SCREENSHOT SAVED")


## Tweens the player sprite's alpha to 0, waits 0.5 seconds, then respawns
## the player via the intro (moves in from the bottom of the screen), with
## full alpha. Mirrors enemy death (explosion first), but instead of
## queue_free() the player is reset and continues.
func _fade_out_player() -> void:
	if _fading_out:
		return
	_fading_out = true
	HitFlashHelper.stop_all_flashes_on(sprite_2d)
	sprite_2d.modulate = Color(1.0, 1.0, 1.0, 1.0)
	sprite_2d.self_modulate = Color.WHITE
	# Save original sprite state and switch to the explodes texture.
	_original_texture = sprite_2d.texture
	_original_region_rect = sprite_2d.region_rect
	sprite_2d.texture = PLAYER_EXPLODES_TEXTURE
	sprite_2d.region_enabled = false
	_fade_tween = create_tween()
	_fade_tween.tween_property(sprite_2d, "modulate:a", 0.0, 0.4)
	_fade_tween.finished.connect(func() -> void:
		var timer := get_tree().create_timer(0.5)
		timer.timeout.connect(func() -> void:
			_respawn_player()
		)
	)


## Reset the player after the fade-out: restore alpha, sprite texture and
## region, then start the intro so the player moves in from the bottom of
## the screen, like the initial game start. Clear the fading flag so E
## can be used again.
func _respawn_player() -> void:
	_fading_out = false
	HitFlashHelper.stop_all_flashes_on(sprite_2d)
	sprite_2d.modulate = Color(1.0, 1.0, 1.0, 1.0)
	sprite_2d.self_modulate = Color.WHITE
	if _original_texture != null:
		sprite_2d.texture = _original_texture
		sprite_2d.region_rect = _original_region_rect
	sprite_2d.region_enabled = true
	_start_intro()
	InfoLabel.show_info("PLAYER RESPAWNED")


func _on_area_entered(area: Area2D) -> void:
	# Entering a level portal — pause briefly and show a message.
	if area.is_in_group("enterhere_portal"):
		InfoLabel.show_info("ENTERING LEVEL...")
		_get_tree_pause_for_seconds(1.0)
		return

	if not _fading_out:
		trigger_hit_flash()

	if area.is_in_group("enemy_bullet"):
		ObjectPool.release_enemy_bullet(area)


func _get_tree_pause_for_seconds(seconds: float) -> void:
	get_tree().paused = true
	var timer := Timer.new()
	timer.one_shot = true
	timer.wait_time = seconds
	timer.pause_mode = ProcessMode.PROCESS_MODE_ALLOWED
	timer.timeout.connect(func() -> void:
		get_tree().paused = false
		timer.queue_free()
	)
	add_child(timer)
	timer.start()