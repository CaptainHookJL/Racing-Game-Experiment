"""Build the original Vesper coupe exterior with Blender 4.3.

Run blender --background --python vehicle/art/build_vesper_coupe.py.
Coordinates passed to mesh() use Godot X right, Y up, Z rear.
"""

from math import sqrt
from pathlib import Path

import bpy
import bmesh


OUTFILE = Path(__file__).with_name("vesper_coupe.glb")
bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)


def material(name, color, roughness, metal=0.0, emission=0.0):
    result = bpy.data.materials.new(name)
    result.diffuse_color = (*color, 1.0)
    result.use_nodes = True
    shader = result.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*color, 1.0)
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Metallic"].default_value = metal
    shader.inputs["Coat Weight"].default_value = 0.4 if metal > 0.3 else 0.1
    shader.inputs["Emission Color"].default_value = (*color, 1.0)
    shader.inputs["Emission Strength"].default_value = emission
    return result


PAINT = material("Vesper | ultramarine metallic", (0.021, 0.23, 0.47), 0.28, 0.76)
DARK_PAINT = material("Carbon blue bumper", (0.015, 0.030, 0.047), 0.31, 0.55)
SILL = material("Mineral blue skirts", (0.022, 0.090, 0.16), 0.34, 0.46)
GLASS = material("Midnight tinted glazing", (0.017, 0.054, 0.087), 0.15, 0.45)
SEAL = material("Window seal and body gaps", (0.011, 0.015, 0.021), 0.49)
MESH = material("Graphite inlet", (0.008, 0.013, 0.018), 0.65, 0.26)
ALLOY = material("Brushed alloy", (0.39, 0.47, 0.57), 0.25, 0.82)
HEADLIGHT = material("Pearl optic", (0.52, 0.84, 1.0), 0.19, 0.1, 1.4)
AMBER = material("Amber optic", (1.0, 0.25, 0.025), 0.24, 0.1, 0.9)
REVERSE = material("Reverse optic", (0.61, 0.77, 0.86), 0.22, 0.1)
TAILLIGHT = material("Ruby optic", (0.82, 0.025, 0.068), 0.23, 0.16, 1.1)
PLATE = material("Ivory plate", (0.62, 0.68, 0.72), 0.55, 0.08)


def mesh(name, points, faces, materials, indices=None, smooth=False, recalc=False):
    data = bpy.data.meshes.new(name)
    data.from_pydata([(x, -z, y) for x, y, z in points], [], faces)
    for mat in materials:
        data.materials.append(mat)
    for face in data.polygons:
        face.use_smooth = smooth
        if indices is not None:
            face.material_index = indices[face.index]
    if recalc:
        topology = bmesh.new()
        topology.from_mesh(data)
        bmesh.ops.recalc_face_normals(topology, faces=topology.faces)
        topology.to_mesh(data)
        topology.free()
    data.update()
    obj = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(obj)
    return obj


# Longitudinal stations for the tapered nose, low hood, shoulder and tail.
# Columns are Z, outer half-width, belt height and bumper underside.
SECTIONS = [
    (-1.845, 0.61, 0.015, -0.27),
    (-1.805, 0.74, 0.060, -0.34),
    (-1.735, 0.81, 0.100, -0.39),
    (-1.570, 0.84, 0.135, -0.37),
    (-1.445, 0.86, 0.164, -0.34),
    (-1.240, 0.88, 0.172, -0.35),
    (-1.065, 0.86, 0.160, -0.34),
    (-0.900, 0.82, 0.163, -0.32),
    (-0.710, 0.80, 0.188, -0.34),
    (-0.325, 0.79, 0.187, -0.35),
    (0.100, 0.79, 0.195, -0.35),
    (0.510, 0.81, 0.205, -0.36),
    (0.850, 0.84, 0.207, -0.35),
    (1.035, 0.88, 0.210, -0.35),
    (1.240, 0.89, 0.218, -0.35),
    (1.435, 0.87, 0.215, -0.36),
    (1.595, 0.86, 0.210, -0.36),
    (1.735, 0.83, 0.202, -0.36),
    (1.805, 0.76, 0.174, -0.34),
    (1.845, 0.63, 0.137, -0.28),
]


def blend_section(z):
    for near, far in zip(SECTIONS, SECTIONS[1:]):
        if z <= far[0]:
            t = (z - near[0]) / (far[0] - near[0])
            return [a + (b - a) * t for a, b in zip(near[1:], far[1:])]
    return list(SECTIONS[-1][1:])


def bottom_of_arch(underside, z):
    distance = abs(abs(z) - 1.24)
    radius = 0.389
    if distance >= radius:
        return underside
    return max(underside, -0.39 + sqrt(radius * radius - distance * distance))


station_z = sorted({row[0] for row in SECTIONS} | {
    center + step * 0.048
    for center in (-1.24, 1.24)
    for step in range(-8, 9)
})
body_points = []
body_faces = []
body_mats = []
for z in station_z:
    width, belt, underside = blend_section(z)
    arch = bottom_of_arch(underside, z)
    # Belt shoulder, upper wing, sculpted bonnet ridge and raised center.
    offset = [
        (-0.94, arch), (-1.0, (arch + belt) * 0.5), (-0.986, belt - 0.047),
        (-0.9, belt), (-0.72, belt + 0.014), (-0.54, belt + 0.021),
        (-0.37, belt + 0.041), (0.0, belt + 0.047),
        (0.37, belt + 0.041), (0.54, belt + 0.021), (0.72, belt + 0.014),
        (0.9, belt), (0.986, belt - 0.047), (1.0, (arch + belt) * 0.5), (0.94, arch),
    ]
    body_points.extend((width * x, y, z) for x, y in offset)

columns = len(offset)
for ring in range(len(station_z) - 1):
    z = (station_z[ring] + station_z[ring + 1]) * 0.5
    a, b = ring * columns, (ring + 1) * columns
    for column in range(columns - 1):
        body_faces.append((a + column, b + column, b + column + 1, a + column + 1))
        dark_bumper = abs(z) > 1.67 and column in (0, columns - 2)
        skirt = abs(z) < 0.82 and column in (0, columns - 2)
        body_mats.append(1 if dark_bumper else 2 if skirt else 0)
    body_faces.append((a + columns - 1, b + columns - 1, b, a))
    body_mats.append(1)
body_faces.extend([tuple(range(columns)), tuple(range((len(station_z)-1)*columns, len(station_z)*columns))[::-1]])
body_mats.extend([0, 0])
mesh("Pressed panels and shaped fenders", body_points, body_faces, [PAINT, DARK_PAINT, SILL], body_mats, smooth=True, recalc=True)

# Independent cabin shell, with material breaks between structural pillars and panes.
# Width values are lower sash and upper sash, from cowl to fastback.
cabin_stations = [
    (-0.81, 0.63, 0.55, 0.211, 0.241),
    (-0.73, 0.65, 0.55, 0.214, 0.269),
    (-0.39, 0.646, 0.50, 0.224, 0.619),
    (-0.35, 0.64, 0.514, 0.225, 0.638),
    (-0.16, 0.636, 0.537, 0.225, 0.674),
    (0.14, 0.64, 0.545, 0.233, 0.680),
    (0.21, 0.643, 0.535, 0.235, 0.676),
    (0.42, 0.655, 0.526, 0.239, 0.649),
    (0.47, 0.66, 0.51, 0.242, 0.626),
    (0.99, 0.65, 0.52, 0.250, 0.286),
    (1.075, 0.65, 0.54, 0.246, 0.269),
]
cabin_points = []
cabin_faces = []
cabin_mats = []
for z, wide, narrow, base, top in cabin_stations:
    cabin_points.extend([
        (-wide, base, z), (-wide + 0.015, base + (top - base)*0.12, z),
        (-narrow - 0.014, top - (top - base)*0.13, z), (-narrow, top - 0.022, z),
        (-narrow * 0.87, top - 0.008, z), (0.0, top, z),
        (narrow * 0.87, top - 0.008, z), (narrow, top - 0.022, z),
        (narrow + 0.014, top - (top - base)*0.13, z), (wide - 0.015, base + (top - base)*0.12, z),
        (wide, base, z),
    ])
for ring in range(len(cabin_stations) - 1):
    a, b = ring * 11, (ring + 1) * 11
    for col in range(10):
        cabin_faces.append((a + col, b + col, b + col + 1, a + col + 1))
        side_glass = col in (1, 8) and ring in (1, 2, 3, 4, 6, 7, 8)
        screen = col in (4, 5) and ring in (1, 8)
        seal = col in (2, 7) and ring not in (0, 5, 9)
        cabin_mats.append(1 if side_glass or screen else 2 if seal else 0)
for ring in (0, len(cabin_stations) - 1):
    start = ring * 11
    z = cabin_stations[ring][0]
    for col in range(10):
        a = start + col
        b = a + 1
        lower_a = len(cabin_points)
        cabin_points.extend([(cabin_points[a][0], 0.18, z), (cabin_points[b][0], 0.18, z)])
        face = (a, b, lower_a + 1, lower_a)
        cabin_faces.append(face if ring == 0 else face[::-1])
        cabin_mats.append(0)
mesh("Canopy, glazing and supports", cabin_points, cabin_faces, [PAINT, GLASS, SEAL], cabin_mats, smooth=True)


# A broken chevron intake and pairs of thin, original angular optics.
def fascia(name, points, mat, side=1, rear=False):
    coords = [(side * x, y, z) for x, y, z in points]
    order = tuple(range(len(coords)))
    flips_facing = (side < 0) != rear
    if flips_facing:
        order = order[::-1]
    mesh(name, coords, [order], [mat])


fascia("Sculpted center intake", [(-0.43, -0.137, -1.848), (-0.38, -0.28, -1.85), (0.38, -0.28, -1.85), (0.43, -0.137, -1.848)], MESH, rear=True)
for side in (-1, 1):
    fascia("Front dark lamp housing", [(0.25, -0.018, -1.850), (0.28, -0.121, -1.848), (0.625, -0.105, -1.835), (0.742, -0.025, -1.807), (0.57, 0.018, -1.85)], SEAL, side, True)
    fascia("White front optic", [(0.29, -0.041, -1.853), (0.30, -0.075, -1.852), (0.575, -0.061, -1.844), (0.673, -0.02, -1.826), (0.55, -0.012, -1.853)], HEADLIGHT, side, True)
    fascia("Amber front optic", [(0.638, -0.070, -1.829), (0.671, -0.079, -1.823), (0.724, -0.034, -1.812), (0.701, -0.027, -1.818)], AMBER, side, True)
    fascia("Corner brake duct", [(0.477, -0.183, -1.851), (0.474, -0.251, -1.851), (0.55, -0.249, -1.851), (0.581, -0.174, -1.851)], MESH, side, True)
    fascia("Rear lamp bezel", [(0.27, 0.116, 1.848), (0.26, -0.048, 1.851), (0.63, -0.063, 1.849), (0.742, 0.04, 1.818), (0.65, 0.128, 1.841)], SEAL, side)
    fascia("Ruby rear boomerang", [(0.304, 0.095, 1.853), (0.30, 0.031, 1.853), (0.59, 0.016, 1.853), (0.668, -0.011, 1.841), (0.711, 0.048, 1.823), (0.61, 0.093, 1.853)], TAILLIGHT, side)
    fascia("Clear reversing pill", [(0.199, 0.024, 1.851), (0.282, 0.024, 1.851),
          (0.281, 0.061, 1.851), (0.204, 0.061, 1.851)], REVERSE, side)
    fascia("Rear bumper reflector", [(0.50, -0.192, 1.851), (0.50, -0.217, 1.851), (0.65, -0.207, 1.843), (0.668, -0.184, 1.838)], TAILLIGHT, side)
for y in [-0.251, -0.211, -0.171]:
    fascia("Intake blade", [(-0.368, y, -1.854), (-0.365, y-0.012, -1.854), (0.365, y-0.012, -1.854), (0.368, y, -1.854)], DARK_PAINT, rear=True)
fascia("Rear plate recess", [(-0.18, 0.009, 1.853), (-0.18, -0.121, 1.853), (0.18, -0.121, 1.853), (0.18, 0.009, 1.853)], SEAL)
fascia("Rear plate insert", [(-0.133, -0.02, 1.855), (-0.133, -0.090, 1.855), (0.133, -0.09, 1.855), (0.133, -0.02, 1.855)], PLATE)
fascia("Vesper nose crest", [(-0.042, 0.014, -1.851), (-0.026, -0.038, -1.851), (0.0, -0.056, -1.851), (0.027, -0.037, -1.851), (0.043, 0.014, -1.851)], ALLOY, rear=True)

# Ducktail taper, mirrors, and etched coupe doors.
def solid_panel(name, vertices, faces, mat):
    return mesh(name, vertices, faces, [mat], smooth=True, recalc=True)


for side in (-1, 1):
    profile = [
        (0.65, 0.290, -0.544), (0.803, 0.300, -0.534), (0.896, 0.330, -0.485),
        (0.925, 0.395, -0.414), (0.884, 0.447, -0.362), (0.766, 0.438, -0.345),
        (0.691, 0.376, -0.366), (0.663, 0.325, -0.406),
    ]
    vertices = [(side*x, y, z) for x, y, z in profile]
    center = tuple(sum(vertex[i] for vertex in vertices) / len(vertices) for i in range(3))
    vertices += [(center[0], center[1]-0.035, center[2]), (center[0], center[1]+0.032, center[2])]
    faces = [(i, (i+1)%8, 8) for i in range(8)] + [(i, 9, (i+1)%8) for i in range(8)]
    solid_panel("Scalloped mirror pod", vertices, faces, SILL)
    fascia("Rearview mirror glass", [(0.744, 0.332, -0.368), (0.887, 0.354, -0.362), (0.877, 0.395, -0.352), (0.756, 0.398, -0.355)], GLASS, side)
    handle = [(side*x, y, z) for x, y, z in [(0.797, 0.093, 0.35), (0.802, 0.113, 0.36), (0.809, 0.113, 0.49), (0.81, 0.090, 0.50)]]
    mesh("Inset door pull", handle, [(0, 1, 2, 3) if side > 0 else (3, 2, 1, 0)], [DARK_PAINT])

lip_rows = [(-0.74, 0.216, 1.74), (-0.58, 0.255, 1.81), (0.0, 0.268, 1.847), (0.58, 0.255, 1.81), (0.74, 0.216, 1.74)]
lip = [(x, y+y_offset, z+z_offset) for x, y, z in lip_rows for y_offset, z_offset in [(0.0, 0.0), (0.025, 0.0), (0.014, 0.030), (-0.012, 0.010)]]
lip_faces = [(0, 1, 2, 3), (19, 18, 17, 16)]
for i in range(len(lip_rows)-1):
    for j in range(4):
        ring = 4*i
        lip_faces.append((ring+j, ring+(j+1)%4, ring+4+(j+1)%4, ring+4+j))
solid_panel("Subtle ducktail spoiler", lip, lip_faces, PAINT)

bpy.ops.export_scene.gltf(filepath=str(OUTFILE), export_format="GLB", export_yup=True)
