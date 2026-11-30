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
var _texture: ImageTexture
var _material := ShaderMaterial.new()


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


func redraw() -> void:
	var array_mesh := ArrayMesh.new()
	array_mesh.add_surface_from_arrays(
		Mesh.PRIMITIVE_TRIANGLES, SheetVisual.build_mesh_arrays(grid)
	)
	mesh = array_mesh
