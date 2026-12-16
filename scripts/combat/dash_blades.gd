extends Node2D

# Mirrored blue wedges follow the tucked default ship’s front edges.
const DAMAGE: int = 6
const ENEMY_MASK: int = (1 << 1) | (1 << 9)
const PIXEL: float = 3.0
const REAR_Y: float = -18.0
const MIN_ROWS: int = 8
const MAX_ROWS: int = 16
const INNER_ROOT_X: float = 18.0
const MIN_FLARE_X: float = 30.0
const MAX_FLARE_X: float = 45.0
const TIP_X: float = 3.0
const OUTLINE: Color = Color8(8, 35, 80)
const BLUE: Color = Color8(0, 115, 255)
const LIGHT: Color = Color8(159, 207, 255)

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
## Requires an active dash and scene-tree membership; queries enemy hulls and tank shields only.
func sweep(start: Vector2, finish: Vector2, facing: float) -> void:
	if not striking or not is_inside_tree():
		return
	var space: PhysicsDirectSpaceState2D = get_world_2d().direct_space_state
	# Each enemy contributes at most a hull and a shield; allow dense late-game waves.
	var max_hits: int = maxi(32, get_tree().get_node_count_in_group("enemy_ai") * 2)
	for side: int in [-1, 1]:
		var points: PackedVector2Array = PackedVector2Array()
		for point: Vector2 in blade_outline(charge, side):
			var offset: Vector2 = point.rotated(facing)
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
		for contact: Dictionary in space.intersect_shape(query, max_hits):
			var target: Node = contact.get("collider") as Node
			if is_instance_valid(target) and target.name == "TankShield":
				target = target.get_parent()
			_register_strike(target)

## Register a live enemy at most once during the current dash, including a shield-blocked hit.
## Delegate health, tank shielding and reward handling to the enemy's existing combat logic.
func _register_strike(target: Node) -> void:
	if not is_instance_valid(target) or not target.is_in_group("enemy_ai"):
		return
	if not target.has_method("receive_dash_blade_hit"):
		return
	var target_id: int = target.get_instance_id()
	if hit_targets.has(target_id):
		return
	hit_targets[target_id] = true
	target.call("receive_dash_blade_hit", DAMAGE)

## Draw the stepped blue arrowhead wedges with a dark outline and bright leading edge.
## Geometry matches the rows used to build the swept hitboxes; no additional glow is introduced.
func _draw() -> void:
	for side: int in [-1, 1]:
		for row: Rect2 in blade_rows(charge, side):
			draw_rect(row, OUTLINE)
			var inner: Rect2 = Rect2(
				row.position + Vector2(0.75, 0.0), Vector2(row.size.x - 1.5, row.size.y)
			)
			draw_rect(inner, BLUE)
			if row.size.x >= PIXEL * 2.0:
				var highlight_x: float = row.end.x - 3.0 if side > 0 else row.position.x + 1.0
				draw_rect(Rect2(Vector2(highlight_x, row.position.y), Vector2(2.0, PIXEL)), LIGHT)
