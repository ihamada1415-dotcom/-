"""مشهد المكتبة ثلاثي الأبعاد (Blender / Cycles).

يبني الغرفة كاملة ويطلع طبقات شفافة يركّبها التطبيق فوق بعض:
  bg.jpg            الغرفة (جدران، مكتبات، شباك، أرضية، سجادة)
  chairs_<r>.png    كراسي الصف r
  table_<r>.png     طاولة الصف r
  props_<r>.png     لمبات المكتب والكتب والكوب (فوق الشخصيات)
  layout.json       أماكن الطاولات والكراسي على الشاشة (للتطبيق)

التشغيل:
  python -m venv bvenv && bvenv/bin/pip install bpy
  bvenv/bin/python tools/blender/library_scene.py --out assets/library [--scale 2] [--samples 96]
"""

import argparse
import json
import math
import os
import random
import sys

import bpy  # noqa: E402  (bmesh يتوفر بعد bpy)
import bmesh
from mathutils import Vector
from bpy_extras.object_utils import world_to_camera_view

# ─────────────── إعدادات ───────────────
ap = argparse.ArgumentParser()
ap.add_argument("--out", default="assets/library")
ap.add_argument("--scale", type=float, default=2.0)  # 390×660 × scale
ap.add_argument("--samples", type=int, default=96)
ap.add_argument("--only", default="")  # طبقة وحدة للتجربة
# المكان: night (المكتبة بالليل)، sunset (وقت الغروب)، rain (ليلة ممطرة). غير night يرندر الخلفية بس.
ap.add_argument("--theme", default="night", choices=["night", "sunset", "rain"])
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else sys.argv[1:]
args = ap.parse_args(argv)
OUT = os.path.abspath(args.out)
os.makedirs(OUT, exist_ok=True)

W, H = 390, 660  # إحداثيات التطبيق
PX_PER_M = 131.0  # مقياس الصف الأمامي (يناسب حجم الشخصيات)
ROW_SCALE_BACK = 0.84
TILT = math.radians(22)
TABLE_H = 0.76
TABLE_DEPTH = 0.62
SEAT_GAP = 0.42
SEATS = 6
# ممر بالنص: كل صف طاولتين (٣ كراسي لكل وحدة)، والناس يدخلون ويطلعون من الممر
AISLE = 0.44
HALF_LEN = 3 * SEAT_GAP + 0.02
TABLE_LEN = 2 * HALF_LEN + AISLE  # من طرف لطرف (مع الممر)
HALF_C = AISLE / 2 + HALF_LEN / 2
WALL_Y = 6.3

random.seed(11)

# ─────────────── تنظيف ───────────────
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
scene.unit_settings.system = "METRIC"

COLL = {}


def coll(name):
    if name not in COLL:
        c = bpy.data.collections.new(name)
        scene.collection.children.link(c)
        COLL[name] = c
    return COLL[name]


def link(obj, cname):
    for c in obj.users_collection:
        c.objects.unlink(obj)
    coll(cname).objects.link(obj)
    return obj


# ─────────────── المواد ───────────────
def _bsdf(mat):
    return mat.node_tree.nodes["Principled BSDF"]


def mat_basic(name, color, rough=0.5, metal=0.0, coat=0.0, emit=None, emit_strength=0.0, sheen=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = _bsdf(m)
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    b.inputs["Coat Weight"].default_value = coat
    b.inputs["Sheen Weight"].default_value = sheen
    if emit:
        b.inputs["Emission Color"].default_value = (*emit, 1)
        b.inputs["Emission Strength"].default_value = emit_strength
    return m


def srgb(h):
    h = h.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4 for x in c)


def mat_wood(name, dark, light, scale=(1, 1, 1), rough=0.42, coat=0.35, grain=6.0, rot=0.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    n, l = nt.nodes, nt.links
    b = _bsdf(m)
    tc = n.new("ShaderNodeTexCoord")
    mp = n.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = scale
    mp.inputs["Rotation"].default_value = (0, 0, rot)
    l.new(tc.outputs["Object"], mp.inputs["Vector"])
    wave = n.new("ShaderNodeTexWave")
    wave.inputs["Scale"].default_value = grain
    wave.inputs["Distortion"].default_value = 2.5
    wave.inputs["Detail"].default_value = 3.0
    wave.inputs["Detail Scale"].default_value = 1.5
    l.new(mp.outputs["Vector"], wave.inputs["Vector"])
    noise = n.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 3.0
    noise.inputs["Detail"].default_value = 6.0
    l.new(mp.outputs["Vector"], noise.inputs["Vector"])
    mix = n.new("ShaderNodeMix")
    mix.data_type = "FLOAT"
    mix.inputs["Factor"].default_value = 0.55
    l.new(wave.outputs["Fac"], mix.inputs["A"])
    l.new(noise.outputs["Fac"], mix.inputs["B"])
    ramp = n.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].color = (*srgb(dark), 1)
    ramp.color_ramp.elements[1].color = (*srgb(light), 1)
    ramp.color_ramp.elements[0].position = 0.25
    ramp.color_ramp.elements[1].position = 0.85
    l.new(mix.outputs["Result"], ramp.inputs["Fac"])
    l.new(ramp.outputs["Color"], b.inputs["Base Color"])
    bump = n.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.06
    l.new(wave.outputs["Fac"], bump.inputs["Height"])
    l.new(bump.outputs["Normal"], b.inputs["Normal"])
    b.inputs["Roughness"].default_value = rough
    b.inputs["Coat Weight"].default_value = coat
    b.inputs["Coat Roughness"].default_value = 0.18
    return m


def mat_leather(name, color, tuft=False):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    n, l = nt.nodes, nt.links
    b = _bsdf(m)
    b.inputs["Base Color"].default_value = (*srgb(color), 1)
    b.inputs["Roughness"].default_value = 0.38
    b.inputs["Coat Weight"].default_value = 0.25
    b.inputs["Coat Roughness"].default_value = 0.3
    tc = n.new("ShaderNodeTexCoord")
    noise = n.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 120
    noise.inputs["Detail"].default_value = 4
    l.new(tc.outputs["Object"], noise.inputs["Vector"])
    bump = n.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.08
    if tuft:
        vor = n.new("ShaderNodeTexVoronoi")
        vor.feature = "DISTANCE_TO_EDGE"
        vor.inputs["Scale"].default_value = 11
        mp = n.new("ShaderNodeMapping")
        mp.inputs["Rotation"].default_value = (0, math.radians(45), 0)
        l.new(tc.outputs["Object"], mp.inputs["Vector"])
        l.new(mp.outputs["Vector"], vor.inputs["Vector"])
        ramp = n.new("ShaderNodeMath")
        ramp.operation = "POWER"
        ramp.inputs[1].default_value = 0.35
        l.new(vor.outputs["Distance"], ramp.inputs[0])
        add = n.new("ShaderNodeMath")
        add.operation = "ADD"
        l.new(ramp.outputs[0], add.inputs[0])
        mul = n.new("ShaderNodeMath")
        mul.operation = "MULTIPLY"
        mul.inputs[1].default_value = 0.05
        l.new(noise.outputs["Fac"], mul.inputs[0])
        l.new(mul.outputs[0], add.inputs[1])
        l.new(add.outputs[0], bump.inputs["Height"])
        bump.inputs["Strength"].default_value = 0.55
        # الثنيات أغمق
        cm = n.new("ShaderNodeMix")
        cm.data_type = "RGBA"
        cm.inputs["A"].default_value = (*[c * 0.35 for c in srgb(color)], 1)
        cm.inputs["B"].default_value = (*srgb(color), 1)
        l.new(ramp.outputs[0], cm.inputs["Factor"])
        l.new(cm.outputs["Result"], b.inputs["Base Color"])
    else:
        l.new(noise.outputs["Fac"], bump.inputs["Height"])
    l.new(bump.outputs["Normal"], b.inputs["Normal"])
    return m


def mat_floor():
    m = bpy.data.materials.new("floor")
    m.use_nodes = True
    nt = m.node_tree
    n, l = nt.nodes, nt.links
    b = _bsdf(m)
    tc = n.new("ShaderNodeTexCoord")
    mp = n.new("ShaderNodeMapping")
    mp.inputs["Rotation"].default_value = (0, 0, math.radians(90))
    l.new(tc.outputs["Object"], mp.inputs["Vector"])
    brick = n.new("ShaderNodeTexBrick")
    brick.offset = 0.37
    brick.inputs["Scale"].default_value = 1.0
    brick.inputs["Mortar Size"].default_value = 0.004
    brick.inputs["Brick Width"].default_value = 1.3
    brick.inputs["Row Height"].default_value = 0.16
    brick.inputs["Color1"].default_value = (*srgb("4a2c1a"), 1)
    brick.inputs["Color2"].default_value = (*srgb("2e1b10"), 1)
    brick.inputs["Mortar"].default_value = (*srgb("120a06"), 1)
    l.new(mp.outputs["Vector"], brick.inputs["Vector"])
    mp2 = n.new("ShaderNodeMapping")
    mp2.inputs["Scale"].default_value = (1, 14, 1)
    l.new(tc.outputs["Object"], mp2.inputs["Vector"])
    wave = n.new("ShaderNodeTexWave")
    wave.inputs["Scale"].default_value = 3
    wave.inputs["Distortion"].default_value = 10
    wave.inputs["Detail"].default_value = 4
    l.new(mp2.outputs["Vector"], wave.inputs["Vector"])
    mix = n.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    mix.inputs["Factor"].default_value = 0.45
    l.new(brick.outputs["Color"], mix.inputs["A"])
    l.new(wave.outputs["Color"], mix.inputs["B"])
    l.new(mix.outputs["Result"], b.inputs["Base Color"])
    bump = n.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.25
    l.new(brick.outputs["Fac"], bump.inputs["Height"])
    l.new(bump.outputs["Normal"], b.inputs["Normal"])
    b.inputs["Roughness"].default_value = 0.5
    b.inputs["Coat Weight"].default_value = 0.18
    b.inputs["Coat Roughness"].default_value = 0.3
    return m


def mat_rug():
    m = bpy.data.materials.new("rug")
    m.use_nodes = True
    nt = m.node_tree
    n, l = nt.nodes, nt.links
    b = _bsdf(m)
    tc = n.new("ShaderNodeTexCoord")
    sep = n.new("ShaderNodeSeparateXYZ")
    l.new(tc.outputs["Generated"], sep.inputs["Vector"])

    def math_node(op, a=None, b_=None, va=None, vb=None):
        mm = n.new("ShaderNodeMath")
        mm.operation = op
        if a is not None:
            l.new(a, mm.inputs[0])
        elif va is not None:
            mm.inputs[0].default_value = va
        if b_ is not None:
            l.new(b_, mm.inputs[1])
        elif vb is not None:
            mm.inputs[1].default_value = vb
        return mm.outputs[0]

    # بعد عن الحافة
    dx = math_node("MINIMUM", sep.outputs["X"], math_node("SUBTRACT", va=1, b_=sep.outputs["X"]))
    dy = math_node("MINIMUM", sep.outputs["Y"], math_node("SUBTRACT", va=1, b_=sep.outputs["Y"]))
    # الحافة بالأمتار تقريباً (السجادة 3.6×2.5)
    edge = math_node("MINIMUM", math_node("MULTIPLY", dx, vb=3.6), math_node("MULTIPLY", dy, vb=2.5))
    border = math_node("LESS_THAN", edge, vb=0.22)
    stripe = math_node("LESS_THAN", math_node("ABSOLUTE", math_node("SUBTRACT", edge, vb=0.27)), vb=0.018)
    stripe2 = math_node("LESS_THAN", math_node("ABSOLUTE", math_node("SUBTRACT", edge, vb=0.05)), vb=0.012)
    # ميدالية بيضاوية بالنص
    cx = math_node("MULTIPLY", math_node("SUBTRACT", sep.outputs["X"], vb=0.5), vb=3.6)
    cy = math_node("MULTIPLY", math_node("SUBTRACT", sep.outputs["Y"], vb=0.5), vb=2.5 * 1.6)
    rr = math_node("SQRT", math_node("ADD", math_node("MULTIPLY", cx, cx), math_node("MULTIPLY", cy, cy)))
    medal = math_node("LESS_THAN", math_node("ADD", math_node("ABSOLUTE", cx), math_node("ABSOLUTE", cy)), vb=0.75)
    ring = math_node("LESS_THAN", math_node("ABSOLUTE", math_node("SUBTRACT", rr, vb=0.5)), vb=0.02)

    noise = n.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 60
    noise.inputs["Detail"].default_value = 8
    l.new(tc.outputs["Generated"], noise.inputs["Vector"])
    vor = n.new("ShaderNodeTexVoronoi")
    vor.inputs["Scale"].default_value = 45
    l.new(tc.outputs["Generated"], vor.inputs["Vector"])

    def mixc(fac, a, bcol):
        mx = n.new("ShaderNodeMix")
        mx.data_type = "RGBA"
        l.new(fac, mx.inputs["Factor"])
        if isinstance(a, tuple):
            mx.inputs["A"].default_value = (*a, 1)
        else:
            l.new(a, mx.inputs["A"])
        mx.inputs["B"].default_value = (*bcol, 1)
        return mx.outputs["Result"]

    base = mixc(math_node("MULTIPLY", vor.outputs["Distance"], vb=0.25), srgb("3a1715"), srgb("26100e"))
    c = mixc(medal, base, srgb("1e2230"))
    c = mixc(ring, c, srgb("6e5636"))
    c = mixc(border, c, srgb("1f2633"))
    c = mixc(stripe, c, srgb("5e4a2e"))
    c = mixc(stripe2, c, srgb("6b2a22"))
    fin = n.new("ShaderNodeMix")
    fin.data_type = "RGBA"
    fin.blend_type = "MULTIPLY"
    l.new(c, fin.inputs["A"])
    l.new(noise.outputs["Color"], fin.inputs["B"])
    fin.inputs["Factor"].default_value = 0.6
    l.new(fin.outputs["Result"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.95
    b.inputs["Sheen Weight"].default_value = 0.25
    bump = n.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.3
    l.new(noise.outputs["Fac"], bump.inputs["Height"])
    l.new(bump.outputs["Normal"], b.inputs["Normal"])
    return m


def mat_book(color):
    m = bpy.data.materials.new("book")
    m.use_nodes = True
    nt = m.node_tree
    n, l = nt.nodes, nt.links
    out = n["Material Output"]
    b = _bsdf(m)
    b.inputs["Base Color"].default_value = (*srgb(color), 1)
    b.inputs["Roughness"].default_value = 0.55
    b.inputs["Coat Weight"].default_value = 0.15
    gold = n.new("ShaderNodeBsdfPrincipled")
    gold.inputs["Base Color"].default_value = (*srgb("c9a256"), 1)
    gold.inputs["Metallic"].default_value = 1
    gold.inputs["Roughness"].default_value = 0.35
    tc = n.new("ShaderNodeTexCoord")
    sep = n.new("ShaderNodeSeparateXYZ")
    l.new(tc.outputs["Generated"], sep.inputs["Vector"])
    fac = None
    for z, w in ((0.1, 0.018), (0.15, 0.008), (0.84, 0.008), (0.89, 0.018)):
        cmp_ = n.new("ShaderNodeMath")
        cmp_.operation = "COMPARE"
        cmp_.inputs[1].default_value = z
        cmp_.inputs[2].default_value = w
        l.new(sep.outputs["Z"], cmp_.inputs[0])
        if fac is None:
            fac = cmp_.outputs[0]
        else:
            add = n.new("ShaderNodeMath")
            add.operation = "MAXIMUM"
            l.new(fac, add.inputs[0])
            l.new(cmp_.outputs[0], add.inputs[1])
            fac = add.outputs[0]
    # الأشرطة الذهبية على الكعب بس (الوجه القريب)
    front = n.new("ShaderNodeMath")
    front.operation = "GREATER_THAN"
    front.inputs[1].default_value = 0.0
    nrm = n.new("ShaderNodeSeparateXYZ")
    l.new(tc.outputs["Normal"], nrm.inputs["Vector"])
    neg = n.new("ShaderNodeMath")
    neg.operation = "MULTIPLY"
    neg.inputs[1].default_value = -1
    l.new(nrm.outputs["Y"], neg.inputs[0])
    l.new(neg.outputs[0], front.inputs[0])
    both = n.new("ShaderNodeMath")
    both.operation = "MULTIPLY"
    l.new(fac, both.inputs[0])
    l.new(front.outputs[0], both.inputs[1])
    ms = n.new("ShaderNodeMixShader")
    l.new(both.outputs[0], ms.inputs[0])
    l.new(b.outputs["BSDF"], ms.inputs[1])
    l.new(gold.outputs["BSDF"], ms.inputs[2])
    l.new(ms.outputs[0], out.inputs["Surface"])
    return m


def mat_night_sky():
    m = bpy.data.materials.new("sky")
    m.use_nodes = True
    nt = m.node_tree
    n, l = nt.nodes, nt.links
    out = n["Material Output"]
    n.remove(n["Principled BSDF"])
    em = n.new("ShaderNodeEmission")
    tc = n.new("ShaderNodeTexCoord")
    sep = n.new("ShaderNodeSeparateXYZ")
    l.new(tc.outputs["Generated"], sep.inputs["Vector"])
    ramp = n.new("ShaderNodeValToRGB")
    lo, hi_ = {"night": ("3a4a78", "080c1e"), "sunset": ("ff8a3d", "3b2f6b"), "rain": ("2c3644", "0d1218")}[args.theme]
    ramp.color_ramp.elements[0].color = (*srgb(lo), 1)
    ramp.color_ramp.elements[1].color = (*srgb(hi_), 1)
    ramp.color_ramp.elements[0].position = 0.42
    ramp.color_ramp.elements[1].position = 0.8
    l.new(sep.outputs["Y"], ramp.inputs["Fac"])
    # نجوم
    vor = n.new("ShaderNodeTexVoronoi")
    vor.inputs["Scale"].default_value = 90
    vor.inputs["Randomness"].default_value = 1
    l.new(tc.outputs["Generated"], vor.inputs["Vector"])
    st = n.new("ShaderNodeMath")
    st.operation = "LESS_THAN"
    st.inputs[1].default_value = 0.035
    l.new(vor.outputs["Distance"], st.inputs[0])
    rnd = n.new("ShaderNodeMath")
    rnd.operation = "GREATER_THAN"
    rnd.inputs[1].default_value = 0.7
    l.new(vor.outputs["Color"], rnd.inputs[0])
    hi = n.new("ShaderNodeMath")
    hi.operation = "MULTIPLY"
    l.new(st.outputs[0], hi.inputs[0])
    l.new(rnd.outputs[0], hi.inputs[1])
    up = n.new("ShaderNodeMath")
    up.operation = "GREATER_THAN"
    up.inputs[1].default_value = 0.5
    l.new(sep.outputs["Y"], up.inputs[0])
    hi2 = n.new("ShaderNodeMath")
    hi2.operation = "MULTIPLY"
    l.new(hi.outputs[0], hi2.inputs[0])
    l.new(up.outputs[0], hi2.inputs[1])
    mx = n.new("ShaderNodeMix")
    mx.data_type = "RGBA"
    l.new(hi2.outputs[0], mx.inputs["Factor"])
    l.new(ramp.outputs["Color"], mx.inputs["A"])
    mx.inputs["B"].default_value = (3, 3, 3.3, 1) if args.theme == "night" else ramp.color_ramp.elements[1].color
    l.new(mx.outputs["Result"], em.inputs["Color"])
    em.inputs["Strength"].default_value = {"night": 1.0, "sunset": 1.15, "rain": 0.8}[args.theme]
    l.new(em.outputs[0], out.inputs["Surface"])
    return m


def mat_city_windows():
    m = bpy.data.materials.new("building")
    m.use_nodes = True
    nt = m.node_tree
    n, l = nt.nodes, nt.links
    b = _bsdf(m)
    b.inputs["Base Color"].default_value = (*srgb({"night": "0b0f1c", "sunset": "3a2a3a", "rain": "141a22"}[args.theme]), 1)
    b.inputs["Roughness"].default_value = 0.9
    tc = n.new("ShaderNodeTexCoord")
    mp = n.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (14, 14, 16)
    l.new(tc.outputs["Object"], mp.inputs["Vector"])
    brick = n.new("ShaderNodeTexBrick")
    brick.offset = 0
    brick.inputs["Mortar Size"].default_value = 0.35
    brick.inputs["Brick Width"].default_value = 1.0
    brick.inputs["Row Height"].default_value = 1.0
    brick.inputs["Scale"].default_value = 1.0
    l.new(mp.outputs["Vector"], brick.inputs["Vector"])
    white = n.new("ShaderNodeTexWhiteNoise")
    white.noise_dimensions = "3D"
    fl = n.new("ShaderNodeVectorMath")
    fl.operation = "FLOOR"
    l.new(mp.outputs["Vector"], fl.inputs[0])
    l.new(fl.outputs[0], white.inputs["Vector"])
    on = n.new("ShaderNodeMath")
    on.operation = "GREATER_THAN"
    on.inputs[1].default_value = {"night": 0.72, "sunset": 0.93, "rain": 0.78}[args.theme]
    l.new(white.outputs["Value"], on.inputs[0])
    lit = n.new("ShaderNodeMath")
    lit.operation = "MULTIPLY"
    inv = n.new("ShaderNodeMath")
    inv.operation = "SUBTRACT"
    inv.inputs[0].default_value = 1
    l.new(brick.outputs["Fac"], inv.inputs[1])
    l.new(inv.outputs[0], lit.inputs[0])
    l.new(on.outputs[0], lit.inputs[1])
    b.inputs["Emission Color"].default_value = (*srgb("ffc977"), 1)
    l.new(lit.outputs[0], b.inputs["Emission Strength"])
    return m


def mat_emit(name, color, strength):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    n = nt.nodes
    n.remove(n["Principled BSDF"])
    em = n.new("ShaderNodeEmission")
    em.inputs["Color"].default_value = (*color, 1)
    em.inputs["Strength"].default_value = strength
    nt.links.new(em.outputs[0], n["Material Output"].inputs["Surface"])
    return m


def mat_curtain():
    m = bpy.data.materials.new("curtain")
    m.use_nodes = True
    b = _bsdf(m)
    b.inputs["Base Color"].default_value = (*srgb("4a1014"), 1)
    b.inputs["Roughness"].default_value = 0.7
    b.inputs["Sheen Weight"].default_value = 1.0
    b.inputs["Sheen Tint"].default_value = (*srgb("c25a5a"), 1)
    return m


M = {
    "walnut": mat_wood("walnut", "1c0f08", "4a2a17", scale=(1, 1, 8), grain=4),
    "walnut_h": mat_wood("walnut_h", "1c0f08", "4a2a17", scale=(8, 1, 1), grain=4),
    "mahogany": mat_wood("mahogany", "2a0f08", "6e2e17", scale=(10, 1, 1), grain=3, coat=0.7, rough=0.3),
    "mahogany_v": mat_wood("mahogany_v", "2a0f08", "6e2e17", scale=(1, 1, 10), grain=3, coat=0.6, rough=0.3),
    "wall": mat_basic("wall", srgb("2c1c14"), rough=0.85),
    "plaster": mat_basic("plaster", srgb("3b2a20"), rough=0.9),
    "floor": mat_floor(),
    "rug": mat_rug(),
    "leather": mat_leather("leather", "5c1418", tuft=True),
    "leather_seat": mat_leather("leather_seat", "5c1418"),
    "pad": mat_leather("pad", "1f3b2b"),
    "brass": mat_basic("brass", srgb("b8893f"), rough=0.28, metal=1.0),
    "brass_dark": mat_basic("brass_dark", srgb("7a5a2a"), rough=0.4, metal=1.0),
    "glass_green": mat_basic("glass_green", srgb("0f4a26"), rough=0.12, coat=1.0),
    "shade_in": mat_emit("shade_in", (1.0, 0.86, 0.6), 2.5),
    "bulb": mat_emit("bulb", (1.0, 0.8, 0.55), 30.0),
    "sky": mat_night_sky(),
    "moon": mat_emit("moon", srgb("ffcf7a" if args.theme == "sunset" else "f4ecd6"), 6.0 if args.theme == "sunset" else 2.2),
    "building": mat_city_windows(),
    "curtain": mat_curtain(),
    "iron": mat_basic("iron", srgb("141210"), rough=0.5, metal=0.8),
    "ceramic": mat_basic("ceramic", srgb("e9e1d3"), rough=0.25, coat=0.6),
    "paper": mat_basic("paper", srgb("e8dcc0"), rough=0.8),
    "leaf": mat_basic("leaf", srgb("2f5a2a"), rough=0.6, sheen=0.3),
    "pot": mat_basic("pot", srgb("7a3e26"), rough=0.7),
    "globe": mat_basic("globe", srgb("a98a52"), rough=0.4, coat=0.8),
    "glass": mat_basic("glass", srgb("1a2433"), rough=0.05, coat=1.0),
}
BOOK_COLORS = ["5a1a1a", "1f3b2e", "1d2a44", "6b4a1e", "3c1f2e", "2c2a26", "7a2a1e", "34452a", "4a2f1a",
               "2a3540", "8a6a3a", "5c3a24", "1b1b1f", "6a1f2a"]
BOOK_MATS = [mat_book(c) for c in BOOK_COLORS]


# ─────────────── أدوات الهندسة ───────────────
def box(name, size, loc, mat, bevel=0.006, cname="room", segs=2, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    o.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel:
        mod = o.modifiers.new("bevel", "BEVEL")
        mod.width = bevel
        mod.segments = segs
        mod.limit_method = "ANGLE"
    o.data.materials.append(mat)
    for p in o.data.polygons:
        p.use_smooth = True
    return link(o, cname)


def cyl(name, r, depth, loc, mat, cname="room", verts=32, rot=(0, 0, 0), r2=None, bevel=0.0):
    if r2 is None:
        bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=r, depth=depth, location=loc, rotation=rot)
    else:
        bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r, radius2=r2, depth=depth, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    o.data.materials.append(mat)
    for p in o.data.polygons:
        p.use_smooth = True
    if bevel:
        mod = o.modifiers.new("bevel", "BEVEL")
        mod.width = bevel
        mod.segments = 2
        mod.limit_method = "ANGLE"
    return link(o, cname)


def sphere(name, r, loc, mat, cname="room", scale=(1, 1, 1)):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=loc, segments=32, ring_count=16)
    o = bpy.context.active_object
    o.name = name
    o.scale = scale
    o.data.materials.append(mat)
    for p in o.data.polygons:
        p.use_smooth = True
    return link(o, cname)


def turned_leg(name, x, y, h, r, mat, cname):
    """رجل مخروطة (خراطة) بمقطع دوار."""
    prof = [(r * 0.75, 0), (r * 0.9, 0.04), (r * 0.6, 0.1), (r * 0.7, h * 0.35), (r * 1.05, h * 0.55),
            (r * 0.7, h * 0.7), (r * 0.8, h * 0.85), (r * 1.1, h * 0.9), (r * 1.1, h)]
    bm = bmesh.new()
    seg = 24
    rings = []
    for (rad, z) in prof:
        ring = [bm.verts.new((x + rad * math.cos(2 * math.pi * k / seg), y + rad * math.sin(2 * math.pi * k / seg), z))
                for k in range(seg)]
        rings.append(ring)
    for a, b in zip(rings, rings[1:]):
        for k in range(seg):
            bm.faces.new((a[k], a[(k + 1) % seg], b[(k + 1) % seg], b[k]))
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    scene.collection.objects.link(o)
    me.materials.append(mat)
    for p in me.polygons:
        p.use_smooth = True
    return link(o, cname)


def join(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    o = bpy.context.active_object
    o.name = name
    return o


def point_light(name, loc, power, color, radius=0.05, cname="lights"):
    ld = bpy.data.lights.new(name, "POINT")
    ld.energy = power
    ld.color = color
    ld.shadow_soft_size = radius
    o = bpy.data.objects.new(name, ld)
    o.location = loc
    scene.collection.objects.link(o)
    return link(o, cname)


def area_light(name, loc, rot, size, power, color, cname="lights", shape="RECTANGLE", size_y=None):
    ld = bpy.data.lights.new(name, "AREA")
    ld.energy = power
    ld.color = color
    ld.shape = shape
    ld.size = size
    if size_y:
        ld.size_y = size_y
    o = bpy.data.objects.new(name, ld)
    o.location = loc
    o.rotation_euler = rot
    scene.collection.objects.link(o)
    return link(o, cname)


WARM = (1.0, 0.74, 0.46)

# ─────────────── الكاميرا ───────────────
# بعيدة بعدسة طويلة: الصف الخلفي أصغر بـ 0.84 والطاولات مسطحة شوي (نفس إحساس الرسم)
f_px = None
d_front = None
row_gap = None
# Δv بين الصفين = 170 بكسل، والعمق بنسبة 1/0.84
dv = 604 - 434
row_gap = dv / (PX_PER_M * ROW_SCALE_BACK) / math.sin(TILT)
d_front = row_gap * math.cos(TILT) / (1 / ROW_SCALE_BACK - 1)
f_px = PX_PER_M * d_front
ROW_Y = [row_gap, 0.0]  # الطرف البعيد لسطح الطاولة: الصف 0 خلفي، 1 أمامي

cam_data = bpy.data.cameras.new("cam")
cam_data.sensor_fit = "HORIZONTAL"
cam_data.sensor_width = 36
cam_data.lens = f_px / W * 36
cam_data.clip_start = 1
cam_data.clip_end = 200
cam = bpy.data.objects.new("cam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam
P = Vector((0, 0, TABLE_H))
view = Vector((0, math.cos(TILT), -math.sin(TILT)))
cam.location = P - view * d_front
cam.rotation_euler = (math.pi / 2 - TILT, 0, 0)

scene.render.resolution_x = int(W * args.scale)
scene.render.resolution_y = int(H * args.scale)
scene.render.resolution_percentage = 100


def project(p):
    v = world_to_camera_view(scene, cam, Vector(p))
    return (v.x * W, (1 - v.y) * H)


# معايرة الإزاحة: الطرف البعيد للطاولة الأمامية عند y=604
bpy.context.view_layer.update()
cam_data.shift_y = 0.0
bpy.context.view_layer.update()
_, v0 = project((0, 0, TABLE_H))
cam_data.shift_y = 0.1
bpy.context.view_layer.update()
_, v1 = project((0, 0, TABLE_H))
cam_data.shift_y = 0.1 * (604 - v0) / (v1 - v0)
bpy.context.view_layer.update()
print("CALIB", v0, v1, project((0, 0, TABLE_H)))

# ─────────────── الغرفة ───────────────
# أرضية
bpy.ops.mesh.primitive_plane_add(size=1, location=(0, 2.5, 0))
floor = bpy.context.active_object
floor.scale = (14, 16, 1)
floor.data.materials.append(M["floor"])
link(floor, "room")

# الجدار الخلفي (بفتحة الشباك)
WIN_W, WIN_BOTTOM, WIN_TOP = 1.06, 1.02, 3.05
wall = box("wall", (12, 0.3, 7), (0, WALL_Y + 0.15, 3.5), M["wall"], bevel=0)
cut = box("cut", (WIN_W, 1, WIN_TOP - WIN_BOTTOM - WIN_W / 2), (0, WALL_Y, WIN_BOTTOM + (WIN_TOP - WIN_BOTTOM - WIN_W / 2) / 2), M["wall"], bevel=0)
arch = cyl("arch", WIN_W / 2, 1, (0, WALL_Y, WIN_TOP - WIN_W / 2), M["wall"], verts=64, rot=(math.pi / 2, 0, 0))
for c in (cut, arch):
    mod = wall.modifiers.new("cut", "BOOLEAN")
    mod.object = c
    mod.operation = "DIFFERENCE"
bpy.context.view_layer.objects.active = wall
for mname in [m.name for m in wall.modifiers]:
    bpy.ops.object.modifier_apply(modifier=mname)
bpy.data.objects.remove(cut)
bpy.data.objects.remove(arch)

# تجليد خشبي سفلي (wainscot)
box("wainscot", (12, 0.06, 1.0), (0, WALL_Y - 0.03, 0.5), M["walnut_h"], bevel=0.004)
for k in range(-6, 7):
    box(f"panel{k}", (0.72, 0.03, 0.62), (k * 0.86, WALL_Y - 0.07, 0.52), M["walnut"], bevel=0.012, segs=3)
box("chair_rail", (12, 0.09, 0.07), (0, WALL_Y - 0.06, 1.02), M["walnut_h"], bevel=0.015, segs=3)
box("skirting", (12, 0.08, 0.14), (0, WALL_Y - 0.08, 0.07), M["walnut_h"], bevel=0.01)

# الشباك
FRAME = 0.07
fy = WALL_Y - 0.02
box("sill", (WIN_W + 0.24, 0.32, 0.06), (0, WALL_Y - 0.1, WIN_BOTTOM - 0.03), M["walnut_h"], bevel=0.012, segs=3)
for sx in (-1, 1):
    box(f"jamb{sx}", (FRAME, 0.36, WIN_TOP - WIN_W / 2 - WIN_BOTTOM), (sx * (WIN_W / 2 + FRAME / 2 - 0.02), fy, WIN_BOTTOM + (WIN_TOP - WIN_W / 2 - WIN_BOTTOM) / 2), M["walnut"], bevel=0.01)
# قوس الإطار
bm = bmesh.new()
ac = Vector((0, fy, WIN_TOP - WIN_W / 2))
r1, r2 = WIN_W / 2 - 0.02, WIN_W / 2 + FRAME - 0.02
N = 40
vs = []
for k in range(N + 1):
    a = math.pi * k / N
    for rr, yy in ((r1, -0.18), (r2, -0.18), (r2, 0.18), (r1, 0.18)):
        vs.append(bm.verts.new((ac.x + rr * math.cos(a), ac.y + yy, ac.z + rr * math.sin(a))))
for k in range(N):
    for j in range(4):
        a0, a1 = k * 4 + j, k * 4 + (j + 1) % 4
        bm.faces.new((vs[a0], vs[a1], vs[a1 + 4], vs[a0 + 4]))
me = bpy.data.meshes.new("archframe")
bm.to_mesh(me)
bm.free()
af = bpy.data.objects.new("archframe", me)
scene.collection.objects.link(af)
me.materials.append(M["walnut"])
link(af, "room")
# قواطع الشباك
mull = 0.035
box("mull_v", (mull, 0.05, WIN_TOP - WIN_BOTTOM), (0, fy + 0.05, (WIN_TOP + WIN_BOTTOM) / 2), M["walnut"], bevel=0.005)
for z in (WIN_BOTTOM + 0.62, WIN_BOTTOM + 1.24):
    box(f"mull_h{z}", (WIN_W, 0.05, mull), (0, fy + 0.05, z), M["walnut"], bevel=0.005)
# زجاج خفيف (انعكاس)
bpy.ops.mesh.primitive_plane_add(size=1, location=(0, fy + 0.07, (WIN_TOP + WIN_BOTTOM) / 2), rotation=(math.pi / 2, 0, 0))
gl = bpy.context.active_object
gl.scale = (WIN_W, WIN_TOP - WIN_BOTTOM, 1)
gm = bpy.data.materials.new("winglass")
gm.use_nodes = True
gb = _bsdf(gm)
gb.inputs["Base Color"].default_value = (0.8, 0.85, 0.95, 1)
gb.inputs["Roughness"].default_value = 0.02
gb.inputs["Transmission Weight"].default_value = 1.0
gb.inputs["IOR"].default_value = 1.05
if args.theme == "rain":
    # قطرات وخيوط مطر على الزجاج
    gn, gL = gm.node_tree.nodes, gm.node_tree.links
    gtc = gn.new("ShaderNodeTexCoord")
    gmp = gn.new("ShaderNodeMapping")
    gmp.inputs["Scale"].default_value = (60, 14, 60)
    gL.new(gtc.outputs["Object"], gmp.inputs["Vector"])
    gv = gn.new("ShaderNodeTexVoronoi")
    gv.feature = "SMOOTH_F1"
    gL.new(gmp.outputs["Vector"], gv.inputs["Vector"])
    gbump = gn.new("ShaderNodeBump")
    gbump.inputs["Strength"].default_value = 0.6
    gL.new(gv.outputs["Distance"], gbump.inputs["Height"])
    gL.new(gbump.outputs["Normal"], gb.inputs["Normal"])
    gb.inputs["Roughness"].default_value = 0.12
    gb.inputs["Base Color"].default_value = (0.7, 0.78, 0.85, 1)
gl.data.materials.append(gm)
link(gl, "room")
gl.visible_shadow = False

# برا: سما ومدينة وقمر (الكاميرا تطل لتحت، فالمشهد قريب وواطي)
bpy.ops.mesh.primitive_plane_add(size=1, location=(0, WALL_Y + 4.5, 0.5), rotation=(math.pi / 2, 0, 0))
sky = bpy.context.active_object
sky.scale = (14, 6, 1)
sky.data.materials.append(M["sky"])
link(sky, "outside")
sky.visible_shadow = False
if args.theme == "night":
    moon = sphere("moon", 0.11, (0.26, WALL_Y + 4.3, 1.5), M["moon"], cname="outside")
    moon.visible_shadow = False
elif args.theme == "sunset":
    sun = sphere("sun", 0.2, (-0.15, WALL_Y + 4.3, 0.55), M["moon"], cname="outside")
    sun.visible_shadow = False
for i in range(18):
    bw = random.uniform(0.35, 0.8)
    top = random.uniform(-0.3, 0.75)
    bx = -3.4 + i * 0.4 + random.uniform(-0.1, 0.1)
    by = WALL_Y + random.uniform(2.4, 4.0)
    b = box(f"bld{i}", (bw, 0.4, top + 3), (bx, by, top - (top + 3) / 2), M["building"], bevel=0, cname="outside")
    b.visible_shadow = False
if args.theme == "sunset":
    # شمس الغروب: ضو دافي واطي يدخل من الشباك
    area_light("sunlight", (-0.3, WALL_Y + 3, 1.8), (math.radians(-80), 0, math.radians(180)), 1.6, 900, (1.0, 0.62, 0.32))
else:
    area_light("moonlight", (2.5, WALL_Y + 4, 5), (math.radians(-60), 0, math.radians(180 + 20)), 2.0,
               180 if args.theme == "night" else 110, (0.55, 0.65, 1.0))

# ستاير
for sx in (-1, 1):
    bpy.ops.mesh.primitive_grid_add(x_subdivisions=60, y_subdivisions=40, size=1,
                                    location=(sx * (WIN_W / 2 + 0.22), WALL_Y - 0.22, 2.15), rotation=(math.pi / 2, 0, 0))
    cu = bpy.context.active_object
    cu.scale = (0.46, 2.6, 1)
    bpy.ops.object.transform_apply(scale=True)
    for v in cu.data.vertices:
        t = (v.co.x + 0.23) / 0.46
        z = v.co.z
        h = (z + 1.3) / 2.6  # 0 تحت، 1 فوق
        pinch = 1 - 0.45 * math.exp(-((h - 0.38) ** 2) / 0.006)  # مربوطة
        v.co.y += 0.035 * math.sin(t * math.pi * 7 + sx) * (0.6 + 0.4 * h)
        v.co.x = v.co.x * pinch + sx * 0.06 * (1 - pinch)
    cu.data.materials.append(M["curtain"])
    for p in cu.data.polygons:
        p.use_smooth = True
    sol = cu.modifiers.new("s", "SOLIDIFY")
    sol.thickness = 0.01
    link(cu, "room")
    box(f"tie{sx}", (0.2, 0.06, 0.035), (sx * (WIN_W / 2 + 0.22), WALL_Y - 0.25, 1.2 + 0.38 * 2.6 - 0.15), M["brass"], bevel=0.01)
box("rod", (WIN_W + 1.2, 0.03, 0.03), (0, WALL_Y - 0.25, 3.5), M["brass"], bevel=0.01)
for sx in (-1, 1):
    sphere(f"finial{sx}", 0.04, (sx * (WIN_W / 2 + 0.62), WALL_Y - 0.25, 3.5), M["brass"])


# ─────────────── المكتبات ───────────────
def bookcase(x0, x1, name):
    depth = 0.38
    y = WALL_Y - depth / 2 - 0.01
    top = 3.25
    parts = []
    parts.append(box(f"{name}_back", (x1 - x0, 0.02, top), ((x0 + x1) / 2, WALL_Y - 0.02, top / 2), M["walnut"], bevel=0))
    for sx in (x0, x1):
        parts.append(box(f"{name}_side{sx}", (0.05, depth, top), (sx, y, top / 2), M["walnut"], bevel=0.008))
    # عمود بالنص
    mid = (x0 + x1) / 2
    parts.append(box(f"{name}_mid", (0.04, depth, top), (mid, y, top / 2), M["walnut"], bevel=0.008))
    parts.append(box(f"{name}_base", (x1 - x0 + 0.08, depth + 0.04, 0.16), ((x0 + x1) / 2, y + 0.01, 0.08), M["walnut_h"], bevel=0.012, segs=3))
    parts.append(box(f"{name}_crown", (x1 - x0 + 0.16, depth + 0.1, 0.1), ((x0 + x1) / 2, y - 0.02, top + 0.05), M["walnut_h"], bevel=0.025, segs=4))
    parts.append(box(f"{name}_crown2", (x1 - x0 + 0.1, depth + 0.06, 0.06), ((x0 + x1) / 2, y - 0.01, top - 0.02), M["walnut_h"], bevel=0.015, segs=3))
    shelves = [0.16 + k * 0.44 for k in range(8)]
    for z in shelves:
        parts.append(box(f"{name}_shelf{z}", (x1 - x0, depth, 0.035), ((x0 + x1) / 2, y, z), M["walnut_h"], bevel=0.006))
    books = []
    for si, z in enumerate(shelves[:-1]):
        for (a, b) in ((x0 + 0.03, mid - 0.025), (mid + 0.025, x1 - 0.03)):
            x = a + random.uniform(0, 0.03)
            gap_done = False
            while x < b - 0.03:
                r = random.random()
                if r < 0.07 and not gap_done and x < b - 0.25:
                    # كومة كتب نايمة
                    w_ = random.uniform(0.18, 0.24)
                    zz = z + 0.0175
                    for k in range(random.randint(2, 4)):
                        th = random.uniform(0.03, 0.05)
                        bk = box("bk", (w_ * random.uniform(0.85, 1), random.uniform(0.2, 0.26), th),
                                 (x + w_ / 2, WALL_Y - 0.16, zz + th / 2), random.choice(BOOK_MATS), bevel=0.004, cname="room")
                        books.append(bk)
                        zz += th
                    x += w_ + 0.01
                    gap_done = True
                    continue
                if r < 0.1:
                    x += random.uniform(0.04, 0.1)
                    continue
                bw = random.uniform(0.024, 0.06)
                if x + bw > b:
                    break
                bh = random.uniform(0.26, 0.38)
                bd = random.uniform(0.2, 0.27)
                tilt = 0
                if r > 0.96 and x + bw + 0.06 < b:
                    tilt = math.radians(random.uniform(8, 16))
                bk = box("bk", (bw, bd, bh), (x + bw / 2 + (bh / 2) * math.sin(tilt), WALL_Y - 0.03 - bd / 2 - random.uniform(0, 0.03),
                                              z + 0.0175 + bh / 2 * math.cos(tilt)),
                         random.choice(BOOK_MATS), bevel=0.003, cname="room", rot=(0, tilt, 0))
                books.append(bk)
                x += bw + random.uniform(0.0, 0.004) + (bh * math.sin(tilt))
    # الكتب: شبكة وحدة
    for bk in books:
        bpy.context.view_layer.objects.active = bk
        bpy.ops.object.select_all(action="DESELECT")
        bk.select_set(True)
        bpy.ops.object.modifier_apply(modifier="bevel")
    join(books, f"{name}_books")
    return parts


bookcase(-2.25, -0.78, "bcL")
bookcase(0.78, 2.25, "bcR")
# بلاستر جنب الشباك مع إضاءة جدارية
for sx in (-1, 1):
    box(f"pil{sx}", (0.16, 0.12, 3.35), (sx * 0.7, WALL_Y - 0.06, 3.35 / 2), M["walnut"], bevel=0.02, segs=3)
    box(f"sconce_plate{sx}", (0.07, 0.02, 0.14), (sx * 0.7, WALL_Y - 0.13, 2.35), M["brass"], bevel=0.008)
    cyl(f"sconce_arm{sx}", 0.008, 0.12, (sx * 0.7, WALL_Y - 0.19, 2.35), M["brass"], rot=(math.pi / 2, 0, 0))
    cyl(f"sconce_shade{sx}", 0.065, 0.11, (sx * 0.7, WALL_Y - 0.26, 2.42), M["shade_in"], r2=0.04, verts=32)
    point_light(f"sconce_l{sx}", (sx * 0.7, WALL_Y - 0.26, 2.42), 22, WARM, radius=0.05)
# كرنيش علوي
box("cornice", (12, 0.2, 0.14), (0, WALL_Y - 0.1, 3.62), M["walnut_h"], bevel=0.03, segs=4)
box("cornice2", (12, 0.12, 0.06), (0, WALL_Y - 0.06, 3.52), M["walnut_h"], bevel=0.015, segs=3)

# سلم على المكتبة اليمين
lx = 1.62
for sx in (-1, 1):
    rail = box(f"lad{sx}", (0.035, 0.03, 3.3), (lx + sx * 0.2, WALL_Y - 0.62, 1.62), M["walnut"], bevel=0.008, rot=(math.radians(-10), 0, 0))
for k in range(9):
    z = 0.3 + k * 0.34
    y = WALL_Y - 0.62 - (z - 1.62) * math.tan(math.radians(10)) * -1
    cyl(f"rung{k}", 0.014, 0.4, (lx, WALL_Y - 0.62 + (z - 1.62) * math.tan(math.radians(10)), z), M["walnut"], rot=(0, math.pi / 2, 0))
cyl("lad_rail", 0.012, 3.6, (0, WALL_Y - 0.33, 3.22), M["brass"], rot=(0, math.pi / 2, 0))

# ─────────────── الطاولات والكراسي ───────────────
seat_xs = [-HALF_C + (i - 1) * SEAT_GAP for i in range(3)] + [HALF_C + (i - 1) * SEAT_GAP for i in range(3)]
LAMP_XS = [(seat_xs[0] + seat_xs[1]) / 2, (seat_xs[4] + seat_xs[5]) / 2]


def table(row):
    yf = ROW_Y[row]
    cname = f"table_{row}"
    yc = yf - TABLE_DEPTH / 2
    for hx in (-HALF_C, HALF_C):
        box(f"top{row}{hx > 0}", (HALF_LEN, TABLE_DEPTH, 0.05), (hx, yc, TABLE_H - 0.025), M["mahogany"], bevel=0.012, segs=3, cname=cname)
        box(f"apron{row}{hx > 0}", (HALF_LEN - 0.14, TABLE_DEPTH - 0.12, 0.13), (hx, yc, TABLE_H - 0.115), M["mahogany"], bevel=0.006, cname=cname)
    # أدراج بمقابض نحاس
    for i, x in enumerate(seat_xs):
        box(f"drawer{row}{i}", (0.34, 0.012, 0.085), (x, yc - (TABLE_DEPTH - 0.12) / 2 - 0.006, TABLE_H - 0.115), M["mahogany_v"], bevel=0.004, cname=cname)
        cyl(f"pull{row}{i}", 0.009, 0.012, (x, yc - (TABLE_DEPTH - 0.12) / 2 - 0.016, TABLE_H - 0.115), M["brass"], rot=(math.pi / 2, 0, 0), cname=cname)
    for hx in (-HALF_C, HALF_C):
        for sx in (-1, 1):
            for sy in (-1, 1):
                turned_leg(f"leg{row}{hx > 0}{sx}{sy}", hx + sx * (HALF_LEN / 2 - 0.1), yc + sy * (TABLE_DEPTH / 2 - 0.08), TABLE_H - 0.18, 0.04, M["mahogany_v"], cname)
    # سطح جلد أخضر لكل كرسي
    for i, x in enumerate(seat_xs):
        box(f"pad{row}{i}", (0.34, 0.36, 0.004), (x, yf - 0.21, TABLE_H + 0.002), M["pad"], bevel=0.002, cname=cname)


def chairs(row):
    yf = ROW_Y[row]
    cname = f"chairs_{row}"
    for i, x in enumerate(seat_xs):
        y = yf + 0.28
        # المقعد
        box(f"seat{row}{i}", (0.35, 0.4, 0.08), (x, y, 0.47), M["leather_seat"], bevel=0.03, segs=4, cname=cname)
        box(f"seatframe{row}{i}", (0.37, 0.42, 0.06), (x, y, 0.41), M["mahogany"], bevel=0.01, cname=cname)
        # الظهر (مبطّن)
        bk = box(f"back{row}{i}", (0.33, 0.07, 0.4), (x, y + 0.2, 0.76), M["leather"], bevel=0.03, segs=4, cname=cname)
        sub = bk.modifiers.new("sub", "SUBSURF")
        sub.levels = 2
        sub.render_levels = 2
        box(f"backframe{row}{i}", (0.37, 0.05, 0.46), (x, y + 0.235, 0.76), M["mahogany"], bevel=0.02, segs=3, cname=cname)
        cyl(f"crest{row}{i}", 0.026, 0.37, (x, y + 0.23, 1.0), M["mahogany"], rot=(0, math.pi / 2, 0), cname=cname)
        for sx in (-1, 1):
            sphere(f"knob{row}{i}{sx}", 0.026, (x + sx * 0.185, y + 0.23, 1.01), M["mahogany"], cname=cname)
        # مسامير نحاس
        for k in range(9):
            t = k / 8
            sphere(f"nail{row}{i}{k}", 0.0055, (x - 0.145 + 0.29 * t, y + 0.162, 0.95), M["brass"], cname=cname)
        for sx in (-1, 1):
            for sy in (-1, 1):
                cyl(f"cleg{row}{i}{sx}{sy}", 0.017, 0.38, (x + sx * 0.145, y + sy * 0.17, 0.19), M["mahogany"], r2=0.013, cname=cname)


def props(row):
    yf = ROW_Y[row]
    cname = f"props_{row}"
    lamps = []
    for k, x in enumerate(LAMP_XS):
        y = yf - 0.12
        base = cyl(f"lbase{row}{k}", 0.06, 0.025, (x, y, TABLE_H + 0.0125), M["brass"], bevel=0.008, cname=cname)
        cyl(f"lstem{row}{k}", 0.01, 0.25, (x, y + 0.03, TABLE_H + 0.14), M["brass"], cname=cname)
        cyl(f"lneck{row}{k}", 0.008, 0.08, (x, y, TABLE_H + 0.28), M["brass"], rot=(math.pi / 2, 0, 0), cname=cname)
        # ظل زجاج أخضر نصف أسطوانة
        bm = bmesh.new()
        seg = 28
        Ls = 0.25
        R = 0.066
        verts = []
        for j in range(seg + 1):
            a = math.pi * j / seg
            for sxx in (-1, 1):
                verts.append(bm.verts.new((x + sxx * Ls / 2, y - 0.03 + R * math.cos(a) * 0.95, TABLE_H + 0.27 + R * math.sin(a) * 0.75)))
        for j in range(seg):
            a, b, c, d = verts[j * 2], verts[j * 2 + 1], verts[j * 2 + 3], verts[j * 2 + 2]
            bm.faces.new((a, b, c, d))
        me = bpy.data.meshes.new("shade")
        bm.to_mesh(me)
        bm.free()
        sh = bpy.data.objects.new(f"shade{row}{k}", me)
        scene.collection.objects.link(sh)
        me.materials.append(M["shade_in"])
        me.materials.append(M["glass_green"])
        for p in me.polygons:
            p.use_smooth = True
        sol = sh.modifiers.new("s", "SOLIDIFY")
        sol.thickness = 0.006
        sol.material_offset = 1
        link(sh, cname)
        for sxx in (-1, 1):
            cyl(f"cap{row}{k}{sxx}", R * 0.95, 0.008, (x + sxx * Ls / 2, y - 0.03, TABLE_H + 0.27), M["brass"], rot=(0, math.pi / 2, 0), cname=cname)
        cyl(f"bulb{row}{k}", 0.015, 0.16, (x, y - 0.03, TABLE_H + 0.28), M["bulb"], rot=(0, math.pi / 2, 0), cname=cname)
        cyl(f"chain{row}{k}", 0.002, 0.07, (x + 0.05, y - 0.06, TABLE_H + 0.21), M["brass"], cname=cname)
        pl = point_light(f"desklamp{row}{k}", (x, y - 0.03, TABLE_H + 0.24), 8, WARM, radius=0.03)
        lamps.append(pl)
    # كتب على أطراف الطاولة وكوب
    for sx in (-1, 1):
        zz = TABLE_H
        for j in range(random.randint(3, 4)):
            th = random.uniform(0.028, 0.045)
            box(f"stack{row}{sx}{j}", (random.uniform(0.17, 0.22), random.uniform(0.24, 0.28), th),
                (sx * (TABLE_LEN / 2 - 0.13) + random.uniform(-0.01, 0.01), yf - 0.3, zz + th / 2), random.choice(BOOK_MATS),
                bevel=0.004, cname=cname, rot=(0, 0, random.uniform(-0.15, 0.15)))
            zz += th
    mug = cyl(f"mug{row}", 0.038, 0.09, (TABLE_LEN / 2 - 0.12, yf - 0.1, TABLE_H + zz * 0 + 0.045), M["ceramic"], cname=cname)
    return lamps


for r in (0, 1):
    table(r)
    chairs(r)
    props(r)

# ─────────────── زينة ───────────────
# نبتة يمين وكرة أرضية يسار
cyl("pot", 0.17, 0.36, (1.75, WALL_Y - 0.8, 0.18), M["pot"], r2=0.13, bevel=0.01)
for k in range(34):
    a = random.uniform(0, 2 * math.pi)
    up = random.uniform(0.25, 0.95)
    ln = random.uniform(0.32, 0.6)
    d = Vector((math.cos(a) * math.cos(up), math.sin(a) * math.cos(up), math.sin(up)))
    c = Vector((1.75, WALL_Y - 0.8, 0.36)) + d * ln * 0.55
    lf = sphere(f"leaf{k}", 1, c, M["leaf"], scale=(0.05, ln * 0.5, 0.012))
    lf.rotation_euler = (up, 0, a - math.pi / 2)  # طول الورقة على Y المحلي
sphere("globe", 0.2, (-1.72, WALL_Y - 0.95, 0.98), M["globe"])
cyl("globe_axis", 0.012, 0.5, (-1.72, WALL_Y - 0.95, 0.98), M["brass"], rot=(math.radians(23), 0, 0))
cyl("globe_stand", 0.02, 0.75, (-1.72, WALL_Y - 0.95, 0.4), M["mahogany_v"])
cyl("globe_foot", 0.14, 0.03, (-1.72, WALL_Y - 0.95, 0.015), M["mahogany_v"], bevel=0.008)
bm = bmesh.new()
bmesh.ops.create_circle(bm, cap_ends=False, radius=0.23, segments=48)
me = bpy.data.meshes.new("meridian")
bm.to_mesh(me)
bm.free()
mer = bpy.data.objects.new("meridian", me)
mer.location = (-1.72, WALL_Y - 0.95, 0.98)
mer.rotation_euler = (math.pi / 2, math.radians(23), math.pi / 2)
scene.collection.objects.link(mer)
mer.data.materials.append(M["brass"])
sk = mer.modifiers.new("sk", "SKIN")
link(mer, "room")
for v in mer.data.skin_vertices[0].data:
    v.radius = (0.007, 0.007)

# السجادة
bpy.ops.mesh.primitive_plane_add(size=1, location=(0, 2.9, 0.004))
rug = bpy.context.active_object
rug.scale = (3.6, 2.5, 1)
bpy.ops.object.transform_apply(scale=True)
rug.data.materials.append(M["rug"])
s = rug.modifiers.new("s", "SOLIDIFY")
s.thickness = 0.008
link(rug, "room")

# لمبات معلقة
PENDANTS = [(-1.05, 2.6), (1.05, 2.6)]
for (px, py) in PENDANTS:
    z = 3.75
    cyl(f"cord{px}", 0.004, 4, (px, py, z + 2.1), M["iron"])
    cyl(f"pshade{px}", 0.24, 0.2, (px, py, z), M["brass"], r2=0.05, verts=48, bevel=0.0)
    s = bpy.context.active_object.modifiers.new("s", "SOLIDIFY")
    s.thickness = 0.006
    cyl(f"pin{px}", 0.22, 0.01, (px, py, z - 0.095), M["shade_in"], verts=48)
    sphere(f"pbulb{px}", 0.05, (px, py, z - 0.1), M["bulb"])
    point_light(f"pendant{px}", (px, py, z - 0.16), 160, WARM, radius=0.08)

# ─────────────── الإضاءة العامة ───────────────
world = bpy.data.worlds.new("w")
scene.world = world
world.use_nodes = True
bg = world.node_tree.nodes["Background"]
bg.inputs["Color"].default_value = (0.012, 0.012, 0.02, 1)
bg.inputs["Strength"].default_value = 1.0
# ارتداد دافي من السقف
area_light("ceiling_fill", (0, 2.5, 4.6), (0, 0, 0), 7, 420, (1.0, 0.8, 0.6), size_y=6)
# ضو خفيف من جهة الكاميرا عشان الطاولات تبان
area_light("front_fill", (0, -4, 4), (math.radians(55), 0, 0), 4, 90, (1.0, 0.85, 0.7))

# ─────────────── الرندر ───────────────
scene.render.engine = "CYCLES"
cy = scene.cycles
cy.device = "CPU"
cy.samples = args.samples
cy.use_adaptive_sampling = True
cy.adaptive_threshold = 0.02
cy.use_denoising = True
cy.max_bounces = 6
cy.diffuse_bounces = 3
cy.glossy_bounces = 3
cy.transmission_bounces = 4
cy.caustics_reflective = False
cy.caustics_refractive = False
cy.blur_glossy = 1.0
scene.view_settings.view_transform = "AgX"
try:
    scene.view_settings.look = "AgX - Medium High Contrast"
except Exception:
    pass
scene.view_settings.exposure = 0.55
scene.render.threads_mode = "AUTO"

vl = scene.view_layers[0]


def set_layer(visible):
    """visible: أسماء المجموعات اللي تبان للكاميرا. الباقي يأثر بالضو والظل بس."""
    for lc in vl.layer_collection.children:
        name = lc.name
        lc.exclude = False
        lc.holdout = False
        lc.indirect_only = name not in visible and name != "lights"


LAYERS = [
    ("bg", ["room", "outside"], False),
    ("chairs_0", ["chairs_0"], True),
    ("table_0", ["table_0"], True),
    ("props_0", ["props_0"], True),
    ("chairs_1", ["chairs_1"], True),
    ("table_1", ["table_1"], True),
    ("props_1", ["props_1"], True),
]

# ─────────────── الأبعاد للتطبيق ───────────────
layout = {"width": W, "height": H, "rows": []}
for r in (0, 1):
    yf = ROW_Y[r]
    lft = project((-TABLE_LEN / 2, yf, TABLE_H))
    rgt = project((TABLE_LEN / 2, yf, TABLE_H))
    near = project((0, yf - TABLE_DEPTH, TABLE_H))
    s = (project((0.5, yf, TABLE_H))[0] - project((-0.5, yf, TABLE_H))[0]) / PX_PER_M
    layout["rows"].append({
        "tableTop": round(lft[1], 2),
        "tableLeft": round(lft[0], 2),
        "tableRight": round(rgt[0], 2),
        "tableNear": round(near[1], 2),
        "scale": round(s, 4),
        "seatX": [round(project((x, yf, TABLE_H))[0], 2) for x in seat_xs],
        "lampX": [round(project((x, yf - 0.15, TABLE_H + 0.3))[0], 2) for x in LAMP_XS],
        "aisle": [round(project((-AISLE / 2, yf, TABLE_H))[0], 2), round(project((AISLE / 2, yf, TABLE_H))[0], 2)],
        "lampY": round(project((0, yf - 0.15, TABLE_H + 0.24))[1], 2),
    })
layout["wallLine"] = round(project((0, WALL_Y - 0.4, 0))[1], 2)
layout["pendants"] = [list(map(lambda v: round(v, 2), project((px, py, 3.65)))) for (px, py) in PENDANTS]
wl = project((-WIN_W / 2, WALL_Y, WIN_TOP))
wr = project((WIN_W / 2, WALL_Y, WIN_BOTTOM))
layout["window"] = [round(wl[0], 2), round(wl[1], 2), round(wr[0], 2), round(wr[1], 2)]
with open(os.path.join(OUT, "layout.json"), "w") as f:
    json.dump(layout, f, indent=2)
print("LAYOUT", json.dumps(layout))

if args.theme != "night":
    LAYERS = [("bg", ["room", "outside"], False)]
for name, vis, transparent in LAYERS:
    if args.only and name not in args.only.split(","):
        continue
    if args.theme != "night":
        name = f"bg_{args.theme}"
    set_layer(vis)
    scene.render.film_transparent = transparent
    if transparent:
        scene.render.image_settings.file_format = "PNG"
        scene.render.image_settings.color_mode = "RGBA"
        scene.render.image_settings.compression = 90
        path = os.path.join(OUT, f"{name}.png")
    else:
        scene.render.image_settings.file_format = "JPEG"
        scene.render.image_settings.color_mode = "RGB"
        scene.render.image_settings.quality = 90
        path = os.path.join(OUT, f"{name}.jpg")
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("RENDERED", path, flush=True)
