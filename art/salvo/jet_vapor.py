"""Render the Salvo's jet vapor: one puff, from its first breath to thin haze, with the factorio-art
kit's rig (camera, sun, sky and colour settings, as the Salvo's sheets use them).

Run by make_vapor.py, which packs the frames into the mod's particle sheet:

    blender -b --factory-startup -P jet_vapor.py -- OUT_DIR [SUPERSAMPLE]

Vapor is not part of the drone: it leaves the jets and stays in the air while the drone flies on, so
the game throws it as particles from the four nozzles (scripts/vapor.lua). One picture serves every
facing, since a cloud looks the same from every side; only how it moves depends on the jet.

The puff is a Cycles volume: pale vapor whose density is churning noise inside a soft ball. Light bounces inside the cloud, as in a real one, so it reads white
and not grey. Over the frames the ball swells from a tight, dense breath at the nozzle to a loose, thin cloud, rising a
little as the heat lifts it; the noise turns over as it goes, so it boils rather than just grows.
The game fades it out at the end of its life. VARIANTS puffs with different noise make the stream
irregular.

Writes OUT_DIR/vapor-V-KK.png (variant V, frame K), SUPERSAMPLE times the sprite size, and
vapor.json: the sprite size, frames and variants.
"""
import json
import math
import os
import sys
from pathlib import Path

import bpy
from mathutils import Euler, Matrix, Vector

KIT = Path(os.environ.get("FACTORIO_ART") or Path(__file__).resolve().parents[3] / "factorio-art")
sys.path.insert(0, str(KIT / "blender"))
import factorio_rig as fr                                # noqa: E402

PX = 1 / 64                                    # metres (tiles) per sprite px
TILT = math.radians(fr.CAM_TILT_DEG)
FORWARD = Vector((0.0, math.sin(TILT), -math.cos(TILT)))
SIZE = 80                                      # sprite px square: 1.25 tiles, the grown puff and a margin
FRAMES = 16
VARIANTS = 3
SAMPLES = 256                                  # a thin cloud is noisy; the denoiser does the rest
VAPOR = (0.96, 0.97, 0.99)                     # pale, a touch cool: water vapor, not smoke


def node(tree, kind, **inputs):
    n = tree.nodes.new(kind)
    for k, v in inputs.items():
        n.inputs[k].default_value = v
    return n


def math_node(tree, op, a, b=None):
    n = tree.nodes.new("ShaderNodeMath")
    n.operation = op
    for i, v in enumerate((a, b)):
        if v is None:
            continue
        if isinstance(v, (int, float)):
            n.inputs[i].default_value = v
        else:
            tree.links.new(v, n.inputs[i])
    return n.outputs[0]


def puff_material():
    """Density = grow(t) * ball^1.3 * noise above a threshold. The ball's centre, radius and the noise's
    W and strength are values on named nodes, set per frame."""
    mat = bpy.data.materials.new("FA_JetVapor")
    mat.use_nodes = True
    tree = mat.node_tree
    tree.nodes.clear()
    out = tree.nodes.new("ShaderNodeOutputMaterial")
    vol = node(tree, "ShaderNodeVolumePrincipled", Color=(*VAPOR, 1.0), Anisotropy=0.25)
    tree.links.new(vol.outputs[0], out.inputs["Volume"])

    coord = tree.nodes.new("ShaderNodeTexCoord").outputs["Object"]
    centre = tree.nodes.new("ShaderNodeCombineXYZ")
    centre.name = "centre"
    rel = tree.nodes.new("ShaderNodeVectorMath")
    rel.operation = "SUBTRACT"
    tree.links.new(coord, rel.inputs[0])
    tree.links.new(centre.outputs[0], rel.inputs[1])
    radius = tree.nodes.new("ShaderNodeValue")
    radius.name = "radius"
    # the ball's outline warped by a second, coarser noise into lumps, so no puff is a sphere
    warp = tree.nodes.new("ShaderNodeTexNoise")
    warp.name = "warp"
    warp.noise_dimensions = "4D"
    warp.inputs["Detail"].default_value = 1.0
    warp_in = tree.nodes.new("ShaderNodeVectorMath")
    warp_in.operation = "SCALE"
    warp_in.name = "warp scale"
    tree.links.new(rel.outputs[0], warp_in.inputs[0])
    tree.links.new(warp_in.outputs[0], warp.inputs["Vector"])
    centred = tree.nodes.new("ShaderNodeVectorMath")
    centred.operation = "SUBTRACT"
    centred.inputs[1].default_value = (0.5, 0.5, 0.5)
    tree.links.new(warp.outputs["Color"], centred.inputs[0])
    lumps = tree.nodes.new("ShaderNodeVectorMath")
    lumps.operation = "SCALE"
    tree.links.new(centred.outputs[0], lumps.inputs[0])
    tree.links.new(math_node(tree, "MULTIPLY", radius.outputs[0], 1.1), lumps.inputs["Scale"])
    warped = tree.nodes.new("ShaderNodeVectorMath")
    warped.operation = "ADD"
    tree.links.new(rel.outputs[0], warped.inputs[0])
    tree.links.new(lumps.outputs[0], warped.inputs[1])
    # a ball a little flattened top to bottom: vapor spreads more than it climbs
    squash = tree.nodes.new("ShaderNodeVectorMath")
    squash.operation = "MULTIPLY"
    squash.inputs[1].default_value = (1.0, 1.0, 1.15)
    tree.links.new(warped.outputs[0], squash.inputs[0])
    length = tree.nodes.new("ShaderNodeVectorMath")
    length.operation = "LENGTH"
    tree.links.new(squash.outputs[0], length.inputs[0])
    ball = math_node(tree, "SUBTRACT", 1.0, math_node(tree, "DIVIDE", length.outputs["Value"], radius.outputs[0]))
    ball = math_node(tree, "MAXIMUM", ball, 0.0)
    ball = math_node(tree, "POWER", ball, 0.8)

    noise = tree.nodes.new("ShaderNodeTexNoise")
    noise.name = "noise"
    noise.noise_dimensions = "4D"
    noise.inputs["Detail"].default_value = 2.0
    noise.inputs["Roughness"].default_value = 0.6
    noise.inputs["Distortion"].default_value = 1.0      # ragged, curling edges
    scale = tree.nodes.new("ShaderNodeVectorMath")
    scale.operation = "SCALE"
    scale.name = "noise scale"
    tree.links.new(rel.outputs[0], scale.inputs[0])
    tree.links.new(scale.outputs[0], noise.inputs["Vector"])
    wisps = math_node(tree, "MULTIPLY", math_node(tree, "SUBTRACT", noise.outputs["Fac"], 0.4), 3.5)
    wisps = math_node(tree, "MINIMUM", math_node(tree, "MAXIMUM", wisps, 0.0), 1.0)
    strength = tree.nodes.new("ShaderNodeValue")
    strength.name = "strength"
    density = math_node(tree, "MULTIPLY", math_node(tree, "MULTIPLY", ball, wisps), strength.outputs[0])
    tree.links.new(density, vol.inputs["Density"])
    return mat


def set_frame(mat, k, variant):
    """Frame k of FRAMES: t runs 0..1 over the puff's life."""
    t = k / (FRAMES - 1)
    nodes = mat.node_tree.nodes
    grow = t ** 0.55
    r = 0.14 + 0.46 * grow                       # radius in tiles: a 0.28-tile breath to a 1.2-tile cloud
    nodes["radius"].outputs[0].default_value = r
    nodes["centre"].inputs["Z"].default_value = 0.12 * t     # heat lifts it a little
    # the noise keeps its size in the cloud as it swells, so wisps grow with it
    nodes["noise scale"].inputs["Scale"].default_value = 1.0 / r
    nodes["warp scale"].inputs["Scale"].default_value = 0.6 / r
    nodes["warp"].inputs["W"].default_value = 3.1 * variant + 0.9 * t + 50.0
    nodes["noise"].inputs["W"].default_value = 7.3 * variant + 1.6 * t
    # dense at the nozzle, thinning as it spreads (the game fades the last of it)
    nodes["strength"].outputs[0].default_value = 22.0 * (1.0 - 0.5 * t) * (0.14 / r) ** 0.9


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = Path(argv[0]) if argv else Path(__file__).resolve().parent / "build-vapor"
    ss = int(argv[1]) if len(argv) > 1 else 4
    out.mkdir(parents=True, exist_ok=True)

    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    fr.create_material_library(None, None, "reflective")
    rig = fr.setup_rig(scene, {"metals": "reflective", "samples": SAMPLES, "tiles": [1, 1],
                               "anchor": "center", "supersample": ss})
    cam, ground = rig["camera"], rig["ground"]
    ground.visible_camera = False                          # as in a main pass
    ground.is_shadow_catcher = False
    ground.location.z = -1.7                               # the nozzles hover 2.4 tiles up; vapor sits lower
    cam.data.sensor_fit = "HORIZONTAL"
    cam.data.ortho_scale = SIZE * PX
    cam.matrix_world = Matrix.Translation(-FORWARD * 40.0) @ Euler((TILT, 0.0, 0.0), "XYZ").to_matrix().to_4x4()
    scene.render.resolution_x = scene.render.resolution_y = SIZE * ss
    scene.render.pixel_aspect_x = scene.render.pixel_aspect_y = 1.0
    scene.render.film_transparent = True
    scene.cycles.volume_step_rate = 0.5                     # fine steps through a small, thin cloud
    scene.cycles.use_denoising = True
    scene.cycles.volume_bounces = 4                         # light bounces inside it, so it reads white
    scene.cycles.max_bounces = max(scene.cycles.max_bounces, 6)

    bpy.ops.mesh.primitive_cube_add(size=1.4, location=(0.0, 0.0, 0.0))
    domain = bpy.context.active_object
    domain.name = "vapor"
    domain.visible_shadow = True                          # the cloud shades its own underside
    mat = puff_material()
    domain.data.materials.append(mat)

    files = []
    for v in range(VARIANTS):
        row = []
        for k in range(FRAMES):
            set_frame(mat, k, v)
            name = f"vapor-{v}-{k:02d}.png"
            scene.render.filepath = str(out / name)
            bpy.ops.render.render(write_still=True)
            row.append(name)
        files.append(row)
    (out / "vapor.json").write_text(json.dumps({"size": SIZE, "supersample": ss, "frames": FRAMES,
                                                "variants": VARIANTS, "files": files}, indent=1))


main()
