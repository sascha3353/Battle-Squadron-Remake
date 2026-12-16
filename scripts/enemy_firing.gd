extends Node

## Seconds between shots. Use <= 0 for single-shot mode (fire once, then stop).
@export var interval: float = 2.0

## Offset added to the parent enemy's position to compute the default firing origin.
@export var offset: Vector2 = Vector2.ZERO

## Pixels the bullet travels invisibly before appearing. Matches HIDE_DISTANCE_DEFAULT in enemy_bullet.gd.
@export var hide_distance: float = 100.0

## Whether auto-firing has been armed (first_delay has elapsed).
var armed: bool = false

## Timer counting down to the next shot.
var timer: float = 0.0

func tick(delta: float) -> void:
	if not armed:
		timer -= delta
		if timer <= 0.0:
			armed = true
			timer = interval
		return
	if timer > 0.0:
		timer -= delta
		return
	# timer <= 0 and armed: a shot is pending, wait for consume() to claim it

func consume() -> bool:
	"""Returns true when a shot should be fired (timer elapsed). Call each frame."""
	if not armed:
		return false
	if timer > 0.0:
		return false
	timer = interval
	if interval <= 0.0:
		armed = false  # single-shot: disable after firing
	return true

func time_left() -> float:
	"""Seconds remaining until the next shot (or first shot if not armed)."""
	return timer

func fire_immediately() -> void:
	"""Arm and set timer to 0 so the next consume() fires right away."""
	armed = true
	timer = 0.0

func reset() -> void:
	timer = 0.0
	armed = false

func fire_at_player(origin: Vector2, parent: Node = null) -> void:
	"""Aim at the player and spawn an enemy bullet from origin."""
	var player := Player.instance
	if not is_instance_valid(player):
		return
	var dir := (player.global_position - origin).normalized()
	var spawn_parent := parent if parent != null else get_parent()
	ObjectPool.spawn_enemy_bullet(spawn_parent, origin, dir, hide_distance)