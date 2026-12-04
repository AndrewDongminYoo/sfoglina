"""Build the pastry workbench and cutting knife for the Godot workshop.

Use meters and the same axes as pasta_machine.py. The worktop is at Z = 0.
The knife tip is at the origin and its handle extends along Blender -Y, which
becomes Godot +Z. These are the interaction planes in the game.
"""

import math
import sys
from pathlib import Path

import bpy
import numpy as np

BENCH_WIDTH = 0.5
BENCH_LENGTH = 1.4
TOP_THICKNESS = 0.02


def _material(name, color, roughness, metallic=0.0):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    shader = material.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (*color, 1.0)
    shader.inputs["Metallic"].default_value = metallic
    shader.inputs["Roughness"].default_value = roughness
    return material


def _surface(name, size, location, material, bevel):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=location)
    obj = bpy.context.object
    obj.name = name
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.data.materials.append(material)
    edges = obj.modifiers.new("Eased edges", "BEVEL")
    edges.width = bevel
    edges.segments = 3
    edges.harden_normals = True
    return obj


def _noise(rng, width, height, across, along):
    grid = rng.random((along, across), dtype=np.float32) - 0.5
    x = np.linspace(0.0, across - 1, width)
    y = np.linspace(0.0, along - 1, height)
    rows = [np.interp(x, np.arange(across), row) for row in grid]
    return np.stack(
        [np.interp(y, np.arange(along), column) for column in np.array(rows).T],
        axis=1,
    )


def _beech_material():
    # Bake the grain into a packed image because glTF only reads texture inputs.
    width, height = 512, 1024
    rng = np.random.default_rng(81)
    bands = _noise(rng, width, height, 48, 7)
    pores = _noise(rng, width, height, 248, 90)
    phase = np.linspace(0.0, 191.0, width)[None, :] + bands * 2.4
    grain = bands * 0.19 + pores * 0.07 + np.sin(phase) * 0.015
    board_edges = (0, 113, 249, 388, width)
    for left, right, tone in zip(board_edges, board_edges[1:], (0.015, -0.017, 0.008, -0.008)):
        grain[:, left:right] += tone
        if left:
            grain[:, left - 1 : left + 1] -= 0.026

    pixels = np.ones((height, width, 4), dtype=np.float32)
    pixels[:, :, :3] = np.array((0.60, 0.43, 0.28)) + grain[:, :, None]
    image = bpy.data.images.new("Oiled beech grain", width=width, height=height, alpha=False)
    image.pixels.foreach_set(pixels.ravel())
    image.pack()
    wood = _material("Oiled beech", (0.33, 0.18, 0.084), 0.69)
    texture = wood.node_tree.nodes.new("ShaderNodeTexImage")
    texture.image = image
    shader = wood.node_tree.nodes["Principled BSDF"]
    wood.node_tree.links.new(texture.outputs["Color"], shader.inputs["Base Color"])
    return wood


def _workbench():
    wood = _beech_material()
    frame = _material("Beech end grain", (0.225, 0.125, 0.060), 0.74)
    top = _surface(
        "Worktop",
        (BENCH_WIDTH, BENCH_LENGTH, TOP_THICKNESS),
        (0.0, 0.0, -TOP_THICKNESS / 2.0),
        wood,
        0.0015,
    )
    top.data.materials.append(frame)
    # The full long grain goes on the faces used to roll and cut pasta.
    for polygon in top.data.polygons:
        if abs(polygon.normal.z) < 0.5:
            polygon.material_index = 1
            continue
        for index in polygon.loop_indices:
            vertex = top.data.vertices[top.data.loops[index].vertex_index].co
            top.data.uv_layers.active.data[index].uv = (
                vertex.x / BENCH_WIDTH + 0.5,
                vertex.y / BENCH_LENGTH + 0.5,
            )

    # Inset the frame so the roller clamp has access to the right edge.
    for x in (-0.169, 0.169):
        _surface("Long apron", (0.026, 1.27, 0.060), (x, 0.0, -0.050), frame, 0.0025)
        for y in (-0.607, 0.607):
            _surface("Leg", (0.045, 0.045, 0.66), (x, y, -0.348), frame, 0.003)
    for y in (-0.607, 0.607):
        _surface("End apron", (0.338, 0.028, 0.060), (0.0, y, -0.050), frame, 0.0025)


def _section_mesh(name, sections, materials):
    count = len(sections[0])
    vertices = [point for section in sections for point in section]
    faces = [tuple(reversed(range(count)))]
    for start in range(0, len(vertices) - count, count):
        for index in range(count):
            following = (index + 1) % count
            faces.append(
                (start + index, start + following, start + count + following, start + count + index)
            )
    faces.append(tuple(range(len(vertices) - count, len(vertices))))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(vertices, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    for material in materials:
        mesh.materials.append(material)
    return obj


def _knife():
    steel = _material("Satin stainless steel", (0.51, 0.54, 0.56), 0.31, 0.92)
    edge = _material("Polished edge", (0.66, 0.69, 0.70), 0.18, 0.95)
    walnut = _material("Oiled walnut handle", (0.18, 0.079, 0.036), 0.52)
    sections = []
    # Each section describes the spine, the shoulder of the bevel, and the edge.
    for length, bottom, top, half in (
        (0.0, 0.0, 0.0002, 0.00006),
        (0.011, 0.0010, 0.012, 0.00043),
        (0.026, 0.0005, 0.019, 0.00067),
        (0.068, 0.0002, 0.022, 0.00083),
        (0.090, 0.0020, 0.020, 0.00083),
    ):
        shoulder = min(bottom + 0.0035, (top + bottom) / 2)
        thin = min(0.00011, half * 0.5)
        sections.append(
            [
                (x, -length, z)
                for x, z in (
                    (half, top), (-half, top), (-half, shoulder), (-thin, bottom),
                    (thin, bottom), (half, shoulder),
                )
            ]
        )
    blade = _section_mesh("Blade", sections, (steel, edge))
    for face in blade.data.polygons[1:-1]:
        if (face.index - 1) % 6 in (2, 3, 4):
            face.material_index = 1

    sections = []
    angles = [math.tau * step / 20 for step in range(20)]
    for length, half_x, half_z in (
        (0.087, 0.003, 0.005), (0.094, 0.0061, 0.0075),
        (0.116, 0.0068, 0.0085), (0.156, 0.0064, 0.0080),
        (0.172, 0.0062, 0.0078), (0.178, 0.0048, 0.0062), (0.180, 0.001, 0.002),
    ):
        sections.append(
            [
                (half_x * math.cos(angle), -length, 0.013 + half_z * math.sin(angle))
                for angle in angles
            ]
        )
    handle = _section_mesh("Walnut handle", sections, (walnut,))
    for face in handle.data.polygons:
        face.use_smooth = True
    for length, depth in ((0.115, 0.0137), (0.155, 0.0131)):
        bpy.ops.mesh.primitive_cylinder_add(
            vertices=24,
            radius=0.00165,
            depth=depth,
            location=(0.0, -length, 0.013),
            rotation=(0.0, math.pi / 2, 0.0),
        )
        rivet = bpy.context.object
        rivet.name = "Flush rivet"
        rivet.data.materials.append(edge)


def main():
    args = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    if len(args) != 1:
        raise SystemExit("FAIL: usage is workshop_props.py -- <assets-directory>")
    output = Path(args[0])
    for name, build in (("workbench", _workbench), ("pasta_knife", _knife)):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        build()
        path = output / (name + ".glb")
        result = bpy.ops.export_scene.gltf(
            filepath=str(path),
            export_format="GLB",
            export_apply=True,
            export_yup=True,
            export_extras=False,
            export_cameras=False,
            export_lights=False,
        )
        if result != {"FINISHED"}:
            raise SystemExit("FAIL: glTF export returned " + str(result))
        print("PASS: exported " + str(path))


if __name__ == "__main__":
    main()
