"""شخصية راوي ثلاثية الأبعاد (Blender / Cycles).

الجسم والوجه والشعر واللبس مبنية بالكود (skin modifier + subsurf + armature).
تنرسم طبقات رمادية يلوّنها التطبيق (بشرة، شعر، غطاء راس، لبس) عشان أي
تركيبة تشتغل، وكل طبقة تنرسم ومعها "holdout" للي قدامها (اليدين، الكتب)
فتركيبها فوق بعض يطلع صحيح.

  bvenv/bin/python tools/blender/character.py --preview --pose writing --hair short --outfit tee
  bvenv/bin/python tools/blender/character.py --render --out build/char_layers   # كل الطبقات
"""

import argparse
import json
import math
import os
import sys

import bpy  # noqa: E402
import bmesh
from mathutils import Matrix, Vector

ap = argparse.ArgumentParser()
ap.add_argument("--out", default="/tmp/char_out")
ap.add_argument("--preview", action="store_true")
ap.add_argument("--render", action="store_true")
ap.add_argument("--hair", default="short")
ap.add_argument("--outfit", default="tee")
ap.add_argument("--pose", default="writing")
ap.add_argument("--res", type=int, default=480)
ap.add_argument("--samples", type=int, default=48)
ap.add_argument("--skin", default="d7a27b")
ap.add_argument("--haircolor", default="3b2619")
ap.add_argument("--cloth", default="4a6fa8")
ap.add_argument("--only", default="")
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
args = ap.parse_args(argv)
os.makedirs(args.out, exist_ok=True)

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

COLL = {}


def coll(name):
    if name not in COLL:
        c = bpy.data.collections.new(name)
        scene.collection.children.link(c)
        COLL[name] = c
    return COLL[name]


def link(obj, cname):
    for c in list(obj.users_collection):
        c.objects.unlink(obj)
    coll(cname).objects.link(obj)
    return obj


def srgb(h):
    h = h.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c)


def smoothstep(e0, e1, x):
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3 - 2 * t)


def gauss(d2, s):
    return math.exp(-d2 / (2 * s * s))


# ═══════════════ المواد ═══════════════
GRAY = (0.86, 0.86, 0.86)


def principled(name, color=GRAY, rough=0.5, sss=0.0, coat=0.0, sheen=0.0, metal=0.0, spec=0.5):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    b.inputs["Coat Weight"].default_value = coat
    b.inputs["Sheen Weight"].default_value = sheen
    b.inputs["Specular IOR Level"].default_value = spec
    if sss:
        b.inputs["Subsurface Weight"].default_value = sss
        b.inputs["Subsurface Radius"].default_value = (1.0, 0.4, 0.25)
        b.inputs["Subsurface Scale"].default_value = 0.01
    return m


def add_texture(m, kind, scale, strength, stretch=(1, 1, 1), color_mix=0.0, coords="Object"):
    """نتوء (bump) ومعه تلوين خفيف بنفس النقشة."""
    nt = m.node_tree
    n, l = nt.nodes, nt.links
    b = n["Principled BSDF"]
    tc = n.new("ShaderNodeTexCoord")
    mp = n.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = stretch
    l.new(tc.outputs[coords], mp.inputs["Vector"])
    if kind == "noise":
        t = n.new("ShaderNodeTexNoise")
        t.inputs["Scale"].default_value = scale
        t.inputs["Detail"].default_value = 8
        out = t.outputs["Fac"]
    elif kind == "wave":
        t = n.new("ShaderNodeTexWave")
        t.inputs["Scale"].default_value = scale
        t.inputs["Distortion"].default_value = 3
        t.inputs["Detail"].default_value = 8
        t.inputs["Detail Roughness"].default_value = 0.7
        out = t.outputs["Fac"]
    elif kind == "rib":
        t = n.new("ShaderNodeTexWave")
        t.wave_type = "BANDS"
        t.bands_direction = "X"
        t.inputs["Scale"].default_value = scale
        t.inputs["Distortion"].default_value = 0
        out = t.outputs["Fac"]
    else:
        t = n.new("ShaderNodeTexVoronoi")
        t.inputs["Scale"].default_value = scale
        out = t.outputs["Distance"]
    l.new(mp.outputs["Vector"], t.inputs["Vector"])
    bump = n.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = strength
    l.new(out, bump.inputs["Height"])
    l.new(bump.outputs["Normal"], b.inputs["Normal"])
    if color_mix:
        mx = n.new("ShaderNodeMix")
        mx.data_type = "RGBA"
        mx.blend_type = "MULTIPLY"
        mx.inputs["Factor"].default_value = color_mix
        mx.inputs["A"].default_value = b.inputs["Base Color"].default_value[:]
        l.new(out, mx.inputs["B"])
        l.new(mx.outputs["Result"], b.inputs["Base Color"])
    return m


def mat_iris():
    m = bpy.data.materials.new("iris")
    m.use_nodes = True
    nt = m.node_tree
    n, l = nt.nodes, nt.links
    b = n["Principled BSDF"]
    tc = n.new("ShaderNodeTexCoord")
    sep = n.new("ShaderNodeSeparateXYZ")
    l.new(tc.outputs["Object"], sep.inputs["Vector"])

    def mul(a, b_):
        x = n.new("ShaderNodeMath")
        x.operation = "MULTIPLY"
        l.new(a, x.inputs[0])
        l.new(b_, x.inputs[1])
        return x.outputs[0]

    add = n.new("ShaderNodeMath")
    add.operation = "ADD"
    l.new(mul(sep.outputs["X"], sep.outputs["X"]), add.inputs[0])
    l.new(mul(sep.outputs["Z"], sep.outputs["Z"]), add.inputs[1])
    r = n.new("ShaderNodeMath")
    r.operation = "SQRT"
    l.new(add.outputs[0], r.inputs[0])
    ramp = n.new("ShaderNodeValToRGB")
    cr = ramp.color_ramp
    cr.interpolation = "EASE"
    R = EYE_R
    cr.elements[0].position = 0.0
    cr.elements[0].color = (0.004, 0.003, 0.003, 1)
    cr.elements[1].position = R * 0.27
    cr.elements[1].color = (0.03, 0.016, 0.008, 1)
    for pos, col in ((R * 0.42, "6b4428"), (R * 0.56, "4a2c18"), (R * 0.63, "1c120b"), (R * 0.68, "efe9e2")):
        e = cr.elements.new(pos)
        e.color = (*srgb(col), 1)
    l.new(r.outputs[0], ramp.inputs["Fac"])
    front = n.new("ShaderNodeMath")
    front.operation = "LESS_THAN"
    front.inputs[1].default_value = 0
    l.new(sep.outputs["Y"], front.inputs[0])
    mix = n.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    l.new(front.outputs[0], mix.inputs["Factor"])
    mix.inputs["A"].default_value = (*srgb("efe9e2"), 1)
    l.new(ramp.outputs["Color"], mix.inputs["B"])
    # خطوط القزحية
    vor = n.new("ShaderNodeTexNoise")
    vor.inputs["Scale"].default_value = 2200
    vor.inputs["Detail"].default_value = 4
    l.new(tc.outputs["Object"], vor.inputs["Vector"])
    mm = n.new("ShaderNodeMix")
    mm.data_type = "RGBA"
    mm.blend_type = "OVERLAY"
    mm.inputs["Factor"].default_value = 0.25
    l.new(mix.outputs["Result"], mm.inputs["A"])
    l.new(vor.outputs["Color"], mm.inputs["B"])
    l.new(mm.outputs["Result"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.1
    b.inputs["Coat Weight"].default_value = 1.0
    b.inputs["Coat Roughness"].default_value = 0.01
    return m


EYE_R = 0.0185

M = {
    "skin": add_texture(principled("skin", GRAY, rough=0.48, sss=0.22, spec=0.4), "noise", 500, 0.025),
    "lips": principled("lips", (0.86, 0.6, 0.6), rough=0.32, sss=0.2),
    "hair": add_texture(principled("hair", GRAY, rough=0.38, coat=0.25), "wave", 3.0, 0.45, stretch=(36, 36, 1.5), color_mix=0.25),
    "curl": add_texture(principled("curl", GRAY, rough=0.45, coat=0.15), "wave", 9.0, 0.5, stretch=(1, 1, 1), color_mix=0.2),
    "brow": add_texture(principled("brow", (0.3, 0.3, 0.3), rough=0.7), "wave", 2.0, 0.3, stretch=(80, 80, 80), color_mix=0.3),
    "beard": add_texture(principled("beard", (0.5, 0.5, 0.5), rough=0.8), "noise", 900, 0.4, color_mix=0.35),
    "cloth": add_texture(principled("cloth", GRAY, rough=0.82, sheen=0.5), "noise", 700, 0.06),
    "knit": add_texture(principled("knit", GRAY, rough=0.9, sheen=0.6), "rib", 260, 0.18),
    "rib": add_texture(principled("rib", GRAY, rough=0.9, sheen=0.5), "rib", 600, 0.25),
    "drape": add_texture(principled("drape", GRAY, rough=0.75, sheen=0.6), "wave", 1.6, 0.25, stretch=(9, 9, 1)),
    "sclera": principled("sclera", srgb("efe9e2"), rough=0.15, coat=1.0),
    "iris": mat_iris(),
    "lash": principled("lash", srgb("120d0b"), rough=0.6),
    "denim": add_texture(principled("denim", srgb("2c3345"), rough=0.85, sheen=0.3), "noise", 900, 0.08),
    "shoe": principled("shoe", srgb("e8e4de"), rough=0.5, coat=0.2),
    "sole": principled("sole", srgb("3a3532"), rough=0.6),
    "white": add_texture(principled("white", srgb("f1efe9"), rough=0.8, sheen=0.4), "noise", 700, 0.05),
    "agal": add_texture(principled("agal", srgb("141416"), rough=0.55, sheen=0.3), "wave", 40, 0.6, stretch=(1, 1, 1)),
    "gold": principled("gold", srgb("c9a256"), rough=0.3, metal=1.0),
    "metal": principled("metal", srgb("aeb3ba"), rough=0.25, metal=1.0),
    "metal_dark": principled("metal_dark", srgb("2b2e33"), rough=0.35, metal=0.6),
    "screen": principled("screen", srgb("0d1118"), rough=0.08, coat=1.0),
    "paper": add_texture(principled("paper", srgb("f2ead8"), rough=0.85), "noise", 300, 0.03),
    "ink": principled("ink", srgb("3a4a7a"), rough=0.6),
    "cover_red": principled("cover_red", srgb("7a2a2a"), rough=0.55, coat=0.2),
    "cover_green": principled("cover_green", srgb("2a5a3c"), rough=0.55, coat=0.2),
    "cover_blue": principled("cover_blue", srgb("2a3e6a"), rough=0.55, coat=0.2),
    "pen": principled("pen", srgb("1b2742"), rough=0.3, coat=0.5),
}


# ═══════════════ أدوات الهندسة ═══════════════
def obj_from_bm(bm, name, mat, cname, smooth=True):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    scene.collection.objects.link(o)
    if mat:
        me.materials.append(mat)
    if smooth:
        for p in me.polygons:
            p.use_smooth = True
    return link(o, cname)


def select_only(o):
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o


def apply_mods(o):
    select_only(o)
    for m in list(o.modifiers):
        bpy.ops.object.modifier_apply(modifier=m.name)


class Graph:
    """هيكل نقاط لـ Skin modifier."""

    def __init__(self):
        self.V, self.E, self.R = [], [], []

    def add(self, p, r, parent=None):
        self.V.append(tuple(p))
        self.R.append(r if isinstance(r, tuple) else (r, r))
        i = len(self.V) - 1
        if parent is not None:
            self.E.append((parent, i))
        return i

    def mesh(self, name, mat, cname, subsurf=2, smooth_branch=0.6):
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.V, self.E, [])
        o = bpy.data.objects.new(name, me)
        scene.collection.objects.link(o)
        sk = o.modifiers.new("skin", "SKIN")
        sk.use_smooth_shade = True
        sk.branch_smoothing = smooth_branch
        for i, v in enumerate(me.skin_vertices[0].data):
            v.radius = self.R[i]
            v.use_root = i == 0
        if subsurf:
            ss = o.modifiers.new("sub", "SUBSURF")
            ss.levels = subsurf
            ss.render_levels = subsurf
        apply_mods(o)
        o.data.materials.append(mat)
        for p in o.data.polygons:
            p.use_smooth = True
        return link(o, cname)


def sphere_bm(radius=1.0, u=48, v=32):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=u, v_segments=v, radius=radius)
    return bm


def lathe(name, profile, mat, cname, segs=64, center=(0, 0, 0), squash=(1, 1), angle=(0, 2 * math.pi), cap=False):
    """سطح دوران: profile = [(r, z)] من فوق لتحت."""
    bm = bmesh.new()
    rings = []
    full = abs(angle[1] - angle[0] - 2 * math.pi) < 1e-6
    n = segs if full else segs + 1
    for (r, z) in profile:
        ring = []
        for k in range(n):
            a = angle[0] + (angle[1] - angle[0]) * k / segs
            ring.append(bm.verts.new((center[0] + r * math.sin(a) * squash[0], center[1] - r * math.cos(a) * squash[1], center[2] + z)))
        rings.append(ring)
    for a, b in zip(rings, rings[1:]):
        for k in range(segs):
            k2 = (k + 1) % n
            bm.faces.new((a[k], a[k2], b[k2], b[k]))
    return obj_from_bm(bm, name, mat, cname)


def add_mod_subsurf(o, lv=1):
    ss = o.modifiers.new("sub", "SUBSURF")
    ss.levels = lv
    ss.render_levels = lv
    return o


def solidify(o, t, offset=1.0):
    s = o.modifiers.new("sol", "SOLIDIFY")
    s.thickness = t
    s.offset = offset
    return o


def tube(name, pts, radii, mat, cname, subsurf=1):
    g = Graph()
    prev = None
    for p, r in zip(pts, radii):
        prev = g.add(p, r, prev)
    return g.mesh(name, mat, cname, subsurf=subsurf)


# ═══════════════ الأبعاد (متر) والهيكل ═══════════════
HIP_Z = 0.70
SH_Z = 1.085
SH_X = 0.152
NECK_BASE = Vector((0, 0.006, 1.115))
HEAD_C = Vector((0, 0.0, 1.29))
HEAD = (0.084, 0.098, 0.114)  # أنصاف الأقطار

BONES = {
    "hips": ((0, 0.01, HIP_Z), (0, 0.01, 0.82), None),
    "spine": ((0, 0.01, 0.82), (0, 0.012, 0.96), "hips"),
    "chest": ((0, 0.012, 0.96), NECK_BASE[:], "spine"),
    "neck": (NECK_BASE[:], (0, 0.0, 1.19), "chest"),
    "head": ((0, 0.0, 1.19), (0, 0.0, 1.40), "neck"),
    "shoulder.L": ((0.03, 0.01, 1.09), (SH_X, 0.012, SH_Z), "chest"),
    "upperarm.L": ((SH_X, 0.012, SH_Z), (SH_X + 0.03, 0.02, 0.87), "shoulder.L"),
    "forearm.L": ((SH_X + 0.03, 0.02, 0.87), (SH_X + 0.04, 0.0, 0.69), "upperarm.L"),
    "hand.L": ((SH_X + 0.04, 0.0, 0.69), (SH_X + 0.043, -0.006, 0.60), "forearm.L"),
    "thigh.L": ((0.075, 0.01, HIP_Z), (0.08, 0.0, 0.39), "hips"),
    "shin.L": ((0.08, 0.0, 0.39), (0.08, 0.02, 0.07), "thigh.L"),
    "foot.L": ((0.08, 0.02, 0.07), (0.08, -0.09, 0.02), "shin.L"),
}
for k in list(BONES):
    if k.endswith(".L"):
        h, t, p = BONES[k]
        BONES[k[:-2] + ".R"] = ((-h[0], h[1], h[2]), (-t[0], t[1], t[2]), p[:-2] + ".R" if p and p.endswith(".L") else p)


def build_armature():
    ad = bpy.data.armatures.new("rig")
    rig = bpy.data.objects.new("rig", ad)
    scene.collection.objects.link(rig)
    link(rig, "rig")
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    for name, (h, t, p) in BONES.items():
        b = ad.edit_bones.new(name)
        b.head = h
        b.tail = t
    for name, (h, t, p) in BONES.items():
        if p:
            ad.edit_bones[name].parent = ad.edit_bones[p]
    bpy.ops.object.mode_set(mode="OBJECT")
    return rig


RIG = build_armature()


def bind_rigid(o, bone):
    bpy.context.view_layer.update()
    mw = o.matrix_world.copy()
    o.parent = RIG
    o.parent_type = "BONE"
    o.parent_bone = bone
    bpy.context.view_layer.update()
    o.matrix_world = mw
    return o


def bind_auto(o):
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    RIG.select_set(True)
    bpy.context.view_layer.objects.active = RIG
    bpy.ops.object.parent_set(type="ARMATURE_AUTO")
    return o


def bind_weights_from(o, src):
    """يعطي اللبس نفس أوزان الجسم (أدق من التلقائي للقماش اللاصق)."""
    o.parent = RIG
    for vg in src.vertex_groups:
        o.vertex_groups.new(name=vg.name)
    dt = o.modifiers.new("dt", "DATA_TRANSFER")
    dt.object = src
    dt.use_vert_data = True
    dt.data_types_verts = {"VGROUP_WEIGHTS"}
    dt.vert_mapping = "POLYINTERP_NEAREST"
    select_only(o)
    bpy.ops.object.datalayout_transfer(modifier="dt")
    bpy.ops.object.modifier_apply(modifier="dt")
    am = o.modifiers.new("arm", "ARMATURE")
    am.object = RIG
    # الـ armature قبل الـ solidify
    while o.modifiers.find("arm") > 0:
        bpy.ops.object.modifier_move_up(modifier="arm")
    return o


# ═══════════════ الجسم ═══════════════
def build_body():
    g = Graph()
    pelvis = g.add((0, 0.012, 0.74), (0.105, 0.078))
    waist = g.add((0, 0.014, 0.85), (0.086, 0.064), pelvis)
    chest = g.add((0, 0.014, 0.97), (0.102, 0.07), waist)
    upper = g.add((0, 0.01, 1.05), (0.098, 0.06), chest)
    neckb = g.add(NECK_BASE, (0.036, 0.036), upper)
    g.add((0, 0.006, 1.215), (0.033, 0.034), neckb)
    for s in (1, -1):
        sh0 = g.add((s * 0.082, 0.012, 1.08), (0.046, 0.044), upper)
        sh = g.add((s * SH_X, 0.012, SH_Z - 0.008), (0.04, 0.038), sh0)
        el = g.add((s * (SH_X + 0.03), 0.02, 0.87), (0.029, 0.029), sh)
        wr = g.add((s * (SH_X + 0.04), 0.0, 0.69), (0.02, 0.016), el)
        hx = s * (SH_X + 0.042)
        palm = g.add((hx, -0.002, 0.648), (0.025, 0.0105), wr)
        for dx, ln in ((-0.0145, 0.033), (-0.0048, 0.039), (0.0048, 0.037), (0.0145, 0.029)):
            fx = hx - dx * s
            b0 = g.add((fx, -0.002, 0.628), (0.0068, 0.0064), palm)
            b1 = g.add((fx, -0.006, 0.628 - ln * 0.55), (0.006, 0.0057), b0)
            g.add((fx, -0.011, 0.628 - ln), (0.0052, 0.005), b1)
        t0 = g.add((hx - s * 0.02, -0.01, 0.672), (0.0092, 0.0082), wr)
        t1 = g.add((hx - s * 0.031, -0.024, 0.652), (0.0075, 0.0071), t0)
        g.add((hx - s * 0.036, -0.032, 0.636), (0.0064, 0.006), t1)
        hp = g.add((s * 0.07, 0.01, HIP_Z + 0.02), (0.066, 0.064), pelvis)
        kn = g.add((s * 0.08, 0.0, 0.39), (0.043, 0.045), hp)
        an = g.add((s * 0.08, 0.02, 0.085), (0.029, 0.029), kn)
        g.add((s * 0.08, -0.075, 0.03), (0.033, 0.021), an)
    return g.mesh("body", M["skin"], "skin", subsurf=2)


def build_head():
    bm = sphere_bm(1.0, 128, 96)
    hx, hy, hz = HEAD
    for v in bm.verts:
        x, y, z = v.co
        X, Y, Z = x * hx, y * hy, z * hz
        low = smoothstep(0.005, -0.11, Z)
        X *= 1 - 0.32 * low
        Y *= 1 - 0.16 * low
        if Y < 0:
            Y -= 0.01 * low  # الذقن لقدام
            Y *= 0.93 + 0.07 * min(1, abs(X) / 0.058)  # وجه مسطح
            Y *= 1 - 0.06 * smoothstep(0.06, 0.1, Z)  # جبهة ترجع
        else:
            Y *= 1.05
        if Y > 0.02:
            Z += 0.004 * smoothstep(0.02, 0.09, Y)
        p = Vector((X, Y, Z))
        nrm = p.normalized()
        d = 0.0
        if Y < -0.035:
            for ex in (0.0345, -0.0345):
                d -= 0.016 * gauss((X - ex) ** 2 * 0.8 + (Z - 0.007) ** 2, 0.015)
            # عظم الحاجب
            d += 0.004 * gauss((Z - 0.03) ** 2, 0.006) * gauss(X ** 2, 0.045)
            # الأنف: جسر وطرف وجناحين
            ridge = smoothstep(0.022, -0.026, Z) * smoothstep(-0.052, -0.02, Z)
            d += 0.017 * ridge * gauss(X ** 2, 0.0068 + 0.004 * smoothstep(0.0, -0.03, Z))
            d += 0.009 * gauss(X ** 2 + (Z + 0.027) ** 2, 0.008)
            for nx in (0.0125, -0.0125):
                d += 0.0045 * gauss((X - nx) ** 2 + (Z + 0.031) ** 2, 0.0055)
            d -= 0.002 * gauss(X ** 2 + (Z + 0.04) ** 2, 0.004)  # تحت الأنف
            # الفم والذقن
            d += 0.006 * gauss(X ** 2 / 2.2 + (Z + 0.056) ** 2, 0.012)
            d -= 0.0025 * gauss(X ** 2 / 3 + (Z + 0.072) ** 2, 0.004)
            d += 0.008 * gauss(X ** 2 * 1.2 + (Z + 0.09) ** 2, 0.013)
            # الخدود
            for cx in (0.046, -0.046):
                d += 0.005 * gauss((X - cx) ** 2 + (Z + 0.018) ** 2, 0.017)
        v.co = p + nrm * d
    o = obj_from_bm(bm, "head", M["skin"], "skin")
    o.location = HEAD_C
    return o


def build_ears():
    out = []
    for s in (1, -1):
        bm = sphere_bm(1, 24, 16)
        for v in bm.verts:
            x, y, z = v.co
            v.co = Vector((x * 0.0075, y * 0.016, z * 0.026))
            if x * s > 0:
                v.co.x -= s * 0.0035 * gauss(y * y + (z - 0.1) ** 2, 0.45)
        o = obj_from_bm(bm, f"ear{s}", M["skin"], "skin")
        o.location = HEAD_C + Vector((s * 0.081, 0.014, 0.0))
        o.rotation_euler = (0.1, s * -0.3, 0)
        out.append(o)
    return out


EYE_C = [HEAD_C + Vector((s * 0.0345, -0.0745, 0.007)) for s in (1, -1)]
EYE_TILT = math.radians(-8)


def cap_mesh(name, edge_deg, cname, s, r_mul=1.1, flip=False):
    bm = bmesh.new()
    r = EYE_R * r_mul
    rows, cols = 16, 30
    grid = []
    for i in range(rows + 1):
        th = math.radians(edge_deg) * i / rows
        row = []
        for j in range(cols + 1):
            ph = math.radians(-105 + 210 * j / cols)
            x = r * math.sin(th) * math.sin(ph)
            y = -r * math.sin(th) * math.cos(ph)
            z = r * math.cos(th) * (-1 if flip else 1)
            row.append(bm.verts.new((x, y, z)))
        grid.append(row)
    for i in range(rows):
        for j in range(cols):
            f = (grid[i][j], grid[i][j + 1], grid[i + 1][j + 1], grid[i + 1][j])
            if len(set(f)) == 4:
                bm.faces.new(f if not flip else f[::-1])
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-7)
    o = obj_from_bm(bm, name, M["skin"], cname)
    return solidify(o, 0.0016)


def build_face():
    parts = {"eyes": [], "lid_upper": [], "lid_lower": [], "lid_closed": [], "lash": [], "brow": []}
    for i, s in enumerate((1, -1)):
        bpy.ops.mesh.primitive_uv_sphere_add(radius=EYE_R, location=(0, 0, 0), segments=48, ring_count=32)
        e = bpy.context.active_object
        e.name = f"eye{s}"
        e.data.materials.append(M["iris"])
        for p in e.data.polygons:
            p.use_smooth = True
        link(e, "eyes")
        e.location = EYE_C[i]
        parts["eyes"].append(e)
        up = cap_mesh(f"lidU{s}", 54, "skin", s)
        lo = cap_mesh(f"lidL{s}", 58, "skin", s, r_mul=1.08, flip=True)
        cl = cap_mesh(f"lidC{s}", 122, "lids", s, r_mul=1.12)
        for o in (up, lo, cl):
            o.location = EYE_C[i]
            o.rotation_euler = (EYE_TILT, 0, s * 0.12)
        parts["lid_upper"].append(up)
        parts["lid_lower"].append(lo)
        parts["lid_closed"].append(cl)
        # رموش على حافة الجفن (تتحرك معه)
        bm = bmesh.new()
        pts = []
        th = math.radians(54)
        r = EYE_R * 1.13
        for k in range(17):
            ph = math.radians(-92 + 184 * k / 16)
            pts.append(bm.verts.new((r * math.sin(th) * math.sin(ph), -r * math.sin(th) * math.cos(ph), r * math.cos(th) + 0.0004)))
        for a_, b_ in zip(pts, pts[1:]):
            bm.edges.new((a_, b_))
        me = bpy.data.meshes.new("lash")
        bm.to_mesh(me)
        bm.free()
        la = bpy.data.objects.new(f"lash{s}", me)
        scene.collection.objects.link(la)
        la.parent = up
        sk = la.modifiers.new("sk", "SKIN")
        for k, v in enumerate(me.skin_vertices[0].data):
            t = k / 16
            outer = t if s > 0 else 1 - t
            rr = 0.001 + 0.0009 * math.sin(math.pi * t) + 0.0014 * outer ** 3
            v.radius = (rr, rr * 0.8)
        me.materials.append(M["lash"])
        link(la, "eyes")
        parts["lash"].append(la)
        # الحاجب
        bm = bmesh.new()
        pts = []
        for k in range(11):
            t = k / 10
            x = s * (0.013 + t * 0.04)
            z = 0.038 + 0.0065 * math.sin(math.pi * (0.15 + 0.75 * t)) - 0.003 * t
            yy = -HEAD[1] * 0.93 + 0.014 * t * t + 0.006
            pts.append(bm.verts.new((x, yy, z)))
        for a_, b_ in zip(pts, pts[1:]):
            bm.edges.new((a_, b_))
        me = bpy.data.meshes.new("brow")
        bm.to_mesh(me)
        bm.free()
        br = bpy.data.objects.new(f"brow{s}", me)
        scene.collection.objects.link(br)
        br.location = HEAD_C
        sk = br.modifiers.new("sk", "SKIN")
        for k, v in enumerate(me.skin_vertices[0].data):
            t = k / 10
            v.radius = (0.0042 * (1 - 0.55 * t) + 0.0014, 0.0017)
        add_mod_subsurf(br, 1)
        me.materials.append(M["brow"])
        link(br, "brows")
        parts["brow"].append(br)
    return parts


def build_lips():
    bm = sphere_bm(1, 40, 20)
    for v in bm.verts:
        x, y, z = v.co
        w = 1 - 0.6 * x * x
        X = x * 0.0195
        Z = z * 0.0068 * w
        Z += (-0.0016 if z < 0 else 0.0007) * (1 - x * x)
        if z > 0:  # قوس كيوبيد
            Z -= 0.0012 * gauss(x * x, 0.12)
            Z += 0.0006 * gauss((abs(x) - 0.25) ** 2, 0.12)
        Y = y * 0.0048 * w
        # ابتسامة خفيفة: الأطراف لفوق
        Z += 0.0018 * x * x
        v.co = Vector((X, Y, Z))
    o = obj_from_bm(bm, "lips", M["lips"], "skin")
    o.location = HEAD_C + Vector((0, -0.0935, -0.0605))
    return o


def build_beard(full=True):
    """لحية مرتبة: قشرة على الفك."""
    bm = sphere_bm(1.0, 96, 64)
    hx, hy, hz = HEAD
    dead = []
    for v in bm.verts:
        x, y, z = v.co
        X, Y, Z = x * hx, y * hy, z * hz
        low = smoothstep(0.005, -0.11, Z)
        X *= 1 - 0.32 * low
        Y *= 1 - 0.16 * low
        if Y < 0:
            Y -= 0.01 * low
            Y *= 0.93 + 0.07 * min(1, abs(X) / 0.058)
        p = Vector((X, Y, Z)) * 1.035
        v.co = p
        # المنطقة: تحت الخدود، والفك، والشنب
        cheek_line = -0.028 + 0.02 * smoothstep(0.03, 0.08, abs(X))
        keep = Z < cheek_line and Y < 0.035 and Z > -0.13
        # فتحة الفم
        if abs(X) < 0.017 and -0.068 < Z < -0.052 and Y < 0:
            keep = False
        # فوق الشفة: شنب بس
        if Z > -0.05 and abs(X) < 0.03 and Y < 0:
            keep = Z < -0.043 and full
        if not full and Z < -0.1:
            keep = False
        if not keep:
            dead.append(v)
    bmesh.ops.delete(bm, geom=dead, context="VERTS")
    o = obj_from_bm(bm, "beard", M["beard"], "beard")
    o.location = HEAD_C
    solidify(o, 0.004)
    return add_mod_subsurf(o, 1)


# ═══════════════ الشعر وأغطية الراس ═══════════════
def hair_cap(name, thick_top=0.016, thick_side=0.006, hairline=0.05, temple=0.03, back_low=-0.07, cname="hairF",
             mat=None, part=0.0, fringe=0.0, sweep=0.0, crown=(0.0, 0.35, 0.94), grooves=26, groove_amp=0.003,
             jag=0.004, quiff=0.0, flow_twist=0.0):
    """شعر منحوت: قشرة بسماكة متغيرة، أخاديد تمشي مع اتجاه الشعر من التاج،
    وخط شعر مسنن (أطراف خصل)."""
    bm = sphere_bm(1.0, 160, 120)
    hx, hy, hz = HEAD
    cr = Vector(crown).normalized()
    ref = Vector((0, -1, 0))
    e1 = (ref - cr * ref.dot(cr)).normalized()
    e2 = cr.cross(e1)
    dead = []
    for v in bm.verts:
        x, y, z = v.co
        X, Y, Z = x * hx, y * hy * (1.05 if y > 0 else 0.97), z * hz
        n = Vector((X / hx ** 2, Y / hy ** 2, Z / hz ** 2)).normalized()
        d = Vector((x, y, z))
        # إحداثيات حول التاج: زاوية الاتجاه (lon) والبعد عنه (dist)
        dist = d.angle(cr)
        lon = math.atan2(d.dot(e2), d.dot(e1)) + flow_twist * dist
        top = smoothstep(-0.02, 0.1, Z)
        th = thick_side + (thick_top - thick_side) * top
        if part:
            th -= 0.004 * gauss((X - part) ** 2, 0.004) * top
        if fringe and Y < 0:
            th += fringe * smoothstep(0.02, 0.075, Z) * smoothstep(-0.03, -0.09, Y)
        if quiff and Y < 0:
            th += quiff * gauss((Z - 0.07) ** 2, 0.025) * smoothstep(-0.02, -0.08, Y)
        # أخاديد الخصل: تقوى بعيد عن التاج
        g = math.sin(lon * grooves) * groove_amp * smoothstep(0.15, 0.9, dist)
        th = max(0.0015, th + g)
        p = Vector((X, Y, Z)) + n * th
        if sweep and Y < 0:
            p.x += sweep * smoothstep(0.03, 0.09, Z) * smoothstep(-0.02, -0.09, Y)
        v.co = p
        t = smoothstep(-0.085, 0.06, Y)
        limit = hairline * (1 - t) + back_low * t
        side = smoothstep(0.05, 0.075, abs(X))
        if Y < 0.02:
            limit = limit * (1 - side) + min(limit, temple) * side
        if abs(X) > 0.072 and -0.03 < Z < temple and -0.01 < Y < 0.045:
            limit = max(limit, temple)
        # أطراف مسننة
        limit += jag * (0.5 + 0.5 * math.sin(lon * grooves + 1.3))
        if Z < limit:
            dead.append(v)
    bmesh.ops.delete(bm, geom=dead, context="VERTS")
    o = obj_from_bm(bm, name, mat or M["hair"], cname)
    o.location = HEAD_C
    return solidify(o, 0.004, offset=-1)


def hair_sheet(name, u0, u1, z0, z1, r_fn, mat, cname, grooves=30, amp=0.003, cols=48, rows=24, y_shift=0.0, jag=0.02):
    """ستارة شعر نازلة: u زاوية حول الراس (0 قدام)، v من z0 لـ z1 (نسبة لمركز الراس)."""
    bm = bmesh.new()
    grid = []
    for i in range(rows + 1):
        v_ = i / rows
        row = []
        for j in range(cols + 1):
            u = u0 + (u1 - u0) * j / cols
            # أطراف مسننة تحت
            zz = z0 + (z1 - z0) * v_
            if i == rows:
                zz += jag * (0.5 + 0.5 * math.sin(j * 2.1))
            r = r_fn(v_, u) + amp * math.sin(u * grooves) * (0.4 + 0.6 * v_)
            row.append(bm.verts.new((r * math.sin(u), -r * math.cos(u) + y_shift, zz)))
        grid.append(row)
    for i in range(rows):
        for j in range(cols):
            bm.faces.new((grid[i][j], grid[i][j + 1], grid[i + 1][j + 1], grid[i + 1][j]))
    o = obj_from_bm(bm, name, mat, cname)
    o.location = HEAD_C
    solidify(o, 0.006, offset=0)
    return add_mod_subsurf(o, 1)


def strand_lock(name, pts, widths, mat, cname, flat=0.45):
    g = Graph()
    prev = None
    for p, w in zip(pts, widths):
        prev = g.add(p, (w, w * flat), prev)
    o = g.mesh(name, mat, cname, subsurf=2)
    return o


def scalp_point(d, lift):
    """نقطة على الجمجمة باتجاه d (من مركز الراس) + رفعة لبرا."""
    d = Vector(d).normalized()
    hx, hy, hz = HEAD
    p = Vector((d.x * hx, d.y * hy * (1.05 if d.y > 0 else 0.97), d.z * hz))
    n = Vector((p.x / hx ** 2, p.y / hy ** 2, p.z / hz ** 2)).normalized()
    return HEAD_C + p + n * lift


def slerp(a, b, t):
    a, b = Vector(a).normalized(), Vector(b).normalized()
    om = a.angle(b)
    if om < 1e-5:
        return a
    return (a * math.sin((1 - t) * om) + b * math.sin(t * om)) / math.sin(om)


def clumps(name, specs, mat, cname, seg=7):
    """خصل شعر: كل خصلة من نقطة لنقطة على الجمجمة، بسماكة ورفعة."""
    g = Graph()
    for (da, db, r0, lift0, bulge, tip_lift, tip_out) in specs:
        prev = None
        for k in range(seg + 1):
            t = k / seg
            d = slerp(da, db, t)
            lift = lift0 + bulge * math.sin(math.pi * min(1, t * 1.1)) + tip_lift * t * t
            p = scalp_point(d, lift)
            if tip_out and t > 0.6:
                p += Vector(tip_out) * ((t - 0.6) / 0.4) ** 2
            r = r0 * (1 - 0.85 * t ** 1.6) + 0.0012
            prev = g.add(p, (r, r * 0.7), prev)
    return g.mesh(name, mat, cname, subsurf=1, smooth_branch=0.0)


def sph(lon, lat):
    """اتجاه من خط طول/عرض: lon=0 قدام، موجب = يسار الشخصية (+x)."""
    return Vector((math.sin(lon) * math.cos(lat), -math.cos(lon) * math.cos(lat), math.sin(lat)))


def hair_short():
    base = hair_cap("hs", thick_top=0.024, thick_side=0.0045, hairline=0.052, temple=0.02, back_low=-0.078,
                    crown=(0.05, 0.4, 0.92), grooves=22, groove_amp=0.0045, jag=0.005, quiff=0.01, sweep=0.008,
                    flow_twist=0.35)
    return {"hairF": [base], "hairB": []}


def hair_long():
    base = hair_cap("hl", thick_top=0.012, thick_side=0.008, hairline=0.06, temple=-0.04, back_low=-0.2,
                    crown=(-0.15, 0.1, 0.98), grooves=30, groove_amp=0.003, jag=0.0, part=-0.014)

    def r_back(v, u):
        return 0.098 + 0.03 * smoothstep(0.2, 0.8, v) + 0.006 * math.cos(u)

    back = hair_sheet("hl_back", math.radians(70), math.radians(290), -0.02, -0.36, r_back, M["hair"], "hairB",
                      grooves=34, amp=0.004, y_shift=0.012)
    front = [base]
    for s_ in (1, -1):
        def r_f(v, u):
            return 0.096 + 0.075 * smoothstep(0.25, 0.75, v)
        u0, u1 = (math.radians(38), math.radians(80)) if s_ > 0 else (math.radians(-80), math.radians(-38))
        front.append(hair_sheet(f"hl_front{s_}", u0, u1, 0.0, -0.3, r_f, M["hair"], "hairF", grooves=40, amp=0.003,
                                cols=16, rows=24, jag=0.03))
    return {"hairF": front, "hairB": [back]}


def hair_bun():
    base = hair_cap("hb_base", thick_top=0.008, thick_side=0.005, hairline=0.055, temple=0.0, back_low=-0.07)
    bm = sphere_bm(1.0, 48, 32)
    for v in bm.verts:
        x, y, z = v.co
        a = math.atan2(y, x)
        v.co = Vector((x * 0.038, y * 0.036, z * 0.03)) * (1 + 0.06 * math.sin(a * 5 + z * 4))
    bun = obj_from_bm(bm, "hb_bun", M["hair"], "hairF")
    bun.location = HEAD_C + Vector((0, 0.035, 0.122))
    tie = lathe("hb_tie", [(0.03, 0.0), (0.031, -0.004), (0.03, -0.008)], M["hair"], "hairF", center=HEAD_C + Vector((0, 0.03, 0.098)))
    return {"hairF": [base, bun, tie], "hairB": []}


def hair_curly():
    base = hair_cap("hc_base", thick_top=0.012, thick_side=0.01, hairline=0.06, temple=0.01, back_low=-0.09, mat=M["curl"])
    import random
    rnd = random.Random(7)
    bm = bmesh.new()
    hx, hy, hz = HEAD
    n = 0
    for i in range(240):
        u = rnd.uniform(-1, 1)
        a = rnd.uniform(0, 2 * math.pi)
        x, y, z = math.sqrt(1 - u * u) * math.cos(a), math.sqrt(1 - u * u) * math.sin(a), u
        Z = z * hz
        t = smoothstep(-0.085, 0.06, y * hy)
        limit = 0.06 * (1 - t) - 0.095 * t
        if Z < limit or (abs(x * hx) > 0.07 and -0.03 < Z < 0.01 and -0.01 < y * hy < 0.04):
            continue
        p = Vector((x * hx * 1.17, y * hy * 1.15, Z * 1.13 + 0.004))
        r = rnd.uniform(0.013, 0.018)
        bmesh.ops.create_icosphere(bm, subdivisions=2, radius=r, matrix=Matrix.Translation(p))
        n += 1
    o = obj_from_bm(bm, "hc_curls", M["curl"], "hairF")
    o.location = HEAD_C
    return {"hairF": [base, o], "hairB": []}


def cap_cover():
    bm = sphere_bm(1.0, 96, 48)
    hx, hy, hz = HEAD
    dead = []
    for v in bm.verts:
        x, y, z = v.co
        p = Vector((x * hx * 1.1, y * hy * 1.09, z * hz * 0.98 + 0.012))
        v.co = p
        # الحافة: فوق الحواجب قدام، تنزل ورا
        edge = 0.052 - 0.06 * smoothstep(-0.06, 0.09, p.y)
        if p.z < edge:
            dead.append(v)
    bmesh.ops.delete(bm, geom=dead, context="VERTS")
    crown = obj_from_bm(bm, "cap_crown", M["cloth"], "cover")
    crown.location = HEAD_C
    solidify(crown, 0.003)
    # خياطة الألواح
    seams = []
    for k in range(3):
        a = math.radians(-60 + 60 * k)
        pts = []
        for t in range(9):
            el = math.radians(32 + 58 * t / 8)
            pts.append(HEAD_C + Vector((math.sin(a) * math.cos(el) * hx * 1.105, -math.cos(a) * math.cos(el) * hy * 1.095,
                                        math.sin(el) * hz * 0.985 + 0.012)))
        seams.append(tube(f"cap_seam{k}", pts, [0.0011] * len(pts), M["cloth"], "cover"))
    # المظلة: قدام بس، منحنية
    bm = bmesh.new()
    rows, cols = 8, 32
    grid = []
    for i in range(rows + 1):
        t = i / rows
        row = []
        for j in range(cols + 1):
            a = math.radians(-64 + 128 * j / cols)
            w = math.cos(a * 1.2) ** 0.6
            x = math.sin(a) * (hx * 1.1 + 0.012 * t)
            y = -math.cos(a) * (hy * 1.09 + 0.062 * t * w)
            z = 0.05 - 0.01 * t ** 1.4 - 0.008 * (1 - math.cos(a))
            row.append(bm.verts.new((x, y, z)))
        grid.append(row)
    for i in range(rows):
        for j in range(cols):
            bm.faces.new((grid[i][j], grid[i][j + 1], grid[i + 1][j + 1], grid[i + 1][j]))
    brim = obj_from_bm(bm, "cap_brim", M["cloth"], "cover")
    brim.location = HEAD_C
    solidify(brim, 0.005, offset=0)
    add_mod_subsurf(brim, 1)
    btn = obj_from_bm(sphere_bm(0.007, 16, 8), "cap_btn", M["cloth"], "cover")
    btn.location = HEAD_C + Vector((0, 0.0, hz * 0.98 + 0.014))
    btn.scale = (1, 1, 0.5)
    return [crown, brim, btn, *seams]


def hair_cap_style():
    base = hair_cap("hk_base", thick_top=0.006, thick_side=0.006, hairline=0.03, temple=0.012, back_low=-0.075)
    return {"hairF": [base], "hairB": [], "cover": cap_cover()}


def hijab_cover():
    hx, hy, hz = HEAD
    bm = sphere_bm(1.0, 128, 96)
    dead = []
    for v in bm.verts:
        x, y, z = v.co
        p = Vector((x * hx * 1.16, y * hy * 1.12, z * hz * 1.1))
        # تحت: يلم تحت الذقن
        low = smoothstep(0.0, -0.11, p.z)
        p.x *= 1 - 0.18 * low
        p.y *= 1 - 0.05 * low
        v.co = p
        # فتحة الوجه
        fx = p.x / 0.056
        fz = (p.z + 0.012) / 0.088
        if p.y < 0 and fx * fx + fz * fz < 1.0:
            dead.append(v)
    bmesh.ops.delete(bm, geom=dead, context="VERTS")
    head_part = obj_from_bm(bm, "hijab_head", M["drape"], "cover")
    head_part.location = HEAD_C
    solidify(head_part, 0.004)
    # الجزء النازل على الكتفين والصدر (مثل الجرس)
    prof = [(0.09, 0.0), (0.086, -0.04), (0.1, -0.08), (0.135, -0.11), (0.162, -0.14), (0.172, -0.17), (0.17, -0.19)]
    drape = lathe("hijab_drape", prof, M["drape"], "cover", segs=72, center=HEAD_C + Vector((0, 0.008, -0.1)), squash=(1.0, 0.72))
    solidify(drape, 0.004)
    add_mod_subsurf(drape, 1)
    return [head_part, drape]


def ghutra_cover():
    hx, hy, hz = HEAD
    bm = sphere_bm(1.0, 128, 96)
    dead = []
    for v in bm.verts:
        x, y, z = v.co
        p = Vector((x * hx * 1.17, y * hy * 1.14, z * hz * 1.1 + 0.004))
        # قمة مرتفعة شوي (الغترة منشّاة)
        if p.z > 0.06:
            p.z += 0.01 * smoothstep(0.06, 0.12, p.z) * (1 - abs(p.x) / 0.1)
        v.co = p
        fx = p.x / 0.064
        if p.y < -0.02 and abs(fx) < 1 and -0.12 < p.z < 0.06:
            dead.append(v)
        if p.z < -0.02 and p.y > -0.02 and abs(p.x) < 0.07:
            pass
    bmesh.ops.delete(bm, geom=dead, context="VERTS")
    top = obj_from_bm(bm, "ghutra_head", M["drape"], "cover")
    top.location = HEAD_C
    solidify(top, 0.004)
    parts = [top]
    # الغترة نازلة على الجنبين والظهر (مفتوحة من قدام)
    prof = [(0.095, 0.0), (0.098, -0.05), (0.115, -0.1), (0.165, -0.15), (0.2, -0.2), (0.21, -0.27), (0.205, -0.33)]
    fall = lathe("ghutra_back", prof, M["drape"], "cover", segs=96, center=HEAD_C + Vector((0, 0.01, -0.03)),
                 squash=(1.0, 0.8), angle=(math.radians(38), math.radians(322)))
    # تموجات القماش
    for v in fall.data.vertices:
        ang = math.atan2(v.co.x, v.co.y - HEAD_C.y - 0.01)
        k = smoothstep(-0.06, -0.3, v.co.z - HEAD_C.z + 0.03)
        v.co.x += 0.006 * k * math.sin(ang * 9) * math.cos(ang)
        v.co.y += 0.006 * k * math.sin(ang * 9) * -math.sin(ang)
    solidify(fall, 0.004)
    add_mod_subsurf(fall, 1)
    parts.append(fall)
    # العقال: حلقتين رفيعة
    agal = []
    for k, (rz, rr) in enumerate(((0.04, 0.0), (0.027, 0.003))):
        bpy.ops.mesh.primitive_torus_add(major_radius=hx * 1.2 + rr, minor_radius=0.0058, major_segments=96, minor_segments=16,
                                         location=HEAD_C + Vector((0, 0.008, rz)))
        t = bpy.context.active_object
        t.name = f"agal{k}"
        t.scale = (1, (hy * 1.17 + rr) / (hx * 1.2 + rr), 1)
        t.rotation_euler = (math.radians(-9), 0, 0)
        t.data.materials.append(M["agal"])
        for p in t.data.polygons:
            p.use_smooth = True
        link(t, "coverFixed")
        agal.append(t)
    return parts, agal


def build_hair(style):
    if style == "short":
        return hair_short()
    if style == "long":
        return hair_long()
    if style == "bun":
        return hair_bun()
    if style == "curly":
        return hair_curly()
    if style == "cap":
        return hair_cap_style()
    if style == "hijab":
        return {"hairF": [], "hairB": [], "cover": hijab_cover()}
    if style == "ghutra":
        parts, agal = ghutra_cover()
        return {"hairF": [], "hairB": [], "cover": parts, "coverFixed": agal}
    raise ValueError(style)


# ═══════════════ اللبس ═══════════════
CUTTER_MAT = principled("cutter", (1, 0, 1))


def cutter_box(lo, hi, rot=None, pivot=None):
    bpy.ops.mesh.primitive_cube_add(size=1)
    c = bpy.context.active_object
    lo, hi = Vector(lo), Vector(hi)
    c.scale = hi - lo
    c.location = (lo + hi) / 2
    if rot is not None:
        # يدور حول pivot
        bpy.context.view_layer.update()
        mw = Matrix.Translation(pivot) @ rot.to_4x4() @ Matrix.Translation(-pivot) @ c.matrix_world
        c.matrix_world = mw
    c.data.materials.append(CUTTER_MAT)
    c.hide_render = True
    return c


def cutter_cyl(center, r, depth, tilt=(0, 0, 0)):
    bpy.ops.mesh.primitive_cylinder_add(vertices=64, radius=r, depth=depth, location=center, rotation=tilt)
    c = bpy.context.active_object
    c.data.materials.append(CUTTER_MAT)
    c.hide_render = True
    return c


def plane_cut(bm, co, no, kill):
    """يقص الشبكة بمستوى (bisect) ويحذف الوجوه اللي kill(مركزها) صح."""
    geom = list(bm.verts) + list(bm.edges) + list(bm.faces)
    bmesh.ops.bisect_plane(bm, geom=geom, plane_co=co, plane_no=no, dist=1e-6)
    dead = [f for f in bm.faces if kill(f.calc_center_median())]
    bmesh.ops.delete(bm, geom=dead, context="FACES")


def garment(name, body, cutters, push, mat, cname, thickness=0.003, push_fn=None, keep_fn=None, planes=()):
    """لبس من نسخة الجسم: ندفعها لبرا، نقص الرقبة (Boolean) والأطراف بمستويات (bisect)."""
    if isinstance(cutters, tuple):
        cutters, more = cutters
        planes = list(more) + list(planes)
    me = body.data.copy()
    o = bpy.data.objects.new(name, me)
    scene.collection.objects.link(o)
    link(o, cname)
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.normal_update()
    for v in bm.verts:
        d = push + (push_fn(v.co) if push_fn else 0)
        v.co = v.co + v.normal * d
    bm.to_mesh(me)
    bm.free()
    me.materials.clear()
    me.materials.append(mat)
    me.materials.append(CUTTER_MAT)
    for c in cutters:
        mod = o.modifiers.new("cut", "BOOLEAN")
        mod.object = c
        mod.operation = "DIFFERENCE"
        mod.solver = "EXACT"
        mod.use_self = True
        mod.material_mode = "TRANSFER"
        apply_mods(o)
    for c in cutters:
        bpy.data.objects.remove(c)
    bm = bmesh.new()
    bm.from_mesh(me)
    dead = [f for f in bm.faces if f.material_index == 1]
    bmesh.ops.delete(bm, geom=dead, context="FACES")
    for co, no, kill in planes:
        plane_cut(bm, co, no, kill)
    if keep_fn:
        dv = [v for v in bm.verts if not keep_fn(v.co)]
        bmesh.ops.delete(bm, geom=dv, context="VERTS")
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.to_mesh(me)
    bm.free()
    while len(me.materials) > 1:
        me.materials.pop()
    for p in me.polygons:
        p.use_smooth = True
        p.material_index = 0
    solidify(o, thickness, offset=-1)
    return o


ARM_X = 0.118


def neck_cut(r=0.056, z=1.1, front_drop=0.02):
    # بيضاوي: فتحة رقبة ناعمة وأوطى من قدام
    bpy.ops.mesh.primitive_uv_sphere_add(segments=64, ring_count=32, radius=1, location=(0, -0.012, z + 0.05))
    c = bpy.context.active_object
    c.scale = (r + 0.012, r + 0.006, 0.075)
    c.data.materials.append(CUTTER_MAT)
    c.hide_render = True
    return c


def sleeve_planes(z_end):
    """يقص الذراعين تحت z_end (وضع الراحة: الذراع نازلة)."""
    return [((0, 0, z_end), (0, 0, 1), lambda c: abs(c.x) > ARM_X and c.z < z_end)]


def hem_planes(z):
    return [((0, 0, z), (0, 0, 1), lambda c: abs(c.x) <= ARM_X and c.z < z)]


def arms_off_planes():
    return [((s_ * ARM_X, 0, 0), (1, 0, 0), (lambda c, s_=s_: c.x * s_ > ARM_X)) for s_ in (1, -1)]


def folds(scale=1.0):
    def f(co):
        return 0.0022 * scale * (math.sin(co.z * 160 + co.x * 40) * 0.5 + math.sin(co.x * 90 - co.z * 70) * 0.5)
    return f


def torso_cuts(hem, sleeve_z=None, neck_r=0.056, neck_z=1.1):
    """(قاطعات Boolean، مستويات)"""
    planes = hem_planes(hem) + (sleeve_planes(sleeve_z) if sleeve_z is not None else arms_off_planes())
    return [neck_cut(neck_r, neck_z)], planes


def is_arm(co):
    return abs(co.x) > ARM_X and co.z > 0.6


def outfit_tee(body):
    main = garment("tee", body, torso_cuts(0.665, sleeve_z=0.965), 0.007, M["cloth"], "outfit", push_fn=folds(0.6))
    return {"outfit": [main], "outfitFixed": []}


def outfit_long(body, name, mat, push=0.009, hem=0.655, neck_r=0.056, neck_z=1.1, push_fn=None):
    return garment(name, body, torso_cuts(hem, sleeve_z=0.695, neck_r=neck_r, neck_z=neck_z), push, mat, "outfit",
                   push_fn=push_fn or folds(1.0))


def outfit_hoodie(body):
    main = outfit_long(body, "hoodie", M["cloth"], push=0.012, hem=0.64)
    g = Graph()
    pts = [(0.07, -0.02, 1.105), (0.09, 0.035, 1.13), (0.055, 0.085, 1.155), (0.0, 0.1, 1.165), (-0.055, 0.085, 1.155),
           (-0.09, 0.035, 1.13), (-0.07, -0.02, 1.105)]
    prev = None
    for k, p in enumerate(pts):
        r = 0.022 + 0.014 * math.sin(math.pi * k / 6)
        prev = g.add(p, (r, r * 0.75), prev)
    hood = g.mesh("hood", M["cloth"], "outfit", subsurf=2)
    bm = sphere_bm(1, 32, 16)
    for v in bm.verts:
        x, y, z = v.co
        v.co = Vector((x * 0.072, y * 0.01, z * 0.038))
    pocket = obj_from_bm(bm, "pocket", M["cloth"], "outfit")
    pocket.location = (0, -0.083, 0.75)
    cords = []
    for s_ in (1, -1):
        c = tube(f"cord{s_}", [(s_ * 0.022, -0.058, 1.1), (s_ * 0.026, -0.09, 1.02), (s_ * 0.027, -0.098, 0.96)], [0.0026] * 3,
                 M["white"], "outfitFixed")
        tip = obj_from_bm(sphere_bm(0.004, 12, 8), f"tip{s_}", M["metal"], "outfitFixed")
        tip.location = (s_ * 0.027, -0.098, 0.955)
        tip.scale = (1, 1, 1.8)
        cords += [c, tip]
    return {"outfit": [main, hood, pocket], "outfitFixed": cords}


def outfit_sweater(body):
    main = outfit_long(body, "sweater", M["knit"], push=0.011, neck_r=0.05)
    collar = lathe("collar", [(0.05, 0.012), (0.057, -0.008), (0.066, -0.03)], M["rib"], "outfit", center=(0, 0.004, 1.112))
    return {"outfit": [main, collar], "outfitFixed": []}


def outfit_jacket(body):
    slit = [((s_ * 0.022, 0, 0), (1, 0, 0), lambda c: abs(c.x) < 0.022 and c.y < 0 and c.z < 1.15) for s_ in (1, -1)]
    main = garment("jacket", body, torso_cuts(0.64, sleeve_z=0.7, neck_z=1.105), 0.016, M["cloth"], "outfit",
                   push_fn=folds(1.0), planes=slit)
    shirt = garment("jacket_shirt", body, torso_cuts(0.65, neck_r=0.05), 0.006, M["white"], "outfitFixed")
    lapels = []
    for s_ in (1, -1):
        g = Graph()
        a_ = g.add((s_ * 0.048, -0.062, 1.095), (0.016, 0.004))
        b_ = g.add((s_ * 0.05, -0.09, 1.0), (0.017, 0.004), a_)
        g.add((s_ * 0.04, -0.097, 0.93), (0.007, 0.003), b_)
        lapels.append(g.mesh(f"lapel{s_}", M["cloth"], "outfit", subsurf=1))
    return {"outfit": [main, *lapels], "outfitFixed": [shirt]}


def robe_skirt(name, mat, top_r=(0.125, 0.095), bottom_r=(0.17, 0.13)):
    prof = []
    for k in range(10):
        t = k / 9
        prof.append((top_r[0] + (bottom_r[0] - top_r[0]) * t, -0.66 * t))
    o = lathe(name, prof, mat, "outfit", segs=64, center=(0, 0.012, 0.74), squash=(1.0, top_r[1] / top_r[0]))
    solidify(o, 0.004)
    return o


def outfit_thobe(body):
    main = outfit_long(body, "thobe", M["cloth"], push=0.01, hem=0.6, neck_r=0.048)
    skirt = robe_skirt("thobe_skirt", M["cloth"])
    collar = lathe("thobe_collar", [(0.049, 0.014), (0.05, 0.0), (0.052, -0.006)], M["cloth"], "outfit", center=(0, 0.004, 1.112))
    btns = []
    for k in range(3):
        b_ = obj_from_bm(sphere_bm(0.0035, 12, 8), f"tb{k}", M["metal"], "outfitFixed")
        b_.location = (0, -0.07 - k * 0.003, 1.07 - k * 0.035)
        btns.append(b_)
    return {"outfit": [main, skirt, collar], "outfitFixed": btns}


def outfit_abaya(body):
    def wide(co):
        if is_arm(co):
            return 0.014 * smoothstep(0.92, 0.72, co.z)
        return 0.003 * math.sin(co.z * 120)
    main = garment("abaya", body, torso_cuts(0.6, sleeve_z=0.705, neck_r=0.05), 0.012, M["drape"], "outfit", push_fn=wide)
    skirt = robe_skirt("abaya_skirt", M["drape"], top_r=(0.13, 0.1), bottom_r=(0.2, 0.15))
    trim = []
    for s_ in (1, -1):
        trim.append(tube(f"trim{s_}", [(s_ * 0.012, -0.068, 1.09), (s_ * 0.03, -0.094, 0.95), (s_ * 0.05, -0.097, 0.78)],
                         [0.002] * 3, M["gold"], "outfitFixed"))
    return {"outfit": [main, skirt], "outfitFixed": trim}


def outfit_tee_long(body):
    return {"outfit": [outfit_long(body, "teeLong", M["cloth"], push=0.008, hem=0.665)], "outfitFixed": []}


def build_outfit(kind, body):
    return {"tee": outfit_tee, "teeLong": outfit_tee_long, "hoodie": outfit_hoodie, "sweater": outfit_sweater, "jacket": outfit_jacket,
            "thobe": outfit_thobe, "abaya": outfit_abaya}[kind](body)


def build_legs(body):
    pl = [((0, 0, 0.8), (0, 0, 1), lambda c: c.z > 0.8), ((0, 0, 0.1), (0, 0, 1), lambda c: c.z < 0.1)]
    pl += [((s_ * 0.155, 0, 0), (1, 0, 0), (lambda c, s_=s_: c.x * s_ > 0.155)) for s_ in (1, -1)]
    pants = garment("pants", body, [], 0.008, M["denim"], "legs", push_fn=folds(0.5), planes=pl)
    shoes = garment("shoes", body, [], 0.011, M["shoe"], "legs", thickness=0.004,
                    planes=[((0, 0, 0.115), (0, 0, 1), lambda c: c.z > 0.115)])
    return [pants, shoes]


# ═══════════════ البناء ═══════════════
STYLES = ["short", "long", "curly", "bun", "cap", "hijab", "ghutra"]
OUTFITS = ["tee", "teeLong", "hoodie", "sweater", "jacket", "thobe", "abaya"]
RIGID_CHEST = ("hood", "collar", "thobe_collar", "lapel", "cord", "tip", "tb", "trim")

body = build_body()
head = build_head()
ears = build_ears()
face = build_face()
lips = build_lips()
legs = build_legs(body)
beard = build_beard(full=True)
bind_auto(body)
for o in legs:
    bind_weights_from(o, body)


def bind_outfit(objs):
    for o in objs:
        if o.name.startswith(RIGID_CHEST) and not o.name.startswith("hoodie"):
            bind_rigid(o, "chest")
        elif o.name.startswith("pocket"):
            bind_rigid(o, "spine")
        elif "skirt" in o.name:
            bind_rigid(o, "hips")
        else:
            bind_weights_from(o, body)


def bind_head(objs):
    for o in objs:
        if o.name.startswith(("hijab_drape", "ghutra_back", "hl_back")):
            bind_rigid(o, "neck")
        else:
            bind_rigid(o, "head")


bind_head([head, lips, beard, *ears, *face["eyes"], *face["lid_upper"], *face["lid_lower"], *face["lid_closed"],
           *face["brow"]])

# في وضع الرندر نبني كل الشعرات وكل اللبس، كل وحدة بمجموعة لحالها
VARIANT_COLLS = []
for st in (STYLES if args.render else [args.hair]):
    h = build_hair(st)
    for key, objs in h.items():
        bind_head(objs)
        for o in objs:
            for ch in [o, *o.children]:
                link(ch, f"{key}_{st}" if args.render else key)
        if args.render and objs:
            VARIANT_COLLS.append(f"{key}_{st}")
for kind in (OUTFITS if args.render else [args.outfit]):
    of = build_outfit(kind, body)
    for key, objs in of.items():
        bind_outfit(objs)
        for o in objs:
            link(o, f"{key}_{kind}" if args.render else key)
        if args.render and objs:
            VARIANT_COLLS.append(f"{key}_{kind}")


# ═══════════════ الوضعيات ═══════════════
ORDER = ["hips", "spine", "chest", "neck", "head",
         "shoulder.L", "upperarm.L", "forearm.L", "hand.L",
         "shoulder.R", "upperarm.R", "forearm.R", "hand.R",
         "thigh.L", "shin.L", "foot.L", "thigh.R", "shin.R", "foot.R"]


def pose(spec):
    """spec: hips_offset + لكل عظمة اتجاه بالعالم (أو (اتجاه، لفّة))."""
    for pb in RIG.pose.bones:
        pb.matrix_basis = Matrix.Identity(4)
    bpy.context.view_layer.update()
    off = Vector(spec.get("hips_offset", (0, 0, 0)))
    for name in ORDER:
        pb = RIG.pose.bones[name]
        rest = pb.bone.matrix_local.copy()
        if pb.parent:
            par = pb.parent
            head_p = par.matrix @ par.bone.matrix_local.inverted() @ rest.translation
        else:
            head_p = rest.translation + off
        rest_rot = rest.to_3x3()
        side = name[-1]
        if name.startswith("upperarm") and f"ik.{side}" in spec:
            tgt, pole = spec[f"ik.{side}"]
            u_dir, f_dir = ik_dirs(head_p, Vector(tgt), RIG.data.bones[name].length,
                                   RIG.data.bones[f"forearm.{side}"].length, Vector(pole))
            spec = dict(spec)
            spec[name] = tuple(u_dir)
            spec[f"forearm.{side}"] = tuple(f_dir)
        if name in spec:
            val = spec[name]
            twist = 0
            if isinstance(val, tuple) and len(val) == 2 and isinstance(val[0], tuple):
                val, twist = val
            target = Vector(val).normalized()
            q = rest_rot.col[1].normalized().rotation_difference(target)
            rot = q.to_matrix() @ rest_rot
            if twist:
                rot = Matrix.Rotation(math.radians(twist), 3, target) @ rot
        elif pb.parent:
            par = pb.parent
            rot = par.matrix.to_3x3() @ (par.bone.matrix_local.to_3x3().inverted() @ rest_rot)
        else:
            rot = rest_rot
        m = rot.to_4x4()
        m.translation = head_p
        pb.matrix = m
        bpy.context.view_layer.update()


def ik_dirs(a, target, l1, l2, pole):
    """IK لعظمتين: اتجاه العضد والساعد عشان الرسغ يوصل للهدف، والكوع ناحية pole."""
    d = target - a
    L = min(d.length, (l1 + l2) * 0.999)
    dn = d.normalized()
    ca = max(-1.0, min(1.0, (l1 * l1 + L * L - l2 * l2) / (2 * l1 * L)))
    A = math.acos(ca)
    pv = pole - dn * pole.dot(dn)
    pv = pv.normalized() if pv.length > 1e-6 else Vector((0, 0, -1))
    u = dn * math.cos(A) + pv * math.sin(A)
    elbow = a + u * l1
    f = (a + dn * L - elbow).normalized()
    return u, f


def seated(extra):
    base = {
        "hips_offset": (0, 0.0, -0.12),
        "thigh.L": (0.03, -1, 0.02), "thigh.R": (-0.03, -1, 0.02),
        "shin.L": (0, 0.1, -1), "shin.R": (0, 0.1, -1),
        "foot.L": (0, -1, -0.2), "foot.R": (0, -1, -0.2),
        "spine": (0, -0.1, 1), "chest": (0, -0.18, 1), "neck": (0, -0.35, 1),
    }
    base.update(extra)
    return base


TZ = 0.785  # ارتفاع الرسغ فوق سطح الطاولة
POLE_R, POLE_L = (-1, 0.4, -0.7), (1, 0.4, -0.7)


def look(dx, dz, twist=0):
    """اتجاه الراس: dx يمين/يسار، dz فوق/تحت (سالب = ينزل)."""
    return ((dx, -0.35 + dz * -1, 1), twist)


def walk_pose(k):
    p = 2 * math.pi * k / 6
    out = {"hips_offset": (0, 0, -0.012 * abs(math.cos(p)))}
    for side, sg in (("L", 1), ("R", -1)):
        ph = p if side == "L" else p + math.pi
        sw = math.sin(ph)
        bend = max(0.0, math.cos(ph))
        out[f"thigh.{side}"] = (sg * 0.03, -0.45 * sw, -1)
        out[f"shin.{side}"] = (0, -0.45 * sw + 0.75 * bend, -1)
        out[f"foot.{side}"] = (0, -1, -0.25 + 0.4 * bend)
        out[f"upperarm.{side}"] = (sg * 0.12, 0.32 * sw, -1)
        out[f"forearm.{side}"] = (sg * 0.06, 0.3 * sw - 0.35, -1)
    out["spine"] = (0, -0.05, 1)
    out["head"] = ((0, -0.12, 1), 0)
    return out


POSES = {
    "stand": {"upperarm.L": (0.14, 0.03, -1), "upperarm.R": (-0.14, 0.03, -1),
              "forearm.L": (0.06, -0.12, -1), "forearm.R": (-0.06, -0.12, -1)},
    "writing": seated({
        "head": look(0.0, 0.3),
        "ik.R": ((-0.05, -0.44, TZ), POLE_R), "hand.R": ((0.45, -1, -0.5), -50),
        "ik.L": ((0.13, -0.42, TZ), POLE_L), "hand.L": ((-0.7, -1, -0.12), 70),
    }),
    "writing1": seated({
        "head": look(-0.04, 0.27, -4),
        "ik.R": ((-0.02, -0.46, TZ + 0.004), POLE_R), "hand.R": ((0.55, -1, -0.45), -45),
        "ik.L": ((0.13, -0.42, TZ), POLE_L), "hand.L": ((-0.7, -1, -0.12), 70),
    }),
    "writingG": seated({
        "chest": (0, -0.1, 1), "neck": (0, -0.15, 1), "head": look(0.35, -0.2, 22),
        "ik.R": ((-0.05, -0.44, TZ), POLE_R), "hand.R": ((0.45, -1, -0.5), -50),
        "ik.L": ((0.13, -0.42, TZ), POLE_L), "hand.L": ((-0.7, -1, -0.12), 70),
    }),
    "read": seated({
        "head": look(0.0, 0.25),
        "ik.R": ((-0.075, -0.33, 0.93), (-1, 0.2, -1)), "hand.R": ((0.4, -0.4, 1), 80),
        "ik.L": ((0.075, -0.33, 0.93), (1, 0.2, -1)), "hand.L": ((-0.4, -0.4, 1), -80),
    }),
    "read1": seated({
        "head": look(0.05, 0.22, 6),
        "ik.R": ((-0.07, -0.335, 0.925), (-1, 0.2, -1)), "hand.R": ((0.4, -0.4, 1), 80),
        "ik.L": ((0.08, -0.325, 0.935), (1, 0.2, -1)), "hand.L": ((-0.4, -0.4, 1), -80),
    }),
    "readG": seated({
        "chest": (0, -0.1, 1), "neck": (0, -0.15, 1), "head": look(-0.35, -0.2, -22),
        "ik.R": ((-0.075, -0.33, 0.92), (-1, 0.2, -1)), "hand.R": ((0.4, -0.4, 1), 80),
        "ik.L": ((0.075, -0.33, 0.92), (1, 0.2, -1)), "hand.L": ((-0.4, -0.4, 1), -80),
    }),
    "laptop": seated({
        "head": look(0.0, 0.05),
        "ik.R": ((-0.07, -0.5, TZ), POLE_R), "hand.R": ((0.15, -1, -0.15), -5),
        "ik.L": ((0.07, -0.5, TZ), POLE_L), "hand.L": ((-0.15, -1, -0.15), 5),
    }),
    "laptop1": seated({
        "head": look(0.03, 0.02, 3),
        "ik.R": ((-0.06, -0.51, TZ + 0.006), POLE_R), "hand.R": ((0.15, -1, -0.25), -5),
        "ik.L": ((0.08, -0.49, TZ), POLE_L), "hand.L": ((-0.15, -1, -0.1), 5),
    }),
    "laptopG": seated({
        "chest": (0, -0.12, 1), "neck": (0, -0.15, 1), "head": look(0.35, -0.2, 22),
        "ik.R": ((-0.07, -0.5, TZ), POLE_R), "hand.R": ((0.15, -1, -0.15), -5),
        "ik.L": ((0.07, -0.5, TZ), POLE_L), "hand.L": ((-0.15, -1, -0.15), 5),
    }),
    "chin": seated({
        "chest": (0.04, -0.22, 1), "neck": (0.08, -0.3, 1), "head": look(0.12, 0.1, -8),
        "ik.L": ((0.03, -0.15, 0.985), (0.4, -0.5, -1)), "hand.L": ((-0.2, -0.15, 1), -90),
        "ik.R": ((-0.08, -0.43, TZ), POLE_R), "hand.R": ((0.5, -1, -0.15), -60),
    }),
    "chin1": seated({
        "chest": (0.04, -0.22, 1), "neck": (0.08, -0.3, 1), "head": look(0.16, 0.06, -12),
        "ik.L": ((0.03, -0.15, 0.985), (0.4, -0.5, -1)), "hand.L": ((-0.2, -0.15, 1), -90),
        "ik.R": ((-0.07, -0.44, TZ), POLE_R), "hand.R": ((0.5, -1, -0.2), -60),
    }),
    "rise": {
        "hips_offset": (0, -0.04, -0.07),
        "thigh.L": (0.03, -1, -0.75), "thigh.R": (-0.03, -1, -0.75),
        "shin.L": (0, 0.25, -1), "shin.R": (0, 0.25, -1),
        "foot.L": (0, -1, -0.2), "foot.R": (0, -1, -0.2),
        "spine": (0, -0.35, 1), "chest": (0, -0.4, 1), "neck": (0, -0.3, 1), "head": look(0, -0.1),
        "ik.R": ((-0.16, -0.36, TZ), POLE_R), "hand.R": ((0.1, -1, -0.3), 0),
        "ik.L": ((0.16, -0.36, TZ), POLE_L), "hand.L": ((-0.1, -1, -0.3), 0),
    },
    "cheer": {"upperarm.L": (0.55, -0.15, 1), "forearm.L": (0.25, -0.15, 1), "hand.L": (0.2, -0.1, 1),
              "upperarm.R": (-0.55, -0.15, 1), "forearm.R": (-0.25, -0.15, 1), "hand.R": (-0.2, -0.1, 1),
              "head": look(0, -0.4)},
    "cheer1": {"upperarm.L": (0.8, -0.1, 0.6), "forearm.L": (0.45, -0.1, 1), "hand.L": (0.3, -0.1, 1),
               "upperarm.R": (-0.8, -0.1, 0.6), "forearm.R": (-0.45, -0.1, 1), "hand.R": (-0.3, -0.1, 1),
               "head": look(0, -0.45), "hips_offset": (0, 0, 0.02)},
}
for k in range(6):
    POSES[f"walk{k}"] = walk_pose(k)
POSES["full"] = POSES["stand"]

# ═══════════════ الأغراض (دفتر، قلم، كتاب، لابتوب) ═══════════════
def hand_tip(side):
    pb = RIG.pose.bones[f"hand.{side}"]
    return RIG.matrix_world @ pb.tail, RIG.matrix_world @ pb.head


def box(name, size, loc, mat, cname="props", rot=(0, 0, 0), bevel=0.002):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    o.scale = size
    o.data.materials.append(mat)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel:
        m = o.modifiers.new("bv", "BEVEL")
        m.width = bevel
        m.segments = 2
    link(o, cname)
    return o


def clear_props():
    for o in list(coll("props").objects):
        bpy.data.objects.remove(o)


def prop_notebook():
    nb = box("notebook", (0.2, 0.15, 0.008), (0.02, -0.47, 0.764), M["paper"], rot=(0, 0, math.radians(-8)))
    cov = box("nb_cover", (0.205, 0.155, 0.003), (0.02, -0.47, 0.7595), M["cover_blue"], rot=(0, 0, math.radians(-8)))
    for k in range(6):
        box(f"line{k}", (0.15, 0.0012, 0.0004), (0.025, -0.52 + k * 0.018, 0.7685), M["ink"],
            rot=(0, 0, math.radians(-8)), bevel=0)
    tip, base = hand_tip("R")
    pen_tip = Vector((tip.x + 0.01, tip.y - 0.015, 0.77))
    top = pen_tip + Vector((0.035, 0.07, 0.11))
    tube("pen", [pen_tip, top], [0.0035, 0.004], M["pen"], "props", subsurf=0)


def prop_book_held():
    tr, _ = hand_tip("R")
    tl, _ = hand_tip("L")
    c = (tr + tl) / 2 + Vector((0, -0.012, 0.0))
    ang = math.radians(35)  # الكتاب مايل لوجه القارئ
    w = abs(tl.x - tr.x) + 0.1
    for s_, mat in ((1, M["cover_red"]),):
        for side in (1, -1):
            # نصين الكتاب مفتوحين على شكل V خفيف
            o = box(f"book{side}", (w / 2, 0.012, 0.2), c + Vector((side * w / 4, 0, 0.02)), mat,
                    rot=(ang, 0, side * math.radians(-6)))
            pg = box(f"pages{side}", (w / 2 - 0.006, 0.009, 0.19), c + Vector((side * w / 4, 0.008, 0.026)), M["paper"],
                     rot=(ang, 0, side * math.radians(-6)))


def prop_book_flat():
    for side in (1, -1):
        box(f"fbook{side}", (0.13, 0.19, 0.012), (side * 0.067 - 0.05, -0.5, 0.766), M["paper"],
            rot=(0, side * math.radians(-4), 0))
    box("fbook_cov", (0.27, 0.2, 0.004), (-0.05, -0.5, 0.7605), M["cover_green"])
    box("mug", (0.05, 0.05, 0.08), (0.17, -0.42, 0.8), M["white"], bevel=0.02)


def prop_laptop():
    box("lap_base", (0.3, 0.21, 0.014), (0, -0.56, 0.767), M["metal"], bevel=0.004)
    box("lap_keys", (0.26, 0.09, 0.002), (0, -0.53, 0.7745), M["metal_dark"], bevel=0)
    hinge = Vector((0, -0.665, 0.775))
    ang = math.radians(14)  # الشاشة تواجه الشخص، وتميل شوي ناحية الكاميرا
    lid = box("lap_lid", (0.3, 0.008, 0.2), hinge + Vector((0, -math.sin(ang) * 0.1, math.cos(ang) * 0.1)), M["metal"],
              rot=(ang, 0, 0), bevel=0.004)
    box("lap_logo", (0.03, 0.002, 0.03), hinge + Vector((0, -math.sin(ang) * 0.1 - 0.005, math.cos(ang) * 0.1)),
        M["white"], rot=(ang, 0, 0), bevel=0)


PROPS = {"writing": prop_notebook, "writing1": prop_notebook, "writingG": prop_notebook,
         "read": prop_book_held, "read1": prop_book_held, "readG": prop_book_held,
         "laptop": prop_laptop, "laptop1": prop_laptop, "laptopG": prop_laptop,
         "chin": prop_book_flat, "chin1": prop_book_flat}

# ═══════════════ الكاميرا والإضاءة ═══════════════
TILT = math.radians(22)
UNITS_PER_M = 142.0
cam_d = bpy.data.cameras.new("cam")
cam_d.type = "ORTHO"
cam_d.sensor_fit = "VERTICAL"
cam_d.ortho_scale = 150 / UNITS_PER_M
cam = bpy.data.objects.new("cam", cam_d)
scene.collection.objects.link(cam)
scene.camera = cam
cam.rotation_euler = (math.pi / 2 - TILT, 0, 0)
FWD = Vector((0, math.cos(TILT), -math.sin(TILT)))
UPV = Vector((0, math.sin(TILT), math.cos(TILT)))
TABLE_EDGE = Vector((0, -0.28, 0.76))  # الطرف البعيد للطاولة قدام الكرسي
cam.location = TABLE_EDGE + UPV * ((104 - 75) / UNITS_PER_M) - FWD * 10
scene.render.resolution_x = int(args.res * 100 / 150)
scene.render.resolution_y = args.res


def light(name, kind, loc, rot, power, color=(1, 1, 1), size=1.0):
    ld = bpy.data.lights.new(name, kind)
    ld.energy = power
    ld.color = color
    if kind == "AREA":
        ld.size = size
    o = bpy.data.objects.new(name, ld)
    o.location = loc
    o.rotation_euler = rot
    scene.collection.objects.link(o)
    return link(o, "lights")


light("key", "AREA", (0.9, -1.5, 2.3), (math.radians(52), 0, math.radians(30)), 110, (1.0, 0.9, 0.78), size=1.3)
light("fill", "AREA", (-1.4, -1.5, 1.4), (math.radians(68), 0, math.radians(-42)), 45, (0.85, 0.9, 1.0), size=1.8)
light("rim", "AREA", (-0.3, 1.3, 1.9), (math.radians(-58), 0, math.radians(10)), 70, (1.0, 0.82, 0.6), size=0.9)
light("bounce", "AREA", (0, -0.6, 0.55), (math.radians(-90 - 30), 0, 0), 12, (1.0, 0.85, 0.65), size=1.0)
world = bpy.data.worlds.new("w")
scene.world = world
world.use_nodes = True
world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.08, 0.07, 0.065, 1)

scene.render.engine = "CYCLES"
scene.cycles.device = "CPU"
scene.cycles.samples = args.samples
scene.cycles.use_denoising = True
scene.view_settings.view_transform = "AgX"
scene.render.film_transparent = True

if args.preview:
    # ألوان تجريبية عشان نحكم على الشكل
    def tint(mname, hexcol):
        b = M[mname].node_tree.nodes["Principled BSDF"]
        col = (*srgb(hexcol), 1)
        b.inputs["Base Color"].default_value = col
        for nd in M[mname].node_tree.nodes:
            if nd.type == "MIX" and nd.data_type == "RGBA" and nd.blend_type == "MULTIPLY":
                nd.inputs["A"].default_value = col
    tint("skin", args.skin)
    lb = M["lips"].node_tree.nodes["Principled BSDF"]
    sk = srgb(args.skin)
    lb.inputs["Base Color"].default_value = (sk[0] * 0.85, sk[1] * 0.55, sk[2] * 0.55, 1)
    for mm in ("hair", "curl", "brow", "beard"):
        tint(mm, args.haircolor)
    for mm in ("cloth", "knit", "rib"):
        tint(mm, args.cloth)
    tint("drape", "2a2a33" if args.hair == "hijab" else "f4f2ec")
    for o in coll("lids").objects:
        o.hide_render = True
    if args.hair not in ("short", "cap") or True:
        for o in coll("beard").objects:
            o.hide_render = args.hair not in ("ghutra",)
    if args.pose != "stand":
        bpy.ops.mesh.primitive_cube_add(size=1, location=(0, -0.28 - 0.31, 0.74))
        tb = bpy.context.active_object
        tb.scale = (1.2, 0.62, 0.04)
        tb.data.materials.append(principled("tablewood", srgb("5a2414"), rough=0.3, coat=0.6))
    pose(POSES.get(args.pose, POSES["stand"]))
    if args.pose.startswith("walk"):
        RIG.rotation_euler = (0, 0, math.pi / 2)
    if args.pose in PROPS:
        PROPS[args.pose]()
    if args.pose in ("stand", "full", "cheer", "cheer1", "rise") or args.pose.startswith("walk"):
        cam_d.ortho_scale = 1.6
        cam.location = Vector((0, 0, 0.74)) - FWD * 10
    scene.render.filepath = os.path.join(args.out, f"prev_{args.pose}_{args.hair}_{args.outfit}.png")
    bpy.ops.render.render(write_still=True)
    print("RENDERED", scene.render.filepath)


# ═══════════════ رندر الطبقات (للتطبيق) ═══════════════
# كل إطار ينرسم كطبقات منفصلة (بشرة، عيون، شعر لكل ستايل، لبس لكل نوع...)
# على خلية 120×260 وحدة (نفس وحدات رسام الشخصية 100×150، والأصل عند -10,-60).
CELL_U0, CELL_V0, CELL_W, CELL_H = -10, -60, 120, 260
PX_PER_UNIT = 2

FRAMES = [
    # (الاسم، الوضعية، طاولة holdout، يمشي)
    ("write0", "writing", True), ("write1", "writing1", True), ("writeG", "writingG", True),
    ("read0", "read", True), ("read1", "read1", True), ("readG", "readG", True),
    ("laptop0", "laptop", True), ("laptop1", "laptop1", True), ("laptopG", "laptopG", True),
    ("chin0", "chin", True), ("chin1", "chin1", True),
    ("rise", "rise", True), ("stand", "stand", False), ("cheer0", "cheer", False), ("cheer1", "cheer1", False),
    *[(f"walk{k}", f"walk{k}", False) for k in range(6)],
]

if args.render:
    def whiten(mname, v=0.5):
        b = M[mname].node_tree.nodes["Principled BSDF"]
        col = (v, v, v, 1)
        b.inputs["Base Color"].default_value = col
        for nd in M[mname].node_tree.nodes:
            if nd.type == "MIX" and nd.data_type == "RGBA" and nd.blend_type == "MULTIPLY":
                nd.inputs["A"].default_value = col
    for mm in ("skin", "hair", "curl", "brow", "beard", "cloth", "knit", "rib", "drape"):
        whiten(mm)
    # الشفايف: أحمر خفيف يتضرب بلون البشرة
    M["lips"].node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.45, 0.27, 0.26, 1)

    # الطاولة: holdout يخفي اللي تحتها + سطح يلقط الظلال
    bpy.ops.mesh.primitive_cube_add(size=1, location=(0, -0.28 - 0.31, 0.38))
    tb = bpy.context.active_object
    tb.name = "table_holdout"
    tb.scale = (3, 0.62, 0.76)
    link(tb, "table")
    bpy.ops.mesh.primitive_plane_add(size=1, location=(0, -0.28 - 0.31, 0.7603))
    sc = bpy.context.active_object
    sc.name = "shadow_catcher"
    sc.scale = (3, 0.62, 1)
    sc.is_shadow_catcher = True
    link(sc, "shadowcatch")
    coll("props")

    cam_d.ortho_scale = CELL_H / UNITS_PER_M
    v_center = CELL_V0 + CELL_H / 2
    u_center = CELL_U0 + CELL_W / 2
    RIGHT = Vector((1, 0, 0))
    cam.location = TABLE_EDGE + UPV * ((104 - v_center) / UNITS_PER_M) + RIGHT * ((u_center - 50) / UNITS_PER_M) - FWD * 10
    scene.render.resolution_x = CELL_W * PX_PER_UNIT
    scene.render.resolution_y = CELL_H * PX_PER_UNIT
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"

    vl = scene.view_layers[0]
    ALL = [c.name for c in scene.collection.children]

    def set_layer(visible, holdout, indirect=()):
        for lc in vl.layer_collection.children:
            n = lc.name
            if n in ("rig", "lights"):
                lc.exclude = False
                lc.holdout = False
                lc.indirect_only = False
                continue
            on = n in visible or n in holdout or n in indirect
            lc.exclude = not on
            if on:
                lc.holdout = n in holdout
                lc.indirect_only = n in indirect

    def layers_for(has_table, has_props):
        H = (["table"] if has_table else []) + (["props"] if has_props else [])
        S = ["skin"]
        out = [("skin", ["skin"], H), ("eyes", ["eyes"], S + H), ("lids", ["lids"], S + H),
               ("brows", ["brows"], S + H), ("beard", ["beard"], S + H), ("legs", ["legs"], S + H)]
        if has_props:
            out.append(("props", ["props"], S + (["table"] if has_table else [])))
        if has_table:
            out.append(("shadow", ["shadowcatch"], [], ["skin", "props", "outfit_tee"]))
        for c in VARIANT_COLLS:
            hold = S + H
            if c.startswith("outfitFixed_"):
                hold = hold + ["outfit_" + c.split("_", 1)[1]]
            if c.startswith("coverFixed_"):
                hold = hold + ["cover_" + c.split("_", 1)[1]]
            out.append((c, [c], hold))
        return out

    only = set(args.only.split(",")) if args.only else None
    manifest = {"cell": [CELL_W, CELL_H], "origin": [CELL_U0, CELL_V0], "pxPerUnit": PX_PER_UNIT, "frames": {}}
    for fname, pname, has_table in FRAMES:
        if only and fname not in only:
            continue
        clear_props()
        RIG.rotation_euler = (0, 0, math.pi / 2 if pname.startswith("walk") else 0)
        bpy.context.view_layer.update()
        pose(POSES[pname])
        has_props = pname in PROPS
        if has_props:
            PROPS[pname]()
        names = []
        for spec in layers_for(has_table, has_props):
            lname, vis, hold = spec[:3]
            ind = spec[3] if len(spec) > 3 else ()
            set_layer(vis, hold, ind)
            d = os.path.join(args.out, "raw", fname)
            os.makedirs(d, exist_ok=True)
            scene.render.filepath = os.path.join(d, lname + ".png")
            bpy.ops.render.render(write_still=True)
            names.append(lname)
        manifest["frames"][fname] = {"table": has_table, "layers": names}
        print("FRAME", fname, flush=True)
    with open(os.path.join(args.out, "raw", "manifest.json" if not only else "manifest_partial.json"), "w") as f:
        json.dump(manifest, f, indent=1)
    print("DONE")
