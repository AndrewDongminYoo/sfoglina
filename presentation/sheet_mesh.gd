class_name SheetMesh
extends MeshInstance3D

## Draws one SheetModel through its SagGrid.
## Call `rebuild()` after roll or fold, which change the grid size.
## Call `refresh_state()` after dry, which changes moisture and so stiffness.
## Call `redraw()` after the grid moves.

const DOUGH_SHADER := preload("res://presentation/dough.gdshader")

var sheet: SheetModel
var grid: SagGrid
## Local Z of the front edge of the bench, handed to each new grid.
var bench_front_z := -INF
## The filling on this sheet and what lies over it; null for a plain sheet. Change it with
## set_filled(). `sheet` is its lower layer.
var filled: DoughLayers = null
## Middles of the round holes to draw in the sheet, from the middle of its grid.
var holes := PackedVector2Array()
var _texture: ImageTexture
var _material := ShaderMaterial.new()
var _before_pinch: ArrayMesh
var _filled_visual: FilledVisual = null


func _init() -> void:
	_material.shader = DOUGH_SHADER
	_material.set_shader_parameter("white_pattern_moisture", SheetModel.WHITE_PATTERN_MOISTURE)
	_material.set_shader_parameter("crack_moisture", SheetModel.CRACK_MOISTURE)
	material_override = _material


func set_sheet(value: SheetModel) -> void:
	sheet = value
	grid = SagGrid.new(sheet)
	grid.bench_front_z = bench_front_z
	rebuild()


func rebuild() -> void:
	grid.rebuild()
	_material.set_shader_parameter(
		"sheet_size", Vector2(sheet.width_cells * sheet.cell_width, sheet.length())
	)
	# ImageTexture.update() needs the same size, so a new grid gets a new texture.
	_texture = ImageTexture.create_from_image(SheetVisual.build_state_image(sheet))
	_material.set_shader_parameter("state", _texture)
	redraw()


func refresh_state() -> void:
	_texture.update(SheetVisual.build_state_image(sheet))
	grid.refresh_from_sheet()
	if _filled_visual != null:
		_filled_visual.refresh_state()


## Draw `value` on this sheet, also after its dollops, cover, or holes changed.
func set_filled(value: DoughLayers) -> void:
	filled = value
	if _filled_visual != null:
		_filled_visual.queue_free()
		remove_child(_filled_visual)
		_filled_visual = null
	holes = PackedVector2Array()
	if value != null:
		_filled_visual = FilledVisual.new()
		add_child(_filled_visual)
		_filled_visual.build(self)
	rebuild()


## Draw the rings that the finger pressed.
func refresh_rings() -> void:
	if _filled_visual != null:
		_filled_visual.refresh_rings()


## How far the dough reaches to each side of the middle, across (X) and along (Y) the sheet.
## A cover can reach past the lower sheet.
func reach() -> Vector2:
	var half := Vector2(sheet.width(), sheet.length()) * 0.5
	if filled is FilledSheet and filled.cover != null:
		var cover := Vector2(filled.cover.width(), filled.cover.length()) * 0.5
		half = half.max(filled.cover_at.abs() + cover)
	return half


func redraw() -> void:
	if filled is StampedPiece:
		# FilledVisual draws all of it: the cells reach past the round outline.
		mesh = null
		return
	_draw(SheetVisual.build_mesh_arrays(grid), 1.0 if sheet.pinched else 0.0)


func show_pinch(progress: float) -> void:
	if progress == 0.0:
		if _before_pinch != null:
			mesh = _before_pinch
			_before_pinch = null
		return
	if _before_pinch == null:
		_before_pinch = mesh as ArrayMesh
	_draw(_before_pinch.surface_get_arrays(0), smoothstep(0.0, 1.0, progress))
	if progress == 1.0:
		_before_pinch = null


func _draw(arrays: Array, pinch: float) -> void:
	if pinch > 0.0:
		SheetVisual.pleat(arrays, Vector2(sheet.width(), sheet.length()), pinch)
	if not holes.is_empty():
		arrays = DoughCutout.cut(arrays, holes)
		for hole in holes:
			DoughCutout.add_hole_wall(arrays, sheet, hole)
	var array_mesh := ArrayMesh.new()
	array_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh = array_mesh
