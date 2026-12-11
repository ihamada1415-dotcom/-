"""شخصيات راوي الواقعية (ولد وبنت) — Blender / Cycles.

الجسم والوجه والهيكل من MPFB (MakeHuman، رخصة CC0)، والباقي مبني هنا بالكود:
  • البشرة: مادة SSS مع مسام خفيفة، والشفايف والخدود من أقنعة MPFB.
  • الشعر والحواجب: آلاف الشعرات الحقيقية (Curves) تتمشط على شكل الراس.
  • اللبس: نسخة من الجسم بنفس الأوزان (يتحرك معه)، تنقص وتتنعّم وعليها قماش.
  • الوضعيات: نفس فكرة character.py (اتجاهات العظام + IK لليدين).

تنرسم طبقات رمادية يلوّنها التطبيق، مثل character.py بالضبط، بس لكل جنس أطلس.

تجهيز MPFB (مرة وحدة):
  git clone --depth 1 https://github.com/makehumancommunity/mpfb2
  ln -s $PWD/mpfb2/src/mpfb ~/.config/blender/<ver>/extensions/user_default/mpfb
  git clone --depth 1 --filter=blob:none https://github.com/makehumancommunity/makehuman  (للعيون)

  bvenv/bin/python tools/blender/human.py -- --gender m --preview --pose writing --hair short --outfit tee
  bvenv/bin/python tools/blender/human.py -- --gender f --render --out build/human_f
"""

import argparse
import importlib
import json
import math
import os
import random
import sys

import bpy
import bmesh
from mathutils import Matrix, Quaternion, Vector
from mathutils.bvhtree import BVHTree

ap = argparse.ArgumentParser()
ap.add_argument("--gender", default="m", choices=["m", "f"])
ap.add_argument("--out", default="/tmp/human_out")
ap.add_argument("--preview", action="store_true")
ap.add_argument("--render", action="store_true")
ap.add_argument("--hair", default="")
ap.add_argument("--outfit", default="")
ap.add_argument("--pose", default="writing")
ap.add_argument("--res", type=int, default=640)
ap.add_argument("--samples", type=int, default=64)
ap.add_argument("--skin", default="c68e68")
ap.add_argument("--haircolor", default="2b1d16")
ap.add_argument("--cloth", default="4a6fa8")
ap.add_argument("--cover", default="")
ap.add_argument("--layers", default="")  # طبقات معيّنة بس (لإعادة رندر جزء)
ap.add_argument("--only", default="")
ap.add_argument("--close", action="store_true", help="معاينة قريبة للوجه")
ap.add_argument("--mh", default=os.environ.get("MAKEHUMAN_DIR", "/home/user/makehumancommunity/makehuman"))
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
args = ap.parse_args(argv)
os.makedirs(args.out, exist_ok=True)
MALE = args.gender == "m"
random.seed(7 if MALE else 11)

scene = bpy.context.scene
for o in list(bpy.data.objects):
    bpy.data.objects.remove(o)

bpy.ops.preferences.addon_enable(module="bl_ext.user_default.mpfb")
_MP = "bl_ext.user_default.mpfb"


def mp(mod, name):
    return getattr(importlib.import_module(_MP + mod), name)


HumanService = mp(".services.humanservice", "HumanService")
HOP = mp(".entities.objectproperties", "HumanObjectProperties")
TargetService = mp(".services.targetservice", "TargetService")
MPFB_DATA = os.path.join(os.path.dirname(importlib.import_module(_MP).__file__), "data")

# ═══════════════ مساعدات ═══════════════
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


def lerp(a, b, t):
    return a + (b - a) * t


# ═══════════════ المواد ═══════════════
GRAY = (0.5, 0.5, 0.5)


def principled(name, color=GRAY, rough=0.5, sss=0.0, coat=0.0, sheen=0.0, metal=0.0, spec=0.5, sheen_tint=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    b.inputs["Coat Weight"].default_value = coat
    b.inputs["Sheen Weight"].default_value = sheen
    b.inputs["Sheen Roughness"].default_value = 0.4
    b.inputs["Specular IOR Level"].default_value = spec
    if sss:
        b.inputs["Subsurface Weight"].default_value = sss
        b.inputs["Subsurface Radius"].default_value = (1.0, 0.35, 0.18)
        b.inputs["Subsurface Scale"].default_value = 0.006
    return m


def nodes(m):
    return m.node_tree.nodes, m.node_tree.links, m.node_tree.nodes["Principled BSDF"]


def base_socket(m):
    """المكان اللي يدخل فيه اللون الأساسي (عشان نقدر نلوّن المعاينة)."""
    n, l, b = nodes(m)
    if "base" not in n:
        rgb = n.new("ShaderNodeRGB")
        rgb.name = "base"
        rgb.outputs[0].default_value = b.inputs["Base Color"].default_value[:]
        mx = n.new("ShaderNodeMix")
        mx.name = "basemul"
        mx.data_type = "RGBA"
        mx.blend_type = "MULTIPLY"
        mx.inputs["Factor"].default_value = 1.0
        mx.inputs["B"].default_value = (1, 1, 1, 1)
        l.new(rgb.outputs[0], mx.inputs["A"])
        l.new(mx.outputs["Result"], b.inputs["Base Color"])
    return n["base"], n["basemul"]


def set_base(m, col):
    rgb, _ = base_socket(m)
    rgb.outputs[0].default_value = (*col, 1)


def tex_coord(m, kind="Object", scale=(1, 1, 1)):
    n, l, _ = nodes(m)
    tc = n.new("ShaderNodeTexCoord")
    mp_ = n.new("ShaderNodeMapping")
    mp_.inputs["Scale"].default_value = scale
    l.new(tc.outputs[kind], mp_.inputs["Vector"])
    return mp_.outputs["Vector"]


def bump(m, height_out, strength, distance=0.001):
    n, l, b = nodes(m)
    bp = n.new("ShaderNodeBump")
    bp.inputs["Strength"].default_value = strength
    bp.inputs["Distance"].default_value = distance
    l.new(height_out, bp.inputs["Height"])
    prev = b.inputs["Normal"].links
    if prev:
        l.new(prev[0].from_socket, bp.inputs["Normal"])
    l.new(bp.outputs["Normal"], b.inputs["Normal"])
    return bp


def multiply_color(m, fac_out, amount):
    """يغمّق/يفتّح اللون حسب نقشة (fac)، بدون ما يغيّر درجة اللون."""
    n, l, b = nodes(m)
    _, mul = base_socket(m)
    mr = n.new("ShaderNodeMapRange")
    mr.inputs["To Min"].default_value = 1 - amount
    mr.inputs["To Max"].default_value = 1.0
    l.new(fac_out, mr.inputs["Value"])
    prev = mul.inputs["B"].links
    if prev:
        m2 = n.new("ShaderNodeMath")
        m2.operation = "MULTIPLY"
        l.new(prev[0].from_socket, m2.inputs[0])
        l.new(mr.outputs[0], m2.inputs[1])
        l.new(m2.outputs[0], mul.inputs["B"])
    else:
        l.new(mr.outputs[0], mul.inputs["B"])


def image_mask(m, path):
    n, l, _ = nodes(m)
    im = n.new("ShaderNodeTexImage")
    im.image = bpy.data.images.load(path, check_existing=True)
    im.image.colorspace_settings.name = "Non-Color"
    uv = n.new("ShaderNodeUVMap")
    l.new(uv.outputs["UV"], im.inputs["Vector"])
    return im.outputs["Color"]


def mat_skin():
    m = principled("skin", GRAY, rough=0.42, sss=0.35, spec=0.45)
    n, l, b = nodes(m)
    base_socket(m)
    # مسام وتفاصيل دقيقة
    v = tex_coord(m, "Object")
    nz = n.new("ShaderNodeTexNoise")
    nz.inputs["Scale"].default_value = 900
    nz.inputs["Detail"].default_value = 6
    l.new(v, nz.inputs["Vector"])
    bump(m, nz.outputs["Fac"], 0.06, 0.0004)
    # تفاوت لون خفيف (البشرة مو لون واحد)
    nz2 = n.new("ShaderNodeTexNoise")
    nz2.inputs["Scale"].default_value = 40
    l.new(v, nz2.inputs["Vector"])
    multiply_color(m, nz2.outputs["Fac"], 0.08)
    # الشفايف: أحمر خفيف يتضرب بلون البشرة
    lips = image_mask(m, os.path.join(MPFB_DATA, "textures", "mpfb_lips.jpg"))
    _, mul = base_socket(m)
    tint = n.new("ShaderNodeMix")
    tint.data_type = "RGBA"
    tint.blend_type = "MULTIPLY"
    tint.inputs["B"].default_value = (1.0, 0.62, 0.6, 1) if MALE else (1.0, 0.5, 0.52, 1)
    sep = n.new("ShaderNodeSeparateColor")
    l.new(lips, sep.inputs["Color"])
    l.new(sep.outputs[0], tint.inputs["Factor"])
    l.new(mul.outputs["Result"], tint.inputs["A"])
    l.new(tint.outputs["Result"], b.inputs["Base Color"])
    # الشفايف تلمع شوي أكثر
    rr = n.new("ShaderNodeMapRange")
    rr.inputs["To Min"].default_value = 0.42
    rr.inputs["To Max"].default_value = 0.28
    l.new(sep.outputs[0], rr.inputs["Value"])
    l.new(rr.outputs[0], b.inputs["Roughness"])
    return m


def mat_cloth(name, kind="cotton", rough=0.85, sheen=0.6, fold=0.35):
    """قماش: نسيج دقيق + طيّات ناعمة بالـ bump."""
    m = principled(name, GRAY, rough=rough, sheen=sheen)
    n, l, b = nodes(m)
    base_socket(m)
    v = tex_coord(m, "Object")
    if kind == "knit":
        w = n.new("ShaderNodeTexWave")
        w.wave_type = "BANDS"
        w.bands_direction = "X"
        w.inputs["Scale"].default_value = 260
        w.inputs["Distortion"].default_value = 1.2
        l.new(v, w.inputs["Vector"])
        bump(m, w.outputs["Fac"], 0.25, 0.0015)
        multiply_color(m, w.outputs["Fac"], 0.12)
    elif kind == "denim":
        w = n.new("ShaderNodeTexWave")
        w.inputs["Scale"].default_value = 900
        w.bands_direction = "DIAGONAL"
        l.new(v, w.inputs["Vector"])
        bump(m, w.outputs["Fac"], 0.08, 0.0005)
        multiply_color(m, w.outputs["Fac"], 0.18)
    else:
        nz = n.new("ShaderNodeTexNoise")
        nz.inputs["Scale"].default_value = 1400
        nz.inputs["Detail"].default_value = 4
        l.new(v, nz.inputs["Vector"])
        bump(m, nz.outputs["Fac"], 0.05, 0.0004)
    # طيّات واسعة
    f = n.new("ShaderNodeTexNoise")
    f.inputs["Scale"].default_value = 9
    f.inputs["Detail"].default_value = 3
    f.inputs["Distortion"].default_value = 1.5
    v2 = tex_coord(m, "Object", (2.5, 2.5, 0.8))
    l.new(v2, f.inputs["Vector"])
    bump(m, f.outputs["Fac"], fold, 0.02)
    multiply_color(m, f.outputs["Fac"], 0.1)
    return m


def mat_hair(name):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    n, l = m.node_tree.nodes, m.node_tree.links
    for nd in list(n):
        if nd.type != "OUTPUT_MATERIAL":
            n.remove(nd)
    out = n["Material Output"]
    h = n.new("ShaderNodeBsdfHairPrincipled")
    h.parametrization = "COLOR"
    h.inputs["Color"].default_value = (*GRAY, 1)
    h.inputs["Roughness"].default_value = 0.32
    h.inputs["Radial Roughness"].default_value = 0.4
    h.inputs["Coat"].default_value = 0.05
    h.inputs["Random Roughness"].default_value = 0.2
    rgb = n.new("ShaderNodeRGB")
    rgb.name = "base"
    rgb.outputs[0].default_value = (*GRAY, 1)
    info = n.new("ShaderNodeHairInfo")
    mr = n.new("ShaderNodeMapRange")
    mr.inputs["To Min"].default_value = 0.8
    mr.inputs["To Max"].default_value = 1.15
    l.new(info.outputs["Random"], mr.inputs["Value"])
    mx = n.new("ShaderNodeMix")
    mx.data_type = "RGBA"
    mx.blend_type = "MULTIPLY"
    mx.inputs["Factor"].default_value = 1.0
    l.new(rgb.outputs[0], mx.inputs["A"])
    cmb = n.new("ShaderNodeCombineColor")
    for i in range(3):
        l.new(mr.outputs[0], cmb.inputs[i])
    l.new(cmb.outputs[0], mx.inputs["B"])
    l.new(mx.outputs["Result"], h.inputs["Color"])
    l.new(h.outputs[0], out.inputs["Surface"])
    return m


def set_hair_base(m, col):
    m.node_tree.nodes["base"].outputs[0].default_value = (*col, 1)


M = {
    "skin": mat_skin(),
    "hair": mat_hair("hair"),
    "brow": mat_hair("brow"),
    "beard": mat_hair("beard"),
    "lash": principled("lash", srgb("0d0907"), rough=0.6),
    "cotton": mat_cloth("cotton"),
    "knit": mat_cloth("knit", "knit", rough=0.92, sheen=0.8),
    "fleece": mat_cloth("fleece", rough=0.95, sheen=0.9),
    "drape": mat_cloth("drape", rough=0.7, sheen=0.5),
    "hijab": mat_cloth("hijab", rough=0.75, sheen=0.6),
    "jacket": mat_cloth("jacket", rough=0.6, sheen=0.3),
    "capcloth": mat_cloth("capcloth", rough=0.8, sheen=0.4, fold=0.08),
    "denim": mat_cloth("denim", "denim", rough=0.85, sheen=0.3),
    "white": mat_cloth("white", rough=0.8, sheen=0.4),
    "shoe": principled("shoe", srgb("3b3a40"), rough=0.5, coat=0.15),
    "sole": principled("sole", srgb("e6e1d8"), rough=0.6),
    "agal": principled("agal", srgb("0c0c0e"), rough=0.75, sheen=0.1),
    "cord": principled("cord", srgb("e9e6df"), rough=0.7, sheen=0.4),
    "zip": principled("zip", srgb("b8bcc2"), rough=0.25, metal=1.0),
    "metal": principled("metal", srgb("aeb3ba"), rough=0.25, metal=1.0),
    "metal_dark": principled("metal_dark", srgb("2b2e33"), rough=0.4, metal=0.6),
    "screen": principled("screen", srgb("0d1118"), rough=0.08, coat=1.0),
    "paper": principled("paper", srgb("f2ead8"), rough=0.85),
    "ink": principled("ink", srgb("3a4a7a"), rough=0.6),
    "cover_blue": principled("cover_blue", srgb("2f4c7d"), rough=0.5),
    "cover_red": principled("cover_red", srgb("8a2a2a"), rough=0.5),
    "cover_green": principled("cover_green", srgb("2f5a3e"), rough=0.5),
    "pen": principled("pen", srgb("1b2742"), rough=0.3, coat=0.5),
    "mug": principled("mug", srgb("f1efe9"), rough=0.3, coat=0.4),
}
for _m in M.values():
    _m.use_fake_user = True  # MPFB يحذف المواد اللي ما أحد يستخدمها
set_base(M["denim"], srgb("2c3448"))
set_base(M["white"], srgb("f3f1ec"))


def mat_shemagh():
    """شماغ: مربعات حمرا على أبيض."""
    m = principled("shemagh", GRAY, rough=0.8, sheen=0.5)
    m.use_fake_user = True
    n, l, b = nodes(m)
    v = tex_coord(m, "Object")
    # مربعات صغيرة مايلة: أغلبه أحمر ونقاط بيضا (زي الشماغ الحقيقي)
    mp = n.new("ShaderNodeMapping")
    mp.inputs["Rotation"].default_value = (0, 0, math.radians(45))
    l.new(v, mp.inputs["Vector"])
    cs = []
    for sc in (80, 160):
        ch = n.new("ShaderNodeTexChecker")
        ch.inputs["Scale"].default_value = sc
        ch.inputs["Color1"].default_value = (1, 1, 1, 1)
        ch.inputs["Color2"].default_value = (0, 0, 0, 1)
        l.new(mp.outputs["Vector"], ch.inputs["Vector"])
        cs.append(ch)
    mul = n.new("ShaderNodeMath")
    mul.operation = "MULTIPLY"
    l.new(cs[0].outputs["Fac"], mul.inputs[0])
    l.new(cs[1].outputs["Fac"], mul.inputs[1])
    mix = n.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.inputs["A"].default_value = (*srgb("b0141e"), 1)
    mix.inputs["B"].default_value = (*srgb("f3efe8"), 1)
    l.new(mul.outputs[0], mix.inputs["Factor"])
    l.new(mix.outputs["Result"], b.inputs["Base Color"])
    return m


M["shemagh"] = mat_shemagh()

# ═══════════════ الإنسان (MPFB) ═══════════════
MACROS = {
    # الطالب: عمره تقريبًا 19، نحيف وطبيعي
    "m": {"gender": 1.0, "age": 0.39, "muscle": 0.56, "weight": 0.48, "height": 0.5, "proportions": 0.75,
          "cupsize": 0.5, "firmness": 0.5, "caucasian": 0.34, "african": 0.18, "asian": 0.1},
    "f": {"gender": 0.0, "age": 0.38, "muscle": 0.45, "weight": 0.47, "height": 0.42, "proportions": 0.8,
          "cupsize": 0.42, "firmness": 0.6, "caucasian": 0.34, "african": 0.18, "asian": 0.1},
}
# ملامح: تفاصيل صغيرة تخلي الوجه أحلى وأقرب لملامحنا
FACE_TARGETS = {
    "m": [("eyebrows/eyebrows-trans-down", 0.25), ("nose/nose-scale-horiz-decr", 0.2), ("nose/nose-hump-incr", 0.3),
          ("chin/chin-width-incr", 0.25), ("eyes/r-eye-scale-incr", 0.15), ("eyes/l-eye-scale-incr", 0.15),
          ("mouth/mouth-scale-horiz-incr", 0.1), ("cheek/r-cheek-bones-incr", 0.2), ("cheek/l-cheek-bones-incr", 0.2)],
    "f": [("eyes/r-eye-scale-incr", 0.35), ("eyes/l-eye-scale-incr", 0.35), ("nose/nose-scale-horiz-decr", 0.3),
          ("nose/nose-scale-vert-decr", 0.2), ("chin/chin-prominent-decr", 0.2), ("mouth/mouth-lowerlip-volume-incr", 0.2),
          ("mouth/mouth-upperlip-volume-incr", 0.2), ("cheek/r-cheek-bones-incr", 0.15), ("cheek/l-cheek-bones-incr", 0.15),
          ("eyebrows/eyebrows-angle-up", 0.2)],
}
UNITS = os.path.join(MPFB_DATA, "targets", "expression", "units", "caucasian")


def target_path(rel):
    for ext in (".target.gz", ".target"):
        p = os.path.join(MPFB_DATA, "targets", rel + ext)
        if os.path.exists(p):
            return p
    return None


BODY = HumanService.create_human()
BODY.name = "body"
for k, v in MACROS[args.gender].items():
    try:
        HOP.set_value(k, v, entity_reference=BODY)
    except Exception as e:  # noqa: BLE001
        print("macro", k, e)
TargetService.reapply_macro_details(BODY)
for rel, w in FACE_TARGETS[args.gender]:
    p = target_path(rel)
    if p:
        TargetService.load_target(BODY, p, weight=w)
    else:
        print("no target", rel)
# تعابير (shape keys نشغّلها وقت الرندر)
EXPR = {}
for unit in ("eye-left-closure", "eye-right-closure", "mouth-corner-puller", "eyebrows-left-up", "eyebrows-right-up"):
    p = os.path.join(UNITS, unit + ".target.gz")
    if os.path.exists(p):
        TargetService.load_target(BODY, p, weight=0.0)
        EXPR[unit] = BODY.data.shape_keys.key_blocks[-1].name

RIG = HumanService.add_builtin_rig(BODY, "default")
RIG.name = "rig"
EYES = HumanService.add_mhclo_asset(os.path.join(args.mh, "makehuman/data/eyes/high-poly/high-poly.mhclo"), BODY,
                                    asset_type="Eyes", material_type="PROCEDURAL_EYES")
link(RIG, "rig")
link(BODY, "skin")
link(EYES, "eyes")
for o in list(bpy.data.objects):
    if o.type in ("LIGHT", "CAMERA") or o.name.startswith("Cube"):
        bpy.data.objects.remove(o)

# لون العيون: بني دافي
try:
    grp = [nd for nd in EYES.material_slots[0].material.node_tree.nodes if nd.type == "GROUP"][0]
    print("EYE SLOTS", [(s_.material.name if s_.material else None) for s_ in EYES.material_slots], len(EYES.data.vertices))
    print("EYE INPUTS", [(i.name, tuple(i.default_value)[:3] if hasattr(i, "default_value") and hasattr(i.default_value, "__len__") else None) for i in grp.inputs])
    # عيون بنية، والبياض أهدأ شوي والقزحية أكبر (عشان تبين العين حتى وهي صغيرة)
    for k, v in {"IrisMinorColor": (0.16, 0.08, 0.035, 1), "IrisMajorColor": (0.06, 0.03, 0.015, 1),
                 "IrisSection4Color": (0.02, 0.012, 0.008, 1), "EyeWhiteColor": (0.6, 0.56, 0.53, 1),
                 "IrisToEyeWhiteRelation": 0.5}.items():
        if k in grp.inputs:
            grp.inputs[k].default_value = v
except Exception as e:  # noqa: BLE001
    print("eyes color", e)

# مادة البشرة: نفس المادة على كل الخانات
BODY.data.materials.clear()
BODY.data.materials.append(M["skin"])
for p in BODY.data.polygons:
    p.material_index = 0
for p in BODY.data.polygons:
    p.use_smooth = True
sub = BODY.modifiers.new("sub", "SUBSURF")
sub.levels = 0
sub.render_levels = 1


def set_expr(name, v):
    if name in EXPR:
        BODY.data.shape_keys.key_blocks[EXPR[name]].value = v


set_expr("mouth-corner-puller", 0.22 if MALE else 0.3)


def rest_mesh(group=None, extra_groups=()):
    """نسخة من شكل الجسم الحالي (مع الـ shape keys) بدون إخفاء الـ helpers ولا armature."""
    mods = {m.name: (m.show_viewport, m.show_render) for m in BODY.modifiers}
    for m in BODY.modifiers:
        m.show_viewport = False
    dg = bpy.context.evaluated_depsgraph_get()
    ev = BODY.evaluated_get(dg)
    me = bpy.data.meshes.new_from_object(ev, preserve_all_data_layers=True, depsgraph=dg)
    for m in BODY.modifiers:
        m.show_viewport, m.show_render = mods[m.name]
    if group:
        bm = bmesh.new()
        bm.from_mesh(me)
        dl = bm.verts.layers.deform.active
        gids = [BODY.vertex_groups[g].index for g in (group, *extra_groups) if g in BODY.vertex_groups]
        dead = [v for v in bm.verts if not any(v[dl].get(g, 0) > 0.5 for g in gids)]
        bmesh.ops.delete(bm, geom=dead, context="VERTS")
        bm.to_mesh(me)
        bm.free()
    return me


def mesh_obj(name, me, cname, mat=None, armature=True):
    o = bpy.data.objects.new(name, me)
    scene.collection.objects.link(o)
    link(o, cname)
    for g in BODY.vertex_groups:
        if g.name not in o.vertex_groups:
            o.vertex_groups.new(name=g.name)
    if mat is not None:
        me.materials.clear()
        me.materials.append(mat)
    if armature:
        o.parent = RIG
        a = o.modifiers.new("Armature", "ARMATURE")
        a.object = RIG
    for p in me.polygons:
        p.use_smooth = True
    return o


# رموش (من helpers جاهزة بالجسم)
_lash_me = rest_mesh("helper-l-eyelashes-1", ("helper-l-eyelashes-2", "helper-r-eyelashes-1", "helper-r-eyelashes-2"))
LASHES = mesh_obj("lashes", _lash_me, "eyes", M["lash"])

# شكل الجسم وقت الراحة (للشعر واللبس)
REST_ME = rest_mesh("body")
REST_BM = bmesh.new()
REST_BM.from_mesh(REST_ME)
REST_BM.verts.ensure_lookup_table()
REST_BM.faces.ensure_lookup_table()
REST_BM.normal_update()
BVH = BVHTree.FromBMesh(REST_BM)
DEFORM = REST_BM.verts.layers.deform.active
VG = {g.name: g.index for g in BODY.vertex_groups}


def bone_rest(name):
    b = RIG.data.bones[name]
    return RIG.matrix_world @ b.head_local, RIG.matrix_world @ b.tail_local


HEAD_H, HEAD_T = bone_rest("head")
NECK_H, _ = bone_rest("neck01")
EYE_L, _ = bone_rest("eye.L")
EYE_R, _ = bone_rest("eye.R")
HEAD_TOP = max(v.co.z for v in REST_BM.verts if v.co.z > HEAD_H.z)
EYE_Z = (EYE_L.z + EYE_R.z) / 2
FACE_Y = min(v.co.y for v in REST_BM.verts if abs(v.co.x) < 0.01 and abs(v.co.z - EYE_Z) < 0.03)
HEAD_C = Vector((0, (HEAD_H.y + HEAD_T.y) / 2 + 0.01, EYE_Z + 0.02))
SH_L, _ = bone_rest("upperarm01.L")
_mouth = [v.co for v in REST_BM.verts if False]
_full = rest_mesh()
_mbm = bmesh.new()
_mbm.from_mesh(_full)
_dl = _mbm.verts.layers.deform.active
_gi = BODY.vertex_groups["joint-mouth"].index
_mv = [v.co.copy() for v in _mbm.verts if v[_dl].get(_gi, 0) > 0.5]
MOUTH = Vector((0, FACE_Y, EYE_Z - 0.068))  # (joint-mouth بعيد عن الشفايف)
_mbm.free()
print("MOUTH", MOUTH)
HIP_Z = bone_rest("root")[1].z
print("HEAD", HEAD_C, "TOP", HEAD_TOP, "EYE_Z", EYE_Z, "FACE_Y", FACE_Y, "HIP_Z", HIP_Z, "SH", SH_L)


# ═══════════════ أدوات الشبكات ═══════════════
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


def lathe_bm(profile, segs=64, center=(0, 0, 0), squash=(1, 1), angle=(0, 2 * math.pi)):
    """سطح دوران: profile = [(r, z)]. الزاوية صفر = قدام (-Y)."""
    bm = bmesh.new()
    rings = []
    full = abs(angle[1] - angle[0] - 2 * math.pi) < 1e-6
    n = segs if full else segs + 1
    for (r, z) in profile:
        ring = []
        for k in range(n):
            a = angle[0] + (angle[1] - angle[0]) * k / segs
            ring.append(bm.verts.new((center[0] + r * math.sin(a) * squash[0], center[1] - r * math.cos(a) * squash[1],
                                      center[2] + z)))
        rings.append(ring)
    for a, b in zip(rings, rings[1:]):
        for k in range(segs if full else segs):
            k2 = (k + 1) % n
            bm.faces.new((a[k], a[k2], b[k2], b[k]))
    return bm


def solidify(o, t, offset=-1.0):
    s = o.modifiers.new("sol", "SOLIDIFY")
    s.thickness = t
    s.offset = offset
    s.use_even_offset = False
    return o


def subsurf(o, lv=1):
    s = o.modifiers.new("sub", "SUBSURF")
    s.levels = 0
    s.render_levels = lv
    return o


def order_mods(o):
    """الـ armature لازم يجي بعد التعديلات اللي على شكل الراحة."""
    names = [m.name for m in o.modifiers]
    if "Armature" in names:
        with bpy.context.temp_override(object=o):
            bpy.ops.object.modifier_move_to_index(modifier="Armature", index=len(names) - 1)
        names = [m.name for m in o.modifiers]
        for keep in ("sub",):
            if keep in names:
                with bpy.context.temp_override(object=o):
                    bpy.ops.object.modifier_move_to_index(modifier=keep, index=len(o.modifiers) - 1)


ARM_BONES = ("upperarm", "lowerarm", "wrist", "finger", "metacarpal")


def weights_of(v):
    return v[DEFORM]


def arm_side(v, thr=0.5):
    w = weights_of(v)
    for side in ("L", "R"):
        s = sum(w.get(VG[n], 0) for n in VG if n.endswith("." + side) and n.startswith(ARM_BONES))
        if s > thr:
            return side
    return None


ARM_AXIS = {}
for _s in ("L", "R"):
    _a, _ = bone_rest(f"upperarm01.{_s}")
    _w, _ = bone_rest(f"wrist.{_s}")
    ARM_AXIS[_s] = (_a, _w - _a)


def arm_t(co, side):
    a, d = ARM_AXIS[side]
    return (co - a).dot(d) / d.length_squared


def arm_dist(co, side):
    a, d = ARM_AXIS[side]
    t = max(0.0, min(1.2, (co - a).dot(d) / d.length_squared))
    return (co - (a + d * t)).length


def head_weight(v):
    w = weights_of(v)
    return sum(w.get(VG[n], 0) for n in VG if n in ("head", "jaw") or n.startswith(("neck", "special", "eye", "levator",
                                                                                     "oris", "orbicularis", "temporalis",
                                                                                     "risorius", "tongue")))


def face_weight(v):
    """وزن الوجه والفك (بدون الرقبة) — عضلات الوجه لها مجموعات خاصة فيها."""
    w = weights_of(v)
    return sum(w.get(VG[n], 0) for n in VG if n in ("head", "jaw") or n.startswith(("special", "levator", "oris",
                                                                                     "orbicularis", "risorius",
                                                                                     "temporalis", "tongue")))


KD = None


ARM_WORDS = ("upperarm", "lowerarm", "wrist", "hand", "finger", "thumb", "metacarpal", "index", "middle", "ring",
             "pinky")


def torso_weights(o, z0, z1):
    """النقاط فوق z0 تاخذ أوزان أقرب نقطة بالجذع (بدون الذراعين)، وتتدرّج لين z1."""
    from mathutils.kdtree import KDTree
    idx_ok = [v.index for v in REST_BM.verts if not arm_side(v, 0.3)]
    kd = KDTree(len(idx_ok))
    for i in idx_ok:
        kd.insert(REST_BM.verts[i].co, i)
    kd.balance()
    names = {g.index: g.name for g in BODY.vertex_groups}
    for v in o.data.vertices:
        t = smoothstep(z0, z1, v.co.z)
        if t <= 0:
            continue
        tot, wsum = {}, 0.0
        for co, i, d in kd.find_n(v.co, 4):
            f = 1 / (d + 1e-4)
            wsum += f
            for gi, w in REST_BM.verts[i][DEFORM].items():
                n_ = names[gi]
                if any(a in n_.lower() for a in ARM_WORDS):
                    continue
                tot[n_] = tot.get(n_, 0) + w * f
        s_ = sum(tot.values()) or 1
        for g in o.vertex_groups:
            try:
                old = g.weight(v.index)
            except RuntimeError:
                old = 0.0
            new = lerp(old, tot.get(g.name, 0) / s_, t)
            if new > 0.002:
                g.add([v.index], new, "REPLACE")
            elif old:
                g.remove([v.index])


def transfer_weights(o, k=4, src_bm=None):
    """يعطي كل نقطة بالشبكة أوزان أقرب نقاط بالجسم (عشان تتحرك معه)."""
    from mathutils.kdtree import KDTree
    global KD
    if KD is None:
        KD = KDTree(len(REST_BM.verts))
        for v in REST_BM.verts:
            KD.insert(v.co, v.index)
        KD.balance()
    for g in BODY.vertex_groups:
        if g.name not in o.vertex_groups:
            o.vertex_groups.new(name=g.name)
    acc = {}
    for v in o.data.vertices:
        near = KD.find_n(o.matrix_world @ v.co, k)
        tot = {}
        wsum = 0
        for co, idx, d in near:
            f = 1 / (d + 1e-4)
            wsum += f
            for gi, w in REST_BM.verts[idx][DEFORM].items():
                tot[gi] = tot.get(gi, 0) + w * f
        for gi, w in tot.items():
            acc.setdefault(gi, []).append((v.index, w / wsum))
    names = {g.index: g.name for g in BODY.vertex_groups}
    for gi, lst in acc.items():
        g = o.vertex_groups[names[gi]]
        for vi, w in lst:
            if w > 0.002:
                g.add([vi], w, "REPLACE")
    if not any(m.type == "ARMATURE" for m in o.modifiers):
        o.parent = RIG
        a = o.modifiers.new("Armature", "ARMATURE")
        a.object = RIG
    order_mods(o)


PUSH_BVH = [None]  # جسم بديل لـ push_out (مثلًا بدون الأذنين للحجاب)


def push_out(co, minimum):
    """لو النقطة داخل الجسم أو قريبة منه، نطلعها برا."""
    loc, nor, _, dist = (PUSH_BVH[0] or BVH).find_nearest(co)
    if loc is None:
        return co
    off = (co - loc).dot(nor)
    if off < minimum:
        return co + nor * (minimum - off)
    return co


# ═══════════════ اللبس من نسخة الجسم ═══════════════
def body_garment(name, cname, mat, keep, push, smooth=6, thickness=0.0025, cuts=(), min_off=0.004, sub=1):
    """keep(v) يقرر وش يبقى، push(co, v) كم تنزاح النقطة لبرا. cuts = [(نقطة، اتجاه، kill(center))]."""
    me = REST_ME.copy()
    me.name = name
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    bm.normal_update()
    dl = bm.verts.layers.deform.active
    src = REST_BM.verts
    dead = [v for v in bm.verts if not keep(src[v.index])]
    for v in bm.verts:
        v.co = v.co + v.normal * push(v.co, src[v.index])
    bmesh.ops.delete(bm, geom=dead, context="VERTS")
    for co, no, kill in cuts:
        geom = list(bm.verts) + list(bm.edges) + list(bm.faces)
        bmesh.ops.bisect_plane(bm, geom=geom, plane_co=co, plane_no=no, dist=1e-6)
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if kill(f.calc_center_median())], context="FACES")
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    # جزر صغيرة بقت بعد القص (مثل الخشم داخل فتحة الوجه): نشيلها
    bm.verts.ensure_lookup_table()
    seen, comps = set(), []
    for v0 in bm.verts:
        if v0 in seen:
            continue
        comp, stack = [], [v0]
        seen.add(v0)
        while stack:
            v = stack.pop()
            comp.append(v)
            for e in v.link_edges:
                w = e.other_vert(v)
                if w not in seen:
                    seen.add(w)
                    stack.append(w)
        comps.append(comp)
    if len(comps) > 1:
        big = max(len(c) for c in comps)
        bmesh.ops.delete(bm, geom=[v for c in comps if len(c) < 0.05 * big for v in c], context="VERTS")
    # الحواف المقصوصة: نخليها خط ناعم بدل الدرج
    for _ in range(6):
        newpos = {}
        for v in bm.verts:
            if v.is_boundary:
                nb = [e.other_vert(v) for e in v.link_edges if e.is_boundary]
                if len(nb) == 2:
                    newpos[v] = v.co * 0.4 + (nb[0].co + nb[1].co) * 0.3
        for v, c in newpos.items():
            v.co = c
    # نعومة القماش: نمسح تفاصيل الجسم (عضلات، سرة...) ونطلعها برا الجسم
    for _ in range(smooth):
        bmesh.ops.smooth_vert(bm, verts=[v for v in bm.verts if not v.is_boundary], factor=0.5,
                              use_axis_x=True, use_axis_y=True, use_axis_z=True)
        for v in bm.verts:
            v.co = push_out(v.co, min_off)
    bm.to_mesh(me)
    bm.free()
    o = mesh_obj(name, me, cname, mat)
    if thickness:
        solidify(o, thickness)
    if sub:
        subsurf(o, sub)
    order_mods(o)
    return o


def above_plane(co, p, n):
    return (co - Vector(p)).dot(Vector(n)) > 0


CHEST_Z = bone_rest("spine02")[0].z
WAIST_Z = bone_rest("spine04")[0].z
NECK_Z = NECK_H.z
KNEE_Z = bone_rest("lowerleg01.L")[0].z
ANKLE_Z = bone_rest("foot.L")[0].z
print("Z", "chest", CHEST_Z, "waist", WAIST_Z, "neck", NECK_Z, "knee", KNEE_Z, "ankle", ANKLE_Z)


def neckline(co, drop=0.045, back=0.0):
    """فوق خط الرقبة؟ (قدام ينزل أكثر من ورا)."""
    z0 = NECK_Z - 0.01 - drop * smoothstep(0.02, -0.08, co.y) + back
    return co.z > z0 + 0.6 * abs(co.x) * (1 if co.y < 0 else 0.2) * 0


def top_keep(sleeve, hem, neck_drop=0.04):
    def keep(v):
        co = v.co
        if head_weight(v) > 0.3:
            return False
        side = arm_side(v)
        if side:
            return arm_t(co, side) < sleeve + 0.03
        if co.z < hem - 0.03:
            return False
        return True
    return keep


def top_cuts(sleeve, hem, neck_drop=0.04):
    cuts = []
    for s in ("L", "R"):
        a, d = ARM_AXIS[s]
        p = a + d * sleeve
        cuts.append((p, d.normalized(), lambda c, s=s: arm_t(c, s) > sleeve and arm_dist(c, s) < 0.075))
    cuts.append(((0, 0, hem), (0, 0, 1), lambda c: c.z < hem and abs(c.x) < 0.3 and c.z < CHEST_Z))
    # فتحة الرقبة: بيضاوية، وقدام تنزل شوي
    yc = NECK_H.y + 0.005
    p = Vector((0, 0, NECK_Z - 0.03))

    def neck_kill(c):
        rx, ry = 0.068, 0.062
        inside = (c.x / rx) ** 2 + ((c.y - yc) / ry) ** 2 < 1
        z0 = NECK_Z - 0.035 - neck_drop * smoothstep(yc, yc - 0.06, c.y)
        return inside and c.z > z0
    cuts.append((p, Vector((0, 0, 1)), neck_kill))
    return cuts


def loose(extra=0.012, base=0.006):
    """القماش يتدلّى من الصدر لتحت (ما يلزق على البطن)."""
    def push(co, v):
        d = base
        if arm_side(v):
            return d + 0.002
        d += extra * smoothstep(CHEST_Z - 0.02, WAIST_Z - 0.1, co.z)
        return d
    return push


def outfit_tee(sleeve=0.38, name="tee", mat=None, extra=0.012, base=0.006, hem=None, collar=False):
    hem = hem if hem is not None else HIP_Z - 0.06
    o = body_garment(name, "outfit", mat or M["cotton"], top_keep(sleeve, hem), loose(extra, base),
                     cuts=top_cuts(sleeve, hem))
    if collar and name in ("tee", "teeLong"):
        col = ring(name + "_collar", "outfit", mat or M["cotton"], (0, NECK_H.y + 0.008, NECK_Z - 0.04),
                   (0.066, 0.062), 0.0045, tilt=0.035)
        for v in col.data.vertices:
            v.co = push_out(v.co, 0.006)
        transfer_weights(col)
        return o, col
    return o


def ring(name, cname, mat, center, radii, tube_r, segs=64, tilt=0.0, back_extra=0.0, open_front=0.0):
    """حلقة (ياقة، عقال، قبعة الهودي المطوية...)."""
    bm = bmesh.new()
    n_t = 12
    rings = []
    for k in range(segs):
        a = 2 * math.pi * k / segs
        back = (1 - math.cos(a)) / 2  # 0 قدام، 1 ورا
        r_t = tube_r + back_extra * back ** 2
        if open_front and back < open_front:
            r_t *= smoothstep(0, open_front, back)
        cx = center[0] + radii[0] * math.sin(a)
        cy = center[1] - radii[1] * math.cos(a)
        cz = center[2] + tilt * (back - 0.5)
        out = Vector((math.sin(a), -math.cos(a), 0))
        loop = []
        for j in range(n_t):
            b = 2 * math.pi * j / n_t
            p = Vector((cx, cy, cz)) + out * (r_t * math.cos(b) + r_t) * 0.9 + Vector((0, 0, r_t * math.sin(b) * 1.1))
            loop.append(bm.verts.new(p))
        rings.append(loop)
    for k in range(segs):
        a, b = rings[k], rings[(k + 1) % segs]
        for j in range(n_t):
            j2 = (j + 1) % n_t
            bm.faces.new((a[j], b[j], b[j2], a[j2]))
    return obj_from_bm(bm, name, mat, cname)


def outfit_hoodie():
    o = outfit_tee(0.96, "hoodie", M["fleece"], extra=0.02, base=0.011, hem=HIP_Z - 0.09)
    hood = ring("hood", "outfit", M["fleece"], (0, NECK_H.y + 0.02, NECK_Z - 0.05), (0.072, 0.07), 0.01,
                back_extra=0.045, tilt=0.06, open_front=0.3)
    for v in hood.data.vertices:
        v.co = push_out(v.co, 0.014)
    transfer_weights(hood)
    subsurf(hood, 1)
    # الحبال
    parts = [hood]
    for s in (1, -1):
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=8, radius1=0.0028, radius2=0.0028, depth=0.16)
        for v in bm.verts:
            v.co = Vector((s * 0.035, NECK_H.y - 0.105, NECK_Z - 0.1)) + Vector((v.co.x, v.co.y, v.co.z))
        c = obj_from_bm(bm, f"cord{s}", M["cord"], "outfitFixed")
        transfer_weights(c)
        parts.append(c)
    return [o, *parts]


def outfit_sweater():
    o = outfit_tee(0.97, "sweater", M["knit"], extra=0.016, base=0.009, hem=HIP_Z - 0.07)
    col = ring("sw_collar", "outfit", M["knit"], (0, NECK_H.y + 0.012, NECK_Z - 0.02), (0.062, 0.06), 0.006, tilt=0.03)
    transfer_weights(col)
    return [o, col]


def outfit_jacket():
    inner = outfit_tee(0.3, "jk_inner", M["white"], extra=0.006, base=0.005)
    link(inner, "outfitFixed")
    o = outfit_tee(0.97, "jacket", M["jacket"], extra=0.02, base=0.014, hem=HIP_Z - 0.1)
    # نفتحه من قدام
    me = o.data
    bm = bmesh.new()
    bm.from_mesh(me)
    geom = list(bm.verts) + list(bm.edges) + list(bm.faces)
    for x in (0.045, -0.045):
        bmesh.ops.bisect_plane(bm, geom=list(bm.verts) + list(bm.edges) + list(bm.faces), plane_co=(x, 0, 0),
                               plane_no=(1, 0, 0), dist=1e-6)

    def opening(c):
        w = 0.045 - 0.03 * smoothstep(NECK_Z, CHEST_Z - 0.05, c.z)
        return abs(c.x) < w and c.y < -0.02
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if opening(f.calc_center_median())], context="FACES")
    bm.to_mesh(me)
    bm.free()
    col = ring("jk_collar", "outfit", M["jacket"], (0, NECK_H.y + 0.015, NECK_Z - 0.03), (0.07, 0.068), 0.01,
               tilt=0.04, open_front=0.25)
    transfer_weights(col)
    return [o, col, inner]


def skirt(name, cname, mat, top_z, bottom_z, flare=0.05, open_front=False, extra=0.02, torso=False):
    """الجزء التحتي من الثوب/العباية: قماش ينزل مستقيم من الخصر (مقاس على الجسم نفسه)."""
    rows = 26
    zs = [lerp(top_z, bottom_z, i / rows) for i in range(rows + 1)]
    ext = []
    for z in zs:
        vs = [v.co for v in REST_BM.verts if abs(v.co.z - z) < 0.02 and abs(v.co.x) < 0.3 and not arm_side(v, 0.3)]
        if vs:
            ext.append([max(abs(c.x) for c in vs), min(c.y for c in vs), max(c.y for c in vs)])
        else:
            ext.append(ext[-1][:] if ext else [0.15, -0.1, 0.12])
    # القماش ما يدخل مع انحناءات الجسم: تحت الورك ما يضيق (ينزل مستقيم)
    for i in range(1, len(ext)):
        ext[i][0] = max(ext[i][0], ext[i - 1][0])
        ext[i][1] = min(ext[i][1], ext[i - 1][1])
        ext[i][2] = max(ext[i][2], ext[i - 1][2])
    bm = bmesh.new()
    segs = 72
    rings = []
    for i, z in enumerate(zs):
        t = i / rows
        xm, yf, yb = ext[i]
        # من فوق يلتصق بالقماش اللي فوقه (بدون درجة عند الخصر)، ويوسع تدريجيًا
        e = lerp(0.008, extra, smoothstep(0.0, 0.3, t))
        rx = xm + e + flare * t
        cy = (yf + yb) / 2
        ry = (yb - yf) / 2 + e + flare * t * 0.7
        loop = []
        for k in range(segs):
            a = 2 * math.pi * k / segs
            if open_front and k == 0:
                a += 0.01
            p = Vector((rx * math.sin(a), cy - ry * math.cos(a), z))
            p.z += 0.004 * t * math.sin(a * 7)  # طيّات خفيفة تحت
            loop.append(bm.verts.new(push_out(p, e * 0.6)))
        rings.append(loop)
    for a_, b_ in zip(rings, rings[1:]):
        for k in range(segs):
            k2 = (k + 1) % segs
            if open_front and k == segs - 1:
                continue
            bm.faces.new((a_[k], a_[k2], b_[k2], b_[k]))
    o = obj_from_bm(bm, name, mat, cname)
    # كل جهة تتبع رجلها
    for g in BODY.vertex_groups:
        o.vertex_groups.new(name=g.name)
    for v in o.data.vertices:
        z = v.co.z
        side = "L" if v.co.x > 0 else "R"
        side_w = smoothstep(0.0, 0.06, abs(v.co.x))
        knee_t = smoothstep(KNEE_Z + 0.08, KNEE_Z - 0.08, z)
        hip = 1 - smoothstep(min(top_z, WAIST_Z + 0.015) - 0.02, min(top_z, WAIST_Z + 0.015) - 0.2, z)
        ws = {"root": hip + (1 - hip) * (1 - side_w) * 0.5,
              f"upperleg02.{side}": (1 - hip) * (1 - knee_t) * (0.5 + 0.5 * side_w),
              f"lowerleg01.{side}": (1 - hip) * knee_t * (0.5 + 0.5 * side_w)}
        other = "R" if side == "L" else "L"
        ws[f"upperleg02.{other}"] = (1 - hip) * (1 - knee_t) * (1 - side_w) * 0.5
        ws[f"lowerleg01.{other}"] = (1 - hip) * knee_t * (1 - side_w) * 0.5
        for gname, w in ws.items():
            if w > 0.001:
                o.vertex_groups[gname].add([v.index], w, "REPLACE")
    if torso:
        # الجزء اللي فوق الخصر يمشي مع الظهر والصدر (مو مع الورك)
        torso_weights(o, WAIST_Z - 0.03, WAIST_Z + 0.05)  # noqa
    o.parent = RIG
    a = o.modifiers.new("Armature", "ARMATURE")
    a.object = RIG
    solidify(o, 0.003)
    subsurf(o, 1)
    order_mods(o)
    return o


def outfit_thobe():
    # الثوب واسع ومستقيم من الصدر لتحت (ما يبيّن الجسم)، مو ضيق فوق ومنفوخ تحت
    top = outfit_tee(0.98, "thobe", M["cotton"], extra=0.024, base=0.01, hem=HIP_Z - 0.12)
    sk = skirt("thobe_skirt", "outfit", M["cotton"], SH_L.z - 0.065, ANKLE_Z - 0.02, flare=0.03, extra=0.03,
               torso=True)
    col = ring("thobe_collar", "outfit", M["cotton"], (0, NECK_H.y + 0.01, NECK_Z - 0.02), (0.06, 0.058), 0.005, tilt=0.03)
    transfer_weights(col)
    # زرار وشق الياقة
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    for v in bm.verts:
        v.co = Vector((v.co.x * 0.006, v.co.y * 0.003, v.co.z * 0.11)) + Vector((0, NECK_H.y - 0.098, NECK_Z - 0.09))
    pl = obj_from_bm(bm, "placket", M["cotton"], "outfit")
    transfer_weights(pl)
    return [top, sk, col, pl]


def outfit_abaya():
    top = outfit_tee(0.99, "abaya", M["drape"], extra=0.02, base=0.012, hem=HIP_Z - 0.12)
    sk = skirt("abaya_skirt", "outfit", M["drape"], WAIST_Z + 0.015, 0.025, flare=0.09, extra=0.034)
    return [top, sk]


def outfit_teelong():
    return [outfit_tee(0.97, "teeLong", M["cotton"], extra=0.014, base=0.007)]


def build_legs():
    pants = body_garment(
        "pants", "legs", M["denim"],
        keep=lambda v: v.co.z < WAIST_Z - 0.02 and v.co.z > ANKLE_Z + 0.02 and not arm_side(v, 0.2),
        push=lambda co, v: 0.007 + 0.004 * smoothstep(KNEE_Z, ANKLE_Z, co.z),
        cuts=[((0, 0, ANKLE_Z + 0.03), (0, 0, 1), lambda c: c.z < ANKLE_Z + 0.03)], smooth=4)
    shoes = body_garment(
        "shoes", "legs", M["shoe"],
        keep=lambda v: v.co.z < ANKLE_Z + 0.06 and not arm_side(v, 0.2),
        push=lambda co, v: 0.01 + 0.004 * (1 - smoothstep(0, 0.03, co.z)), smooth=10, thickness=0, min_off=0.008)
    me = shoes.data
    for v in me.vertices:
        if v.co.z < 0.012:
            v.co.z = 0.0
    return [pants, shoes]


# ═══════════════ الشعر (Curves) ═══════════════
_scalp_me = rest_mesh("helper-hair")
SCALP_BM = bmesh.new()
SCALP_BM.from_mesh(_scalp_me)
SCALP_BM.faces.ensure_lookup_table()


def sample_scalp(n, keep):
    """نقاط عشوائية على فروة الراس (موزعة بالمساحة) + اتجاه السطح."""
    faces = list(SCALP_BM.faces)
    areas = [f.calc_area() for f in faces]
    tot = sum(areas)
    out = []
    tries = 0
    while len(out) < n and tries < n * 20:
        tries += 1
        r = random.random() * tot
        acc = 0
        for f, a in zip(faces, areas):
            acc += a
            if acc >= r:
                break
        vs = [v.co for v in f.verts]
        u, w = random.random(), random.random()
        if u + w > 1:
            u, w = 1 - u, 1 - w
        p = vs[0] + (vs[1] - vs[0]) * u + (vs[-1] - vs[0]) * w
        loc, nor, _, _ = BVH.find_nearest(p)
        if loc is None or not keep(loc):
            continue
        out.append((loc, nor))
    return out


def rel(co):
    return co - HEAD_C


def hairline_ok(co, front=0.0, side=0.0, back=0.0):
    """هل النقطة داخل منطقة الشعر؟ (front/side/back يرفعون خط الشعر)."""
    r = rel(co)
    if r.y < -0.04 and r.z < 0.038 + front - 1.8 * r.x * r.x:
        return False
    if r.z < -0.035 + side and r.y < 0.02:
        return False
    if abs(r.x) > 0.058 and r.z < -0.005 + side and -0.045 < r.y < 0.035:
        return False  # حول الإذن
    if r.y >= 0.02 and r.z < -0.09 + back:
        return False
    return True


class Groom:
    """يمشط الشعرة خطوة خطوة: اتجاه من دالة + جاذبية + ما تدخل في الجسم."""

    def __init__(self, bvh, head_m):
        self.bvh = bvh
        self.hm = head_m  # راحة → وضعية الراس
        self.rot = head_m.to_3x3()

    def strand(self, root, nor, length, steps, dir_fn, lift, layer_fn, hug=None):
        """hug(t): أقصى بعد عن الجسم (الشعر القصير يلزق بالراس بدل ما يطلع بالهوا)."""
        pts = [root - nor * 0.002]
        p = root + nor * 0.001
        n_cur = nor
        d = dir_fn(p, 0.0, nor)
        seg = length / steps
        for i in range(1, steps + 1):
            t = i / steps
            d = (d * 0.65 + dir_fn(p, t, n_cur) * 0.35).normalized()
            p = p + d * seg
            loc, n2, _, _ = self.bvh.find_nearest(p)
            if loc is not None:
                n_cur = n2
                off = (p - loc).dot(n2)
                lay = layer_fn(t) + lift
                if off < lay:
                    p = p + n2 * (lay - off)
                elif hug is not None and off > lay + hug(t):
                    p = p - n2 * (off - lay - hug(t))
            pts.append(p.copy())
        return pts


def tangent(v, nor):
    return (v - nor * v.dot(nor)).normalized() if (v - nor * v.dot(nor)).length > 1e-6 else v.normalized()


def curl_strand(s, curl, curl_r, ramp=(0.0, 0.15)):
    """لفّة حلزونية على الشعرة الدليلة (وأبناؤها يلفّون معها = خصلة كيرلي مرتبة)."""
    ph = random.random() * 6.28
    k = random.uniform(0.85, 1.15)
    # نقاط كفاية لكل لفّة (~10)
    n = max(len(s), int(curl * k / (2 * math.pi) * 10) + 3)
    if n > len(s):
        src = s
        s = []
        for j in range(n):
            u = j / (n - 1) * (len(src) - 1)
            i0 = min(int(u), len(src) - 2)
            s.append(src[i0].lerp(src[i0 + 1], u - i0))
    ns = []
    a = None
    for i, p in enumerate(s):
        t = i / (len(s) - 1)
        d = (s[min(i + 1, len(s) - 1)] - s[max(i - 1, 0)]).normalized()
        # إطار ينتقل مع الشعرة (بدون قفزات لما تلف)
        a = d.orthogonal() if a is None else a - d * a.dot(d)
        if a.length < 1e-6:
            a = d.orthogonal()
        a.normalize()
        b = d.cross(a)
        ang = ph + t * curl * k
        ns.append(p + (a * math.cos(ang) + b * math.sin(ang)) * curl_r * smoothstep(ramp[0], ramp[1], t))
    return ns


def make_curves(name, strands, radius_root, radius_tip, mat, cname, children=0, spread=0.003, clump=0.6, frizz=0.0,
                curl=0.0, curl_r=0.0, curl_ramp=(0.0, 0.15)):
    """يبني كائن Curves من الشعرات الدليلة (+ شعرات أبناء حواليها)."""
    if curl:
        strands = [curl_strand(s, curl, curl_r, curl_ramp) for s in strands]
        frizz = 0.0
    allp = []
    for s in strands:
        allp.append(s)
        for c in range(children):
            off = Vector((random.gauss(0, spread), random.gauss(0, spread), random.gauss(0, spread)))
            ph = random.random() * 6.28
            ns = []
            for i, p in enumerate(s):
                t = i / (len(s) - 1)
                q = p + off * (1 - clump * t)
                if frizz:
                    q = q + Vector((random.gauss(0, frizz), random.gauss(0, frizz), random.gauss(0, frizz))) * t
                ns.append(q)
            allp.append(ns)
    cv = bpy.data.hair_curves.new(name)
    cv.add_curves([len(s) for s in allp])
    flat = [c for s in allp for p in s for c in p]
    cv.position_data.foreach_set("vector", flat)
    rad = []
    for s in allp:
        n = len(s)
        for i in range(n):
            rad.append(lerp(radius_root, radius_tip, (i / (n - 1)) ** 1.5))
    if "radius" not in cv.attributes:
        cv.attributes.new("radius", "FLOAT", "POINT")
    cv.attributes["radius"].data.foreach_set("value", rad)
    cv.materials.append(mat)
    o = bpy.data.objects.new(name, cv)
    scene.collection.objects.link(o)
    link(o, cname)
    return o


SCALP = {}


def roots(key, n, keep):
    if key not in SCALP:
        SCALP[key] = sample_scalp(n, keep)
    return SCALP[key]


def head_matrix():
    pb = RIG.pose.bones["head"]
    # الإحداثيات "الراحة" محسوبة والهيكل بدون دوران، فما نضرب بمعكوسه
    return RIG.matrix_world @ pb.matrix @ pb.bone.matrix_local.inverted()


def posed_bvh():
    dg = bpy.context.evaluated_depsgraph_get()
    ev = BODY.evaluated_get(dg)
    me = ev.to_mesh()
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.transform(BODY.matrix_world)
    ev.to_mesh_clear()
    return BVHTree.FromBMesh(bm)


DOWN = Vector((0, 0, -1))


def hair_short(G, curly=False):
    """قصة قصيرة مرتبة: فوق مسرّح لورا وفيه رفعة خفيفة قدام، والجوانب قصيرة (fade)."""
    rr = roots("short", 6500, lambda c: hairline_ok(c, front=0.0, side=0.0, back=0.045))
    rot = G.rot
    strands = []
    for root, nor in rr:
        r = rel(root)
        # خط الشعر من قدام: يخف بهدوء (مو مقصوص)
        edge = r.z - (0.038 - 1.8 * r.x * r.x) if r.y < -0.04 else 1.0
        soft = smoothstep(0.0, 0.012, edge)
        top = smoothstep(0.0, 0.055, r.z)
        front = smoothstep(-0.02, -0.07, r.y) * top
        side_k = (1 - top)
        L = lerp(0.013, 0.045, top) * random.uniform(0.9, 1.05) * (0.6 + 0.4 * soft)
        if curly:
            L = lerp(0.018, 0.04, top) * random.uniform(0.85, 1.1)
        if r.y > 0.03 and r.z < 0.02:
            L *= 0.7
        rp = G.hm @ root
        np_ = (rot @ nor).normalized()
        sx = 1 if r.x > -0.035 else -1  # فرق جانبي على اليسار
        if top > 0.4:
            # تسريحة جانبية بدون فرق: كله يمشي لورا ومايل شوي لجهة وحدة (ما يطلع فراغ بالنص)
            want_r = Vector((0.3 + 0.25 * front, 0.9, 0.0))
        else:
            want_r = Vector((0.1 * sx, 0.4, -1))
        want = (rot @ want_r).normalized()
        lift = 0.22 * front * (0.6 if curly else 1)

        def dfn(p, t, n, want=want, np_=np_, lift=lift):
            return (tangent(want, n) + np_ * lift * (1 - t) ** 2).normalized()
        strands.append(G.strand(rp, np_, L, 10, dfn, 0.0,
                                lambda t, top=top, front=front: 0.001 + (0.0025 + 0.005 * front) * top * math.sin(math.pi * min(t, 0.8) / 1.6),
                                hug=lambda t, front=front: 0.0012 + 0.003 * front * (1 - t)))
    if os.environ.get("HDEBUG"):
        low = [s_ for s_ in strands if min(p.z for p in s_) < EYE_Z - 0.06]
        print("LOW", len(low), len(strands))
        for s_ in low[:5]:
            print("  root", tuple(round(c, 3) for c in rel(s_[0])), "end", tuple(round(c, 3) for c in rel(s_[-1])),
                  "len", round(sum((s_[i + 1] - s_[i]).length for i in range(len(s_) - 1)), 3))
    if curly:
        return [make_curves("hair_curly", strands, 0.0005, 0.00028, M["hair"], "hairF_curly", children=8,
                            spread=0.0016, clump=0.15, curl=26, curl_r=0.0034)]
    return [make_curves("hair_short", strands, 0.00045, 0.00018, M["hair"], "hairF_short", children=8, spread=0.0016,
                        clump=0.35, frizz=0.00005)]


def hair_long(G, curly=False, length=None, cname="hairF_long"):
    """شعر طويل بفرق بالنص، ينزل ورا الكتوف (length يقصّره: للولد لين الكتف، وللبنت قصة bob)."""
    # الكيرلي: خصل أقل وأتخن (كل خصلة لفّة واضحة) بدل شعرات كثيرة كل وحدة تلف لحالها
    rr = roots("long", 3200 if not curly else 1100, lambda c: hairline_ok(c, front=0.012))
    rot = G.rot
    strands = []
    for root, nor in rr:
        r = rel(root)
        sx = 1 if r.x >= 0 else -1
        L = random.uniform(0.38, 0.46) if not curly else random.uniform(0.3, 0.36)
        if length:
            L = length * random.uniform(0.93, 1.05)
        rp = G.hm @ root
        np_ = (rot @ nor).normalized()
        away = rot @ Vector((sx * 0.9, 0.25 + 0.3 * smoothstep(-0.05, 0.05, r.y), -0.35))
        behind = rot @ Vector((0, 1, 0))

        def dfn(p, t, n, away=away, behind=behind):
            g = smoothstep(0.0, 0.35, t)
            v = away.normalized() * (1 - g) + DOWN * (0.3 + 1.2 * g) + behind * 0.35 * g
            return v.normalized()
        if length:
            # قصير: يلزق بالراس وينزل مرتب (بدون نفخة على الجوانب)
            away = rot @ Vector((sx * 0.55, 0.3 + 0.3 * smoothstep(-0.05, 0.05, r.y), -0.6))
            strands.append(G.strand(rp, np_, L, 16, dfn, 0.0, lambda t: 0.003 + 0.005 * smoothstep(0, 0.4, t),
                                    hug=lambda t: 0.002 + 0.025 * smoothstep(0.45, 0.95, t)))
            continue
        strands.append(G.strand(rp, np_, L, 22, dfn, 0.0, lambda t: 0.004 + 0.012 * smoothstep(0, 0.3, t),
                                hug=lambda t: 0.003 + 0.5 * smoothstep(0.15, 0.4, t)))
    if curly:
        return [make_curves("hair_lcurly", strands, 0.00055, 0.0003, M["hair"], "hairF_curly", children=26,
                            spread=0.0032, clump=0.35, curl=34, curl_r=0.014, curl_ramp=(0.08, 0.4))]
    return [make_curves("hair_long", strands, 0.00045, 0.0002, M["hair"], cname, children=9,
                        spread=0.0025 if length else 0.004, clump=0.55 if length else 0.4,
                        frizz=0.00025 if length else 0.0008)]


def hair_bun(G):
    """ذيل حصان مرفوع (كعكة): يتجمع ورا الراس ويلتف."""
    # الكيرلي: خصل أقل وأتخن (كل خصلة لفّة واضحة) بدل شعرات كثيرة كل وحدة تلف لحالها
    rr = roots("long", 3200, lambda c: hairline_ok(c, front=0.012))
    rot = G.rot
    gather_rest = HEAD_C + Vector((0, 0.085, 0.045))
    gp = G.hm @ gather_rest
    axis = (rot @ Vector((0, 0.8, 0.6))).normalized()
    a1 = axis.orthogonal().normalized()
    a2 = axis.cross(a1)
    strands = []
    for root, nor in rr:
        rp = G.hm @ root
        np_ = (rot @ nor).normalized()
        to_g = gp - rp
        L = to_g.length * 1.15

        def dfn(p, t, n, gp=gp):
            return (gp - p).normalized()
        s = G.strand(rp, np_, L, 10, dfn, 0.0, lambda t: 0.003 + 0.004 * t, hug=lambda t: 0.002 + 0.03 * t ** 3)
        th0 = random.random() * 6.28
        R = random.uniform(0.025, 0.04)
        for k in range(1, 12):
            th = th0 + k * 0.55
            rr_ = R * (1 - k / 16)
            s.append(gp + axis * (0.022 * math.sin(k / 11 * math.pi)) + (a1 * math.cos(th) + a2 * math.sin(th)) * rr_)
        strands.append(s)
    return [make_curves("hair_bun", strands, 0.00045, 0.00025, M["hair"], "hairF_bun", children=7, spread=0.0035,
                        clump=0.5, frizz=0.0005)]


def hair_under_cap(G):
    rr = roots("capside", 1500, lambda c: hairline_ok(c, back=0.02) and rel(c).z < 0.01)
    rot = G.rot
    strands = []
    for root, nor in rr:
        rp = G.hm @ root
        np_ = (rot @ nor).normalized()
        want = (rot @ Vector((0, 0.4, -1))).normalized()
        strands.append(G.strand(rp, np_, random.uniform(0.01, 0.018), 4, lambda p, t, n, w=want: tangent(w, n), 0.0,
                                lambda t: 0.0025, hug=lambda t: 0.0015))
    return [make_curves("hair_cap", strands, 0.0005, 0.0002, M["hair"], "hairF_cap", children=6, spread=0.003)]


def brows(G):
    strands = []
    rot = G.rot
    for s in (1, -1):
        for _ in range(260):
            u = random.random()
            x = s * lerp(0.011, 0.058 if MALE else 0.055, u)
            # حاجب طبيعي: شبه مستقيم، أعلى نقطة عند الثلثين، والذيل ينزل شوي (مو مايل لفوق)
            A = 0.0028 if MALE else 0.0045
            arch = A * math.sin(math.pi * 0.5 * min(1.0, u / 0.68)) - (0.006 if MALE else 0.007) * max(0.0, u - 0.68) / 0.32 * max(0.0, u - 0.68) / 0.32
            h = (0.0058 if MALE else 0.0042) * (1 - 0.5 * u) + 0.0014
            z = EYE_Z + (0.0215 if MALE else 0.0235) + arch + random.uniform(-h / 2, h / 2)
            hit, nor, _, _ = BVH.ray_cast(Vector((x, -0.4, z)), Vector((0, 1, 0)))
            if hit is None:
                continue
            outward = Vector((s, 0, 0.15 if u > 0.18 else 0.6)).normalized()
            rp = G.hm @ hit
            np_ = (rot @ nor).normalized()
            d = tangent(rot @ outward, np_)
            L = random.uniform(0.005, 0.0075)
            pts = [rp - np_ * 0.0005, rp + np_ * 0.0006 + d * L * 0.5, rp + np_ * 0.0009 + d * L]
            strands.append(pts)
    return [make_curves("brows", strands, 0.00017 if MALE else 0.00014, 0.00008, M["brow"], "brows", children=2,
                        spread=0.0005, clump=0.6)]


def beard_shape(x, z):
    """كم النقطة داخل اللحية (موجب = داخل، بالمتر)، بخطوط مرتبة مثل الحلاق."""
    ax = abs(x)
    mz = z - MOUTH.z
    # خط الخد: مستقيم من السوالف لزاوية الفم
    x0, z0, x1, z1 = 0.068, 0.05, 0.032, 0.012
    t = (ax - x1) / (x0 - x1)
    cheek = (z1 + (z0 - z1) * t) - mz if ax >= x1 else 1.0
    lips = ((x / 0.027) ** 2 + ((mz + 0.001) / 0.0115) ** 2)  # <1 داخل الشفايف
    if lips < 1.25:
        return -0.002
    mustache = min(0.032 - ax, mz - 0.006, 0.0165 - mz)
    if mustache > 0:
        return min(mustache, 0.003) + 0.0015
    if ax < 0.032 and mz > 0.006:
        return -0.002  # تحت الخشم بدون شارب
    return min(cheek, 0.07 - ax + 0.004)


def beard(G):
    """لحية قصيرة مرتبة: كثافة تخف بهدوء عند الحواف + خط خد وخط رقبة واضحين."""
    strands = []
    rot = G.rot
    n = 0
    tries = 0
    while n < 15000 and tries < 120000:
        tries += 1
        x = random.uniform(-0.075, 0.075)
        z = random.uniform(EYE_Z - 0.15, EYE_Z - 0.02)
        d = beard_shape(x, z)
        if d <= 0 or random.random() > smoothstep(0.0, 0.0025, d):
            continue
        hit, nor, fi, _ = BVH.ray_cast(Vector((x, -0.4, z)), Vector((0, 1, 0)))
        if hit is None or nor.y > -0.1:
            continue
        # بس على الوجه والفك (مو الرقبة)، ويخف عند خط الرقبة
        f = REST_BM.faces[fi]
        jw = sum(face_weight(v) for v in f.verts) / len(f.verts)
        if random.random() > smoothstep(0.45, 0.62, jw):
            continue
        d = min(d, (jw - 0.35) * 0.03)
        rp = G.hm @ hit
        np_ = (rot @ nor).normalized()
        d_dir = tangent(rot @ Vector((0, -0.15, -1)), np_)
        L = random.uniform(0.0022, 0.0034) * (0.55 + 0.45 * smoothstep(0, 0.008, d))
        pts = [rp - np_ * 0.0004]
        for k in (0.5, 1.0):
            q = rp + d_dir * L * k
            loc, n2, _, _ = G.bvh.find_nearest(q)
            pts.append(loc + n2 * (0.0005 + 0.0004 * k) if loc is not None else q)
        strands.append(pts)
        n += 1
    return [make_curves("beard", strands, 0.00015, 0.00006, M["beard"], "beard", children=2, spread=0.0005, clump=0.3)]


# ═══════════════ أغطية الراس ═══════════════
def head_cover(name, cname, mat, keep_face, push_top, push_side, extra_keep=None, smooth=14, min_off=0.006):
    def keep(v):
        co = v.co
        hw = head_weight(v)
        if hw < 0.3 and not (extra_keep and extra_keep(v)):
            return False
        return not keep_face(co)

    def push(co, v):
        r = rel(co)
        return lerp(push_side, push_top, smoothstep(-0.04, 0.08, r.z))
    o = body_garment(name, cname, mat, keep, push, smooth=smooth, thickness=0.002, min_off=min_off)
    return o


def face_hole(rx, rz_top, rz_bot, back=-0.035):
    def inside(co):
        r = rel(co)
        if r.y > back:
            return False
        zc = (rz_top + rz_bot) / 2
        hz = (rz_top - rz_bot) / 2
        return (r.x / rx) ** 2 + ((r.z - zc) / hz) ** 2 < 1
    return inside


def drape(name, cname, mat, z_top, r_top, hem_fn, r_bot, center_y, off=0.02, segs=96, rows=22, angle=None,
          ripple=0.0):
    """قماش ينزل حوالين الرقبة والكتوف (سطح دوران يتشكل على الجسم)."""
    bm = bmesh.new()
    full = angle is None
    a0, a1 = angle or (0, 2 * math.pi)
    n = segs if full else segs + 1
    grid = []
    for i in range(rows + 1):
        t = i / rows
        row = []
        for k in range(n):
            a = a0 + (a1 - a0) * k / segs
            zb = hem_fn(a)
            z = lerp(z_top, zb, t)
            r = lerp(r_top, r_bot, smoothstep(0.15, 1.0, t)) + ripple * t * math.sin(a * 11)
            p = Vector((r * math.sin(a), center_y - r * math.cos(a), z))
            row.append(bm.verts.new(push_out(p, off)))
        grid.append(row)
    for i in range(rows):
        for k in range(segs):
            k2 = (k + 1) % n
            bm.faces.new((grid[i][k], grid[i][k2], grid[i + 1][k2], grid[i + 1][k]))
    for _ in range(8):
        bmesh.ops.smooth_vert(bm, verts=[v for v in bm.verts if not v.is_boundary], factor=0.5,
                              use_axis_x=True, use_axis_y=True, use_axis_z=True)
        for v in bm.verts:
            v.co = push_out(v.co, off)
    o = obj_from_bm(bm, name, mat, cname)
    transfer_weights(o)
    solidify(o, 0.002)
    subsurf(o, 1)
    order_mods(o)
    return o


def cover_hijab():
    """حجاب (شيلة) ملفوف: يحاوط الوجه بشكل بيضاوي مرتب (من خط الشعر لتحت الذقن)،
    ويغطي الراس والرقبة وينزل على الكتوف والصدر بطرف ناعم."""
    def in_face(v):
        co = v.co
        r = rel(co)
        # الوجه بس (الجلد اللي يطالع قدام)، مو الحلق اللي تحت الذقن
        if r.y > -0.02:
            return False
        # الحلق اللي تحت الذقن يطالع تحت؛ العيون والشفايف والخشم قدام وعميقة
        if r.y > -0.06 and (v.normal.y > -0.3 or v.normal.z < -0.5):
            return False
        zc, hz = (0.024 + -0.128) / 2, (0.024 + 0.128) / 2
        rx = 0.061 - 0.012 * max(0.0, (r.z - zc) / hz) ** 2  # أضيق شوي فوق
        return (r.x / rx) ** 2 + ((r.z - zc) / hz) ** 2 < 1

    def hem(co):
        a = math.atan2(co.x, -(co.y - NECK_H.y))
        front = (1 + math.cos(a)) / 2
        # طرف مدوّر (U): أعمق بالنص وقدام، ويرتفع ناعم للكتوف
        w = max(0.0, 1 - (co.x / 0.16) ** 2) ** 0.7
        return NECK_Z - 0.035 - (0.02 + 0.08 * front ** 2) * w

    def keep(v):
        co = v.co
        if arm_side(v, 0.4):
            return False
        if in_face(v):
            return False
        if co.z < hem(co):
            return False
        return abs(co.x) < 0.16

    def push(co, v):
        r = rel(co)
        head = smoothstep(-0.13, -0.06, r.z)
        back = smoothstep(0.0, 0.08, r.y) * smoothstep(-0.06, 0.02, r.z)
        sh = smoothstep(0.06, 0.12, abs(co.x))  # على الكتوف القماش ينزل ويلزق
        return lerp(lerp(0.03, 0.011, head), 0.007, sh) + 0.012 * back * (1 - sh)  # الرقبة واسعة (القماش ما يلزق)، الراس مرتب
    # الأذنين تنغطى: نسطّحها على الراس في جسم push_out
    flat = REST_BM.copy()
    for v in flat.verts:
        r = rel(v.co)
        if abs(r.x) > 0.058 and -0.07 < r.z < 0.035 and -0.05 < r.y < 0.04:
            v.co.x = math.copysign(0.058, r.x) + HEAD_C.x
    PUSH_BVH[0] = BVHTree.FromBMesh(flat)
    try:
        o = body_garment("hijab", "cover_hijab", M["hijab"], keep, push, smooth=30, thickness=0.0022, min_off=0.009)
    finally:
        PUSH_BVH[0] = None
        flat.free()
    return [o]


def cover_ghutra(kind="ghutra"):
    """غترة (بيضا) أو شماغ (أحمر وأبيض): فوق الراس بطيّة قدام، والطرفين ينزلون على الكتوف."""
    mat = M["white"] if kind == "ghutra" else M["shemagh"]
    cn, cf = f"cover_{kind}", f"coverFixed_{kind}"
    hole = face_hole(0.07, 0.035, -0.2, back=-0.02)

    def keep(v):
        return head_weight(v) >= 0.3 and not hole(v.co)

    def push(co, v):
        r = rel(co)
        base = lerp(0.012, 0.016, smoothstep(-0.04, 0.08, r.z))
        # الطيّة (الخشم) فوق الجبهة
        crease = 0.009 * math.exp(-(r.x / 0.022) ** 2) * smoothstep(-0.03, -0.08, r.y) * smoothstep(0.0, 0.05, r.z)
        return base + crease
    shell = body_garment(f"{kind}_top", cn, mat, keep, push, smooth=10, thickness=0.002, min_off=0.006)
    # الطرفين: يتدلّى من الراس للكتوف ومفتوح قدام
    top_r = 0.1
    prof = []
    for i in range(14):
        t = i / 13
        z = lerp(0.0, -(HEAD_C.z - (SH_L.z - 0.03)), t)
        r = lerp(top_r, 0.19, smoothstep(0.2, 1.0, t)) + 0.01 * math.sin(t * 3)
        prof.append((r, z))
    bm = lathe_bm(prof, segs=72, center=(0, HEAD_C.y + 0.01, HEAD_C.z + 0.01), squash=(1.0, 0.95),
                  angle=(math.radians(36), math.radians(324)))
    z_top = HEAD_C.z + 0.01
    for v in bm.verts:
        a = math.atan2(v.co.x, -(v.co.y - HEAD_C.y))
        front = (1 + math.cos(a)) / 2
        t = smoothstep(0.0, 0.25, z_top - v.co.z)
        # الطرفين قدام أطول (ينزلون على الصدر)، وطيّات تكبر كل ما نزل
        v.co.z = z_top + (v.co.z - z_top) * (1 + 0.45 * front ** 2)
        d = Vector((v.co.x, v.co.y - HEAD_C.y, 0))
        if d.length > 1e-6:
            v.co += d.normalized() * (0.007 * t * math.sin(a * 8) + 0.004 * t)
        v.co = push_out(v.co, 0.012)
    drape = obj_from_bm(bm, f"{kind}_drape", mat, cn)
    transfer_weights(drape)
    solidify(drape, 0.002)
    subsurf(drape, 1)
    order_mods(drape)
    parts = [shell, drape]
    # العقال: حلقتين سود فوق الراس
    for k, dz in enumerate((0.052, 0.04)):
        bm = bmesh.new()
        segs, n_t, tr = 72, 10, 0.0068
        loops = []
        for i in range(segs):
            a = 2 * math.pi * i / segs
            back = (1 - math.cos(a)) / 2
            z = HEAD_C.z + dz - 0.03 * back
            o_ = Vector((0, HEAD_C.y + 0.01, z))
            dirv = Vector((math.sin(a), -math.cos(a), 0))
            hit, _, _, _ = BVH.ray_cast(o_ + dirv * 0.3, -dirv)
            rad = ((hit - o_).length if hit is not None else 0.09) + 0.016 + 0.0068
            c_ = o_ + dirv * rad
            loop = []
            for j in range(n_t):
                b = 2 * math.pi * j / n_t
                loop.append(bm.verts.new(c_ + dirv * tr * math.cos(b) + Vector((0, 0, tr * 1.15 * math.sin(b)))))
            loops.append(loop)
        for i in range(segs):
            a_, b_ = loops[i], loops[(i + 1) % segs]
            for j in range(n_t):
                j2 = (j + 1) % n_t
                bm.faces.new((a_[j], b_[j], b_[j2], a_[j2]))
        c = obj_from_bm(bm, f"agal{kind}{k}", M["agal"], cf)
        transfer_weights(c)
        parts.append(c)
    return parts


def cover_cap():
    """كاب: قبة على الراس مقصوصة بخط نظيف، ومقدمة لقدام بس."""
    th = math.radians(28)
    pn = Vector((0, math.sin(th), math.cos(th)))
    pp = HEAD_C + Vector((0, -0.03, 0.03))

    def keep(v):
        return head_weight(v) > 0.3 and (v.co - pp).dot(pn) > -0.012

    def push(co, v):
        return 0.013
    o = body_garment("cap", "cover_cap", M["capcloth"], keep, push, smooth=12, thickness=0.002, min_off=0.011,
                     cuts=[(pp, pn, lambda c: (c - pp).dot(pn) < 0)])
    bm = bmesh.new()
    segs, rows = 28, 6
    grid = []
    span = math.radians(58)
    for i in range(rows + 1):
        t = i / rows
        row = []
        for k in range(segs + 1):
            a = -span + 2 * span * k / segs
            u = a / span
            # نقطة على حافة القبة من قدام
            base = HEAD_C + Vector((0, -0.03, 0.03))
            dirv = Vector((math.sin(a), -math.cos(a), 0))
            hit, _, _, _ = BVH.ray_cast(base + dirv * 0.3 + Vector((0, 0, 0.088 * math.tan(th) * math.cos(a))),
                                        -dirv)
            edge = (hit if hit is not None else base + dirv * 0.09) + dirv * 0.014
            L = 0.07 * (1 - u * u) ** 0.6
            p = edge + dirv * L * t + Vector((0, 0, -0.018 * t * t - 0.006 * t))
            row.append(bm.verts.new(p))
        grid.append(row)
    for i in range(rows):
        for k in range(segs):
            bm.faces.new((grid[i][k], grid[i][k + 1], grid[i + 1][k + 1], grid[i + 1][k]))
    brim = obj_from_bm(bm, "cap_brim", M["capcloth"], "cover_cap")
    transfer_weights(brim)
    solidify(brim, 0.004)
    subsurf(brim, 1)
    order_mods(brim)
    return [o, brim]


# ═══════════════ الوضعيات ═══════════════
CHAINS = {
    "spine": ["spine05", "spine04", "spine03"],
    "chest": ["spine02", "spine01"],
    "neck": ["neck01", "neck02", "neck03"],
    "head": ["head"],
}
for _s in ("L", "R"):
    CHAINS[f"upperarm.{_s}"] = [f"upperarm01.{_s}", f"upperarm02.{_s}"]
    CHAINS[f"forearm.{_s}"] = [f"lowerarm01.{_s}", f"lowerarm02.{_s}"]
    CHAINS[f"hand.{_s}"] = [f"wrist.{_s}"]
    CHAINS[f"thigh.{_s}"] = [f"upperleg01.{_s}", f"upperleg02.{_s}"]
    CHAINS[f"shin.{_s}"] = [f"lowerleg01.{_s}", f"lowerleg02.{_s}"]
    CHAINS[f"foot.{_s}"] = [f"foot.{_s}"]
PHYS = {b: k for k, bs in CHAINS.items() for b in bs}


def chain_len(key):
    return sum(RIG.data.bones[b].length for b in CHAINS[key])


def hier(bone):
    yield bone
    for c in bone.children:
        yield from hier(c)


BONE_ORDER = [b.name for root in RIG.data.bones if root.parent is None for b in hier(root)]
FINGERS = [b for b in BONE_ORDER if b.startswith("finger")]


def pose(spec):
    """spec: hips_offset + لكل جزء اتجاه بالعالم (أو (اتجاه، لفّة)) + ik.L/ik.R + grip.L/grip.R."""
    for pb in RIG.pose.bones:
        pb.matrix_basis = Matrix.Identity(4)
    bpy.context.view_layer.update()
    spec = dict(spec)
    off = Vector(spec.get("hips_offset", (0, 0, 0)))
    done_ik = set()
    for name in BONE_ORDER:
        pb = RIG.pose.bones[name]
        key = PHYS.get(name)
        if name == "root":
            m = pb.bone.matrix_local.copy()
            m.translation = m.translation + off
            if "hips_rot" in spec:
                r = Matrix.Rotation(math.radians(spec["hips_rot"]), 4, "X")
                m = Matrix.Translation(m.translation) @ r @ Matrix.Translation(-m.translation) @ m
            pb.matrix = m
            bpy.context.view_layer.update()
            continue
        if key is None:
            continue
        side = key[-1]
        if key.startswith("upperarm") and f"ik.{side}" in spec and side not in done_ik:
            done_ik.add(side)
            tgt, pole = spec[f"ik.{side}"]
            par = pb.parent
            head_p = par.matrix @ par.bone.matrix_local.inverted() @ pb.bone.matrix_local.translation
            u, f = ik_dirs(head_p, Vector(tgt), chain_len(f"upperarm.{side}"), chain_len(f"forearm.{side}"), Vector(pole))
            spec[f"upperarm.{side}"] = tuple(u)
            spec[f"forearm.{side}"] = tuple(f)
        if key not in spec:
            continue
        val = spec[key]
        twist = 0
        if isinstance(val, tuple) and len(val) == 2 and isinstance(val[0], tuple):
            val, twist = val
        target = Vector(val).normalized()
        rest = pb.bone.matrix_local
        par = pb.parent
        head_p = par.matrix @ par.bone.matrix_local.inverted() @ rest.translation
        rest_rot = rest.to_3x3()
        # الاتجاه الحالي للعظمة لو تبعت أبوها (نحافظ على لفّتها)
        cur = par.matrix.to_3x3() @ par.bone.matrix_local.to_3x3().inverted() @ rest_rot
        q = cur.col[1].normalized().rotation_difference(target)
        rot = q.to_matrix() @ cur
        if twist:
            rot = Matrix.Rotation(math.radians(twist), 3, target) @ rot
        m = rot.to_4x4()
        m.translation = head_p
        pb.matrix = m
        bpy.context.view_layer.update()
    # الأصابع: ثني طبيعي
    for side in ("L", "R"):
        g = spec.get(f"grip.{side}", 0.25)
        for b in FINGERS:
            if not b.endswith("." + side):
                continue
            pb = RIG.pose.bones[b]
            thumb = b.startswith("finger1")
            seg = int(b.split("-")[1].split(".")[0])
            ang = (g * (55 if not thumb else 25) + (8 if not thumb else 4)) * (1.0 if seg > 1 else 0.7)
            pb.rotation_mode = "XYZ"
            pb.rotation_euler = (math.radians(ang), 0, 0)
    bpy.context.view_layer.update()


def ik_dirs(a, target, l1, l2, pole):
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


SEAT_HIP = 0.55
SEAT_DY = -0.05


def seated(extra):
    base = {
        "hips_offset": (0, SEAT_DY, SEAT_HIP - HIP_Z),
        "thigh.L": (0.06, -1, 0.03), "thigh.R": (-0.06, -1, 0.03),
        "shin.L": (0.01, 0.12, -1), "shin.R": (-0.01, 0.12, -1),
        "foot.L": (0.05, -1, -0.45), "foot.R": (-0.05, -1, -0.45),
        "spine": (0, -0.12, 1), "chest": (0, -0.2, 1), "neck": (0, -0.3, 1),
    }
    base.update(extra)
    return base


TZ = 0.79  # الرسغ فوق سطح الطاولة
POLE_R, POLE_L = (-1, 0.5, -0.6), (1, 0.5, -0.6)


def look(dx, dz, twist=0):
    return ((dx, -0.3 + dz * -1, 1), twist)


def walk_pose(k):
    p = 2 * math.pi * k / 6
    out = {"hips_offset": (0, 0, -0.015 * abs(math.cos(p)))}
    for side, sg in (("L", 1), ("R", -1)):
        ph = p if side == "L" else p + math.pi
        sw = math.sin(ph)
        bend = max(0.0, math.cos(ph))
        out[f"thigh.{side}"] = (sg * 0.04, -0.42 * sw, -1)
        out[f"shin.{side}"] = (sg * 0.02, -0.42 * sw + 0.7 * bend, -1)
        out[f"foot.{side}"] = (sg * 0.06, -1, -0.3 + 0.4 * bend)
        out[f"upperarm.{side}"] = (sg * 0.2, 0.3 * sw, -1)
        out[f"forearm.{side}"] = (sg * 0.12, 0.25 * sw - 0.3, -1)
        out[f"hand.{side}"] = ((sg * 0.12, 0.2 * sw - 0.25, -1), 0)
    out["spine"] = (0, -0.03, 1)
    out["head"] = ((0, -0.08, 1), 0)
    return out


HX = 0.13  # بعد اليدين عن النص
POSES = {
    "stand": {"upperarm.L": (0.2, 0.03, -1), "upperarm.R": (-0.2, 0.03, -1),
              "forearm.L": (0.08, -0.15, -1), "forearm.R": (-0.08, -0.15, -1),
              "hand.L": ((0.05, -0.1, -1), 0), "hand.R": ((-0.05, -0.1, -1), 0)},
    "writing": seated({
        "head": look(0.0, 0.35),
        "ik.R": ((-0.07, -0.47, TZ), POLE_R), "hand.R": ((0.4, -1, -0.35), -40), "grip.R": 0.6,
        "ik.L": ((HX + 0.02, -0.44, TZ - 0.005), POLE_L), "hand.L": ((-0.6, -1, -0.12), 60), "grip.L": 0.2,
    }),
    "writing1": seated({
        "head": look(-0.05, 0.32, -4),
        "ik.R": ((-0.04, -0.49, TZ + 0.004), POLE_R), "hand.R": ((0.5, -1, -0.32), -36), "grip.R": 0.6,
        "ik.L": ((HX + 0.02, -0.44, TZ - 0.005), POLE_L), "hand.L": ((-0.6, -1, -0.12), 60), "grip.L": 0.2,
    }),
    "writingG": seated({
        "chest": (0, -0.12, 1), "neck": (0, -0.15, 1), "head": look(0.35, -0.15, 18),
        "ik.R": ((-0.07, -0.47, TZ), POLE_R), "hand.R": ((0.4, -1, -0.35), -40), "grip.R": 0.6,
        "ik.L": ((HX + 0.02, -0.44, TZ - 0.005), POLE_L), "hand.L": ((-0.6, -1, -0.12), 60), "grip.L": 0.2,
    }),
    "read": seated({
        "head": look(0.0, 0.3),
        "ik.R": ((-0.08, -0.34, 0.95), (-1, 0.3, -1)), "hand.R": ((0.3, -0.5, 1), 70), "grip.R": 0.35,
        "ik.L": ((0.08, -0.34, 0.95), (1, 0.3, -1)), "hand.L": ((-0.3, -0.5, 1), -70), "grip.L": 0.35,
    }),
    "read1": seated({
        "head": look(0.05, 0.27, 6),
        "ik.R": ((-0.075, -0.345, 0.945), (-1, 0.3, -1)), "hand.R": ((0.3, -0.5, 1), 70), "grip.R": 0.35,
        "ik.L": ((0.085, -0.335, 0.955), (1, 0.3, -1)), "hand.L": ((-0.3, -0.5, 1), -70), "grip.L": 0.35,
    }),
    "readG": seated({
        "chest": (0, -0.12, 1), "neck": (0, -0.15, 1), "head": look(-0.35, -0.15, -18),
        "ik.R": ((-0.08, -0.34, 0.94), (-1, 0.3, -1)), "hand.R": ((0.3, -0.5, 1), 70), "grip.R": 0.35,
        "ik.L": ((0.08, -0.34, 0.94), (1, 0.3, -1)), "hand.L": ((-0.3, -0.5, 1), -70), "grip.L": 0.35,
    }),
    "laptop": seated({
        "head": look(0.0, 0.08),
        "ik.R": ((-0.08, -0.52, TZ), POLE_R), "hand.R": ((0.15, -1, -0.12), -5), "grip.R": 0.3,
        "ik.L": ((0.08, -0.52, TZ), POLE_L), "hand.L": ((-0.15, -1, -0.12), 5), "grip.L": 0.3,
    }),
    "laptop1": seated({
        "head": look(0.03, 0.05, 3),
        "ik.R": ((-0.07, -0.53, TZ + 0.006), POLE_R), "hand.R": ((0.15, -1, -0.2), -5), "grip.R": 0.35,
        "ik.L": ((0.09, -0.51, TZ), POLE_L), "hand.L": ((-0.15, -1, -0.08), 5), "grip.L": 0.25,
    }),
    "laptopG": seated({
        "chest": (0, -0.14, 1), "neck": (0, -0.15, 1), "head": look(0.35, -0.15, 18),
        "ik.R": ((-0.08, -0.52, TZ), POLE_R), "hand.R": ((0.15, -1, -0.12), -5), "grip.R": 0.3,
        "ik.L": ((0.08, -0.52, TZ), POLE_L), "hand.L": ((-0.15, -1, -0.12), 5), "grip.L": 0.3,
    }),
    "chin": seated({
        "chest": (0.04, -0.24, 1), "neck": (0.08, -0.3, 1), "head": look(0.12, 0.12, -8),
        "ik.L": ((0.035, -0.2, EYE_Z - 0.12 - (HIP_Z - SEAT_HIP) - 0.04), (0.4, -0.3, -1)),
        "hand.L": ((-0.15, -0.2, 1), -90), "grip.L": 0.55,
        "ik.R": ((-0.09, -0.45, TZ), POLE_R), "hand.R": ((0.5, -1, -0.15), -50), "grip.R": 0.3,
    }),
    "chin1": seated({
        "chest": (0.04, -0.24, 1), "neck": (0.08, -0.3, 1), "head": look(0.16, 0.08, -12),
        "ik.L": ((0.035, -0.2, EYE_Z - 0.12 - (HIP_Z - SEAT_HIP) - 0.04), (0.4, -0.3, -1)),
        "hand.L": ((-0.15, -0.2, 1), -90), "grip.L": 0.55,
        "ik.R": ((-0.08, -0.46, TZ), POLE_R), "hand.R": ((0.5, -1, -0.2), -50), "grip.R": 0.3,
    }),
    "rise": {
        "hips_offset": (0, -0.02, SEAT_HIP - HIP_Z + 0.16),
        "thigh.L": (0.06, -1, -0.8), "thigh.R": (-0.06, -1, -0.8),
        "shin.L": (0.01, 0.3, -1), "shin.R": (-0.01, 0.3, -1),
        "foot.L": (0.05, -1, -0.3), "foot.R": (-0.05, -1, -0.3),
        "spine": (0, -0.4, 1), "chest": (0, -0.42, 1), "neck": (0, -0.3, 1), "head": look(0, -0.05),
        "ik.R": ((-0.17, -0.38, TZ), POLE_R), "hand.R": ((0.1, -1, -0.3), 0),
        "ik.L": ((0.17, -0.38, TZ), POLE_L), "hand.L": ((-0.1, -1, -0.3), 0),
    },
    "cheer": {"upperarm.L": (0.55, -0.15, 1), "forearm.L": (0.25, -0.15, 1), "hand.L": ((0.2, -0.1, 1), 0),
              "upperarm.R": (-0.55, -0.15, 1), "forearm.R": (-0.25, -0.15, 1), "hand.R": ((-0.2, -0.1, 1), 0),
              "head": look(0, -0.35), "grip.L": 0.9, "grip.R": 0.9},
    "cheer1": {"upperarm.L": (0.8, -0.1, 0.6), "forearm.L": (0.45, -0.1, 1), "hand.L": ((0.3, -0.1, 1), 0),
               "upperarm.R": (-0.8, -0.1, 0.6), "forearm.R": (-0.45, -0.1, 1), "hand.R": ((-0.3, -0.1, 1), 0),
               "head": look(0, -0.4), "hips_offset": (0, 0, 0.02), "grip.L": 0.9, "grip.R": 0.9},
}
for k in range(6):
    POSES[f"walk{k}"] = walk_pose(k)


# ═══════════════ الأغراض ═══════════════
def bone_world(name, tail=True):
    pb = RIG.pose.bones[name]
    return RIG.matrix_world @ (pb.tail if tail else pb.head)


def box(name, size, loc, mat, cname="props", rot=(0, 0, 0), bevel=0.002):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1)
    for v in bm.verts:
        v.co = Vector((v.co.x * size[0], v.co.y * size[1], v.co.z * size[2]))
    o = obj_from_bm(bm, name, mat, cname, smooth=False)
    o.rotation_euler = rot
    o.location = loc
    if bevel:
        m = o.modifiers.new("bv", "BEVEL")
        m.width = bevel
        m.segments = 2
    return o


def cyl(name, a, b, r, mat, cname="props"):
    a, b = Vector(a), Vector(b)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=12, radius1=r, radius2=r * 0.9, depth=(b - a).length)
    o = obj_from_bm(bm, name, mat, cname)
    o.location = (a + b) / 2
    o.rotation_mode = "QUATERNION"
    o.rotation_quaternion = Vector((0, 0, 1)).rotation_difference((b - a).normalized())
    return o


def clear_props():
    for o in list(coll("props").objects):
        bpy.data.objects.remove(o)


def prop_notebook():
    rz = math.radians(-8)
    box("notebook", (0.21, 0.15, 0.008), (0.0, -0.49, 0.764), M["paper"], rot=(0, 0, rz))
    box("nb_cover", (0.215, 0.155, 0.003), (0.0, -0.49, 0.7595), M["cover_blue"], rot=(0, 0, rz))
    for k in range(6):
        box(f"line{k}", (0.15, 0.0012, 0.0004), (0.005, -0.54 + k * 0.018, 0.7685), M["ink"], rot=(0, 0, rz), bevel=0)
    tip = bone_world("finger2-3.R")
    pen_tip = Vector((tip.x + 0.008, tip.y - 0.012, 0.77))
    cyl("pen", pen_tip, pen_tip + Vector((0.03, 0.07, 0.11)), 0.0038, M["pen"])


def prop_book_held():
    tr = bone_world("wrist.R")
    tl = bone_world("wrist.L")
    c = (tr + tl) / 2 + Vector((0, -0.03, 0.03))
    ang = math.radians(35)
    w = abs(tl.x - tr.x) + 0.1
    for side in (1, -1):
        box(f"book{side}", (w / 2, 0.012, 0.21), c + Vector((side * w / 4, 0, 0.02)), M["cover_red"],
            rot=(ang, 0, side * math.radians(-6)))
        box(f"pages{side}", (w / 2 - 0.006, 0.009, 0.2), c + Vector((side * w / 4, -0.006, 0.026)), M["paper"],
            rot=(ang, 0, side * math.radians(-6)))


def prop_book_flat():
    for side in (1, -1):
        box(f"fbook{side}", (0.13, 0.19, 0.012), (side * 0.067 - 0.05, -0.5, 0.766), M["paper"],
            rot=(0, side * math.radians(-4), 0))
    box("fbook_cov", (0.27, 0.2, 0.004), (-0.05, -0.5, 0.7605), M["cover_green"])
    cyl("mug", (0.17, -0.42, 0.76), (0.17, -0.42, 0.85), 0.035, M["mug"])


def prop_laptop():
    box("lap_base", (0.31, 0.21, 0.014), (0, -0.58, 0.767), M["metal"], bevel=0.004)
    box("lap_keys", (0.27, 0.09, 0.002), (0, -0.55, 0.7745), M["metal_dark"], bevel=0)
    hinge = Vector((0, -0.685, 0.775))
    ang = math.radians(14)
    box("lap_lid", (0.31, 0.008, 0.2), hinge + Vector((0, -math.sin(ang) * 0.1, math.cos(ang) * 0.1)), M["metal"],
        rot=(ang, 0, 0), bevel=0.004)
    box("lap_logo", (0.03, 0.002, 0.03), hinge + Vector((0, -math.sin(ang) * 0.1 - 0.005, math.cos(ang) * 0.1)),
        M["white"], rot=(ang, 0, 0), bevel=0)


PROPS = {"writing": prop_notebook, "writing1": prop_notebook, "writingG": prop_notebook,
         "read": prop_book_held, "read1": prop_book_held, "readG": prop_book_held,
         "laptop": prop_laptop, "laptop1": prop_laptop, "laptopG": prop_laptop,
         "chin": prop_book_flat, "chin1": prop_book_flat}

# ═══════════════ الخيارات لكل جنس ═══════════════
STYLES = {"m": ["short", "long", "curly", "cap", "ghutra", "shemagh"], "f": ["long", "short", "bun", "curly", "hijab"]}[args.gender]
OUTFITS = {"m": ["tee", "hoodie", "sweater", "jacket", "thobe"],
           "f": ["teeLong", "hoodie", "sweater", "jacket", "abaya"]}[args.gender]
OUTFIT_FN = {"tee": lambda: [outfit_tee()], "teeLong": outfit_teelong, "hoodie": outfit_hoodie,
             "sweater": outfit_sweater, "jacket": outfit_jacket, "thobe": outfit_thobe, "abaya": outfit_abaya}
COVER_FN = {"hijab": cover_hijab, "ghutra": cover_ghutra, "shemagh": lambda: cover_ghutra("shemagh"), "cap": cover_cap}


def rename_coll(objs, key):
    """ينقل الكائنات من مجموعتها العامة لمجموعة باسم المتغيّر (outfit_tee...)."""
    for o in objs:
        base = o.users_collection[0].name
        link(o, f"{base}_{key}" if not base.endswith("_" + key) else base)


VARIANTS = []  # أسماء المجموعات
if args.render:
    want_outfits, want_styles = OUTFITS, STYLES
else:
    want_outfits = [args.outfit or OUTFITS[0]]
    want_styles = [args.hair or STYLES[0]]
for kind in want_outfits:
    objs = OUTFIT_FN[kind]()
    rename_coll(objs, kind)
    for o in objs:
        c = o.users_collection[0].name
        if c not in VARIANTS:
            VARIANTS.append(c)
LEGS = build_legs()
COVERS = {}
for st in want_styles:
    if st in COVER_FN:
        objs = COVER_FN[st]()
        COVERS[st] = objs
        for o in objs:
            c = o.users_collection[0].name
            if c not in VARIANTS:
                VARIANTS.append(c)


# ═══════════════ طبقة لون تحت الشعر واللحية ═══════════════
# مثل الحلاق الحقيقي: الجلد تحت الشعر الكثيف ما يبين. طبقة رقيقة بلون الشعر
# تخف بهدوء عند خط الشعر، فما يطلع جلد بين الشعرات ولا حافة مرسومة.
def mat_shell(name, rough=0.7):
    m = principled(name, GRAY, rough=rough, spec=0.25)
    m.use_fake_user = True
    n, l, b = nodes(m)
    at = n.new("ShaderNodeAttribute")
    at.attribute_name = "dens"
    tr = n.new("ShaderNodeBsdfTransparent")
    mx = n.new("ShaderNodeMixShader")
    out = n["Material Output"]
    l.new(at.outputs["Fac"], mx.inputs["Fac"])
    l.new(tr.outputs[0], mx.inputs[1])
    l.new(b.outputs[0], mx.inputs[2])
    l.new(mx.outputs[0], out.inputs["Surface"])
    try:
        m.blend_method = "HASHED"
    except Exception:  # noqa: BLE001
        pass
    base_socket(m)
    return m


M["scalp"] = mat_shell("scalp")
M["beardshade"] = mat_shell("beardshade", rough=0.8)
set_base(M["scalp"], (0.3, 0.3, 0.3))
set_base(M["beardshade"], (0.35, 0.35, 0.35))


def skin_shell(name, cname, mat, dens_fn, push=0.0007):
    me = REST_ME.copy()
    me.name = name
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    bm.normal_update()
    lay = bm.verts.layers.float.new("dens")
    src = REST_BM.verts
    dead = []
    for v in bm.verts:
        d = dens_fn(src[v.index])
        v[lay] = d
        if d <= 0.0:
            dead.append(v)
        v.co = v.co + v.normal * push
    # نخلي حلقة وحدة من النقاط الصفرية عشان التلاشي يكمل لين الصفر
    keep_ring = {v for v in dead for f in v.link_faces if any(w[lay] > 0 for w in f.verts)}
    bmesh.ops.delete(bm, geom=[v for v in dead if v not in keep_ring], context="VERTS")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(me)
    bm.free()
    o = mesh_obj(name, me, cname, mat)
    subsurf(o, 1)
    order_mods(o)
    return o


def hair_density(v, front=0.0, side=0.0, back=0.0, fade=0.012):
    if head_weight(v) < 0.5:
        return 0.0
    r = rel(v.co)
    m = 1.0
    if r.y < -0.03:
        m = min(m, r.z - (0.038 + front - 1.8 * r.x * r.x))
    if r.y < 0.02:
        m = min(m, r.z - (-0.035 + side))
    if abs(r.x) > 0.052 and -0.05 < r.y < 0.04:
        m = min(m, r.z - (-0.005 + side))
    if r.y >= 0.0:
        m = min(m, r.z - (-0.09 + back))
    return smoothstep(-0.002, fade, m) * 0.92


SHELL_ARGS = {"short": dict(back=0.045), "curly": dict(back=0.045), "long": dict(front=0.012), "bun": dict(front=0.012),
              "cap": dict(back=0.02)}
for st in want_styles:
    if st in SHELL_ARGS:
        kw = SHELL_ARGS[st]
        if st == "short" and not MALE:
            kw = dict(front=0.012)
        skin_shell(f"scalp_{st}", f"hairF_{st}", M["scalp"], lambda v, kw=kw: hair_density(v, **kw))


def beard_density(v):
    co = v.co
    hw = face_weight(v)
    if co.y > 0.0:
        return 0.0
    d = beard_shape(co.x, co.z)
    return smoothstep(0.0, 0.007, d) * smoothstep(0.45, 0.65, hw) * 0.6


# الجسم بدون الرجلين: holdout للبس الطويل (الثوب والعباية). الرجلين أحيانًا تطلع
# من القماش وهي تمشي، فلو كانت holdout تخرّم الثوب ويبين الجينز من تحته.
LEG_GROUPS = [VG[n] for n in VG if n.startswith(("upperleg", "lowerleg", "foot", "toe"))]


def upper_body(v):
    w = weights_of(v)
    return 0.0 if sum(w.get(g, 0) for g in LEG_GROUPS) > 0.3 else 1.0


skin_shell("body_upper", "skinUpper", M["skin"], upper_body, push=0.0)

if MALE:
    skin_shell("beard_shade", "beard", M["beardshade"], beard_density, push=0.0004)


def build_hairs():
    """الشعر يتمشط من جديد لكل وضعية (عشان ينزل صح مع الجاذبية)."""
    for cname in [c for c in list(COLL) if c.startswith(("hairF_", "brows", "beard"))]:
        for o in list(coll(cname).objects):
            if o.type == "CURVES":  # الطبقة اللي تحت الشعر (mesh) تبقى
                bpy.data.objects.remove(o)
    random.seed(11)  # نفس الشعر بكل إطار (ما يرجف بين الإطارات)
    G = Groom(posed_bvh(), head_matrix())
    out = []
    for st in want_styles:
        if st == "short" and not MALE:
            hair_long(G, length=0.13, cname="hairF_short")
        elif st == "long" and MALE:
            hair_long(G, length=0.17)
        elif st == "short":
            hair_short(G)
        elif st == "curly":
            (hair_short(G, curly=True) if MALE else hair_long(G, curly=True))
        elif st == "cap":
            hair_under_cap(G)
        elif st == "long":
            hair_long(G)
        elif st == "bun":
            hair_bun(G)
        if f"hairF_{st}" not in VARIANTS and st not in ("hijab", "ghutra", "shemagh"):
            VARIANTS.append(f"hairF_{st}")
    brows(G)
    if MALE:
        beard(G)
    return out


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
TABLE_EDGE = Vector((0, -0.28, 0.76))
cam.location = TABLE_EDGE + UPV * ((104 - 75) / UNITS_PER_M) - FWD * 10
scene.render.resolution_x = int(args.res * 100 / 150)
scene.render.resolution_y = args.res


def light(name, loc, rot, power, color=(1, 1, 1), size=1.0):
    ld = bpy.data.lights.new(name, "AREA")
    ld.energy = power
    ld.color = color
    ld.size = size
    o = bpy.data.objects.new(name, ld)
    o.location = loc
    o.rotation_euler = rot
    scene.collection.objects.link(o)
    return link(o, "lights")


# نفس جو المكتبة: لمبة دافية فوق، وضو بارد خفيف من الشباك، وحافة دافية من ورا
light("key", (0.9, -1.5, 2.3), (math.radians(52), 0, math.radians(30)), 130, (1.0, 0.88, 0.74), size=1.3)
light("fill", (-1.4, -1.5, 1.4), (math.radians(68), 0, math.radians(-42)), 50, (0.82, 0.88, 1.0), size=1.8)
light("rim", (-0.3, 1.3, 1.9), (math.radians(-58), 0, math.radians(10)), 90, (1.0, 0.8, 0.58), size=0.9)
light("bounce", (0, -0.6, 0.55), (math.radians(-120), 0, 0), 14, (1.0, 0.85, 0.65), size=1.0)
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
try:
    scene.cycles_curves.shape = "THICK"
except Exception:  # noqa: BLE001
    pass

STANDING = ("stand", "cheer", "cheer1", "rise")


def set_frame_pose(pname):
    clear_props()
    RIG.rotation_euler = (0, 0, 0)
    if pname.startswith("walkS"):
        RIG.rotation_euler = (0, 0, math.pi / 2)
    elif pname.startswith("walkB"):
        RIG.rotation_euler = (0, 0, math.pi)
    bpy.context.view_layer.update()
    base = pname
    for pre in ("walkS", "walkF", "walkB"):
        if pname.startswith(pre):
            base = "walk" + pname[len(pre):]
    pose(POSES[base])
    if pname in PROPS:
        PROPS[pname]()
    build_hairs()


if args.preview:
    set_base(M["skin"], srgb(args.skin))
    for k in ("hair", "brow", "beard"):
        set_hair_base(M[k], srgb(args.haircolor))
    hc_ = srgb(args.haircolor)
    set_base(M["scalp"], tuple(c * 0.55 for c in hc_))
    set_base(M["beardshade"], tuple(c * 0.7 for c in hc_))
    for k in ("cotton", "knit", "fleece", "jacket", "capcloth"):
        set_base(M[k], srgb(args.cloth))
    cover = args.cover or ("26242b" if args.hair == "hijab" else "f4f2ec")
    set_base(M["hijab"], srgb(cover))
    set_base(M["drape"], srgb(cover))
    if args.outfit == "abaya":
        set_base(M["drape"], srgb("1f1e24"))
    set_frame_pose(args.pose)
    if not MALE or args.hair == "ghutra":
        pass
    for c in list(COLL):
        if c == "beard" and args.hair not in ("ghutra", "short") and False:
            for o in coll(c).objects:
                o.hide_render = True
    if args.pose not in STANDING and not args.pose.startswith("walk"):
        box("tableprev", (1.2, 0.62, 0.04), (0, -0.28 - 0.31, 0.74), principled("tablewood", srgb("5a2414"), rough=0.3,
                                                                                coat=0.6), cname="tableprev")
    if args.pose in STANDING or args.pose.startswith("walk"):
        cam_d.ortho_scale = 1.9
        cam.location = Vector((0, 0, 0.88)) - FWD * 10
    if args.close:
        cam_d.ortho_scale = 0.42
        hc = head_matrix() @ HEAD_C
        cam.location = hc - FWD * 10
        scene.render.resolution_x = scene.render.resolution_y = args.res
    scene.render.filepath = os.path.join(args.out, f"prev_{args.gender}_{args.pose}_{args.hair}_{args.outfit}"
                                                   f"{'_close' if args.close else ''}.png")
    for hc in os.environ.get("HIDE", "").split(","):
        if hc in COLL:
            for o in coll(hc).objects:
                o.hide_render = True
    if os.environ.get("HDEBUG"):
        for o in bpy.data.objects:
            if o.type in ("CURVES", "MESH") and o.visible_get():
                bb = [o.matrix_world @ Vector(c) for c in o.bound_box]
                ext = max((a - b).length for a in bb for b in bb)
                print("OBJ", o.type, o.name, round(ext, 3), o.users_collection[0].name)
    bpy.ops.render.render(write_still=True)
    print("RENDERED", scene.render.filepath)


# ═══════════════ رندر الطبقات (للتطبيق) ═══════════════
# كل إطار ينرسم طبقات منفصلة (بشرة، عيون، شعر لكل ستايل، لبس لكل نوع...)
# على خلية 120×260 وحدة (نفس وحدات رسام الشخصية 100×150، والأصل عند -10,-60).
CELL_U0, CELL_V0, CELL_W, CELL_H = -10, -60, 120, 260
PX_PER_UNIT = 2

FRAMES = [
    # (الاسم، الوضعية، طاولة holdout)
    ("write0", "writing", True), ("write1", "writing1", True), ("writeG", "writingG", True),
    ("read0", "read", True), ("read1", "read1", True), ("readG", "readG", True),
    ("laptop0", "laptop", True), ("laptop1", "laptop1", True), ("laptopG", "laptopG", True),
    ("chin0", "chin", True), ("chin1", "chin1", True),
    ("rise", "rise", True), ("stand", "stand", False), ("cheer0", "cheer", False), ("cheer1", "cheer1", False),
    # يمشي: لجنب (S)، جاي للكاميرا (F)، رايح عنها (B)
    *[(f"walk{d}{k}", f"walk{d}{k}", False) for d in "SFB" for k in range(6)],
]

if args.render:
    from bpy_extras.object_utils import world_to_camera_view

    GRAY_V = 0.5
    for k in ("skin",):
        set_base(M[k], (GRAY_V,) * 3)
    for k in ("hair", "brow", "beard"):
        set_hair_base(M[k], (0.5, 0.5, 0.5))
    for k in ("cotton", "knit", "fleece", "jacket", "capcloth", "hijab", "drape"):
        set_base(M[k], (GRAY_V,) * 3)

    # الطاولة: holdout يخفي اللي تحتها + سطح يلقط الظلال
    box("table_holdout", (3, 0.62, 0.76), (0, -0.28 - 0.31, 0.38), M["white"], cname="table", bevel=0)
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
    scene.render.use_crop_to_border = False

    vl = scene.view_layers[0]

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
        out = [("skin", ["skin"], H), ("eyes", ["eyes"], S + H), ("brows", ["brows"], S + H), ("legs", ["legs"], S + H)]
        if MALE:
            out.append(("beard", ["beard"], S + H))
        if has_props:
            out.append(("props", ["props"], S + (["table"] if has_table else [])))
        if has_table:
            out.append(("shadow", ["shadowcatch"], [], ["skin", "props", f"outfit_{OUTFITS[0]}"]))
        for c in VARIANTS:
            hold = (["skinUpper"] if c in ("outfit_thobe", "outfit_abaya") else S) + H
            if c.startswith("outfitFixed_"):
                hold = hold + ["outfit_" + c.split("_", 1)[1]]
            if c.startswith("coverFixed_"):
                hold = hold + ["cover_" + c.split("_", 1)[1]]
            out.append((c, [c], hold))
        return out

    def eye_border():
        """مربع حول العيون (بإحداثيات الكاميرا) لطبقة الجفون."""
        hm = head_matrix()
        pts = []
        for e in (EYE_L, EYE_R):
            for dx in (-0.022, 0.022):
                for dz in (-0.016, 0.016):
                    w = hm @ (e + Vector((dx, -0.01, dz)))
                    pts.append(world_to_camera_view(scene, cam, w))
        xs = [p.x for p in pts]
        ys = [p.y for p in pts]
        return min(xs), max(xs), min(ys), max(ys)

    only = set(args.only.split(",")) if args.only else None
    manifest = {"cell": [CELL_W, CELL_H], "origin": [CELL_U0, CELL_V0], "pxPerUnit": PX_PER_UNIT, "frames": {}}
    man_path = os.path.join(args.out, "raw", "manifest.json")
    if (only or args.layers) and os.path.exists(man_path):
        # دفعة من اللقطات (--only): نكمّل على المانيفست اللي قبل
        with open(man_path) as f:
            manifest["frames"] = json.load(f).get("frames", {})
    import time
    for fname, pname, has_table in FRAMES:
        if only and fname not in only:
            continue
        t0 = time.time()
        set_frame_pose(pname)
        has_props = pname in PROPS
        names = []
        d = os.path.join(args.out, "raw", fname)
        os.makedirs(d, exist_ok=True)

        def shot(lname):
            scene.render.filepath = os.path.join(d, lname + ".png")
            bpy.ops.render.render(write_still=True)
            names.append(lname)
        want_layers = set(args.layers.split(",")) if args.layers else None
        for spec in layers_for(has_table, has_props):
            lname, vis, hold = spec[:3]
            if want_layers and lname not in want_layers:
                continue
            set_layer(vis, hold, spec[3] if len(spec) > 3 else ())
            shot(lname)
        # الجفون: البشرة والعيون مسكّرة، بس حول العيون
        if not pname.startswith("walkB") and (not want_layers or "lids" in want_layers):
            set_expr("eye-left-closure", 1.0)
            set_expr("eye-right-closure", 1.0)
            x0, x1, y0, y1 = eye_border()
            scene.render.use_border = True
            scene.render.border_min_x, scene.render.border_max_x = max(0, x0), min(1, x1)
            scene.render.border_min_y, scene.render.border_max_y = max(0, y0), min(1, y1)
            set_layer(["skin"], (["table"] if has_table else []) + (["props"] if has_props else []))
            shot("lids")
            scene.render.use_border = False
            set_expr("eye-left-closure", 0.0)
            set_expr("eye-right-closure", 0.0)
        if want_layers and fname in manifest["frames"]:
            names = sorted(set(manifest["frames"][fname]["layers"]) | set(names))
        manifest["frames"][fname] = {"table": has_table, "layers": names}
        # نكتبه بعد كل لقطة: لو انقطع الرندر نكمّل بـ --only
        with open(man_path, "w") as f:
            json.dump(manifest, f, indent=1)
        print("FRAME", fname, round(time.time() - t0), "s", flush=True)
    print("DONE")
