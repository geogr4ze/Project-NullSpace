extends Node2D

# Mirrored blue wedges follow the tucked default ship’s front edges.
const DAMAGE: int = 6
const ENEMY_MASK: int = (1 << 1) | (1 << 9)
const PIXEL: float = 3.0
const REAR_Y: float = -18.0
const MIN_ROWS: int = 7
const MAX_ROWS: int = 11
const INNER_ROOT_X: float = 15.0
const MIN_FLARE_X: float = 21.0
const MAX_FLARE_X: float = 27.0
const TIP_X: float = 3.0
const OUTLINE: Color = Color8(8, 35, 80)
# The four ordered tones are sampled from the authored player/laser sprite palette.
const BLADE_PALETTE: Array[Color] = [
	Color8(58, 91, 130),
	Color8(0, 115, 255),
	Color8(73, 155, 255),
	Color8(156, 200, 255)
]

var charge: float = 0.0
var striking: bool = false
var hit_targets: Dictionary = {}

## Start hidden above the ship sprite; no permanent art or collision nodes are modified.
func _ready() -> void:
	z_index = 1
	hide()

## Return stepped, mirrored triangular blade rows for a clamped charge fraction.
## Side must be -1 or 1. The narrow forward tips widen diagonally toward the ship's sides.
## The inner edge hugs the tucked nose and forward arm; the outer flare grows with charge.
## Together the maximum-charge rows cover approximately one third of the compact ship artwork.
static func blade_rows(fraction: float, side: int) -> Array[Rect2]:
	var normalized_charge: float = clampf(fraction, 0.0, 1.0)
	var row_count: int = roundi(lerpf(MIN_ROWS, MAX_ROWS, normalized_charge))
	var flare: float = lerpf(MIN_FLARE_X, MAX_FLARE_X, normalized_charge)
	var rows: Array[Rect2] = []
	for index: int in row_count:
		var progress: float = float(index) / float(row_count - 1)
		var inner_x: float = snappedf(lerpf(INNER_ROOT_X, TIP_X, progress), PIXEL)
		var outer_x: float = snappedf(lerpf(flare, TIP_X + PIXEL, progress), PIXEL)
		var width: float = maxf(PIXEL, outer_x - inner_x)
		var left_x: float = inner_x if side > 0 else -inner_x - width
		rows.append(Rect2(left_x, REAR_Y - PIXEL * float(index + 1), width, PIXEL))
	return rows

## Return a convex outline around each blade's actual pixel strips for swept collision.
## The repeated final hull point is removed for ConvexPolygonShape2D.
static func blade_outline(fraction: float, side: int) -> PackedVector2Array:
	var points: PackedVector2Array = PackedVector2Array()
	for row: Rect2 in blade_rows(fraction, side):
		points.append_array(PackedVector2Array([
			row.position, Vector2(row.end.x, row.position.y),
			row.end, Vector2(row.position.x, row.end.y)
		]))
	var hull: PackedVector2Array = Geometry2D.convex_hull(points)
	if hull.size() > 1 and hull[0].is_equal_approx(hull[-1]):
		hull.remove_at(hull.size() - 1)
	return hull

## Show growing blades during charge, but do not permit a strike before the dash starts.
func show_charge(fraction: float) -> void:
	charge = clampf(fraction, 0.0, 1.0)
	striking = false
	show()
	queue_redraw()

## Commit the current blade length and start a fresh per-dash hit registry.
func begin_dash(fraction: float) -> void:
	charge = clampf(fraction, 0.0, 1.0)
	hit_targets.clear()
	striking = true
	show()
	queue_redraw()

## Remove both the visuals and strike state after cancellation, completion or player death.
func end_dash() -> void:
	if visible:
		hide()
	striking = false
	hit_targets.clear()

## Sweep both charged blade outlines along the actual dash segment, hitting each enemy once.
## Requires an active dash and scene-tree membership; queries hulls and active tank shields.
func sweep(start: Vector2, finish: Vector2, facing: float) -> void:
	if not striking or not is_inside_tree():
		return
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	# Each enemy contributes at most a hull and a shield; allow dense late-game waves.
	var max_hits: int = maxi(32, get_tree().get_node_count_in_group("enemy_ai") * 2)
	for side: int in [-1, 1]:
		var points: PackedVector2Array = PackedVector2Array()
		for point: Vector2 in blade_outline(charge, side):
			var offset: Vector2 = (point * Shopcontrol.increase("alternate1_blade_size", 0.1)).rotated(facing)
			points.append(start + offset)
			points.append(finish + offset)
		var hull: PackedVector2Array = Geometry2D.convex_hull(points)
		if hull.size() > 1 and hull[0].is_equal_approx(hull[-1]):
			hull.remove_at(hull.size() - 1)
		var shape: ConvexPolygonShape2D = ConvexPolygonShape2D.new()
		shape.points = hull
		var query: PhysicsShapeQueryParameters2D = PhysicsShapeQueryParameters2D.new()
		query.shape = shape
		query.collision_mask = ENEMY_MASK
		query.collide_with_areas = true
		query.collide_with_bodies = false
		var contacts: Array[Dictionary] = space.intersect_shape(query, max_hits)
		# Resolve shield contacts before hulls so a single strike cannot bypass the arc.
		for contact: Dictionary in contacts:
			var sensor: Node = contact.get("collider") as Node
			if is_instance_valid(sensor) and sensor.name == "TankShield":
				var tank: Node = sensor.get_parent()
				if tank != null and tank.call("is_tank_shield_active"):
					_register_strike(tank, true)
		var boss_zones: Dictionary = {}
		for contact: Dictionary in contacts:
			var target: Node = contact.get("collider") as Node
			if not is_instance_valid(target) or target.name == "TankShield":
				continue
			if target.is_in_group("enemy_bosses"):
				var owner: Object = target.shape_owner_get_owner(
					target.shape_find_owner(int(contact.shape)))
				var zone: int = int(owner.get_meta("boss_zone", 0))
				if zone > 0 and (not boss_zones.has(target) or zone == 1):
					boss_zones[target] = zone
			else:
				_register_strike(target)
		for target: Node in boss_zones:
			_register_strike(target, false, int(boss_zones[target]))

## Register a live enemy at most once during the current dash, including a shield-blocked hit.
## Delegate damage to the enemy; shield_contact indicates a real shield sensor intersection.
func _register_strike(target: Node, shield_contact: bool = false, boss_zone: int = 0) -> void:
	if not is_instance_valid(target) or not target.is_in_group("enemy_ai"):
		return
	if not target.has_method("receive_dash_blade_hit"):
		return
	var target_id: int = target.get_instance_id()
	if hit_targets.has(target_id):
		return
	hit_targets[target_id] = true
	target.call("receive_dash_blade_hit",
		DAMAGE + 2 * Shopcontrol.upgrade_level("alternate1_damage"), shield_contact, boss_zone)

## Return one discrete palette tone from the inner blade root toward its outer cutting edge.
## Column must be in [0, column_count); count must be positive. A one-cell tip uses bright blue.
static func blade_cell_color(column: int, column_count: int) -> Color:
	if column_count == 1:
		return BLADE_PALETTE[2]
	var gradient_position: float = float(column) / float(column_count - 1)
	var palette_index: int = roundi(gradient_position * float(BLADE_PALETTE.size() - 1))
	# Two-cell sections retain the middle blue tones rather than jumping dark to pale.
	if column_count == 2:
		palette_index = column + 1
	return BLADE_PALETTE[palette_index]

## Draw compact pixel wedges with a navy outline and mirrored, discrete blue cutting-edge shading.
## The rows are also used for swept collision; no extra glow or effects extend beyond the blades.
func _draw() -> void:
	var blade_scale: float = Shopcontrol.increase("alternate1_blade_size", 0.1)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE * blade_scale)
	for side: int in [-1, 1]:
		for row: Rect2 in blade_rows(charge, side):
			draw_rect(row, OUTLINE)
			var interior: Rect2 = Rect2(
				row.position + Vector2(0.75, 0.0), Vector2(row.size.x - 1.5, row.size.y)
			)
			var column_count: int = roundi(row.size.x / PIXEL)
			for column: int in column_count:
				var cell_x: float = row.position.x + PIXEL * float(column)
				if side < 0:
					cell_x = row.end.x - PIXEL * float(column + 1)
				var cell: Rect2 = Rect2(Vector2(cell_x, row.position.y), Vector2(PIXEL, PIXEL))
				draw_rect(cell.intersection(interior), blade_cell_color(column, column_count))
