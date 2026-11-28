"""Hide and Seek props (design doc 9.3): textured low-poly models.

Each prop is one low-poly mesh with one material, so one draw call. Detail
lives in two 512 px textures baked here from procedural Blender materials:
  albedo   colour, with ambient occlusion multiplied in
  normal   surface relief (straw strands, grain, tread)
Both are JPEGs packed inside the .glb.
Origin is the bottom centre; sizes match Props.KINDS in scripts/props.gd.

    python3 hideseek/tools/blender/props.py [name ...] [--no-preview]

Writes hideseek/assets/models/<name>.glb and a preview sheet to
/tmp/hideseek-previews/<name>.png.
"""
import os
import sys
import math
import random
import bpy
from mathutils import Vector
import bmesh

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "..", "..", "racing", "tools", "blender"))
import common as c  # noqa: E402  (racing's helpers: materials, preview, export)

MODELS = os.path.join(HERE, "..", "..", "assets", "models")
PREVIEWS = "/tmp/hideseek-previews"
TEX = 512


# ---------------------------------------------------------------- baking --

def node(nt, kind, loc=(0, 0), **inputs):
    n = nt.nodes.new(kind)
    n.location = loc
    for k, v in inputs.items():
        n.inputs[k].default_value = v
    return n


def bake(obj, name, samples=24, size=TEX, roughness=0.85):
    """Bake the object's procedural materials (one or several) into albedo
    (with AO) and a tangent-space normal map, then give it one plain material
    that uses them: one draw call however many materials it was built from."""
    import numpy as np
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    sc.cycles.samples = samples
    if sc.world is None:
        sc.world = bpy.data.worlds.new("World")
    sc.world.light_settings.distance = 0.25
    def target(label):
        img = bpy.data.images.new(name + "_" + label, size, size, alpha=False, float_buffer=False)
        img.colorspace_settings.name = "sRGB" if label == "albedo" else "Non-Color"
        for mat in obj.data.materials:
            nt = mat.node_tree
            n = nt.nodes.new("ShaderNodeTexImage")
            n.image = img
            for other in nt.nodes:
                other.select = False
            n.select = True
            nt.nodes.active = n
        return img, None

    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bk = sc.render.bake
    bk.margin = 6
    bk.use_pass_direct = False
    bk.use_pass_indirect = False
    bk.use_pass_color = True

    albedo, n1 = target("albedo")
    bpy.ops.object.bake(type="DIFFUSE")
    ao, n2 = target("ao")
    # A floor under the prop darkens its base, like standing on the ground.
    bpy.ops.mesh.primitive_plane_add(size=6, location=(0, 0, -0.002))
    floor = bpy.context.object
    obj.select_set(True)
    floor.select_set(False)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.bake(type="AO")
    bpy.data.objects.remove(floor, do_unlink=True)
    normal, n3 = target("normal")
    bk.normal_space = "TANGENT"
    bpy.ops.object.bake(type="NORMAL")

    a = np.array(albedo.pixels[:]).reshape(-1, 4)
    o = np.array(ao.pixels[:]).reshape(-1, 4)[:, :1]
    a[:, :3] *= 0.5 + 0.5 * o      # soft: creases darken, nothing goes black
    albedo.pixels.foreach_set(a.ravel().astype(np.float32))
    albedo.update()

    tmp = os.path.join("/tmp", "hideseek-bake")
    os.makedirs(tmp, exist_ok=True)
    out = {}
    for img, label in [(albedo, "albedo"), (normal, "normal")]:
        path = os.path.join(tmp, "%s_%s.jpg" % (name, label))
        img.filepath_raw = path
        img.file_format = "JPEG"
        sc.render.image_settings.quality = 90
        img.save()
        out[label] = path
    # The game material: the two baked maps, nothing else.
    final = bpy.data.materials.new(name)
    final.use_nodes = True
    ft = final.node_tree
    bsdf = ft.nodes["Principled BSDF"]
    bsdf.inputs["Roughness"].default_value = roughness
    ta = ft.nodes.new("ShaderNodeTexImage")
    ta.image = bpy.data.images.load(out["albedo"])
    ft.links.new(ta.outputs["Color"], bsdf.inputs["Base Color"])
    tn = ft.nodes.new("ShaderNodeTexImage")
    tn.image = bpy.data.images.load(out["normal"])
    tn.image.colorspace_settings.name = "Non-Color"
    nm = ft.nodes.new("ShaderNodeNormalMap")
    ft.links.new(tn.outputs["Color"], nm.inputs["Color"])
    ft.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    obj.data.materials.clear()
    obj.data.materials.append(final)
    return out


def unwrap(obj, margin=0.02):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(50), island_margin=margin)
    bpy.ops.uv.pack_islands(margin=margin)
    bpy.ops.object.mode_set(mode="OBJECT")


def tris(obj):
    return sum(len(p.vertices) - 2 for p in obj.data.polygons)


# ----------------------------------------------------------------- props --

def bale():
    """A small square hay bale, 1.0 x 0.5 x 0.55 m: soft puffy sides, straw
    lying along its length with the faint seams of its flakes, cut stalk
    ends on the ends, and two orange twines running lengthwise over the
    top and around the ends (as on a real bale)."""
    L, H, W = 1.0, 0.5, 0.55
    TW = 0.14                       # twines at y = +-TW
    bpy.ops.mesh.primitive_cube_add(size=1)
    o = bpy.context.object
    o.name = "bale"
    o.scale = (L, W, H)
    bpy.ops.object.transform_apply(scale=True)
    o.location.z = H / 2
    bpy.ops.object.transform_apply(location=True)
    c.bevel(o, 0.06, 3)
    c.apply_all(o)
    bm = bmesh.new()
    bm.from_mesh(o.data)
    cut = lambda co, no: bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=co, plane_no=no)
    for x in (-0.3, -0.1, 0.1, 0.3):
        cut((x, 0, 0), (1, 0, 0))
    for y in (-TW - 0.03, -TW, -TW + 0.03, TW - 0.03, TW, TW + 0.03):
        cut((0, y, 0), (0, 1, 0))
    cut((0, 0, H / 2), (0, 0, 1))
    rnd = random.Random(4)
    for v in bm.verts:
        x, y, z = v.co
        # Puffy between the twines, pulled in under them.
        d = abs(abs(y) - TW)
        pinch = 1.0 - math.exp(-(d / 0.035) ** 2)
        if z > H - 0.07 or z < 0.07:
            v.co.z += (0.016 * pinch - 0.006) * (1 if z > H / 2 else 0)
        if abs(x) > L / 2 - 0.07:
            v.co.x += math.copysign(0.014 * pinch - 0.004 + rnd.uniform(-0.006, 0.006), x)
        if abs(y) > W / 2 - 0.07:
            bulge = 1.0 - (abs(x) / (L / 2)) ** 4
            v.co.y += math.copysign(0.014 * bulge + rnd.uniform(-0.004, 0.004), y)
    bm.to_mesh(o.data)
    bm.free()
    o.data.shade_smooth()

    m = bpy.data.materials.new("straw_proc")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    L_ = nt.links.new
    tc = node(nt, "ShaderNodeTexCoord", (-1600, 0))
    sep = node(nt, "ShaderNodeSeparateXYZ", (-1400, -500))
    L_(tc.outputs["Object"], sep.inputs["Vector"])
    # Strands: noise stretched along x (thin across, long along).
    mp = node(nt, "ShaderNodeMapping", (-1400, 0))
    mp.inputs["Scale"].default_value = (1.2, 32.0, 32.0)
    L_(tc.outputs["Object"], mp.inputs["Vector"])
    strands = node(nt, "ShaderNodeTexNoise", (-1200, 150), Scale=1.0, Detail=8.0, Roughness=0.72, Distortion=0.3)
    L_(mp.outputs["Vector"], strands.inputs["Vector"])
    mp2 = node(nt, "ShaderNodeMapping", (-1400, 250))
    mp2.inputs["Scale"].default_value = (0.6, 90.0, 90.0)
    L_(tc.outputs["Object"], mp2.inputs["Vector"])
    hairs = node(nt, "ShaderNodeTexNoise", (-1200, 400), Scale=1.0, Detail=3.0)
    L_(mp2.outputs["Vector"], hairs.inputs["Vector"])
    mixs = node(nt, "ShaderNodeMix", (-1000, 250))
    mixs.inputs["Factor"].default_value = 0.4
    L_(strands.outputs["Fac"], mixs.inputs["A"])
    L_(hairs.outputs["Fac"], mixs.inputs["B"])
    ramp = node(nt, "ShaderNodeValToRGB", (-800, 250))
    el = ramp.color_ramp.elements
    el[0].position, el[0].color = 0.36, (*c.srgb(0.5, 0.36, 0.14), 1)
    el[1].position, el[1].color = 0.64, (*c.srgb(1.0, 0.9, 0.58), 1)
    e = el.new(0.5)
    e.color = (*c.srgb(0.86, 0.68, 0.3), 1)
    L_(mixs.outputs["Result"], ramp.inputs["Fac"])
    # Flakes: faint darker seams across the length every ~9 cm.
    wave = node(nt, "ShaderNodeTexWave", (-1200, -150), Scale=3.2, Distortion=1.2, Detail=0.0)
    wave.wave_type = "BANDS"
    wave.bands_direction = "X"
    L_(tc.outputs["Object"], wave.inputs["Vector"])
    seam = node(nt, "ShaderNodeMapRange", (-1000, -150))
    seam.inputs["From Min"].default_value = 0.0
    seam.inputs["From Max"].default_value = 0.05
    seam.inputs["To Min"].default_value = 0.86
    seam.inputs["To Max"].default_value = 1.0
    L_(wave.outputs["Fac"], seam.inputs["Value"])
    patch = node(nt, "ShaderNodeTexNoise", (-1200, -350), Scale=3.0, Detail=2.0)
    L_(tc.outputs["Object"], patch.inputs["Vector"])
    pr = node(nt, "ShaderNodeValToRGB", (-1000, -350))
    pr.color_ramp.elements[0].color = (*c.srgb(0.86, 0.9, 0.72), 1)
    pr.color_ramp.elements[1].color = (*c.srgb(1.0, 0.96, 0.88), 1)
    L_(patch.outputs["Fac"], pr.inputs["Fac"])
    t1 = node(nt, "ShaderNodeMix", (-600, 150))
    t1.data_type = "RGBA"
    t1.blend_type = "MULTIPLY"
    t1.inputs["Factor"].default_value = 1.0
    L_(ramp.outputs["Color"], t1.inputs["A"])
    L_(pr.outputs["Color"], t1.inputs["B"])
    t2 = node(nt, "ShaderNodeMix", (-400, 150))
    t2.data_type = "RGBA"
    t2.blend_type = "MULTIPLY"
    t2.inputs["Factor"].default_value = 1.0
    L_(t1.outputs["Result"], t2.inputs["A"])
    L_(seam.outputs["Result"], t2.inputs["B"])
    # Twine mask: | |y| - TW | < 0.016 with a slight wander.
    wob = node(nt, "ShaderNodeTexNoise", (-1200, -700), Scale=3.0)
    L_(tc.outputs["Object"], wob.inputs["Vector"])
    wobs = node(nt, "ShaderNodeMath", (-1000, -700))
    wobs.operation = "MULTIPLY_ADD"
    wobs.inputs[1].default_value = 0.012
    wobs.inputs[2].default_value = -0.006
    L_(wob.outputs["Fac"], wobs.inputs[0])
    ay = node(nt, "ShaderNodeMath", (-1200, -550))
    ay.operation = "ABSOLUTE"
    L_(sep.outputs["Y"], ay.inputs[0])
    off = node(nt, "ShaderNodeMath", (-1000, -550))
    off.operation = "SUBTRACT"
    off.inputs[1].default_value = TW
    L_(ay.outputs[0], off.inputs[0])
    off2 = node(nt, "ShaderNodeMath", (-850, -600))
    off2.operation = "ADD"
    L_(off.outputs[0], off2.inputs[0])
    L_(wobs.outputs[0], off2.inputs[1])
    ad = node(nt, "ShaderNodeMath", (-700, -600))
    ad.operation = "ABSOLUTE"
    L_(off2.outputs[0], ad.inputs[0])
    band = node(nt, "ShaderNodeMapRange", (-550, -600))
    band.inputs["From Min"].default_value = 0.017
    band.inputs["From Max"].default_value = 0.011
    L_(ad.outputs[0], band.inputs["Value"])
    twist = node(nt, "ShaderNodeTexWave", (-850, -850), Scale=45.0, Distortion=0.5)
    twist.wave_type = "BANDS"
    twist.bands_direction = "DIAGONAL"
    L_(tc.outputs["Object"], twist.inputs["Vector"])
    tcol = node(nt, "ShaderNodeMix", (-350, -700))
    tcol.data_type = "RGBA"
    tcol.inputs["A"].default_value = (*c.srgb(0.95, 0.45, 0.14), 1)
    tcol.inputs["B"].default_value = (*c.srgb(0.7, 0.27, 0.07), 1)
    L_(twist.outputs["Fac"], tcol.inputs["Factor"])
    final = node(nt, "ShaderNodeMix", (-150, 100))
    final.data_type = "RGBA"
    L_(band.outputs["Result"], final.inputs["Factor"])
    L_(t2.outputs["Result"], final.inputs["A"])
    L_(tcol.outputs["Result"], final.inputs["B"])
    L_(final.outputs["Result"], bsdf.inputs["Base Color"])
    # Relief: strands, flake seams, and the twine standing proud.
    h1 = node(nt, "ShaderNodeMath", (-400, -250))
    h1.operation = "MULTIPLY"
    L_(mixs.outputs["Result"], h1.inputs[0])
    L_(seam.outputs["Result"], h1.inputs[1])
    h = node(nt, "ShaderNodeMath", (-300, -350))
    h.operation = "MULTIPLY_ADD"
    h.inputs[1].default_value = 0.5
    L_(band.outputs["Result"], h.inputs[0])
    L_(h1.outputs[0], h.inputs[2])
    bump = node(nt, "ShaderNodeBump", (-150, -300), Strength=1.0, Distance=0.02)
    L_(h.outputs[0], bump.inputs["Height"])
    L_(bump.outputs["Normal"], bsdf.inputs["Normal"])
    o.data.materials.append(m)
    unwrap(o)
    return o, dict(target=(0, 0, 0.25), dist=2.6)




# ------------------------------------------------------------- scenery --

def proc(name, base, var=0.12, scale=6.0, dust=0.3, wear=0.0, wear_col=(0.5, 0.45, 0.4), bump=0.15, bands=0):
    """A procedural finish for baking: a base colour with soft mottling,
    dust settling low down, optional worn edges (pointiness) and optional
    horizontal bands (a grille)."""
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    L_ = nt.links.new
    tc = node(nt, "ShaderNodeTexCoord", (-1200, 0))
    nz = node(nt, "ShaderNodeTexNoise", (-1000, 100), Scale=scale, Detail=6.0, Roughness=0.6)
    L_(tc.outputs["Object"], nz.inputs["Vector"])
    shade = node(nt, "ShaderNodeMapRange", (-800, 100))
    shade.inputs["To Min"].default_value = 1.0 - var
    shade.inputs["To Max"].default_value = 1.0 + var
    L_(nz.outputs["Fac"], shade.inputs["Value"])
    col = node(nt, "ShaderNodeMix", (-600, 100))
    col.data_type = "RGBA"
    col.blend_type = "MULTIPLY"
    col.inputs["Factor"].default_value = 1.0
    col.inputs["A"].default_value = (*c.srgb(*base), 1)
    L_(shade.outputs["Result"], col.inputs["B"])
    out = col.outputs["Result"]
    if wear > 0:
        geo = node(nt, "ShaderNodeNewGeometry", (-1000, -200))
        edge = node(nt, "ShaderNodeMapRange", (-800, -200))
        edge.inputs["From Min"].default_value = 0.52
        edge.inputs["From Max"].default_value = 0.6
        edge.inputs["To Max"].default_value = wear
        L_(geo.outputs["Pointiness"], edge.inputs["Value"])
        wm = node(nt, "ShaderNodeMix", (-400, 0))
        wm.data_type = "RGBA"
        wm.inputs["B"].default_value = (*c.srgb(*wear_col), 1)
        L_(edge.outputs["Result"], wm.inputs["Factor"])
        L_(out, wm.inputs["A"])
        out = wm.outputs["Result"]
    if bands:
        sep0 = node(nt, "ShaderNodeSeparateXYZ", (-1000, -500))
        L_(tc.outputs["Object"], sep0.inputs["Vector"])
        w = node(nt, "ShaderNodeMath", (-850, -500))
        w.operation = "MULTIPLY"
        w.inputs[1].default_value = bands * math.tau
        L_(sep0.outputs["Z"], w.inputs[0])
        sn = node(nt, "ShaderNodeMath", (-700, -500))
        sn.operation = "SINE"
        L_(w.outputs[0], sn.inputs[0])
        bm_ = node(nt, "ShaderNodeMapRange", (-550, -500))
        bm_.inputs["From Min"].default_value = -0.2
        bm_.inputs["From Max"].default_value = 0.2
        bm_.inputs["To Min"].default_value = 0.25
        L_(sn.outputs[0], bm_.inputs["Value"])
        bmix = node(nt, "ShaderNodeMix", (-300, -100))
        bmix.data_type = "RGBA"
        bmix.blend_type = "MULTIPLY"
        bmix.inputs["Factor"].default_value = 1.0
        L_(out, bmix.inputs["A"])
        L_(bm_.outputs["Result"], bmix.inputs["B"])
        out = bmix.outputs["Result"]
    if dust > 0:
        sep = node(nt, "ShaderNodeSeparateXYZ", (-1000, -350))
        L_(tc.outputs["Object"], sep.inputs["Vector"])
        low = node(nt, "ShaderNodeMapRange", (-800, -350))
        low.inputs["From Min"].default_value = 0.9
        low.inputs["From Max"].default_value = 0.0
        low.inputs["To Max"].default_value = dust
        L_(sep.outputs["Z"], low.inputs["Value"])
        dn = node(nt, "ShaderNodeTexNoise", (-800, -500), Scale=9.0, Detail=4.0)
        L_(tc.outputs["Object"], dn.inputs["Vector"])
        dd = node(nt, "ShaderNodeMath", (-600, -400))
        dd.operation = "MULTIPLY"
        L_(low.outputs["Result"], dd.inputs[0])
        L_(dn.outputs["Fac"], dd.inputs[1])
        dm = node(nt, "ShaderNodeMix", (-200, 0))
        dm.data_type = "RGBA"
        dm.inputs["B"].default_value = (*c.srgb(0.5, 0.42, 0.32), 1)
        L_(dd.outputs[0], dm.inputs["Factor"])
        L_(out, dm.inputs["A"])
        out = dm.outputs["Result"]
    L_(out, bsdf.inputs["Base Color"])
    if bump > 0:
        bp = node(nt, "ShaderNodeBump", (-200, -300), Strength=bump, Distance=0.01)
        L_(nz.outputs["Fac"], bp.inputs["Height"])
        L_(bp.outputs["Normal"], bsdf.inputs["Normal"])
    return m


def part(mat, op, **kw):
    """Add a primitive with a material; returns it."""
    getattr(bpy.ops.mesh, op)(**kw)
    o = bpy.context.object
    o.data.materials.append(mat)
    return o


def bent_bar(mat, pts, across, w, h, name="bar"):
    """One continuous bar of rectangular section along a polyline `pts`:
    `w` wide along the fixed axis `across`, `h` thick across the path.
    Ends capped. For curved rockers and rails (no seams between pieces)."""
    across = Vector(across).normalized()
    pts = [Vector(p) for p in pts]
    bm = bmesh.new()
    rings = []
    for i, p in enumerate(pts):
        t = (pts[min(i + 1, len(pts) - 1)] - pts[max(i - 1, 0)]).normalized()
        up = t.cross(across).normalized()
        ring = [bm.verts.new(p + across * sx * w / 2 + up * sy * h / 2) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
        rings.append(ring)
    for a, b in zip(rings, rings[1:]):
        for k in range(4):
            bm.faces.new((a[k], a[(k + 1) % 4], b[(k + 1) % 4], b[k]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    o.data.materials.append(mat)
    return o


def join(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        if o.modifiers:
            c.apply_all(o)
    bpy.ops.object.join()
    o = bpy.context.object
    o.name = name
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    return o


def wheel(mats, x, y, r, width, rim_r, lugs):
    """A tyre with a cream rim, centred at (x, y, r); axle along X. Big rear
    tyres get chevron lugs."""
    rubber, rim, metal = mats
    out = []
    t = part(rubber, "primitive_cylinder_add", vertices=28, radius=r - (0.04 if lugs else 0), depth=width,
             location=(x, y, r), rotation=(0, math.pi / 2, 0))
    c.bevel(t, 0.05 if lugs else 0.04, 2)
    out.append(t)
    side = 1 if x > 0 else -1
    d = part(rim, "primitive_cylinder_add", vertices=20, radius=rim_r, depth=width + 0.02,
             location=(x, y, r), rotation=(0, math.pi / 2, 0))
    out.append(d)
    hub = part(metal, "primitive_cylinder_add", vertices=12, radius=rim_r * 0.35, depth=width + 0.08,
               location=(x, y, r), rotation=(0, math.pi / 2, 0))
    out.append(hub)
    if lugs:
        # Chevron lugs on the tread: each half of the V a block lying on the
        # tyre, twisted about its own radial axis, then turned to its angle.
        rs = r - 0.03
        for i in range(lugs):
            a = math.tau * i / lugs
            for sgn in (-1, 1):
                bpy.ops.mesh.primitive_cube_add(size=1)
                lug = bpy.context.object
                lug.data.materials.append(rubber)
                lug.scale = (width * 0.46, 0.075, 0.07)
                lug.rotation_mode = "ZYX"
                lug.rotation_euler = (-a, 0, sgn * 0.45)
                lug.location = (x + sgn * width * 0.24, y + math.sin(a) * rs, r + math.cos(a) * rs)
                out.append(lug)
    return out


def tractor():
    """A small red farm tractor (an original design): big lugged rear tyres,
    small front ones, a long hood with a grille, fenders, a seat, a steering
    wheel and an exhaust stack. About 3.3 x 1.9 x 2.2 m; forward is +Y."""
    red = proc("paint", (0.68, 0.1, 0.07), var=0.08, scale=5, dust=0.35, wear=0.55, wear_col=(0.42, 0.36, 0.33), bump=0.05)
    rubber = proc("rubber", (0.08, 0.08, 0.085), var=0.15, scale=14, dust=0.18, bump=0.3)
    rim = proc("rim", (0.86, 0.8, 0.62), var=0.1, scale=8, dust=0.3, wear=0.4, wear_col=(0.45, 0.36, 0.28), bump=0.05)
    metal = proc("metal", (0.33, 0.34, 0.35), var=0.15, scale=10, dust=0.25, wear=0.4, wear_col=(0.6, 0.6, 0.6), bump=0.1)
    black = proc("seat", (0.09, 0.09, 0.1), var=0.1, scale=10, dust=0.1, bump=0.1)
    grille = proc("grille", (0.25, 0.25, 0.26), var=0.1, scale=10, dust=0.1, bands=28, bump=0.0)
    parts = []
    # Wheels.
    for x in (-0.78, 0.78):
        parts += wheel((rubber, rim, metal), x, -0.75, 0.72, 0.38, 0.44, 18)
    for x in (-0.56, 0.56):
        parts += wheel((rubber, rim, metal), x, 1.15, 0.37, 0.2, 0.22, 0)
    # Front axle and the frame under the hood.
    a = part(metal, "primitive_cube_add", size=1, location=(0, 1.15, 0.37))
    a.scale = (1.0, 0.12, 0.12)
    parts.append(a)
    e = part(metal, "primitive_cube_add", size=1, location=(0, 0.6, 0.62))
    e.scale = (0.44, 1.3, 0.42)
    parts.append(e)
    # Hood: long, rounded on top.
    h = part(red, "primitive_cube_add", size=1, location=(0, 0.6, 1.03))
    h.scale = (0.56, 1.5, 0.48)
    c.bevel(h, 0.09, 3)
    parts.append(h)
    # Grille and headlights.
    g = part(grille, "primitive_cube_add", size=1, location=(0, 1.36, 0.95))
    g.scale = (0.46, 0.04, 0.5)
    parts.append(g)
    for x in (-0.2, 0.2):
        l = part(rim, "primitive_cylinder_add", vertices=12, radius=0.06, depth=0.06, location=(x, 1.37, 1.15), rotation=(math.pi / 2, 0, 0))
        parts.append(l)
    # Body over the transmission, and the footplate.
    b = part(red, "primitive_cube_add", size=1, location=(0, -0.62, 0.72))
    b.scale = (0.62, 0.95, 0.6)
    c.bevel(b, 0.06, 2)
    parts.append(b)
    f = part(metal, "primitive_cube_add", size=1, location=(0, -0.2, 0.5))
    f.scale = (1.25, 0.45, 0.04)
    parts.append(f)
    # Fenders: half shells over the rear tyres.
    for x in (-0.78, 0.78):
        bpy.ops.mesh.primitive_cylinder_add(vertices=28, radius=0.82, depth=0.46, location=(x, -0.75, 0.72), rotation=(0, math.pi / 2, 0), end_fill_type="NOTHING")
        fe = bpy.context.object
        fe.data.materials.append(red)
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
        bm = bmesh.new()
        bm.from_mesh(fe.data)
        # Keep the top half (mesh is now centred on the axle, Z up).
        bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, 0, 0.05), plane_no=(0, 0, 1), clear_inner=True)
        bm.to_mesh(fe.data)
        bm.free()
        sol = fe.modifiers.new("s", "SOLIDIFY")
        sol.thickness = 0.04
        parts.append(fe)
    # Seat with a backrest.
    st = part(black, "primitive_cube_add", size=1, location=(0, -0.85, 1.12))
    st.scale = (0.46, 0.4, 0.09)
    c.bevel(st, 0.04, 2)
    bk = part(black, "primitive_cube_add", size=1, location=(0, -1.06, 1.3))
    bk.scale = (0.46, 0.08, 0.34)
    c.bevel(bk, 0.04, 2)
    sp = part(metal, "primitive_cube_add", size=1, location=(0, -0.85, 1.0))
    sp.scale = (0.08, 0.08, 0.2)
    parts += [st, bk, sp]
    # Steering column and wheel.
    col = part(metal, "primitive_cylinder_add", vertices=10, radius=0.03, depth=0.62, location=(0, -0.28, 1.35), rotation=(-0.55, 0, 0))
    sw = part(black, "primitive_torus_add", major_radius=0.19, minor_radius=0.022, major_segments=20, minor_segments=6,
              location=(0, -0.43, 1.6), rotation=(-0.55, 0, 0))
    parts += [col, sw]
    # Exhaust stack with a cap, and the air intake.
    ex = part(black, "primitive_cylinder_add", vertices=10, radius=0.045, depth=0.75, location=(0.17, 1.0, 1.6))
    cap = part(black, "primitive_cylinder_add", vertices=10, radius=0.06, depth=0.05, location=(0.17, 1.0, 1.98))
    ai = part(metal, "primitive_cylinder_add", vertices=10, radius=0.055, depth=0.38, location=(-0.17, 0.9, 1.43))
    parts += [ex, cap, ai]
    # Drawbar at the back.
    dbar = part(metal, "primitive_cube_add", size=1, location=(0, -1.28, 0.48))
    dbar.scale = (0.14, 0.45, 0.05)
    parts.append(dbar)
    o = join(parts, "tractor")
    o.data.shade_smooth()
    bpy.ops.object.shade_auto_smooth(angle=math.radians(35))
    c.apply_all(o)
    unwrap(o, margin=0.01)
    return o, dict(target=(0, 0, 0.9), dist=5.6), dict(size=1024, roughness=0.6)


def combine():
    """A parked combine harvester (an original design) for the back edge of
    the farm: a wide header with a reel at the front, a feeder house up to
    the cab, a grain tank with its unloading auger folded along the side,
    big lugged drive tyres at the front and small steering tyres at the
    back. About 5.0 x 7.2 x 4.4 m; forward is +Y. Scenery only."""
    paint = proc("paint", (0.86, 0.66, 0.16), var=0.08, scale=4, dust=0.4, wear=0.5, wear_col=(0.45, 0.38, 0.3), bump=0.05)
    rubber = proc("rubber", (0.08, 0.08, 0.085), var=0.15, scale=14, dust=0.2, bump=0.3)
    rim = proc("rim", (0.86, 0.8, 0.62), var=0.1, scale=8, dust=0.3, wear=0.4, wear_col=(0.45, 0.36, 0.28), bump=0.05)
    metal = proc("metal", (0.33, 0.34, 0.35), var=0.15, scale=10, dust=0.3, wear=0.4, wear_col=(0.6, 0.6, 0.6), bump=0.1)
    dark = proc("dark", (0.1, 0.1, 0.11), var=0.1, scale=10, dust=0.15, bump=0.1)
    glass = proc("glass", (0.18, 0.26, 0.3), var=0.05, scale=3, dust=0.1, bump=0.0)
    grille = proc("grille", (0.22, 0.22, 0.23), var=0.1, scale=10, dust=0.1, bands=30, bump=0.0)
    parts = []

    def box(mat, loc, size, bev=0.0, rot=(0, 0, 0)):
        o = part(mat, "primitive_cube_add", size=1, location=loc, rotation=rot)
        o.scale = size
        if bev:
            c.bevel(o, bev, 2)
        parts.append(o)
        return o

    def rod(mat, loc, r, length, rot, verts=10):
        o = part(mat, "primitive_cylinder_add", vertices=verts, radius=r, depth=length, location=loc, rotation=rot)
        parts.append(o)
        return o

    along_x = (0, math.pi / 2, 0)
    along_y = (math.pi / 2, 0, 0)
    # Tyres: big drive tyres at the front, small steering ones at the back.
    for x in (-1.42, 1.42):
        parts.extend(wheel((rubber, rim, metal), x, 0.55, 0.86, 0.62, 0.5, 20))
    for x in (-1.08, 1.08):
        parts.extend(wheel((rubber, rim, metal), x, -2.55, 0.5, 0.3, 0.3, 0))
    box(metal, (0, 0.55, 0.86), (2.3, 0.22, 0.22))
    box(metal, (0, -2.55, 0.5), (1.9, 0.18, 0.18))
    # Body: the threshing housing, with an engine grille and a chopper hood.
    box(paint, (0, -1.05, 2.0), (2.05, 3.9, 2.0), 0.08)
    box(dark, (0, -1.05, 0.95), (1.7, 3.6, 0.3))
    for x in (-1.04, 1.04):
        box(grille, (x, -2.2, 2.45), (0.03, 1.2, 0.7))
    box(paint, (0, -3.15, 1.45), (1.7, 0.55, 1.0), 0.06, (0.35, 0, 0))
    box(dark, (0, -3.3, 0.9), (1.5, 0.35, 0.25))
    # Grain tank on top, with a lip, and the auger folded along the left.
    box(paint, (0, -1.2, 3.45), (2.2, 2.3, 0.9), 0.06)
    box(metal, (0, -1.2, 3.93), (2.25, 2.35, 0.06))
    rod(paint, (-1.28, -0.9, 3.65), 0.15, 4.4, along_y, 14)
    rod(paint, (-1.28, -3.1, 3.65), 0.17, 0.12, along_y, 14)
    box(dark, (-1.28, 1.25, 3.5), (0.22, 0.22, 0.3))
    box(metal, (-1.28, -2.95, 3.0), (0.1, 0.1, 1.2))
    # Exhaust and air intake behind the tank.
    rod(dark, (0.6, -2.55, 3.55), 0.07, 1.1, (0, 0, 0))
    rod(metal, (-0.4, -2.5, 3.3), 0.24, 0.5, (0, 0, 0), 16)
    # Cab: glass box on a pedestal, a roof with an overhang, black posts,
    # and a ladder down the left side.
    box(paint, (0, 0.95, 2.6), (1.5, 1.35, 0.4), 0.04)
    box(glass, (0, 1.05, 3.4), (1.4, 1.3, 1.2))
    for x in (-0.72, 0.72):
        for y in (0.42, 1.68):
            box(dark, (x, y, 3.4), (0.07, 0.07, 1.22))
    box(paint, (0, 1.05, 4.1), (1.7, 1.6, 0.18), 0.05)
    box(dark, (0, 1.05, 4.22), (0.5, 0.3, 0.08))
    for x in (-1.12, -1.42):
        box(dark, (x, 1.25, 1.6), (0.05, 0.05, 2.4), rot=(0.12, 0, 0))
    for i in range(7):
        box(dark, (-1.27, 1.25 - i * 0.04, 0.55 + i * 0.36), (0.32, 0.05, 0.04))
    box(metal, (-1.05, 1.0, 2.82), (0.35, 0.9, 0.05))
    # Feeder house, sloping down from under the cab to the header.
    box(paint, (0, 2.05, 1.2), (1.25, 1.6, 0.75), 0.05, (-0.62, 0, 0))
    # Header: a wide trough with a cutter bar, crop dividers at the ends,
    # and the reel turning over it on two arms.
    hy = 3.05
    box(paint, (0, hy, 0.28), (4.9, 1.15, 0.08))
    box(paint, (0, hy - 0.55, 0.75), (4.9, 0.12, 1.0), 0.03)
    for x in (-2.45, 2.45):
        box(paint, (x, hy, 0.6), (0.08, 1.2, 0.72), 0.02)
        cone = part(paint, "primitive_cone_add", vertices=8, radius1=0.16, radius2=0.0, depth=0.6, location=(x, hy + 0.85, 0.35), rotation=(-math.pi / 2, 0, 0))
        parts.append(cone)
    box(metal, (0, hy + 0.6, 0.27), (4.9, 0.12, 0.05))
    for i in range(24):
        box(metal, (-2.3 + i * 0.2, hy + 0.7, 0.27), (0.05, 0.18, 0.03))
    rod(metal, (0, hy + 0.15, 0.45), 0.13, 4.7, along_x, 12)
    ry, rz = hy + 0.25, 1.25
    rod(metal, (0, ry, rz), 0.06, 4.8, along_x)
    for x in (-2.2, 2.2):
        box(paint, (x, (ry + hy - 0.6) / 2, (rz + 1.35) / 2), (0.08, 0.95, 0.1), rot=(-0.2, 0, 0))
        for k in range(6):
            a = math.tau * k / 6
            box(dark, (x, ry + math.sin(a) * 0.28, rz + math.cos(a) * 0.28), (0.04, 0.04, 0.56), rot=(a, 0, 0))
    for k in range(6):
        a = math.tau * k / 6
        rod(rim, (0, ry + math.sin(a) * 0.55, rz + math.cos(a) * 0.55), 0.035, 4.6, along_x, 6)
    o = join(parts, "combine")
    # join() keeps the last part's origin (up in the reel); put it back on
    # the ground at the centre, as the game expects.
    bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)
    o.data.shade_smooth()
    bpy.ops.object.shade_auto_smooth(angle=math.radians(35))
    c.apply_all(o)
    unwrap(o, margin=0.008)
    return o, dict(target=(0, 0.2, 1.9), dist=11.5), dict(size=1024, roughness=0.6)


def rocking_chair():
    """A wooden rocking chair for the farmhouse fireplace (scenery): two
    curved rockers, turned legs, a spindle back with a curved top rail,
    arms, and a patchwork cushion. About 0.62 x 0.9 x 1.12 m; it faces +Y."""
    wood = proc("wood", (0.46, 0.3, 0.17), var=0.12, scale=18, dust=0.15, wear=0.35, wear_col=(0.62, 0.45, 0.28), bump=0.08, bands=0)
    cushion = proc("cushion", (0.66, 0.2, 0.18), var=0.18, scale=9, dust=0.05, bump=0.1)
    parts = []

    def box(mat, loc, size, rot=(0, 0, 0), bev=0.006):
        o = part(mat, "primitive_cube_add", size=1, location=loc, rotation=rot)
        o.scale = size
        if bev:
            c.bevel(o, bev, 2)
        parts.append(o)
        return o

    def rod(mat, a, b, r, verts=8):
        a = Vector(a)
        b = Vector(b)
        d = b - a
        o = part(mat, "primitive_cylinder_add", vertices=verts, radius=r, depth=d.length, location=(a + b) / 2)
        o.rotation_mode = "QUATERNION"
        o.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(d.normalized())
        parts.append(o)
        return o

    # Rockers: arcs under each side, low in the middle, curling up at the ends.
    R, half = 1.35, 0.46
    for x in (-0.27, 0.27):
        n = 16
        pts = []
        for i in range(n + 1):
            t = -half + 2 * half * i / n
            a = t / R
            pts.append((x, R * math.sin(a), 0.035 + R * (1 - math.cos(a))))
        parts.append(bent_bar(wood, pts, (1, 0, 0), 0.035, 0.045, "rocker"))
    # Legs from the rockers up to the seat.
    for x in (-0.25, 0.25):
        for y in (-0.2, 0.22):
            rod(wood, (x, y, 0.06), (x, y, 0.44), 0.022)
    # Seat, stretchers and the cushion.
    box(wood, (0, 0.01, 0.46), (0.56, 0.5, 0.04))
    for y in (-0.2, 0.22):
        rod(wood, (-0.25, y, 0.18), (0.25, y, 0.18), 0.012)
    box(cushion, (0, 0.02, 0.505), (0.48, 0.44, 0.06), bev=0.02)
    # Back: two posts leaning back, a curved top rail, spindles.
    lean = 0.16
    for x in (-0.25, 0.25):
        rod(wood, (x, -0.22, 0.44), (x, -0.22 - lean, 1.1), 0.022)
    top = []
    for i in range(9):
        x = -0.25 + 0.5 * i / 8
        top.append((x, -0.22 - lean - 0.035 * (1 - (2 * i / 8 - 1) ** 2), 1.06))
    parts.append(bent_bar(wood, top, (0, 0, 1), 0.09, 0.03, "top_rail"))
    for i in range(5):
        x = -0.17 + 0.34 * i / 4
        rod(wood, (x, -0.22, 0.48), (x, -0.22 - lean * 0.85, 1.02), 0.011, 6)
    box(wood, (0, -0.22 - lean * 0.25, 0.62), (0.5, 0.03, 0.04))
    # Arms on two supports each side.
    for x in (-0.29, 0.29):
        rod(wood, (x, 0.2, 0.47), (x, 0.2, 0.68), 0.016)
        box(wood, (x, 0.0, 0.69), (0.07, 0.5, 0.03))
    o = join(parts, "rocking_chair")
    bpy.ops.object.transform_apply(location=True, rotation=False, scale=False)
    c.apply_all(o)
    unwrap(o, margin=0.01)
    return o, dict(target=(0, 0, 0.55), dist=2.6), dict(size=512, roughness=0.7)


BUILDERS = {"bale": bale, "tractor": tractor, "combine": combine, "rocking_chair": rocking_chair}


def build(name, show=True):
    c.reset()
    res = BUILDERS[name]()
    obj, view = res[0], res[1]
    print("tris", name, tris(obj))
    bake(obj, name, **(res[2] if len(res) > 2 else {}))
    os.makedirs(MODELS, exist_ok=True)
    path = os.path.join(MODELS, name + ".glb")
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True,
                              export_yup=True, export_image_format="AUTO")
    print("wrote", path, os.path.getsize(path) // 1024, "KB")
    if show:
        os.makedirs(PREVIEWS, exist_ok=True)
        c.sheet(os.path.join(PREVIEWS, name + ".png"), [(18, 35), (30, 150), (8, 90)], **view)


if __name__ == "__main__":
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    for n in args or list(BUILDERS):
        build(n, show="--no-preview" not in sys.argv)
