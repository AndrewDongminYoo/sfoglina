class_name FillingMesh
extends RefCounted

## Pure builder for one dollop of ricotta and spinach: a lumpy white mound with green flecks.

const HEIGHT := 0.0055
const RINGS := 14
const SIDES := 44
const FLECK_SHARE := 0.1
const RICOTTA := Color(0.97, 0.96, 0.92)
const SPINACH := Color(0.16, 0.36, 0.12)
## Each dollop has the same lumps, so it does not change when it is drawn again.
const SEED := 20261220


## A dollop about its middle. `bounds` moves a point (X, Z) of the mound to where filling can
## lie, so that a stamp that cut the dollop leaves a flat side.
static func build(bounds := Callable()) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = SEED
	var lines: Array[PackedVector3Array] = []
	for ring in RINGS + 1:
		var share := float(ring) / RINGS
		var line := PackedVector3Array()
		for side in SIDES:
			var lump := rng.randf_range(-1.0, 1.0)
			var radius := DoughLayers.DOLLOP_RADIUS * share * (0.985 + 0.015 * lump)
			var at := Vector2.from_angle(TAU * side / SIDES) * radius
			var height := HEIGHT * pow(1.0 - share * share, 0.7)
			height *= 1.0 + 0.09 * lump * (1.0 if ring > 0 else 0.0)
			if bounds.is_valid():
				at = bounds.call(at)
			line.append(Vector3(at.x, height, at.y))
		lines.append(line)
	var tool := SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	for ring in RINGS:
		for side in SIDES:
			var next := (side + 1) % SIDES
			var a := lines[ring][side]
			var b := lines[ring][next]
			var c := lines[ring + 1][side]
			var d := lines[ring + 1][next]
			for triangle: Array in [[a, c, d], [a, d, b]]:
				tool.set_color(SPINACH if rng.randf() < FLECK_SHARE else RICOTTA)
				for point: Vector3 in triangle:
					tool.add_vertex(point)
	tool.generate_normals()
	return tool.commit()


static func material() -> StandardMaterial3D:
	var surface := StandardMaterial3D.new()
	surface.vertex_color_use_as_albedo = true
	surface.vertex_color_is_srgb = true
	surface.roughness = 0.75
	return surface
