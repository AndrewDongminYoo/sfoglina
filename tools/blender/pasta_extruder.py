"""Build a low-profile Arcobaleno-style commercial desktop pasta extruder with a brass die.

Uses meters and the same axes as pasta_machine.py: base rests on Z = 0, front extrusion
barrel and brass die face Blender -Y (Godot +Z). A `Nozzle` empty marks the die exit face.
"""

import math
import sys
from pathlib import Path

import bpy


def _material(name, color, roughness, metallic=0.0):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    shader = material.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (*color, 1.0)
    shader.inputs["Metallic"].default_value = metallic
    shader.inputs["Roughness"].default_value = roughness
    return material


def _box(name, size, location, material, bevel=0.003):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=location)
    obj = bpy.context.object
    obj.name = name
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.data.materials.append(material)
    if bevel > 0.0:
        mod = obj.modifiers.new("Bevel", "BEVEL")
        mod.width = bevel
        mod.segments = 3
        mod.harden_normals = True
    return obj


def _cyl(name, radius, depth, location, rotation, material, vertices=36):
    bpy.ops.mesh.primitive_cylinder_add(
        vertices=vertices,
        radius=radius,
        depth=depth,
        location=location,
        rotation=rotation,
    )
    obj = bpy.context.object
    obj.name = name
    obj.data.materials.append(material)
    return obj


def _build_extruder():
    steel = _material("Brushed stainless", (0.64, 0.66, 0.68), 0.30, 0.90)
    dark_steel = _material("Dark stainless", (0.28, 0.30, 0.32), 0.42, 0.85)
    brass = _material("Machined brass die", (0.78, 0.58, 0.22), 0.24, 0.92)
    brass_dark = _material("Brass recess", (0.45, 0.32, 0.12), 0.38, 0.88)
    rubber = _material("Rubber feet", (0.08, 0.08, 0.09), 0.82, 0.0)
    lid_clear = _material("Acrylic lid frame", (0.82, 0.86, 0.88), 0.16, 0.10)
    switch_green = _material("Power switch", (0.14, 0.56, 0.24), 0.35, 0.0)
    switch_red = _material("Stop switch", (0.72, 0.14, 0.14), 0.35, 0.0)

    # Low-profile commercial footprint: 15 cm wide x 24 cm deep x 22 cm tall.
    for x in (-0.058, 0.058):
        for y in (-0.095, 0.095):
            _cyl("Foot", 0.011, 0.014, (x, y, 0.007), (0.0, 0.0, 0.0), rubber, 20)

    # Main stainless housing (low, sturdy horizontal chassis).
    _box("Chassis", (0.150, 0.230, 0.165), (0.0, 0.010, 0.096), steel, 0.004)
    # Recessed lower skirt panel.
    _box("FrontPanel", (0.136, 0.008, 0.145), (0.0, -0.103, 0.096), dark_steel, 0.0015)

    # Top rectangular mixing hopper with rim and acrylic safety lid frame.
    _box("HopperWallBack", (0.134, 0.010, 0.068), (0.0, 0.068, 0.210), steel, 0.002)
    _box("HopperWallFront", (0.134, 0.010, 0.068), (0.0, -0.068, 0.210), steel, 0.002)
    _box("HopperWallLeft", (0.010, 0.144, 0.068), (-0.062, 0.0, 0.210), steel, 0.002)
    _box("HopperWallRight", (0.010, 0.144, 0.068), (0.062, 0.0, 0.210), steel, 0.002)
    _box("HopperFloor", (0.118, 0.130, 0.010), (0.0, 0.0, 0.180), dark_steel, 0.001)
    _box("HopperLid", (0.142, 0.152, 0.006), (0.0, 0.0, 0.247), lid_clear, 0.0015)

    # Side ventilation slots and start/stop control buttons on the right cheek.
    for i in range(4):
        _box(
            f"Vent{i}",
            (0.004, 0.055, 0.006),
            (0.075, 0.045, 0.055 + i * 0.016),
            dark_steel,
            0.0008,
        )
    _cyl(
        "StartSwitch",
        0.009,
        0.008,
        (0.076, -0.055, 0.115),
        (0.0, math.pi / 2.0, 0.0),
        switch_green,
        24,
    )
    _cyl(
        "StopSwitch",
        0.009,
        0.008,
        (0.076, -0.055, 0.085),
        (0.0, math.pi / 2.0, 0.0),
        switch_red,
        24,
    )

    # Horizontal stainless extrusion barrel protruding forward (Blender -Y -> Godot +Z).
    nozzle_z = 0.125
    _cyl(
        "Barrel",
        0.032,
        0.055,
        (0.0, -0.130, nozzle_z),
        (math.pi / 2.0, 0.0, 0.0),
        steel,
        40,
    )
    # Heavy machined brass locking ring and die face.
    _cyl(
        "BrassCollar",
        0.037,
        0.026,
        (0.0, -0.166, nozzle_z),
        (math.pi / 2.0, 0.0, 0.0),
        brass,
        40,
    )
    # Knurled lugs around the brass locking ring for realistic Arcobaleno silhouette.
    for step in range(8):
        angle = math.tau * step / 8.0
        lx = math.cos(angle) * 0.038
        lz = nozzle_z + math.sin(angle) * 0.038
        _cyl(
            f"BrassLug{step}",
            0.0045,
            0.022,
            (lx, -0.166, lz),
            (math.pi / 2.0, 0.0, 0.0),
            brass,
            12,
        )
    # Recessed brass die face with visible dark extrusion holes.
    _cyl(
        "BrassDieFace",
        0.028,
        0.008,
        (0.0, -0.180, nozzle_z),
        (math.pi / 2.0, 0.0, 0.0),
        brass_dark,
        36,
    )
    hole_dark = _material("Die hole interior", (0.04, 0.03, 0.02), 0.9, 0.1)
    hole_positions = [(-0.015 + i * 0.0043, 0.005 if i % 2 == 0 else -0.005) for i in range(8)]
    for idx, (hx, hz) in enumerate(hole_positions):
        _cyl(
            f"DieHole{idx}",
            0.0021,
            0.004,
            (hx, -0.184, nozzle_z + hz),
            (math.pi / 2.0, 0.0, 0.0),
            hole_dark,
            14,
        )

    # Empty marker at the exact center of the brass die exit face.
    bpy.ops.object.empty_add(type="PLAIN_AXES", location=(0.0, -0.185, nozzle_z))
    nozzle = bpy.context.object
    nozzle.name = "Nozzle"


def main():
    args = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    if len(args) != 1:
        raise SystemExit("FAIL: usage is pasta_extruder.py -- <output.glb>")
    destination = Path(args[0])
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _build_extruder()
    result = bpy.ops.export_scene.gltf(
        filepath=str(destination),
        export_format="GLB",
        export_apply=True,
        export_yup=True,
        export_extras=False,
        export_cameras=False,
        export_lights=False,
    )
    if result != {"FINISHED"}:
        raise SystemExit("FAIL: glTF export returned " + str(result))
    print("PASS: exported " + str(destination))


if __name__ == "__main__":
    main()
