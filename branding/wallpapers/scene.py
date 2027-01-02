"""The Grassfield hills as a real place: the land of terrain.py under a physical sky, its grass blade by blade, its gallery forests.

    python scene.py LAND.npz OUT.exr --phase day --width 1920 --samples 64

Rendered by Cycles (Blender as the Python module `bpy`), which is a tool of the build only: nothing of it ships. Writes a
multilayer EXR: the light of the sun and of the sky apart (so that clouds can shade the land later), the distance and the place of
every pixel (so that the mist can move between the hills), the albedo and the normal.
"""
import argparse
import math
import os
import sys

import bpy
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import terrain  # noqa: E402
from scene_light import SUNS as PHASES  # noqa: E402


def mesh_from(name, verts, faces, uvs=None):
    me = bpy.data.meshes.new(name)
    verts = np.asarray(verts, np.float32)
    faces = np.asarray(faces, np.int32)
    me.vertices.add(len(verts))
    me.vertices.foreach_set("co", verts.ravel())
    k = faces.shape[1]
    me.loops.add(faces.size)
    me.loops.foreach_set("vertex_index", faces.ravel())
    me.polygons.add(len(faces))
    me.polygons.foreach_set("loop_start", np.arange(0, faces.size, k, dtype=np.int32))
    me.update(calc_edges=True)
    return me


def attribute(me, name, values):
    a = me.attributes.new(name, "FLOAT", "POINT")
    a.data.foreach_set("value", np.asarray(values, np.float32).ravel())


def add_object(name, me, material, collection=None):
    ob = bpy.data.objects.new(name, me)
    me.materials.append(material)
    (collection or bpy.context.scene.collection).objects.link(ob)
    return ob


# ---- materials ----

class Nodes:
    def __init__(self, name):
        self.mat = bpy.data.materials.new(name)
        self.mat.use_nodes = True
        self.t = self.mat.node_tree
        self.t.nodes.clear()
        self.out = self.t.nodes.new("ShaderNodeOutputMaterial")

    def node(self, kind, **inputs):
        n = self.t.nodes.new(kind)
        for k, v in inputs.items():
            k = k.replace("_", " ")
            if hasattr(v, "is_output"):
                self.t.links.new(v, n.inputs[k])
            else:
                n.inputs[k].default_value = v
        return n

    def attr(self, name, kind="GEOMETRY"):
        n = self.t.nodes.new("ShaderNodeAttribute")
        n.attribute_name = name
        n.attribute_type = kind
        return n.outputs["Fac"]

    def math(self, op, a, b=0.0, c=0.0):
        n = self.t.nodes.new("ShaderNodeMath")
        n.operation = op
        for i, v in enumerate((a, b, c)):
            if hasattr(v, "is_output"):
                self.t.links.new(v, n.inputs[i])
            else:
                n.inputs[i].default_value = v
        return n.outputs[0]

    def mix(self, fac, a, b):
        n = self.t.nodes.new("ShaderNodeMix")
        n.data_type = "RGBA"
        for i, v in ((0, fac), (6, a), (7, b)):
            if hasattr(v, "is_output"):
                self.t.links.new(v, n.inputs[i])
            else:
                n.inputs[i].default_value = v if i == 0 else (*v, 1)
        return n.outputs[2]

    def noise(self, scale, detail=4.0, rough=0.55, vector=None):
        n = self.node("ShaderNodeTexNoise", Scale=scale, Detail=detail, Roughness=rough)
        self.t.links.new(vector or self.position(), n.inputs["Vector"])
        return n.outputs["Fac"]

    def position(self):
        return self.t.nodes.new("ShaderNodeNewGeometry").outputs["Position"]

    def ramp(self, v, lo, hi):
        n = self.t.nodes.new("ShaderNodeMapRange")
        n.interpolation_type = "SMOOTHSTEP"
        self.t.links.new(v, n.inputs[0])
        n.inputs[1].default_value, n.inputs[2].default_value = lo, hi
        return n.outputs[0]

    def surface(self, shader):
        self.t.links.new(shader, self.out.inputs["Surface"])
        return self.mat


def leaf_shader(n, colour, through, gloss=0.09, rough=0.6):
    """A thin leaf: light bounces off it, and passes through it warmer."""
    diffuse = n.node("ShaderNodeBsdfDiffuse", Color=colour).outputs[0]
    translucent = n.node("ShaderNodeBsdfTranslucent", Color=through).outputs[0]
    body = n.node("ShaderNodeMixShader", Fac=0.42)
    n.t.links.new(diffuse, body.inputs[1])
    n.t.links.new(translucent, body.inputs[2])
    sheen = n.node("ShaderNodeBsdfGlossy", Color=(1, 1, 1, 1), Roughness=rough).outputs[0]
    fresnel = n.node("ShaderNodeFresnel", IOR=1.4).outputs[0]
    top = n.node("ShaderNodeMixShader", Fac=n.math("MULTIPLY", fresnel, gloss))
    n.t.links.new(body.outputs[0], top.inputs[1])
    n.t.links.new(sheen, top.inputs[2])
    return top.outputs[0]


def grass_material():
    n = Nodes("grass")
    up = n.attr("up")
    kind = n.attr("kind")
    chance = n.t.nodes.new("ShaderNodeObjectInfo").outputs["Random"]
    patch = n.noise(0.35, 3.0)
    green = n.mix(up, (0.030, 0.060, 0.012), (0.105, 0.190, 0.034))
    lush = n.mix(up, (0.022, 0.058, 0.014), (0.060, 0.150, 0.030))
    straw = n.mix(up, (0.090, 0.080, 0.030), (0.290, 0.235, 0.105))
    c = n.mix(n.ramp(patch, 0.40, 0.62), green, lush)
    c = n.mix(n.math("MULTIPLY", chance, 0.35), c, (0.150, 0.190, 0.045))
    c = n.mix(n.math("MINIMUM", kind, 1.0), c, straw)
    petal = n.mix(n.ramp(chance, 0.45, 0.55), (0.72, 0.70, 0.62), (0.74, 0.50, 0.05))
    c = n.mix(n.math("GREATER_THAN", kind, 1.5), c, petal)
    warm = n.node("ShaderNodeHueSaturation", Hue=0.490, Saturation=1.05, Value=1.35, Color=c).outputs[0]
    return n.surface(leaf_shader(n, c, warm))


def leaves_material():
    n = Nodes("leaves")
    chance = n.t.nodes.new("ShaderNodeObjectInfo").outputs["Random"]
    tone = n.attr("tone")
    c = n.mix(chance, (0.030, 0.068, 0.016), (0.070, 0.112, 0.026))
    c = n.mix(tone, c, (0.085, 0.135, 0.034))
    warm = n.node("ShaderNodeHueSaturation", Hue=0.485, Saturation=1.1, Value=1.5, Color=c).outputs[0]
    return n.surface(leaf_shader(n, c, warm, 0.18, 0.5))


def bark_material():
    n = Nodes("bark")
    return n.surface(n.node("ShaderNodeBsdfDiffuse", Color=(0.075, 0.055, 0.040, 1)).outputs[0])


def land_material():
    n = Nodes("land")
    wet = n.attr("wet")
    steep = n.attr("steep")
    fine = n.noise(0.022, 8.0, 0.62)
    broad = n.noise(0.0042, 6.0, 0.55)
    tuft = n.noise(0.45, 4.0, 0.7)
    c = n.mix(n.ramp(broad, 0.36, 0.66), (0.066, 0.108, 0.026), (0.118, 0.142, 0.040))
    c = n.mix(n.ramp(fine, 0.42, 0.74), c, (0.150, 0.150, 0.052))
    c = n.mix(n.math("MULTIPLY", n.ramp(wet, 0.25, 0.9), 0.75), c, (0.036, 0.072, 0.018))
    c = n.mix(n.math("MULTIPLY", n.ramp(steep, 0.62, 0.95), n.ramp(fine, 0.45, 0.6)), c, (0.125, 0.085, 0.052))
    c = n.mix(n.math("MULTIPLY", n.ramp(tuft, 0.35, 0.75), 0.45), c, (0.030, 0.052, 0.014))
    bump = n.node("ShaderNodeBump", Strength=0.55, Distance=0.9, Height=tuft).outputs[0]
    bsdf = n.node("ShaderNodeBsdfDiffuse", Color=c, Roughness=0.9, Normal=bump)
    return n.surface(bsdf.outputs[0])


# ---- plants ----

def grass_clump(rng, blades, radius, tall, straw=0.06, seed_heads=0.0, flowers=0):
    """Curved ribbons that taper to a point; `up` runs from the root to the tip, `kind` is 1 on dry blades and seed heads."""
    seg = 5
    verts, faces, up, kind = [], [], [], []
    for _ in range(blades):
        r, a = radius * math.sqrt(rng.random()), rng.random() * 2 * math.pi
        root = np.array([r * math.cos(a), r * math.sin(a), 0.0])
        lean_dir = a * 0.5 + rng.normal(0.35, 0.9)          # the wind comes from the left
        lean = abs(rng.normal(0.30, 0.20))
        length = tall * (0.45 + 0.65 * rng.random())
        stem = rng.random() < seed_heads
        if stem:
            length *= 1.35
        width = 0.0011 if stem else 0.0022 + 0.0030 * rng.random()
        dry = 1.0 if stem or rng.random() < straw else 0.10 * rng.random()
        out = np.array([math.cos(lean_dir), math.sin(lean_dir), 0.0])
        side = np.array([-out[1], out[0], 0.0])
        turn = rng.normal(0, 0.9)
        side = side * math.cos(turn) + out * math.sin(turn)
        base = len(verts)
        for s in range(seg + 1):
            t = s / seg
            bend = lean * t * t * length * 1.1
            p = root + out * bend + np.array([0, 0, length * (t - 0.30 * lean * t * t)])
            w = width * (1 - t ** 2.2) * (0.7 + 0.6 * t) if not stem else width
            if stem:                                        # a thin stalk, and the seed head's slender spindle
                w = (0.0008, 0.0008, 0.0007, 0.0007, 0.0021, 0.0003)[s]
            if s == seg and not stem:
                w = 0.0002
            verts.extend([p - side * w, p + side * w])
            up.extend([t, t])
            kind.extend([dry, dry])
            if s:
                b = base + 2 * s
                faces.append([b - 2, b - 1, b + 1, b])
    for _ in range(flowers):
        # A small flower on its stalk: seven petals round a heart, turned a little to the light.
        p = np.array([rng.normal(0, radius * 0.6), rng.normal(0, radius * 0.6), tall * rng.uniform(0.75, 1.15)])
        size = rng.uniform(0.007, 0.012)
        tilt = np.array([rng.normal(0, 0.35), rng.normal(0, 0.35), 1.0])
        tilt /= np.linalg.norm(tilt)
        t1 = np.cross(tilt, [1.0, 0.0, 0.0])
        t1 /= np.linalg.norm(t1)
        t2 = np.cross(tilt, t1)
        for k in range(7):
            a = k * 2 * math.pi / 7
            out, side = t1 * math.cos(a) + t2 * math.sin(a), -t1 * math.sin(a) + t2 * math.cos(a)
            b = len(verts)
            verts.extend([p - side * size * 0.12, p + side * size * 0.12, p + out * size + side * size * 0.36 + tilt * size * 0.2, p + out * size - side * size * 0.36 + tilt * size * 0.2])
            up.extend([1.0] * 4)
            kind.extend([2.0] * 4)
            faces.append([b, b + 1, b + 2, b + 3])
        b = len(verts)
        foot = np.array([p[0] * 0.8, p[1] * 0.8, 0.0])
        verts.extend([foot - t2 * 0.0008, foot + t2 * 0.0008, p + t2 * 0.0008, p - t2 * 0.0008])
        up.extend([0.2, 0.2, 0.8, 0.8])
        kind.extend([0.0] * 4)
        faces.append([b, b + 1, b + 2, b + 3])
    return np.array(verts), np.array(faces), up, kind


def tree(rng, height, spread, leaves, trunk_share=0.28, clusters=16):
    """A broadleaf crown: leaf quads thrown on the shells of many small clusters, darker and sparser inside."""
    centres, radii = [], []
    for _ in range(clusters):
        a, e = rng.random() * 2 * math.pi, rng.random()
        r = spread * 0.62 * math.sqrt(rng.random())
        z = height * (trunk_share + (1 - trunk_share) * (0.18 + 0.68 * e))
        taper = math.sqrt(max(0.05, 1 - ((z / height - 0.58) / 0.50) ** 2))
        centres.append([r * math.cos(a) * taper, r * math.sin(a) * taper, z])
        radii.append(spread * (0.20 + 0.16 * rng.random()))
    centres, radii = np.array(centres), np.array(radii)
    pick = rng.integers(0, clusters, leaves)
    d = rng.normal(size=(leaves, 3))
    d /= np.linalg.norm(d, axis=1, keepdims=True)
    d[:, 2] = np.where(d[:, 2] < -0.35, -d[:, 2], d[:, 2])
    shell = 0.62 + 0.46 * rng.random(leaves) ** 0.7
    # Twigs: the leaves gather in small sprays, with the light between them.
    sprays = rng.normal(size=(clusters * 46, 3))
    sprays /= np.linalg.norm(sprays, axis=1, keepdims=True)
    near = sprays[rng.integers(0, 46, leaves) + pick * 46]
    d = near + rng.normal(scale=0.17, size=d.shape)
    d /= np.linalg.norm(d, axis=1, keepdims=True)
    d[:, 2] = np.where(d[:, 2] < -0.45, -d[:, 2], d[:, 2])
    p = centres[pick] + d * (radii[pick] * shell)[:, None] * np.array([1, 1, 0.72])
    size = height * (0.0042 + 0.0044 * rng.random(leaves))
    nrm = d + rng.normal(scale=0.55, size=d.shape)
    nrm /= np.linalg.norm(nrm, axis=1, keepdims=True)
    t1 = np.cross(nrm, rng.normal(size=d.shape))
    t1 /= np.linalg.norm(t1, axis=1, keepdims=True)
    t2 = np.cross(nrm, t1)
    s = size[:, None]
    quad = np.stack([p - t1 * s - t2 * s * 0.55, p + t1 * s - t2 * s * 0.55, p + t1 * s + t2 * s * 0.55, p - t1 * s + t2 * s * 0.55], 1)
    tone = np.repeat(np.clip(0.5 * (p[:, 2] / height) + 0.35 * rng.random(leaves), 0, 1), 4)
    verts = quad.reshape(-1, 3)
    faces = np.arange(len(verts)).reshape(-1, 4)
    # The trunk: a tapering tube up into the crown.
    k, top = 7, height * 0.62
    ring = np.arange(k) * 2 * math.pi / k
    r0 = height * 0.022
    tv = np.concatenate([np.stack([r0 * f * np.cos(ring), r0 * f * np.sin(ring), np.full(k, z)], 1) for f, z in ((1.5, -1.0), (1.0, height * 0.06), (0.45, top))])
    tf = np.array([[r * k + i, r * k + (i + 1) % k, (r + 1) * k + (i + 1) % k, (r + 1) * k + i] for r in range(2) for i in range(k)])
    # The limbs: from the trunk to the heart of each cluster.
    for c in centres:
        foot = np.array([0.0, 0.0, min(top * 0.95, max(height * trunk_share * 0.8, c[2] * 0.62))])
        way = c - foot
        side = np.cross(way, [0.0, 0.0, 1.0])
        side /= max(np.linalg.norm(side), 1e-6)
        other = np.cross(way, side)
        other /= max(np.linalg.norm(other), 1e-6)
        b = len(tv)
        bend = foot + way * 0.5 - np.array([0, 0, 0.05 * height])
        rings = [(foot, r0 * 0.40), (bend, r0 * 0.27), (c, r0 * 0.10)]
        tv = np.concatenate([tv] + [np.stack([p + (side * math.cos(q) + other * math.sin(q)) * w for q in (0, 2.09, 4.19)]) for p, w in rings])
        tf = np.concatenate([tf, [[b + 3 * r + i, b + 3 * r + (i + 1) % 3, b + 3 * r + 3 + (i + 1) % 3, b + 3 * r + 3 + i] for r in range(2) for i in range(3)]])
    return verts, faces, tone, tv, tf


def scatter(name, variants, points, scale, seed):
    """Instances of a collection's objects on points, by geometry nodes: a hundred thousand plants cost what one does."""
    me = bpy.data.meshes.new(name)
    me.vertices.add(len(points))
    me.vertices.foreach_set("co", np.asarray(points, np.float32).ravel())
    attribute(me, "size", scale)
    rng = np.random.default_rng(seed)
    attribute(me, "turn", rng.random(len(points)) * 2 * math.pi)
    which = me.attributes.new("which", "INT", "POINT")
    which.data.foreach_set("value", rng.integers(0, len(variants.objects), len(points)).astype(np.int32))
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    tree_ = bpy.data.node_groups.new(name, "GeometryNodeTree")
    tree_.interface.new_socket("Geometry", in_out="INPUT", socket_type="NodeSocketGeometry")
    tree_.interface.new_socket("Geometry", in_out="OUTPUT", socket_type="NodeSocketGeometry")
    N, L = tree_.nodes, tree_.links
    gi, go = N.new("NodeGroupInput"), N.new("NodeGroupOutput")
    info = N.new("GeometryNodeCollectionInfo")
    info.inputs["Collection"].default_value = variants
    info.inputs["Separate Children"].default_value = True
    info.inputs["Reset Children"].default_value = True
    to_points = N.new("GeometryNodeMeshToPoints")
    inst = N.new("GeometryNodeInstanceOnPoints")
    inst.inputs["Pick Instance"].default_value = True

    def named(attr, kind):
        a = N.new("GeometryNodeInputNamedAttribute")
        a.data_type = kind
        a.inputs["Name"].default_value = attr
        return a.outputs["Attribute"]
    L.new(gi.outputs[0], to_points.inputs["Mesh"])
    L.new(to_points.outputs[0], inst.inputs["Points"])
    L.new(info.outputs[0], inst.inputs["Instance"])
    L.new(named("which", "INT"), inst.inputs["Instance Index"])
    rot = N.new("ShaderNodeCombineXYZ")
    L.new(named("turn", "FLOAT"), rot.inputs["Z"])
    L.new(rot.outputs[0], inst.inputs["Rotation"])
    L.new(named("size", "FLOAT"), inst.inputs["Scale"])
    L.new(inst.outputs[0], go.inputs[0])
    mod = ob.modifiers.new(name, "NODES")
    mod.node_group = tree_
    return ob


def hidden_collection(name):
    c = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(c)
    bpy.context.view_layer.layer_collection.children[name].exclude = True
    return c


# ---- the place ----

class Land:
    """The height field, the near ground under the eye included."""

    EYE = 1.55

    def __init__(self, path):
        d = np.load(path)
        h, area = d["h"], d["area"]
        terrain.CELL = terrain.NX * terrain.CELL / h.shape[1]
        self.h = terrain.sampler(h, 3)
        self.area = terrain.sampler(np.log10(area + 1).astype(np.float32), 1)
        gy, gx = np.gradient(h, terrain.CELL)
        self.slope = terrain.sampler(np.sqrt(gx * gx + gy * gy).astype(np.float32), 1)
        rng = np.random.default_rng(3)
        self.lattice = rng.standard_normal((512, 512)).astype(np.float32)

    def fine(self, x, y, wavelength):
        from scipy.ndimage import map_coordinates
        return map_coordinates(self.lattice, [np.asarray(y) / wavelength, np.asarray(x) / wavelength], order=3, mode="grid-wrap")

    def at(self, x, y):
        x, y = np.asarray(x, np.float64), np.asarray(y, np.float64)
        z = self.h(x, y)
        # The near hill: the eye stands on its shoulder; its edge follows the artwork's nearest hill line, then the land drops.
        d = np.maximum(y, 0.5)
        u = 0.5 + x / d * terrain.FOCAL / terrain.ASPECT
        edge = 26.0
        line = edge * (terrain.HORIZON - (terrain.hill_line(3, u) - 0.045)) / terrain.FOCAL
        t = np.clip(y / edge, 0, None)
        near = -self.EYE + (line + self.EYE) * np.clip(t, 0, 1) ** 1.35
        over = np.maximum(y - edge, 0)
        near = near - 0.0105 * over ** 1.75
        near += 0.10 * self.fine(x, y, 3.1) * np.clip(t, 0.2, 1) + 0.035 * self.fine(x + 9, y, 1.1)
        # The carved land only takes over past the valley that lies under the near hill.
        z = z - 70 * (1 - np.clip((y - 40) / 240, 0, 1)) ** 2
        k = 3.0
        z = np.where(y > 420, z, k * np.logaddexp(np.clip(z, -900, 900) / k, np.clip(near, -900, 900) / k))
        return z + np.clip(y / 400, 0, 1) * (0.9 * self.fine(x, y, 19.0) + 0.35 * self.fine(x, y, 7.0))


def build_land(land, columns, rows, material):
    u = np.linspace(-1.35, 1.35, columns)
    near, far = 0.6, 12600.0
    y = near * (far / near) ** np.linspace(0, 1, rows)
    gy, gu = np.meshgrid(y, u, indexing="ij")
    half = terrain.ASPECT / 2 / terrain.FOCAL
    gx = gu * half * (gy + 3.0)
    z = land.at(gx, gy)
    v = np.stack([gx, gy, z], -1).reshape(-1, 3)
    i = np.arange((rows - 1) * columns).reshape(rows - 1, columns)[:, :-1].ravel()
    f = np.stack([i, i + 1, i + columns + 1, i + columns], 1)
    me = mesh_from("land", v, f)
    attribute(me, "wet", np.clip((land.area(gx, gy) - 3.4) / 2.4, 0, 1))
    attribute(me, "steep", np.clip(land.slope(gx, gy), 0, 2))
    me.polygons.foreach_set("use_smooth", np.ones(len(f), bool))
    return add_object("land", me, material)


def in_view(rng, count, near, far, power=1.0, margin=1.15):
    """Points in the camera's wedge, `power` 2 even over the ground, lower denser near the eye."""
    half = terrain.ASPECT / 2 / terrain.FOCAL
    t = rng.random(count)
    y = (near ** power + t * (far ** power - near ** power)) ** (1 / power)
    x = (rng.random(count) * 2 - 1) * margin * half * (y + 1.5)
    return x, y


def plant(land, rng, amount):
    grass, leaves, bark = grass_material(), leaves_material(), bark_material()
    lawn = hidden_collection("lawn")
    for k in range(9):
        v, f, up, kind = grass_clump(rng, 170, 0.24, 0.26 + 0.05 * (k % 3), 0.07, 0.0 if k % 3 else 0.09, 1 if k == 4 else 0)
        me = mesh_from("clump%d" % k, v, f)
        attribute(me, "up", up)
        attribute(me, "kind", kind)
        add_object("clump%d" % k, me, grass, lawn)
    for near, far, count, size, power in ((1.3, 9, 11000, 1.0, 1.7), (7, 42, 70000, 1.15, 1.5), (36, 480, 190000, 1.9, 1.2)):
        x, y = in_view(rng, int(count * amount), near, far, power)
        z = land.at(x, y)
        tall = 0.75 + 0.5 * np.clip(0.5 + 0.5 * land.fine(x, y, 4.0), 0, 1.4)
        scatter("grass%d" % near, lawn, np.stack([x, y, z - 0.02], 1), size * tall * (0.8 + 0.4 * rng.random(len(x))), 1)

    wood = hidden_collection("wood")
    for k in range(7):
        height = 1.0
        lv, lf, tone, tv, tf = tree(rng, height, 0.36 + 0.05 * (k % 4), 34000, 0.16 + 0.05 * (k % 3), 13 + 2 * k)
        v = np.concatenate([lv, tv])
        me = mesh_from("tree%d" % k, v, np.concatenate([lf, tf + len(lv)]))
        attribute(me, "tone", np.concatenate([tone, np.zeros(len(tv))]))
        ob = add_object("tree%d" % k, me, leaves, wood)
        me.materials.append(bark)
        me.polygons.foreach_set("material_index", np.concatenate([np.zeros(len(lf), np.int32), np.ones(len(tf), np.int32)]))
        ob.data.update()
    # Gallery forests along the water, copses in the hollows, lone trees on the slopes.
    a, b = in_view(rng, int(600000 * amount), 170, 2600, 1.6, 1.25), in_view(rng, int(900000 * amount), 1000, 7500, 1.7, 1.15)
    x, y = np.concatenate([a[0], b[0]]), np.concatenate([a[1], b[1]])
    wet = np.clip((land.area(x, y) - 4.0) / 1.5, 0, 1)
    grove = np.clip(land.fine(x, y, 260.0) * 0.6 + land.fine(x, y, 90.0) * 0.45 - 0.55, 0, 1)
    slope = land.slope(x, y)
    chance = np.clip(wet ** 1.2 * 1.0 + grove * 0.9 + 0.010, 0, 1) * np.clip(1.25 - slope, 0, 1)
    keep = rng.random(len(x)) < chance * np.clip(y / 700, 0.16, 1)
    x, y = x[keep], y[keep]
    size = (6.5 + 7.5 * rng.random(len(x)) ** 1.6) * np.where(wet[keep] > 0.3, 1.25, 0.9)
    scatter("trees", wood, np.stack([x, y, land.at(x, y) - 0.25], 1), size, 2)
    print("trees", len(x), flush=True)


def light(phase):
    p = PHASES[phase]
    scene = bpy.context.scene
    e, b = math.radians(p["elevation"]), math.radians(p["bearing"])
    for old in [o for o in bpy.data.objects if o.name.startswith("sun")]:
        bpy.data.objects.remove(old)
    world = bpy.data.worlds.new("sky")
    scene.world = world
    world.use_nodes = True
    t = world.node_tree
    t.nodes.clear()
    sky = t.nodes.new("ShaderNodeTexSky")
    sky.sky_type = "MULTIPLE_SCATTERING"
    sky.sun_disc = False
    sky.sun_elevation = e
    sky.sun_rotation = b
    sky.altitude = 1400
    sky.aerosol_density = p["aerosol"]
    bg = t.nodes.new("ShaderNodeBackground")
    bg.inputs["Strength"].default_value = 0.11 * p["sky"]
    out = t.nodes.new("ShaderNodeOutputWorld")
    t.links.new(sky.outputs[0], bg.inputs["Color"])
    t.links.new(bg.outputs[0], out.inputs["Surface"])
    world.lightgroup = "sky"
    lamp = bpy.data.lights.new("sun", "SUN")
    lamp.energy = p["power"]
    lamp.color = p["sun"]
    lamp.angle = math.radians(0.6)
    ob = bpy.data.objects.new("sun", lamp)
    scene.collection.objects.link(ob)
    # A sun lamp shines along its -Z: turn it so that it comes from the bearing and the elevation.
    ob.rotation_euler = (math.pi / 2 - e, 0, math.pi - b)
    ob.lightgroup = "sun"


def main():
    a = argparse.ArgumentParser()
    a.add_argument("land")
    a.add_argument("out", help="the EXR; {phase} stands for the hour")
    a.add_argument("--phase", default="day", help="one or several of %s, with commas" % ", ".join(PHASES))
    a.add_argument("--width", type=int, default=1920)
    a.add_argument("--samples", type=int, default=64)
    a.add_argument("--amount", type=float, default=1.0, help="share of the plants (drafts)")
    a.add_argument("--mesh", type=int, default=2200, help="columns of the land's mesh")
    a.add_argument("--seed", type=int, default=7)
    a.add_argument("--border", help="left,top,right,bottom in fractions: render and keep that part only (a look at the detail)")
    args = a.parse_args()

    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    layer = bpy.context.view_layer
    for g in ("sun", "sky"):
        layer.lightgroups.add(name=g)
    land = Land(args.land)
    build_land(land, args.mesh, int(args.mesh * 0.8), land_material())
    plant(land, np.random.default_rng(args.seed), args.amount)

    cam = bpy.data.cameras.new("eye")
    cam.sensor_width = 36
    cam.lens = terrain.FOCAL * 36 / terrain.ASPECT
    cam.shift_y = (terrain.HORIZON - 0.5) / terrain.ASPECT
    cam.clip_start, cam.clip_end = 0.1, 60000
    ob = bpy.data.objects.new("eye", cam)
    ob.rotation_euler = (math.pi / 2, 0, 0)
    scene.collection.objects.link(ob)
    scene.camera = ob

    r = scene.render
    r.engine = "CYCLES"
    r.resolution_x, r.resolution_y = args.width, round(args.width / terrain.ASPECT)
    if args.border:
        left, top, right, bottom = map(float, args.border.split(","))
        r.use_border = r.use_crop_to_border = True
        r.border_min_x, r.border_max_x, r.border_min_y, r.border_max_y = left, right, 1 - bottom, 1 - top
    r.film_transparent = True                # the sky is developed apart: a hill's edge is then a true coverage
    c = scene.cycles
    c.device = "CPU"
    c.samples = args.samples
    c.use_adaptive_sampling = True
    c.adaptive_threshold = 0.02
    c.max_bounces, c.diffuse_bounces, c.transmission_bounces, c.glossy_bounces = 6, 3, 4, 2
    c.sample_clamp_indirect = 6
    c.use_denoising = False
    layer.cycles.denoising_store_passes = True
    for p in ("use_pass_z", "use_pass_position"):
        setattr(layer, p, True)
    scene.view_settings.view_transform = "Raw"
    s = r.image_settings
    if hasattr(s, "media_type"):
        s.media_type = "MULTI_LAYER_IMAGE"
    s.file_format = "OPEN_EXR_MULTILAYER"
    s.color_depth = "32"
    r.use_file_extension = False
    r.use_persistent_data = True
    for phase in args.phase.split(","):
        light(phase)
        r.filepath = os.path.abspath(args.out.replace("{phase}", phase))
        bpy.ops.render.render(write_still=True)
        print("rendered", phase, flush=True)
    # The bare sky of each hour, small: it has no detail.
    for c_ in list(scene.collection.children):
        scene.collection.children.unlink(c_)
    for o in list(scene.collection.objects):
        if o.type == "MESH":
            scene.collection.objects.unlink(o)
    r.film_transparent = False
    r.resolution_x, r.resolution_y = 640, 360
    c.samples = 16
    r.use_border = False
    for phase in args.phase.split(","):
        light(phase)
        r.filepath = os.path.abspath(args.out.replace("{phase}", phase)).replace(".exr", "-sky.exr")
        bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    main()
