extends Node

const BULLET_SCENE := preload("res://scenes/bullet.tscn")
const ENEMY_BULLET_SCENE := preload("res://scenes/enemy_bullet.tscn")
const EXPLOSION_SCENE := preload("res://scenes/explosion.tscn")

var _bullet_pool: Array[Area2D] = []
var _enemy_bullet_pool: Array[Area2D] = []
var _explosion_pool: Array[Node2D] = []

# Track active (non-pooled) counts for DevHUD custom monitors.
var _active_player_bullets: int = 0
var _active_enemy_bullets: int = 0
var _active_explosions: int = 0

# Single stable parent for all pooled bullets.  This autoload sits at the
# world origin, so a child Node2D here is also at (0,0) — meaning a pooled
# bullet's local position equals its global position.  Spawners pass their
# own local coordinates, which we convert to global via parent.to_global().
# Keeping every bullet under this one container means pooled bullets are
# never reparented (no _exit_tree/_enter_tree churn, no group re-registration)
# when reused across different spawners.
#
# Explosions are intentionally NOT pooled under this container: some are
# spawned as children of scrolling worldmap objects (turret/garage/shed/
# sphere) and must track the moving parent.  They are low-frequency, so the
# reparenting cost is negligible.
var _bullet_container: Node2D = null


func _ready() -> void:
	_bullet_container = Node2D.new()
	_bullet_container.name = "BulletContainer"
	add_child(_bullet_container)

	Performance.add_custom_monitor("player_bullets_active", func(): return _active_player_bullets)
	Performance.add_custom_monitor("enemy_bullets_active", func(): return _active_enemy_bullets)
	Performance.add_custom_monitor("explosions_active", func(): return _active_explosions)


func spawn_player_bullet(parent: Node, pos: Vector2, cfg: BulletConfig.BulletData) -> Area2D:
	var bullet: Area2D
	if _bullet_pool.is_empty():
		bullet = BULLET_SCENE.instantiate() as Area2D
		_bullet_container.add_child(bullet)
	else:
		bullet = _bullet_pool.pop_back()
		if not is_instance_valid(bullet):
			bullet = BULLET_SCENE.instantiate() as Area2D
			_bullet_container.add_child(bullet)
	_active_player_bullets += 1
	bullet.activate((parent as Node2D).to_global(pos), cfg)
	return bullet


func release_player_bullet(bullet: Area2D) -> void:
	if not is_instance_valid(bullet):
		return
	if bullet.has_method("deactivate") and bullet.get("_is_active") == false:
		return
	_active_player_bullets -= 1
	bullet.deactivate()
	_bullet_pool.append(bullet)


func spawn_enemy_bullet(parent: Node, pos: Vector2, dir: Vector2, hide_distance: float = 100.0) -> Area2D:
	var bullet: Area2D
	if _enemy_bullet_pool.is_empty():
		bullet = ENEMY_BULLET_SCENE.instantiate() as Area2D
		_bullet_container.add_child(bullet)
	else:
		bullet = _enemy_bullet_pool.pop_back()
		if not is_instance_valid(bullet):
			bullet = ENEMY_BULLET_SCENE.instantiate() as Area2D
			_bullet_container.add_child(bullet)
	_active_enemy_bullets += 1
	bullet.activate((parent as Node2D).to_global(pos), dir, hide_distance)
	return bullet


func release_enemy_bullet(bullet: Area2D) -> void:
	if not is_instance_valid(bullet):
		return
	if bullet.has_method("deactivate") and bullet.get("_is_active") == false:
		return
	_active_enemy_bullets -= 1
	bullet.deactivate()
	_enemy_bullet_pool.append(bullet)


func spawn_explosion(parent: Node, pos: Vector2, scale: float = 1.0, sheet: Texture2D = null, frame_count: int = -1, stage_width: float = -1.0, stage_height: float = -1.0, fps: float = -1.0) -> Node2D:
	var explosion: Node2D
	if _explosion_pool.is_empty():
		explosion = EXPLOSION_SCENE.instantiate() as Node2D
		parent.add_child(explosion)
	else:
		explosion = _explosion_pool.pop_back()
		if not is_instance_valid(explosion):
			explosion = EXPLOSION_SCENE.instantiate() as Node2D
			parent.add_child(explosion)
		elif explosion.get_parent() != parent:
			var old_parent := explosion.get_parent()
			if old_parent != null:
				old_parent.remove_child(explosion)
			parent.add_child(explosion)
	_active_explosions += 1
	explosion.activate(pos, sheet, frame_count, stage_width, stage_height, fps)
	explosion.scale = Vector2(scale, scale)
	return explosion


func release_explosion(explosion: Node2D) -> void:
	if not is_instance_valid(explosion):
		return
	_active_explosions -= 1
	explosion.deactivate()
	_explosion_pool.append(explosion)


func get_active_explosion_count() -> int:
	# _active_explosions is already tracked as an integer counter in
	# spawn_explosion()/release_explosion(), so no group scan is needed.
	return _active_explosions
