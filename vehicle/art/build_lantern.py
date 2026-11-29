"""Author Lantern's compact commuter shell in Godot-axis metres with Blender 4.3."""

from math import sqrt
from pathlib import Path

import bpy

bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)


def material(name, color, roughness, metallic=0.0, emission=0.0):
    asset = bpy.data.materials.new(name)
    asset.diffuse_color = (*color, 1.0)
    asset.use_nodes = True
    shader = asset.node_tree.nodes.get("Principled BSDF")
    shader.inputs["Base Color"].default_value = (*color, 1.0)
    shader.inputs["Metallic"].default_value = metallic
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Emission Color"].default_value = (*color, 1.0)
    shader.inputs["Emission Strength"].default_value = emission
    return asset


GOLD = material("Milled ochre", (0.63, 0.37, 0.096), 0.35, 0.35)
ROOF = material("Porcelain roof", (0.64, 0.65, 0.53), 0.44, 0.20)
APRON = material("Charcoal lower trim", (0.037, 0.048, 0.044), 0.54)
GAPS = material("Graphite seals", (0.012, 0.020, 0.021), 0.52)
GLASS = material("Smoke-tint glazing", (0.032, 0.087, 0.107), 0.23, 0.34)
ALLOY = material("Bright trim", (0.52, 0.55, 0.49), 0.29, 0.52)
HEAD = material("Pearl optic", (0.64, 0.83, 1.0), 0.24, 0.10, 1.3)
TAIL = material("Ruby optic", (0.87, 0.027, 0.055), 0.19, 0.15, 0.8)
REVERSE = material("Reverse optic", (0.76, 0.85, 0.83), 0.26, 0.1)
PLATE = material("Registration backing", (0.89, 0.86, 0.69), 0.55)


def mesh(name, points, faces, mats, slots=None):
    data = bpy.data.meshes.new(name)
    data.from_pydata([(x, -z, y) for x, y, z in points], [], faces)
    for mat in mats:
        data.materials.append(mat)
    for poly in data.polygons:
        if slots is not None:
            poly.material_index = slots[poly.index]
    data.update()
    obj = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(obj)


# Z, half width, shoulder height, valance height. Front wheel arches wrap a short
# hood and rear fenders end in a tall, squared-off liftgate.
SECTIONS = [
    (-1.825, .66, .131, -.225), (-1.773, .75, .196, -.317),
    (-1.61, .80, .251, -.34), (-1.24, .847, .278, -.35),
    (-.91, .824, .292, -.35), (-.73, .799, .291, -.365),
    (-.32, .803, .278, -.36), (.15, .814, .271, -.36),
    (.64, .816, .277, -.36), (.93, .836, .286, -.355),
    (1.24, .853, .297, -.35), (1.55, .825, .297, -.35),
    (1.749, .781, .278, -.316), (1.817, .716, .253, -.248),
]


def profile(z):
    for left, right in zip(SECTIONS, SECTIONS[1:]):
        if z <= right[0]:
            percent = (z - left[0]) / (right[0] - left[0])
            return [a + (b - a) * percent for a, b in zip(left[1:], right[1:])]
    return list(SECTIONS[-1][1:])


def shell_row(z):
    width, belt, rocker = profile(z)
    delta = min(abs(z + 1.24), abs(z - 1.24))
    arch = -.38 + sqrt(max(0.0, .345**2 - delta**2))
    bottom = max(rocker, arch)
    return [
        (-width * .91, bottom, z), (-width, bottom * .47 + belt * .53, z),
        (-width * .98, belt, z), (-width * .69, belt + .028, z),
        (width * .69, belt + .028, z), (width * .98, belt, z),
        (width, bottom * .47 + belt * .53, z), (width * .91, bottom, z),
    ]


stations = [row[0] for row in SECTIONS]
stations += [center + .345 * step / 12 for center in (-1.24, 1.24) for step in range(-12, 13)]
stations = sorted(set(round(z, 6) for z in stations))
points = [point for z in stations for point in shell_row(z)]
faces, surfaces = [], []
for row in range(len(stations) - 1):
    for panel in range(7):
        here = row * 8 + panel
        faces.append((here, here + 8, here + 9, here + 1))
        surfaces.append(1 if panel in (0, 6) and abs(stations[row]) > 1.53 else 0)
faces.extend([tuple(range(8)), tuple(range(len(points) - 1, len(points) - 9, -1))])
surfaces.extend([1, 1])
mesh("Bevelled five-door body with radiused fenders", points, faces, [GOLD, APRON], surfaces)

# The forward and rear glass slope differently. Narrow pillar stations mark the
# separate doors, with a rear quarter window taper beside the liftgate.
cab = [
    (-.78, .734, .314, .310), (-.385, .645, .657, .336),
    (-.305, .639, .725, .339), (.112, .647, .75, .331),
    (.181, .651, .75, .326), (.667, .654, .746, .328),
    (.741, .653, .745, .329), (.994, .645, .718, .329),
    (1.088, .638, .697, .330), (1.32, .663, .505, .329),
    (1.49, .713, .329, .322),
]
canopy_points = []
for z, upper_width, top, bottom in cab:
    lower_width = min(profile(z)[0] * .926, upper_width + .095)
    canopy_points.extend([
        (-lower_width, bottom, z), (-upper_width, top, z),
        (-upper_width * .66, top + .018, z), (upper_width * .66, top + .018, z),
        (upper_width, top, z), (lower_width, bottom, z),
    ])
faces, surfaces = [], []
for row in range(len(cab) - 1):
    for panel in range(5):
        here = row * 6 + panel
        faces.append((here, here + 6, here + 7, here + 1))
        if row in (0, 9):
            surfaces.append(0)
        elif panel in (0, 4):
            surfaces.append(1 if row in (1, 3, 5, 7) else 0)
        else:
            surfaces.append(2)
mesh("Five-door glazing and porcelain canopy", canopy_points, faces, [GLASS, GAPS, ROOF], surfaces)


def panel(name, points, mat):
    mesh(name, points, [tuple(range(len(points)))], [mat])


for side in (-1, 1):
    def lens(name, silhouette, mat):
        panel(name, [(side * x, y, z) for x, y, z in silhouette], mat)

    lens("Faceted headlamp", [
        (.34, .087, -1.828), (.617, .088, -1.829), (.723, .145, -1.789),
        (.694, .202, -1.777), (.384, .174, -1.803)
    ], HEAD)
    lens("Vertical scarlet taillamp", [
        (.558, .094, 1.822), (.699, .075, 1.821), (.752, .173, 1.794),
        (.72, .25, 1.808), (.586, .248, 1.82)
    ], TAIL)
    lens("Clear reversing optic", [
        (.563, .114, 1.826), (.695, .100, 1.826), (.712, .132, 1.821),
        (.578, .149, 1.825)
    ], REVERSE)
    for z in (-.055, .55):
        w = profile(z)[0] * side
        lens("Flush alloy door pull", [
            (abs(w), .173, z - .075), (abs(w) + .007, .165, z + .064),
            (abs(w) + .005, .141, z + .068), (abs(w), .139, z - .073)
        ], ALLOY)
    for z in (-.701, .15, .822):
        w, belt, _rocker = profile(z)
        lens("Door shut line", [
            (w * .954, -.29, z), (w * .954, -.29, z + .014),
            (w * .984, belt - .002, z + .012), (w * .984, belt, z)
        ], GAPS)

panel("Black grille with inset lip", [
    (-.32, .02, -1.831), (.32, .02, -1.831), (.27, .13, -1.829), (-.27, .13, -1.829)
], GAPS)
for strip in range(3):
    y = .042 + strip * .031
    panel("Horizontal grille slat", [
        (-.265, y, -1.833), (.265, y, -1.833), (.257, y + .011, -1.833), (-.257, y + .011, -1.833)
    ], ALLOY)
panel("Rear plate inset", [
    (-.224, -.082, 1.823), (.224, -.082, 1.823), (.224, -.195, 1.823), (-.224, -.195, 1.823)
], GAPS)
panel("Rear registration plate", [
    (-.166, -.106, 1.827), (.166, -.106, 1.827), (.166, -.17, 1.827), (-.166, -.17, 1.827)
], PLATE)

bpy.ops.export_scene.gltf(
    filepath=str(Path(__file__).with_name("lantern.glb")), export_format="GLB", export_yup=True
)
