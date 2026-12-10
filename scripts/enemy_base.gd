extends Area2D
class_name EnemyBase

## Debug toggle: when true, enemies do NOT explode on player collision.
static var collision_explosions_disabled: bool = true

var hits_remaining: int = 1
var _sprite_2d: Sprite2D = null

## Threshold of the visible-height fraction at which worldmap buildings and
## enemies become vulnerable (used by turret, shed, sphere, tracker, garage).
const VISIBILITY_VULNERABLE_RATIO := 1.0 / 3.0
const EXPLOSION_1 := preload("res://audio/explosion_1.wav")

## Set to true once the enemy/building can take damage. Turret/shed/sphere/
## tracker latch it via update_visibility_vulnerability(); the garage tank is
## switched externally via tank.set_vulnerable().
var _is_vulnerable: bool = false

## Opt-in flag for the pre-vulnerability pass-through in _on_bullet_hit.
## Set automatically by update_visibility_vulnerability() — i.e. by entities
## whose damage is gated on scroll visibility (worldmap buildings). Flying
## enemies never call it and are therefore always hittable.
var _visibility_gated: bool = false

## When > 0, every hit applies exactly this much damage regardless of the
## bullet's double-damage flag (turret and tank apply a flat 1 per hit).
## 0 (default) = use the bullet's own damage (2 for double-damage bullets).
var _flat_damage_per_hit: int = 0


## Fraction (0..1) of a region starting at global [param top_y] with the given
## [param region_height] that is currently inside a viewport of height
## [param screen_height]. Static so non-EnemyBase scripts (garage) can use it.
static func visible_height_ratio(top_y: float, region_height: float, screen_height: float) -> float:
	var bottom_y := top_y + region_height
	var visible_height := clampf(bottom_y, 0.0, screen_height) - clampf(top_y, 0.0, screen_height)
	return visible_height / maxf(region_height, 1.0)


## Latches _is_vulnerable once the region is at least
## VISIBILITY_VULNERABLE_RATIO visible on screen. Returns true only on the
## frame the latch happens (for one-shot side effects, e.g. sphere blinking).
## Calling this opts the entity into visibility-gated damage: bullets pass
## through until the latch (see _on_bullet_hit).
func update_visibility_vulnerability(top_y: float, region_height: float, screen_height: float) -> bool:
	_visibility_gated = true
	if _is_vulnerable:
		return false
	if visible_height_ratio(top_y, region_height, screen_height) >= VISIBILITY_VULNERABLE_RATIO:
		_is_vulnerable = true
		return true
	return false


func _ready() -> void:
	# Auto-discover the tint target: every enemy scene names its main sprite
	# "Sprite2D". Subclasses with non-standard layouts can reassign _sprite_2d.
	_sprite_2d = get_node_or_null("Sprite2D") as Sprite2D
	area_entered.connect(_on_area_entered)


func _apply_flash_color(flash: bool) -> void:
	if flash:
		HitFlashHelper.flash(self, 2)


func _on_area_entered(area: Area2D) -> void:
	if area.is_in_group("player"):
		_on_player_collision()
		return
	_on_bullet_hit(area)


func _on_player_collision() -> void:
	if collision_explosions_disabled:
		return
	ObjectPool.spawn_explosion(get_parent(), position, 0.6)
	queue_free()



func _on_bullet_hit(bullet: Area2D) -> void:
	# Pre-vulnerability pass-through: only for visibility-gated entities
	# (worldmap buildings before the 1/3-visible latch). Flying enemies are
	# always hittable — _visibility_gated is only set by the latch function.
	if _visibility_gated and not _is_vulnerable:
		ObjectPool.release_player_bullet(bullet)
		return

	# Flat damage overrides the bullet's own damage (tank/turret apply exactly
	# 1 per hit regardless of double-damage bullets); 0 = use bullet damage.
	var damage := _flat_damage_per_hit if _flat_damage_per_hit > 0 \
		else (2 if bullet.get("_double_damage") == true else 1)
	ObjectPool.release_player_bullet(bullet)
	hits_remaining -= damage

	# Hit feedback hook — subclasses override this to express their own
	# feedback (tint, texture swap, overlay, ...); default is the green flash.
	_apply_hit_feedback()

	if hits_remaining <= 0:
		_on_killed()
	else:
		_on_damaged()


## Per-hit feedback hook. Default: the standard green double flash on every
## direct Sprite2D child (both tilt layers for enemy1). Override to customize.
func _apply_hit_feedback() -> void:
	_apply_flash_color(true)


func _on_killed() -> void:
	# Stop any active flash before dying
	HitFlashHelper.stop_all_flashes_on(_sprite_2d)
	Sfx.play(EXPLOSION_1)
	ObjectPool.spawn_explosion(get_parent(), position, 0.6)
	queue_free()


func _on_damaged() -> void:
	pass