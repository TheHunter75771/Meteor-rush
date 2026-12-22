"""Makes the mining drone's painted model light enough for the game.

The model from Meshy (DroneBase.glb) has about a million triangles and a 4096
texture. This makes a copy with few triangles and bakes the paint onto it:

    python scripts/bake-drone.py path/to/DroneBase.glb out/DroneBody.glb

It needs Blender's Python module (pip install bpy). scripts/paint-drones.py then
paints the result once for every drone skin.
"""

import math
import sys

import bpy  # noqa: F401  first: it makes mathutils importable
from mathutils import Matrix, Vector

TRIANGLES = 13000  # Roblox allows 20,000 in one mesh
PIXELS = 1024
WIDTH = 7.6  # studs from side to side, before Config.Drones.Size
# Meshy left the motors floating in their guards. A cross of bars holds each one:
# right, up and back of its middle, in the game's axes.
MOTORS = [(-2.37, 0.75, -2.02), (2.37, 0.75, -2.02), (-2.6, 1.55, 2.26), (2.6, 1.55, 2.26)]
SPOKE = (1.74, 0.13, 0.12)

source, target = sys.argv[1:3]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=source)
meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
bpy.ops.object.select_all(action="DESELECT")
for o in meshes:
    o.select_set(True)
bpy.context.view_layer.objects.active = meshes[0]
bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
if len(meshes) > 1:
    bpy.ops.object.join()
bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
high = bpy.context.view_layer.objects.active
# Into the game's own frame: studs, middle at zero and looking along -Z (Blender's +Y).
corners = [Vector(c) for c in high.bound_box]
middle = (corners[0] + corners[6]) / 2
scale = WIDTH / high.dimensions.x
high.data.transform(Matrix.Rotation(math.pi, 4, "Z") @ Matrix.Scale(scale, 4) @ Matrix.Translation(-middle))
high.data.update()
print("triangles", len(high.data.polygons), "size", tuple(high.dimensions))

low = high.copy()
low.data = high.data.copy()
low.name = low.data.name = "DroneBody"
bpy.context.collection.objects.link(low)
bpy.ops.object.select_all(action="DESELECT")
low.select_set(True)
bpy.context.view_layer.objects.active = low
# Meshy cuts the mesh along its texture's seams. Close those first, or it tears.
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.mesh.remove_doubles(threshold=1e-5)
bpy.ops.object.mode_set(mode="OBJECT")
fewer = low.modifiers.new("Fewer", "DECIMATE")
fewer.ratio = TRIANGLES / len(low.data.polygons)
bpy.ops.object.modifier_apply(modifier="Fewer")
for x, y, z in MOTORS:
    for angle in (45, 135):
        bpy.ops.mesh.primitive_cube_add(size=1, location=(x, -z, y), rotation=(0, 0, math.radians(angle)))
        bar = bpy.context.view_layer.objects.active
        bar.scale = SPOKE
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        bpy.ops.object.select_all(action="DESELECT")
        bar.select_set(True)
        low.select_set(True)
        bpy.context.view_layer.objects.active = low
        bpy.ops.object.join()
bpy.ops.object.shade_smooth_by_angle(angle=0.7)
bpy.ops.object.mode_set(mode="EDIT")
bpy.ops.mesh.select_all(action="SELECT")
bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.004)
bpy.ops.object.mode_set(mode="OBJECT")
print("now", len(low.data.polygons))

# The old paint as pure light, so the bake takes its color and nothing else.
for material in high.data.materials:
    nodes, links = material.node_tree.nodes, material.node_tree.links
    shader = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")
    paint = shader.inputs["Base Color"].links[0].from_socket
    glow = nodes.new("ShaderNodeEmission")
    links.new(paint, glow.inputs["Color"])
    output = next(n for n in nodes if n.type == "OUTPUT_MATERIAL")
    links.new(glow.outputs["Emission"], output.inputs["Surface"])

image = bpy.data.images.new("DronePaint", PIXELS, PIXELS)
material = bpy.data.materials.new("Drone")
material.use_nodes = True
nodes, links = material.node_tree.nodes, material.node_tree.links
picture = nodes.new("ShaderNodeTexImage")
picture.image = image
nodes.active = picture
low.data.materials.clear()
low.data.materials.append(material)

scene = bpy.context.scene
scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = 4
bake = scene.render.bake
bake.use_selected_to_active = True
bake.cage_extrusion = max(low.dimensions) * 0.01
bake.max_ray_distance = max(low.dimensions) * 0.03
bake.margin = 8
bpy.ops.object.select_all(action="DESELECT")
high.select_set(True)
low.select_set(True)
bpy.context.view_layer.objects.active = low
bpy.ops.object.bake(type="EMIT")

# Soft shadows in the corners, which paint-drones.py puts under its own colors.
shade = bpy.data.images.new("DroneShade", PIXELS, PIXELS)
picture.image = shade
bake.use_selected_to_active = False
scene.cycles.samples = 48
bpy.data.objects.remove(high)
bpy.ops.object.bake(type="AO")
shade.filepath_raw = target.replace(".glb", "-shade.png")
shade.file_format = "PNG"
shade.save()
picture.image = image

shader = next(n for n in nodes if n.type == "BSDF_PRINCIPLED")
shader.inputs["Roughness"].default_value = 0.5
links.new(picture.outputs["Color"], shader.inputs["Base Color"])
image.pack()
low.select_set(True)
bpy.ops.export_scene.gltf(filepath=target, use_selection=True, export_image_format="AUTO")
