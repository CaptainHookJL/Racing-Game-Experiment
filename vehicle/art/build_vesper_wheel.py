"""Build the matching Vesper alloy and tyre with Blender 4.3.

The wheel centre is at the origin and the outward face is along Godot +X.
"""

from math import cos, sin, tau
from pathlib import Path

import bmesh
import bpy


bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)


def material(name, color, rough, metallic=0.0):
    asset = bpy.data.materials.new(name)
    asset.use_nodes = True
    shader = asset.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*color, 1.0)
    shader.inputs["Roughness"].default_value = rough
    shader.inputs["Metallic"].default_value = metallic
    return asset


RUBBER = material("Graphite sidewall", (.021, .025, .03), .88)
TREAD = material("Milled tread", (.013, .017, .022), .95)
GROOVE = material("Recessed sipe", (.005, .006, .008), .96)
LIP = material("Machined alloy edge", (.40, .46, .54), .23, .85)
SPOKE = material("Graphite alloy spokes", (.18, .22, .32), .33, .72)
HUB = material("Dark hub hardware", (.062, .075, .096), .49, .62)
DISC = material("Brake disc", (.13, .16, .19), .42, .85)


def polar(axial, radius, angle):
    return (axial, radius * sin(angle), radius * cos(angle))


def mesh(name, vertices, faces, palette, bands=None, smooth=True, closed=True):
    data = bpy.data.meshes.new(name)
    data.from_pydata([(x, -z, y) for x, y, z in vertices], [], faces)
    for mat in palette:
        data.materials.append(mat)
    for face in data.polygons:
        face.use_smooth = smooth
        if bands is not None:
            face.material_index = bands[face.index]
    if closed:
        topology = bmesh.new()
        topology.from_mesh(data)
        bmesh.ops.recalc_face_normals(topology, faces=topology.faces)
        topology.to_mesh(data)
        topology.free()
    data.update()
    obj = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(obj)


def ring(name, profile, palette, segments=48, materials=None):
    points = [polar(x, radius, angle * tau / segments)
              for x, radius in profile for angle in range(segments)]
    faces = []
    for band in range(len(profile)):
        a = band * segments
        b = ((band + 1) % len(profile)) * segments
        for j in range(segments):
            k = (j + 1) % segments
            faces.append((a + j, a + k, b + k, b + j))
    bands = None if materials is None else [mat for mat in materials for _ in range(segments)]
    mesh(name, points, faces, palette, bands)


ring("Shaped low-profile radial", [
    (-.101, .222), (-.115, .252), (-.113, .288), (-.103, .310),
    (-.074, .320), (.074, .320), (.103, .310), (.113, .288),
    (.115, .252), (.101, .222), (.080, .219), (-.080, .219),
], [RUBBER, TREAD], materials=[0, 0, 0, 1, 1, 1, 0, 0, 0, 0, 0, 0])

# The axial steps carry twin shoulder rows and a zigzag across the crown.
tread_points = []
tread_faces = []
for row in range(40):
    angle = row * tau / 40
    for side in (-1, 1):
        for start, end, slant in [(.007, .052, .073), (.058, .073, -.040), (.077, .098, -.045)]:
            offset = len(tread_points)
            start_radius = .3209 - max(0.0, abs(start) - .074) * .34
            end_radius = .3209 - max(0.0, abs(end) - .074) * .34
            for axial, radius, phase in [(start, start_radius, 0.0), (end, end_radius, slant),
                                         (end, end_radius, slant + .022), (start, start_radius, .022)]:
                tread_points.append(polar(side * axial, radius, angle + phase))
            order = (0, 1, 2, 3) if side > 0 else (3, 2, 1, 0)
            tread_faces.append(tuple(offset + i for i in order))
mesh("Chevron and shoulder tread cuts", tread_points, tread_faces, [GROOVE], smooth=False, closed=False)

ring("Stepped and polished rim barrel", [
    (-.103, .199), (-.105, .225), (-.087, .231), (.091, .231),
    (.109, .231), (.122, .222), (.122, .210), (.110, .206),
    (.097, .211), (-.093, .208),
], [SPOKE, LIP], materials=[1, 1, 0, 0, 1, 1, 1, 0, 0, 0])
ring("Vented backing disc", [
    (-.031, .025), (-.031, .161), (-.021, .168),
    (.006, .168), (.012, .160), (.012, .025),
], [DISC], segments=32)
ring("Hub ring", [
    (.017, .012), (.018, .081), (.052, .081),
    (.062, .064), (.067, .014), (.038, .010),
], [HUB], segments=32)

# Six curved split spokes, with a machined ridge and a chamfered outer sweep.
spoke_vertices = []
spoke_faces = []
bands = []
for spoke in range(6):
    theta = tau * spoke / 6
    for split in (-1, 1):
        outline = [
            (.064, -.12), (.098, -.125), (.149, -.100), (.212, -.082),
            (.216, .02), (.163, .065), (.104, .115), (.064, .112),
        ]
        offset = len(spoke_vertices)
        dish = [(.029, 0.0), (.051, .002), (.080, .001), (.100, 0.0),
                (.100, 0.0), (.083, .003), (.054, .002), (.029, 0.0)]
        for backing in (0.0, .012):
            for (radius, span), (axial, bevel) in zip(outline, dish):
                angle = theta + split * (span * .34 + (radius - .035) * 1.13)
                spoke_vertices.append(polar(axial + bevel - backing, radius, angle))
        spoke_faces.append(tuple(offset + i for i in range(8)))
        spoke_faces.append(tuple(offset + i for i in range(15, 7, -1)))
        bands.extend([0, 0])
        for side in range(8):
            other = (side + 1) % 8
            spoke_faces.append((offset + side, offset + other, offset + other + 8, offset + side + 8))
            bands.append(1 if side in (1, 2, 3) else 0)
mesh("Directional six split-spoke alloy", spoke_vertices, spoke_faces, [SPOKE, LIP], bands)


def bolts():
    points = []
    faces = []
    for bolt in range(5):
        angle = tau * bolt / 5
        _, y, z = polar(0.0, .045, angle)
        offset = len(points)
        for axial, radius in [(.055, .0114), (.074, .0098)]:
            for i in range(6):
                da = tau * i / 6
                points.append((axial, y + radius * sin(da), z + radius * cos(da)))
        faces.extend([tuple(offset + i for i in range(6)),
                      tuple(offset + i for i in range(11, 5, -1))])
        for i in range(6):
            k = (i + 1) % 6
            faces.append((offset + i, offset + k, offset + k + 6, offset + i + 6))
    return points, faces


points, faces = bolts()
mesh("Five exposed wheel fasteners", points, faces, [LIP], smooth=False)
bpy.ops.export_scene.gltf(
    filepath=str(Path(__file__).with_name("vesper_wheel.glb")),
    export_format="GLB",
    export_yup=True,
)
