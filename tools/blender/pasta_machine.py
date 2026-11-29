"""Build the hand-cranked pasta machine and export it as a glTF binary.

Run headless through scripts/build_assets.sh, not by hand:
    blender --background --factory-startup --python tools/blender/pasta_machine.py -- <out.glb>

Blender axes: X runs along the rollers (crank on +X, dial on -X), -Y is the
front where the sheet comes out, +Y is the back where it waits, Z is up, and the
bench top is Z = 0. The glTF export turns this into Godot axes: X stays X, Z
becomes Y (up), and -Y (front) becomes +Z.

Parts that game code moves are separate objects with their origin on their axis.
Godot finds them by these names: RollerFront, RollerBack, Crank (with the child
CrankKnob), Dial, and the empty Nip at the center of the roller gap. The rollers
sit side by side with a vertical gap: the sheet goes in at the top and comes out
at the bottom. The crank turns the front roller.

Dimensions are in meters. The roller width is the published 150 mm. Values
marked ESTIMATE come from photos of the Marcato Atlas 150, not from a
specification or a measurement.
"""

import math
import sys

import bpy

ROLLER_LENGTH = 0.150
ROLLER_RADIUS = 0.016  # ESTIMATE
NIP_HEIGHT = 0.105  # ESTIMATE: center of the roller gap above the bench top
PLATE_THICKNESS = 0.012  # ESTIMATE
PLATE_X = ROLLER_LENGTH / 2.0 + 0.006 + PLATE_THICKNESS / 2.0
PLATE_DEPTH = 0.090  # ESTIMATE
PLATE_TOP = 0.135  # ESTIMATE
RAIL_WIDTH = 0.024  # ESTIMATE
BASE_DEPTH = 0.135  # ESTIMATE
BASE_THICKNESS = 0.012  # ESTIMATE
WALL_THICKNESS = 0.006  # ESTIMATE
LID_THICKNESS = 0.005  # ESTIMATE
SLOT_WIDTH = 0.014  # ESTIMATE: room for dough folded to about 10 mm
CRANK_ARM = 0.110  # ESTIMATE: hub axis to handle axis
CRANK_ROD_RADIUS = 0.004  # ESTIMATE
HANDLE_LENGTH = 0.060  # ESTIMATE
HANDLE_RADIUS = 0.011  # ESTIMATE
DIAL_RADIUS = 0.018  # ESTIMATE
DIAL_LENGTH = 0.022  # ESTIMATE


def _material(name, color, metallic, roughness):
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    shader = material.node_tree.nodes["Principled BSDF"]
    shader.inputs["Base Color"].default_value = (*color, 1.0)
    shader.inputs["Metallic"].default_value = metallic
    shader.inputs["Roughness"].default_value = roughness
    return material


def _finish(obj, material, bevel=0.0):
    obj.data.materials.append(material)
    if bevel > 0.0:
        modifier = obj.modifiers.new("Bevel", "BEVEL")
        modifier.width = bevel
        modifier.segments = 3
    bpy.ops.object.shade_smooth()
    return obj


def _box(name, size, location, material, bevel=0.002):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=location)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return _finish(obj, material, bevel)


def _cylinder_x(name, radius, length, location, material, vertices=48):
    """A cylinder whose axis runs along X, with its origin on that axis."""
    bpy.ops.mesh.primitive_cylinder_add(
        vertices=vertices,
        radius=radius,
        depth=length,
        location=location,
        rotation=(0.0, math.pi / 2.0, 0.0),
    )
    obj = bpy.context.active_object
    obj.name = name
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=False)
    return _finish(obj, material)


def _join(name, parts):
    bpy.ops.object.select_all(action="DESELECT")
    for part in parts:
        for modifier in part.modifiers:
            bpy.context.view_layer.objects.active = part
            bpy.ops.object.modifier_apply(modifier=modifier.name)
        part.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    joined = bpy.context.active_object
    joined.name = name
    return joined


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    chrome = _material("Chrome", (0.78, 0.80, 0.83), 1.0, 0.18)
    roller_steel = _material("RollerSteel", (0.70, 0.71, 0.72), 1.0, 0.32)
    handle_wood = _material("Handle", (0.55, 0.36, 0.20), 0.0, 0.6)

    # Static body. Two rails under the side plates stand on the bench; between
    # them the bench is open, so the sheet falls from the rollers to the bench.
    # Front and back walls and two lids cover the rollers and leave a slot on top
    # where the sheet goes in.
    parts = []
    for side in (-1.0, 1.0):
        parts.append(
            _box(
                "Rail",
                (RAIL_WIDTH, BASE_DEPTH, BASE_THICKNESS),
                (side * PLATE_X, 0.0, BASE_THICKNESS / 2.0),
                chrome,
            )
        )
    plate_height = PLATE_TOP - BASE_THICKNESS
    for side in (-1.0, 1.0):
        parts.append(
            _box(
                "Plate",
                (PLATE_THICKNESS, PLATE_DEPTH, plate_height),
                (side * PLATE_X, 0.0, BASE_THICKNESS + plate_height / 2.0),
                chrome,
                bevel=0.004,
            )
        )
    cover_span = 2.0 * PLATE_X - PLATE_THICKNESS
    wall_y = 2.0 * ROLLER_RADIUS + 0.006
    wall_bottom = NIP_HEIGHT - ROLLER_RADIUS
    wall_height = PLATE_TOP - wall_bottom
    lid_depth = wall_y + WALL_THICKNESS / 2.0 - SLOT_WIDTH / 2.0
    for side in (-1.0, 1.0):
        parts.append(
            _box(
                "Wall",
                (cover_span, WALL_THICKNESS, wall_height),
                (0.0, side * wall_y, wall_bottom + wall_height / 2.0),
                chrome,
                bevel=0.002,
            )
        )
        parts.append(
            _box(
                "Lid",
                (cover_span, lid_depth, LID_THICKNESS),
                (
                    0.0,
                    side * (SLOT_WIDTH / 2.0 + lid_depth / 2.0),
                    PLATE_TOP - LID_THICKNESS / 2.0,
                ),
                chrome,
                bevel=0.0015,
            )
        )
    hub_x = PLATE_X + PLATE_THICKNESS / 2.0 + 0.012
    parts.append(
        _cylinder_x(
            "CrankSocket",
            0.012,
            0.010,
            (PLATE_X + PLATE_THICKNESS / 2.0 + 0.005, -ROLLER_RADIUS, NIP_HEIGHT),
            chrome,
        )
    )
    # The clamp hangs past the bench edge on the crank side and grips under it.
    rail_outer = PLATE_X + RAIL_WIDTH / 2.0
    parts.append(
        _box("ClampPost", (0.010, 0.030, 0.066), (rail_outer + 0.005, 0.0, -0.023), chrome)
    )
    parts.append(
        _box("ClampJaw", (0.040, 0.030, 0.008), (rail_outer - 0.010, 0.0, -0.052), chrome)
    )
    _join("Body", parts)

    # The two rollers sit side by side; the gap between them is vertical, so the
    # sheet goes in from the top and comes out at the bottom.
    for name, y in (("RollerFront", -ROLLER_RADIUS), ("RollerBack", ROLLER_RADIUS)):
        _cylinder_x(name, ROLLER_RADIUS, ROLLER_LENGTH, (0.0, y, NIP_HEIGHT), roller_steel)

    # Crank: origin on the front roller axis, the arm points up (+Z) at rest.
    hub = (hub_x, -ROLLER_RADIUS, NIP_HEIGHT)
    bpy.ops.object.empty_add(type="PLAIN_AXES", location=hub)
    crank = bpy.context.active_object
    crank.name = "Crank"
    rod = _box(
        "CrankArm",
        (2.0 * CRANK_ROD_RADIUS, 2.0 * CRANK_ROD_RADIUS, CRANK_ARM),
        (hub_x + 0.004, -ROLLER_RADIUS, NIP_HEIGHT + CRANK_ARM / 2.0),
        chrome,
        bevel=0.0015,
    )
    rod.parent = crank
    rod.matrix_parent_inverse = crank.matrix_world.inverted()
    knob = _cylinder_x(
        "CrankKnob",
        HANDLE_RADIUS,
        HANDLE_LENGTH,
        (hub_x + 0.008 + HANDLE_LENGTH / 2.0, -ROLLER_RADIUS, NIP_HEIGHT + CRANK_ARM),
        handle_wood,
        vertices=24,
    )
    knob.parent = crank
    knob.matrix_parent_inverse = crank.matrix_world.inverted()

    # Dial on the other side, above the gap, with a notch.
    dial_x = -(PLATE_X + PLATE_THICKNESS / 2.0 + DIAL_LENGTH / 2.0)
    dial_z = NIP_HEIGHT + ROLLER_RADIUS
    dial = _cylinder_x("Dial", DIAL_RADIUS, DIAL_LENGTH, (dial_x, 0.0, dial_z), chrome)
    notch = _box(
        "DialNotch",
        (0.004, 0.003, 0.010),
        (dial_x - DIAL_LENGTH / 2.0, 0.0, dial_z + DIAL_RADIUS * 0.6),
        handle_wood,
        bevel=0.0,
    )
    notch.parent = dial
    notch.matrix_parent_inverse = dial.matrix_world.inverted()

    bpy.ops.object.empty_add(type="PLAIN_AXES", location=(0.0, 0.0, NIP_HEIGHT))
    bpy.context.active_object.name = "Nip"


def export(path):
    bpy.ops.object.select_all(action="DESELECT")
    result = bpy.ops.export_scene.gltf(
        filepath=path,
        export_format="GLB",
        export_apply=True,
        export_yup=True,
        export_extras=False,
        export_cameras=False,
        export_lights=False,
    )
    # A cancelled export raises nothing and would leave an old file in place.
    if result != {"FINISHED"}:
        raise SystemExit("FAIL: glTF export returned " + str(result))


def main():
    args = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    if len(args) != 1:
        raise SystemExit("FAIL: usage is pasta_machine.py -- <out.glb>")
    build()
    export(args[0])
    print("PASS: exported " + args[0])


main()
