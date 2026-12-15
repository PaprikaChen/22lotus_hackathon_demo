"""courtyard_03 拼箱子：母亲出远门用的旧箱子（精致过，如今破败）。Blender 4.5，后台运行。

用法（在项目根目录）：
    blender -b -P tools/blender/make_box_pieces.py -- <输出 glb 的目录> [预览图目录] [lacquer|wood]

做什么：
    按 scripts/ui/box_puzzle_data.gd 的体素尺寸，生成底座 + 三块碎片（左侧板、右侧板、盖子）。
    外形（只取参考图的气质，不照搬款式）：
    · 侧板是框板结构：前后立柱、上下横档撑住形状，里外各嵌一层薄板（约 3 厘米）
    · 盖子：薄顶板 + 一圈盖沿 + 薄前脸（背后两根穿带）；前脸一块圆面叶、一条搭扣
    · 底座做成带线脚的台座；后板是薄板加穿带
    · 铜件：圆面叶 + 搭扣、盖子和底座的包角（缺了一只）、底座两头的提环
    · 两块侧板两面一模一样（里外两层薄板、两面金线、伤口穿透两层），不泄露朝向
    · 描金线：板心四周一圈浅刻金线
    破败：木条弓起扭曲、边角磨圆磕缺、凹坑、劈缝、断茬；盖子右前角、右侧板后上角各掉了一大块
          （都避开榫卯接口，不影响拼装）；断口露出新木色；
    材质二选一（第三个参数）：
    · lacquer（默认）：旧朱漆，蛇腹断纹，大片剥落露出漆灰和木胎，残存的描金纹，铜件发黑生绿
    · wood：深色硬木，积灰、水渍、磨亮的边
    程序化材质烘焙成 颜色 / 法线 / 粗糙度 贴图嵌进 .glb（Godot 里直接能看到）。
    每块单独导出一个 .glb（坐标 = 装好时的位置，单位米，一格 = 0.1 米，Godot 坐标系）。
"""

import math
import os
import random
import sys
import zlib

import bmesh
import bpy
from mathutils import Vector, noise

CELL = 0.1
GAP = 0.003          # 木条之间的缝
BEVEL = 0.004        # 边角倒圆（做旧磨圆另算）
STEP = 0.015         # 木条网格密度（米）
TEX_RES = 2048
BASE_TEX_RES = 1024
PANEL = 0.03         # 薄板厚度
random.seed(22)

args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
OUT_DIR = os.path.abspath(args[0]) if args else os.path.abspath("assets/art/models/box")
PREVIEW_DIR = os.path.abspath(args[1]) if len(args) > 1 and args[1] else ""
FINISH = args[2] if len(args) > 2 else "lacquer"


# --- 坐标：Godot（Y 上，Z 朝镜头）→ Blender（Z 上，-Y 朝镜头） -------------------

def g2b(x, y, z):
    return Vector((x, -z, y))


def b2g(v):
    return Vector((v.x, v.z, -v.y))


def cells_to_bounds(c0, c1):
    lo = Vector(c0) * CELL
    hi = (Vector(c1) + Vector((1, 1, 1))) * CELL
    return lo, hi


# --- 基础几何 ---------------------------------------------------------------

def new_obj(name, bm):
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def cuboid(name, glo, ghi, inset=0.0):
    """8 个顶点的长方体（切割体、铜片）。"""
    lo = Vector(glo) + Vector((inset,) * 3)
    hi = Vector(ghi) - Vector((inset,) * 3)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co = g2b(lo.x if v.co.x < 0 else hi.x, lo.y if v.co.y < 0 else hi.y, lo.z if v.co.z < 0 else hi.z)
    return new_obj(name, bm)


def plank(name, glo, ghi, inset=GAP * 0.5, step=STEP):
    """细分过的长方体木条（均匀网格，弯曲、磨损时才有顶点可动）。"""
    lo = [glo[i] + inset for i in range(3)]
    hi = [ghi[i] - inset for i in range(3)]
    n = [max(1, round((hi[i] - lo[i]) / step)) for i in range(3)]
    bm = bmesh.new()
    cache = {}

    def vert(idx):
        key = tuple(idx)
        if key not in cache:
            cache[key] = bm.verts.new(g2b(*[lo[a] + (hi[a] - lo[a]) * idx[a] / n[a] for a in range(3)]))
        return cache[key]

    for axis in range(3):
        a1, a2 = [d for d in range(3) if d != axis]
        for side in (0, n[axis]):
            for p in range(n[a1]):
                for q in range(n[a2]):
                    quad = []
                    for dp, dq in ((0, 0), (1, 0), (1, 1), (0, 1)):
                        idx = [0, 0, 0]
                        idx[axis], idx[a1], idx[a2] = side, p + dp, q + dq
                        quad.append(vert(idx))
                    bm.faces.new(quad)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = new_obj(name, bm)
    obj["g_lo"] = lo
    obj["g_hi"] = hi
    return obj


def prism(name, outline_2d, plane, depth_range):
    """Godot 平面里画多边形再拉伸：plane = "xy"（沿 z）/ "zy"（沿 x）/ "xz"（沿 y）。"""
    bm = bmesh.new()
    d0, d1 = depth_range
    verts = []
    for a, b in outline_2d:
        if plane == "xy":
            verts.append(bm.verts.new(g2b(a, b, d0)))
        elif plane == "zy":
            verts.append(bm.verts.new(g2b(d0, b, a)))
        else:
            verts.append(bm.verts.new(g2b(a, d0, b)))
    face = bm.faces.new(verts)
    ext = bmesh.ops.extrude_face_region(bm, geom=[face])
    moved = [e for e in ext["geom"] if isinstance(e, bmesh.types.BMVert)]
    delta = {"xy": g2b(0, 0, d1 - d0), "zy": g2b(d1 - d0, 0, 0), "xz": g2b(0, d1 - d0, 0)}[plane]
    bmesh.ops.translate(bm, verts=moved, vec=delta)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return new_obj(name, bm)


def cylinder(name, center_g, radius, axis, length, segments=20):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=segments, radius1=radius, radius2=radius, depth=length)
    obj = new_obj(name, bm)
    obj.location = g2b(*center_g)
    if axis == "x":
        obj.rotation_euler = (0, math.pi / 2, 0)
    elif axis == "z":
        obj.rotation_euler = (math.pi / 2, 0, 0)
    return obj


def ring(name, center_g, major, minor):
    """提环：圆环所在平面平行于侧板（Godot yz 平面）。"""
    bpy.ops.mesh.primitive_torus_add(major_radius=major, minor_radius=minor, major_segments=28,
                                     minor_segments=8, location=g2b(*center_g), rotation=(0, math.pi / 2, 0))
    obj = bpy.context.active_object
    obj.name = name
    return obj


def boolean(target, cutter, op="DIFFERENCE", transfer=False):
    mod = target.modifiers.new("bool", "BOOLEAN")
    mod.operation = op
    mod.solver = "EXACT"
    mod.object = cutter
    if transfer:
        mod.material_mode = "TRANSFER"
    bpy.context.view_layer.objects.active = target
    bpy.ops.object.modifier_apply(modifier=mod.name)
    bpy.data.objects.remove(cutter, do_unlink=True)


def bevel(obj, width=BEVEL):
    mod = obj.modifiers.new("bevel", "BEVEL")
    mod.width = width
    mod.segments = 2
    mod.limit_method = "ANGLE"
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.modifier_apply(modifier=mod.name)


def give(obj, mat):
    obj.data.materials.clear()
    obj.data.materials.append(mat)


def join(name, objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    objs[0].name = name
    objs[0].data.name = name
    return objs[0]


# --- 木头的“伤”：劈缝、断茬、大缺角 ----------------------------------------------

RAW_MAT = None       # 新断口的木色材质（main 里设置）；切口面换成它


def hurt_cut(obj, cutter):
    if RAW_MAT is not None:
        give(cutter, RAW_MAT)
        boolean(obj, cutter, transfer=True)
    else:
        boolean(obj, cutter)


def splinter_path(p0, p1, grain, n=16, amp=0.012, spike=0.045, seed=0):
    """p0→p1 的参差断口线（2D 点列）。grain: 木纹在 2D 里是第 0 还是第 1 个坐标；顺纹出长刺，横纹小抖。"""
    rnd = random.Random(seed)
    dx, dy = p1[0] - p0[0], p1[1] - p0[1]
    length = math.hypot(dx, dy)
    ux, uy = dx / length, dy / length
    pts, last = [], -1.0
    for i in range(n + 1):
        t = i / n
        q = [p0[0] + dx * t, p0[1] + dy * t]
        if 0 < i < n:
            q[grain] += rnd.uniform(-1.0, 1.0) * amp
            if i % 2:
                q[grain] += spike * rnd.random() ** 1.5 * rnd.choice((-1, 1))
            q[1 - grain] += rnd.uniform(-1.0, 1.0) * amp * 0.3
        # 沿 p0→p1 方向只进不退，断口线不会自己打结（打结的话布尔会悄悄失败）
        proj = (q[0] - p0[0]) * ux + (q[1] - p0[1]) * uy
        if proj < last + 0.004:
            q[0] += (last + 0.004 - proj) * ux
            q[1] += (last + 0.004 - proj) * uy
            proj = last + 0.004
        last = proj
        pts.append(tuple(q))
    return pts


def chunk_outline(p0, p1, corner, grain, seed):
    """一块掉了的大角：参差断口线 + 外侧的角点围成的多边形。"""
    return splinter_path(p0, p1, grain, seed=seed) + [corner]


def chunk(obj, outline, plane, through_range):
    hurt_cut(obj, prism(obj.name + "_chunk", outline, plane, through_range))

def split_crack(obj, along, start, length, across_mid, through_range, open_gap=0.02):
    """从木条一头劈进去的一道裂缝（along: "z"/"x"；length 带符号；across 是 Godot y）。"""
    n = 14
    top, bottom = [], []
    for i in range(n + 1):
        t = i / n
        pos = start + length * t
        wobble = (random.random() - 0.5) * 0.01 + math.sin(t * 9.0) * 0.003
        half = open_gap * 0.5 * (1.0 - t) ** 1.4 + 0.0004
        top.append((pos, across_mid + wobble + half))
        bottom.append((pos, across_mid + wobble - half))
    top.insert(0, (start - math.copysign(0.01, length), top[0][1]))
    bottom.insert(0, (start - math.copysign(0.01, length), bottom[0][1]))
    plane = "zy" if along == "z" else "xy"
    hurt_cut(obj, prism(obj.name + "_crack", top + list(reversed(bottom)), plane, through_range))


def broken_end(obj, along, end, across_range, through_range, max_bite=0.05, inward=-1):
    """木条一头参差的断茬（一根根长短不一的木纤维）。"""
    lo, hi = across_range
    t0, t1 = through_range
    ni, nj = 16, 5
    strands = [max_bite * (0.15 + 0.85 * random.random() ** 1.6) for _ in range(ni + 1)]
    outer = end - inward * 0.03
    bm = bmesh.new()

    def gpos(a, across, through):
        return g2b(through, across, a) if along == "z" else g2b(a, across, through)

    surf, back = [], []
    for i in range(ni + 1):
        y = lo - 0.01 + (hi - lo + 0.02) * i / ni
        row_s, row_o = [], []
        for j in range(nj + 1):
            t = t0 - 0.01 + (t1 - t0 + 0.02) * j / nj
            mid = abs(j / nj - 0.5) * 2.0
            bite = strands[i] * (1.0 - 0.35 * mid) + (random.random() - 0.5) * 0.008
            row_s.append(bm.verts.new(gpos(end + inward * max(bite, 0.002), y, t)))
            row_o.append(bm.verts.new(gpos(outer, y, t)))
        surf.append(row_s)
        back.append(row_o)
    for i in range(ni):
        for j in range(nj):
            bm.faces.new((surf[i][j], surf[i + 1][j], surf[i + 1][j + 1], surf[i][j + 1]))
            bm.faces.new((back[i][j], back[i][j + 1], back[i + 1][j + 1], back[i + 1][j]))
    for i in range(ni):
        bm.faces.new((surf[i][0], back[i][0], back[i + 1][0], surf[i + 1][0]))
        bm.faces.new((surf[i][nj], surf[i + 1][nj], back[i + 1][nj], back[i][nj]))
    for j in range(nj):
        bm.faces.new((surf[0][j], surf[0][j + 1], back[0][j + 1], back[0][j]))
        bm.faces.new((surf[ni][j], back[ni][j], back[ni][j + 1], surf[ni][j + 1]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    hurt_cut(obj, new_obj(obj.name + "_break", bm))


# --- 描金线：板心四周一圈浅刻线，刻槽面换成金色材质 -------------------------------

def rect_line(axis, coord, sgn, a_range, b_range, width=0.005, depth=0.0035):
    """某个面上的一圈矩形线 → 4 根切割条（Godot min/max）。axis: 面法线轴 0/1/2；sgn: 面朝外的方向。"""
    others = [d for d in range(3) if d != axis]
    a, b = others
    (a0, a1), (b0, b1) = a_range, b_range
    bars = []
    for (lo_a, hi_a, lo_b, hi_b) in [(a0, a1, b0, b0 + width), (a0, a1, b1 - width, b1),
                                     (a0, a0 + width, b0, b1), (a1 - width, a1, b0, b1)]:
        lo, hi = [0.0] * 3, [0.0] * 3
        lo[a], hi[a], lo[b], hi[b] = lo_a, hi_a, lo_b, hi_b
        lo[axis], hi[axis] = sorted((coord - sgn * depth, coord + sgn * 0.02))
        bars.append((lo, hi))
    return bars


def straight_line(axis, coord, sgn, along, a_range, at, width=0.005, depth=0.0035):
    lo, hi = [0.0] * 3, [0.0] * 3
    other = 3 - axis - along
    lo[along], hi[along] = a_range
    lo[other], hi[other] = at - width * 0.5, at + width * 0.5
    lo[axis], hi[axis] = sorted((coord - sgn * depth, coord + sgn * 0.02))
    return [(lo, hi)]


def cut_lines(obj, bars, gold):
    lo, hi = obj["g_lo"], obj["g_hi"]
    for k, (blo, bhi) in enumerate(bars):
        if all(blo[i] < hi[i] + 0.01 and bhi[i] > lo[i] - 0.01 for i in range(3)):
            c = cuboid("%s_line%d" % (obj.name, k), blo, bhi)
            give(c, gold)
            boolean(obj, c, transfer=True)


# --- 旧木头的形：弓、扭、翘、磨圆、磕缺、凹坑、错位 ------------------------------

def age_plank(obj, along, strength=1.0):
    """along: 木条长度方向（"x"/"y"/"z"）；厚度方向自动取剩下两轴里较薄的那个。"""
    rnd = random.Random(zlib.crc32(obj.name.encode()))
    lo, hi = list(obj["g_lo"]), list(obj["g_hi"])
    ax = "xyz".index(along)
    r1, r2 = [d for d in range(3) if d != ax]
    th, ac = (r1, r2) if hi[r1] - lo[r1] <= hi[r2] - lo[r2] else (r2, r1)
    mid = [(lo[i] + hi[i]) * 0.5 for i in range(3)]
    half = [(hi[i] - lo[i]) * 0.5 for i in range(3)]
    bow = rnd.uniform(0.002, 0.005) * rnd.choice((-1, 1)) * strength
    twist = rnd.uniform(0.02, 0.05) * rnd.choice((-1, 1)) * strength
    cup = rnd.uniform(0.001, 0.0025) * rnd.choice((-1, 1)) * strength
    shift = Vector([rnd.uniform(-0.0012, 0.0012) * strength for _ in range(3)])
    offs = [Vector([rnd.uniform(0, 100) for _ in range(3)]) for _ in range(3)]
    dents = []
    for _ in range(rnd.randint(2, 5)):
        c = [0.0, 0.0, 0.0]
        c[ax] = rnd.uniform(lo[ax], hi[ax])
        c[ac] = rnd.uniform(lo[ac], hi[ac])
        dents.append((c, rnd.choice((-1, 1)), rnd.uniform(0.01, 0.025), rnd.uniform(0.001, 0.003)))
    edge_r = min(0.014, half[th] * 1.2)

    def near(dist):
        return max(0.0, 1.0 - dist / edge_r)

    for v in obj.data.vertices:
        g = b2g(v.co)
        d = Vector((0.0, 0.0, 0.0))
        t = min(1.0, max(0.0, (g[ax] - lo[ax]) / (hi[ax] - lo[ax])))
        ra, rt = g[ac] - mid[ac], g[th] - mid[th]
        d[th] += bow * math.sin(math.pi * t) + twist * (t - 0.5) * ra + cup * (ra / half[ac]) ** 2
        d[ac] -= twist * (t - 0.5) * rt
        da, dt = half[ac] - abs(ra), half[th] - abs(rt)
        dl = min(g[ax] - lo[ax], hi[ax] - g[ax])
        fa, ft, fl = near(da), near(dt), near(dl)
        chip = 0.5 + 0.5 * noise.noise(g * 28.0 + offs[0])
        chip2 = 0.5 + 0.5 * noise.noise(g * 85.0 + offs[1])
        wear = 0.002 + 0.007 * chip ** 2.2 + 0.0015 * chip2
        sa = 1.0 if ra > 0 else -1.0
        st = 1.0 if rt > 0 else -1.0
        sl = 1.0 if g[ax] > mid[ax] else -1.0
        d[ac] -= sa * wear * (fa * ft + fa * fl)
        d[th] -= st * wear * (fa * ft + ft * fl)
        d[ax] -= sl * wear * (fa * fl + ft * fl) * 0.7
        if dt < 0.003:
            for c, side, r, depth in dents:
                if side * rt <= 0:
                    continue
                dist = math.hypot(g[ax] - c[ax], g[ac] - c[ac])
                if dist < r:
                    d[th] -= side * depth * (1.0 - (dist / r) ** 2) ** 2
        d += noise.noise_vector(g * 7.0 + offs[2]) * 0.001
        v.co = g2b(*(g + d + shift))


def finish(p, along, body, gold, lines=(), damage=(), strength=0.7, bevel_w=BEVEL):
    """倒角 → 刻金线 → 劈裂 / 断茬（新茬不倒角）→ 做旧变形（金线、裂口跟着木头一起弯）。

    body: {木纹方向: 材质}；damage: 一组 f(plank) 回调
    """
    give(p, body[along])
    bevel(p, bevel_w)
    cut_lines(p, lines, gold)
    for hurt in damage:
        hurt(p)
    age_plank(p, along, strength)


def densify(obj, cuts=8):
    """低面数小件加密网格（不然边缘检测会把整面当成磨损的边）。"""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=cuts, use_grid_fill=True)
    bm.to_mesh(obj.data)
    bm.free()


def brass(name, glo, ghi, metal):
    p = cuboid(name, glo, ghi)
    bevel(p, 0.0012)
    give(p, metal)
    return p


# --- 材质（程序化，只用来烘焙） --------------------------------------------------

class Kit:
    """搭节点的小工具。"""

    def __init__(self, mat):
        mat.use_nodes = True
        self.nt = mat.node_tree
        self.N, self.L = self.nt.nodes, self.nt.links
        self.bsdf = self.N["Principled BSDF"]
        self.coord = self.N.new("ShaderNodeTexCoord")
        self.geo = self.N.new("ShaderNodeNewGeometry")

    def feed(self, sock, val):
        if isinstance(val, bpy.types.NodeSocket):
            self.L.new(val, sock)
        elif isinstance(val, tuple) and len(val) == 3:
            sock.default_value = (*val, 1.0)
        else:
            sock.default_value = val

    def mapped(self, scale):
        m = self.N.new("ShaderNodeMapping")
        m.inputs["Scale"].default_value = scale
        self.L.new(self.coord.outputs["Object"], m.inputs["Vector"])
        return m.outputs["Vector"]

    def noise(self, vec, scale, detail=8.0, rough=0.55, distortion=0.0):
        t = self.N.new("ShaderNodeTexNoise")
        t.inputs["Scale"].default_value = scale
        t.inputs["Detail"].default_value = detail
        t.inputs["Roughness"].default_value = rough
        t.inputs["Distortion"].default_value = distortion
        self.L.new(vec, t.inputs["Vector"])
        return t.outputs["Fac"]

    def ramp(self, fac, stops):
        r = self.N.new("ShaderNodeValToRGB")
        els = r.color_ramp.elements
        els[0].position, els[0].color = stops[0][0], (*stops[0][1], 1.0)
        els[1].position, els[1].color = stops[-1][0], (*stops[-1][1], 1.0)
        for pos, col in stops[1:-1]:
            els.new(pos).color = (*col, 1.0)
        self.feed(r.inputs["Fac"], fac)
        return r.outputs["Color"]

    def mix(self, fac, a, b, blend="MIX"):
        m = self.N.new("ShaderNodeMix")
        m.data_type = "RGBA"
        m.blend_type = blend
        self.feed(m.inputs[0], fac)
        self.feed(m.inputs[6], a)
        self.feed(m.inputs[7], b)
        return m.outputs[2]

    def op(self, operation, a, b=0.0):
        m = self.N.new("ShaderNodeMath")
        m.operation = operation
        self.feed(m.inputs[0], a)
        self.feed(m.inputs[1], b)
        return m.outputs[0]

    def ao(self, distance=0.03):
        a = self.N.new("ShaderNodeAmbientOcclusion")
        a.only_local = True
        a.samples = 16
        a.inputs["Distance"].default_value = distance
        return a.outputs["AO"]

    def bump(self, height, strength, distance=0.003):
        b = self.N.new("ShaderNodeBump")
        b.inputs["Strength"].default_value = strength
        b.inputs["Distance"].default_value = distance
        self.feed(b.inputs["Height"], height)
        self.L.new(b.outputs["Normal"], self.bsdf.inputs["Normal"])


WHITE, BLACK = (1.0, 1.0, 1.0), (0.0, 0.0, 0.0)


def body_material(name, grain_axis, tone=1.0, finish=None):
    """木胎 + 面层（FINISH 决定是旧朱漆还是硬木）。grain_axis: Blender 物体坐标 "X"/"Y"。"""
    mat = bpy.data.materials.new(name)
    mat["kind"] = "body"
    k = Kit(mat)

    def stretch(along, across):
        return {"X": (along, across, across), "Y": (across, along, across), "Z": (across, across, along)}[grain_axis]

    fibers = k.noise(k.mapped(stretch(0.6, 40.0)), 3.0, 14.0, 0.65)
    wave = k.N.new("ShaderNodeTexWave")
    wave.wave_type = "BANDS"
    wave.bands_direction = grain_axis
    wave.inputs["Scale"].default_value = 2.0
    wave.inputs["Distortion"].default_value = 2.5
    wave.inputs["Detail"].default_value = 4.0
    wave.inputs["Detail Scale"].default_value = 1.5
    k.L.new(k.mapped(stretch(0.15, 7.0)), wave.inputs["Vector"])
    wood_fac = k.op("ADD", k.op("MULTIPLY", wave.outputs["Fac"], 0.35), k.op("MULTIPLY", fibers, 0.65))
    pointy = k.geo.outputs["Pointiness"]
    chip = k.ramp(k.noise(k.mapped((1.0, 1.0, 1.0)), 16.0, 4.0), [(0.45, BLACK), (0.6, WHITE)])
    edge = k.mix(chip, BLACK, k.ramp(pointy, [(0.52, BLACK), (0.6, WHITE)]))
    stains = k.ramp(k.noise(k.mapped(stretch(0.6, 1.4)), 2.2, 4.0, 0.55, 0.4), [(0.42, WHITE), (0.72, (0.62, 0.56, 0.5))])

    if (finish or FINISH) == "lacquer":
        wood_col = k.ramp(wood_fac, [(0.3, (0.1, 0.07, 0.045)), (0.8, (0.3, 0.22, 0.15))])
        ground = k.mix(k.noise(k.mapped((1.0, 1.0, 1.0)), 9.0, 4.0), (0.15, 0.125, 0.1), wood_col)   # 漆灰 / 木胎
        lac = k.ramp(k.noise(k.mapped((1.0, 1.0, 1.0)), 3.0, 5.0, 0.6),
                     [(0.25, (0.045, 0.012, 0.008)), (0.55, (0.12, 0.026, 0.016)), (0.85, (0.2, 0.045, 0.026))])
        # 残存的描金纹：扭曲的细线，大片已经磨掉
        trace = k.N.new("ShaderNodeTexWave")
        trace.wave_type = "RINGS"
        trace.inputs["Scale"].default_value = 7.0
        trace.inputs["Distortion"].default_value = 14.0
        trace.inputs["Detail"].default_value = 3.0
        k.L.new(k.coord.outputs["Object"], trace.inputs["Vector"])
        trace_line = k.ramp(trace.outputs["Fac"], [(0.46, BLACK), (0.5, WHITE), (0.54, BLACK)])
        trace_keep = k.ramp(k.noise(k.mapped((1.0, 1.0, 1.0)), 4.0, 6.0), [(0.52, BLACK), (0.66, (0.45, 0.45, 0.45))])
        lac = k.mix(k.mix(trace_keep, BLACK, trace_line), lac, (0.3, 0.21, 0.08))
        # 蛇腹断：横着木纹的一道道断纹
        vor = k.N.new("ShaderNodeTexVoronoi")
        vor.feature = "DISTANCE_TO_EDGE"
        vor.inputs["Scale"].default_value = 60.0
        k.L.new(k.mapped(stretch(2.2, 0.7)), vor.inputs["Vector"])
        craq = k.ramp(vor.outputs["Distance"], [(0.0, (0.16, 0.11, 0.1)), (0.04, WHITE)])
        lac = k.mix(1.0, lac, craq, "MULTIPLY")
        # 剥落：一片片掉漆 + 边角磨穿
        flake_n = k.noise(k.mapped((1.0, 1.0, 1.0)), 5.0, 10.0, 0.72, 0.3)
        flake = k.ramp(flake_n, [(0.585, BLACK), (0.6, WHITE)])
        hard_edge = k.mix(chip, BLACK, k.ramp(pointy, [(0.58, BLACK), (0.68, WHITE)]))
        flake = k.mix(hard_edge, flake, WHITE)
        # 漆面老化：大片发褐发黑；朝上的面落灰
        darken = k.ramp(k.noise(k.mapped((1.0, 1.0, 1.0)), 1.8, 4.0), [(0.42, BLACK), (0.72, (0.65, 0.65, 0.65))])
        lac = k.mix(darken, lac, (0.05, 0.022, 0.015))
        col = k.mix(flake, lac, ground)
        up = k.N.new("ShaderNodeSeparateXYZ")
        k.L.new(k.geo.outputs["Normal"], up.inputs[0])
        dust = k.op("MULTIPLY", k.op("MAXIMUM", up.outputs["Z"], 0.0),
                    k.ramp(k.noise(k.mapped((1.0, 1.0, 1.0)), 6.0, 5.0), [(0.3, (0.15, 0.15, 0.15)), (0.75, (0.55, 0.55, 0.55))]))
        col = k.mix(dust, col, (0.19, 0.17, 0.15))
        rough = k.mix(flake, (0.42, 0.42, 0.42), (0.88, 0.88, 0.88))
        height = k.op("ADD", k.op("MULTIPLY", k.op("SUBTRACT", 1.0, flake), 0.6), k.op("MULTIPLY", fibers, 0.15))
        height = k.op("MULTIPLY", height, craq)
        bump_strength = 0.45
    else:
        wood_col = k.ramp(wood_fac, [(0.3, (0.05, 0.022, 0.012)), (0.55, (0.15, 0.065, 0.035)), (0.8, (0.24, 0.11, 0.06))])
        dust = k.ramp(k.noise(k.mapped((1.0, 1.0, 1.0)), 2.5, 3.0), [(0.35, BLACK), (0.8, (0.55, 0.55, 0.55))])
        col = k.mix(dust, wood_col, k.ramp(wood_fac, [(0.3, (0.1, 0.085, 0.07)), (0.8, (0.3, 0.26, 0.22))]))
        col = k.mix(edge, col, (0.32, 0.17, 0.09))
        rough = k.mix(edge, (0.75, 0.75, 0.75), (0.45, 0.45, 0.45))
        height = k.op("ADD", k.op("MULTIPLY", fibers, 0.6), k.op("MULTIPLY", wave.outputs["Fac"], 0.25))
        bump_strength = 0.6
    col = k.mix(1.0, col, stains, "MULTIPLY")
    col = k.mix(1.0, col, k.ramp(k.ao(0.04), [(0.0, (0.16, 0.13, 0.11)), (0.9, WHITE)]), "MULTIPLY")
    col = k.mix(1.0, col, k.ramp(pointy, [(0.4, (0.45, 0.4, 0.36)), (0.5, WHITE)]), "MULTIPLY")
    col = k.mix(1.0, col, (tone, tone, tone), "MULTIPLY")
    k.L.new(col, k.bsdf.inputs["Base Color"])
    k.L.new(rough, k.bsdf.inputs["Roughness"])
    k.bump(height, bump_strength)
    return mat


def metal_material(name):
    """旧铜件：发黑、缝里生绿、凸起处磨出铜色。"""
    mat = bpy.data.materials.new(name)
    mat["kind"] = "metal"
    k = Kit(mat)
    n = k.noise(k.mapped((1.0, 1.0, 1.0)), 18.0, 6.0, 0.6)
    col = k.ramp(n, [(0.3, (0.04, 0.032, 0.022)), (0.6, (0.11, 0.085, 0.045)), (0.85, (0.22, 0.17, 0.08))])
    verd = k.ramp(k.noise(k.mapped((1.0, 1.0, 1.0)), 30.0, 4.0), [(0.5, BLACK), (0.7, WHITE)])
    verd = k.mix(k.ramp(k.ao(0.01), [(0.4, WHITE), (0.95, BLACK)]), verd, WHITE)
    col = k.mix(k.op("MULTIPLY", verd, 0.7), col, (0.17, 0.25, 0.19))
    shine = k.ramp(k.geo.outputs["Pointiness"], [(0.53, BLACK), (0.62, WHITE)])
    col = k.mix(shine, col, (0.36, 0.28, 0.14))
    k.L.new(col, k.bsdf.inputs["Base Color"])
    k.L.new(k.mix(shine, (0.7, 0.7, 0.7), (0.35, 0.35, 0.35)), k.bsdf.inputs["Roughness"])
    k.bump(k.noise(k.mapped((1.0, 1.0, 1.0)), 60.0, 4.0), 0.3, 0.001)
    return mat


def gold_material(name):
    """描金线：金色残存，断断续续。"""
    mat = bpy.data.materials.new(name)
    mat["kind"] = "gold"
    k = Kit(mat)
    keep = k.ramp(k.noise(k.mapped((1.0, 1.0, 1.0)), 25.0, 5.0), [(0.4, BLACK), (0.55, WHITE)])
    col = k.mix(keep, (0.12, 0.07, 0.04), (0.45, 0.33, 0.13))
    k.L.new(col, k.bsdf.inputs["Base Color"])
    k.L.new(k.mix(keep, (0.85, 0.85, 0.85), (0.4, 0.4, 0.4)), k.bsdf.inputs["Roughness"])
    return mat


# --- 四个部件 ---------------------------------------------------------------

def make_wall(side, body, gold, metal):
    """侧板（side = "left" / "right"）：前后立柱 + 上下横档 + 里外两层薄板（夹板），左边带燕尾榫，右边带两根方榫。

    两面做成一模一样（两层薄板、两面金线、裂缝断茬穿透两层、不装提环），
    玩家没法靠“哪面是外面”猜出朝向，翻面 / 分左右这两个卡点才卡得住。
    """
    x0, x1 = (0.1, 0.3) if side == "left" else (1.3, 1.5)
    hole_z = 0.25 if side == "left" else 0.55
    skins = [(x0 + 0.005, x0 + 0.005 + PANEL, x0 + 0.005, -1),       # 外层：(x 范围, 刻线的面, 面朝向)
             (x1 - 0.005 - PANEL, x1 - 0.005, x1 - 0.005, 1)]         # 里层
    parts = []
    post_f = plank(side + "_post_f", (x0, 0.2, 0.7), (x1, 1.1, 0.8))
    post_b = plank(side + "_post_b", (x0, 0.2, 0.0), (x1, 1.1, 0.1))
    rail_t = plank(side + "_rail_t", (x0, 1.0, 0.1), (x1, 1.1, 0.7))
    rail_b = plank(side + "_rail_b", (x0, 0.2, 0.1), (x1, 0.3, 0.7))
    boolean(rail_t, cylinder(side + "_hole", (x0 + 0.15 if side == "left" else x0 + 0.05, 1.06, hole_z), 0.035, "y", 0.14))
    frame = (x0 - 0.01, x1 + 0.01)       # 裂缝 / 断茬切穿整个厚度 → 两层一起伤
    if side == "left":
        panel_dmg = {1: [lambda p: split_crack(p, "z", 0.7, -0.36, 0.83, frame)],
                     0: [lambda p: broken_end(p, "z", 0.1, (0.3, 0.65), frame, max_bite=0.08, inward=1)]}
        frame_dmg = {post_f: [lambda p: broken_end(p, "z", 0.8, (0.98, 1.1), frame, max_bite=0.04)]}
    else:
        # 后上角掉了一大块（离顶上的圆榫眼 z=0.55 远远的）
        lost = chunk_outline((0.31, 1.13), (-0.02, 0.72), (-0.03, 1.14), 0, seed=7)
        lose = [lambda p: chunk(p, lost, "zy", frame)]
        panel_dmg = {0: [lambda p: split_crack(p, "z", 0.1, 0.4, 0.45, frame)], 1: lose}
        frame_dmg = {rail_t: lose, post_b: lose}
    for p, along in [(post_f, "y"), (post_b, "y"), (rail_t, "z"), (rail_b, "z")]:
        finish(p, along, body, gold, damage=frame_dmg.get(p, ()))
        parts.append(p)
    for s_i, (px0, px1, face_x, sgn) in enumerate(skins):
        lines = rect_line(0, face_x, sgn, (0.33, 0.97), (0.13, 0.67))   # (y, z) 一圈金线
        for i, (y0, y1) in enumerate([(0.3, 0.65), (0.65, 1.0)]):
            pan = plank("%s_panel%d_%d" % (side, s_i, i), (px0, y0, 0.1), (px1, y1, 0.7))
            finish(pan, "z", body, gold, lines, damage=panel_dmg.get(i, ()))
            parts.append(pan)
    if side == "left":
        tenon = prism("left_tenon", [(0.1, 0.0), (0.38, 0.0), (0.3, 0.2), (0.1, 0.2)], "xy", (0.1 + GAP, 0.8 - GAP))
        give(tenon, body["z"])
        bevel(tenon)
        densify(tenon, 10)
        parts.append(tenon)
    else:
        for name, c0, c1 in [("right_peg_thin", (13, 0, 2), (14, 1, 2)), ("right_peg_thick", (13, 0, 5), (14, 1, 6))]:
            lo, hi = cells_to_bounds(c0, c1)
            peg = cuboid(name, lo, hi, 0.006)
            give(peg, body["z"])
            bevel(peg)
            densify(peg, 6)
            parts.append(peg)
    return join(side, parts)


def make_lid(body, gold, metal):
    """盖子：薄顶板 + 一圈盖沿 + 薄前脸（背后两根穿带），圆面叶 + 搭扣、包角，两根圆榫。"""
    parts = []
    top_lines = rect_line(1, 1.2, 1, (0.14, 1.46), (0.04, 0.76))
    front_lines = rect_line(2, 0.8, 1, (0.33, 1.27), (0.23, 1.07))
    tops = [plank("lid_top%d" % i, (0.1, 1.2 - 0.035, z0), (1.5, 1.2, z1))
            for i, (z0, z1) in enumerate([(0.0, 0.27), (0.27, 0.53), (0.53, 0.8)])]
    # 中间那根顶板从右头劈开
    n = 12
    top, bottom = [], []
    for k in range(n + 1):
        t = k / n
        x = 1.5 - 0.62 * t
        wob = (random.random() - 0.5) * 0.008
        half = 0.009 * (1 - t) ** 1.4 + 0.0004
        top.append((x, 0.41 + wob + half))
        bottom.append((x, 0.41 + wob - half))
    top.insert(0, (1.52, top[0][1]))
    bottom.insert(0, (1.52, bottom[0][1]))
    crack = top + list(reversed(bottom))
    # 右前角掉了一大块：顶板 + 盖沿 + 前脸右上角（避开右边圆榫 x=1.35, z=0.55）
    lost_top = chunk_outline((1.17, 0.82), (1.52, 0.61), (1.54, 0.84), 0, seed=3)
    lost_front = chunk_outline((1.09, 1.18), (1.32, 0.8), (1.33, 1.19), 0, seed=5)
    lose_top = [lambda q: chunk(q, lost_top, "xz", (1.09, 1.21))]       # 顶板、盖沿
    lose_front = [lambda q: chunk(q, lost_front, "xy", (0.715, 0.82))]  # 前脸、穿带
    for i, p in enumerate(tops):
        hurt = [lambda q: hurt_cut(q, prism("lid_crack", crack, "xz", (1.15, 1.21)))] if i == 1 else []
        finish(p, "x", body, gold, top_lines, damage=hurt + (lose_top if i == 2 else []))
        parts.append(p)
    apron = [
        (plank("lid_apron_f", (0.1, 1.1, 0.77), (1.5, 1.165, 0.8)), "x"),
        (plank("lid_apron_b", (0.1, 1.1, 0.0), (1.5, 1.165, 0.03)), "x"),
        (plank("lid_apron_l", (0.1, 1.1, 0.03), (0.13, 1.165, 0.77)), "z"),
        (plank("lid_apron_r", (1.47, 1.1, 0.03), (1.5, 1.165, 0.77)), "z"),
    ]
    for p, along in apron:
        finish(p, along, body, gold, damage=lose_top)
        parts.append(p)
    fronts = [plank("lid_front%d" % i, (0.3, y0, 0.8 - 0.035), (1.3, y1, 0.8))
              for i, (y0, y1) in enumerate([(0.2, 0.5), (0.5, 0.8), (0.8, 1.1)])]
    hurts = [[lambda p: broken_end(p, "x", 0.3, (0.2, 0.5), (0.75, 0.82), max_bite=0.06, inward=1)],
             [lambda p: split_crack(p, "x", 1.3, -0.3, 0.62, (0.75, 0.82), 0.014)],
             lose_front]
    for p, hurt in zip(fronts, hurts):
        finish(p, "x", body, gold, front_lines, damage=hurt)
        parts.append(p)
    for i, (x0, x1) in enumerate([(0.38, 0.44), (1.16, 1.22)]):
        b = plank("lid_batten%d" % i, (x0, 0.22, 0.725), (x1, 1.08, 0.765))
        finish(b, "y", body, gold, damage=lose_front if i == 1 else (), strength=0.4)
        parts.append(b)
    for c, name in [((0.25, 1.078, 0.25), "lid_peg_l"), ((1.35, 1.078, 0.55), "lid_peg_r")]:
        peg = cylinder(name, c, 0.03, "y", 0.175)
        give(peg, body["y"])
        bevel(peg)
        parts.append(peg)
    # 圆面叶 + 搭扣 + 锁鼻
    plate = cylinder("lid_lockplate", (0.8, 0.93, 0.802), 0.085, "z", 0.004, 40)
    give(plate, metal)
    bevel(plate, 0.0012)
    parts += [plate,
              brass("lid_hasp", (0.787, 0.93, 0.802), (0.813, 1.2, 0.808), metal),
              brass("lid_hasp_top", (0.787, 1.2, 0.74), (0.813, 1.204, 0.808), metal),
              brass("lid_lock_nose", (0.79, 0.875, 0.804), (0.81, 0.895, 0.83), metal)]
    # 包角：只剩左前一只（右前那只丢了）
    parts += [brass("lid_corner_top", (0.1, 1.2, 0.73), (0.17, 1.203, 0.8), metal),
              brass("lid_corner_front", (0.1, 1.12, 0.8), (0.17, 1.2, 0.803), metal),
              brass("lid_corner_side", (0.097, 1.12, 0.73), (0.1, 1.2, 0.8), metal)]
    return join("lid", parts)


def make_base(body, gold, metal):
    """底座：带线脚的台座（开燕尾槽和两个方榫眼）；后板两块薄板 + 穿带；前面两只包角。"""
    slab = plank("base_slab", (0.0, 0.0, 0.0), (1.6, 0.2, 0.8), 0.0, 0.016)
    groove = prism("base_groove", [(0.1 - 0.003, -0.01), (0.383, -0.01), (0.302, 0.21), (0.1 - 0.003, 0.21)],
                   "xy", (0.1, 0.82))
    boolean(slab, groove)
    for c0, c1 in [((13, 0, 2), (14, 1, 2)), ((13, 0, 5), (14, 1, 6))]:
        glo, ghi = cells_to_bounds(c0, c1)
        boolean(slab, cuboid("base_hole", glo - Vector((0, 0.01, 0)), ghi + Vector((0, 0.01, 0))))
    # 线脚：顶面前、左、右三边退一道台阶
    for lo, hi in [((-0.01, 0.17, 0.788), (1.61, 0.21, 0.81)),
                   ((-0.01, 0.17, -0.01), (0.012, 0.21, 0.81)),
                   ((1.588, 0.17, -0.01), (1.61, 0.21, 0.81))]:
        boolean(slab, cuboid("base_step", lo, hi))
    lines = straight_line(2, 0.8, 1, 0, (0.07, 1.53), 0.12)
    finish(slab, "x", body, gold, lines, strength=0.0, bevel_w=0.003)
    parts = [slab]
    for i, (y0, y1) in enumerate([(0.2, 0.65), (0.65, 1.1)]):
        p = plank("base_back%d" % i, (0.3, y0, 0.0), (1.3, y1, PANEL))
        finish(p, "x", body, gold)
        parts.append(p)
    for i, (x0, x1) in enumerate([(0.4, 0.46), (1.14, 1.2)]):
        b = plank("base_batten%d" % i, (x0, 0.22, PANEL), (x1, 1.08, PANEL + 0.04))
        finish(b, "y", body, gold, strength=0.4)
        parts.append(b)
    # 提环挪到底座两头（底座不动，不会泄露侧板朝向）
    for x_face, sgn in ((0.0, -1), (1.6, 1)):
        plate = cylinder("base_ring_plate", (x_face + sgn * 0.002, 0.11, 0.4), 0.03, "x", 0.004)
        give(plate, metal)
        hoop = ring("base_ring", (x_face + sgn * 0.008, 0.075, 0.4), 0.036, 0.0042)
        give(hoop, metal)
        parts += [plate, hoop]
    for xs, side_x in [((0.0, 0.07), (-0.003, 0.0)), ((1.53, 1.6), (1.6, 1.603))]:
        parts += [brass("base_corner_f", (xs[0], 0.02, 0.8), (xs[1], 0.165, 0.803), metal),
                  brass("base_corner_s", (side_x[0], 0.02, 0.73), (side_x[1], 0.165, 0.8), metal)]
    return join("base", parts)


# --- 烘焙贴图 ---------------------------------------------------------------

EXPORT_METALLIC = {"body": 0.0, "metal": 0.85, "gold": 0.6}


def unwrap(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.003)
    bpy.ops.object.mode_set(mode="OBJECT")


def bake_piece(obj, res, tex_dir):
    """各材质槽的程序化材质 → 共用一套 颜色 / 法线 / 粗糙度 贴图；再换成 glTF 认得的导出材质。"""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 4
    for o in scene.objects:
        o.hide_render = o is not obj
    unwrap(obj)
    bake_mats = [s.material for s in obj.material_slots]
    nodes = []
    for m in bake_mats:
        node = m.node_tree.nodes.new("ShaderNodeTexImage")
        m.node_tree.nodes.active = node
        nodes.append(node)
    images = {}
    for kind, bake_type in (("color", "DIFFUSE"), ("normal", "NORMAL"), ("rough", "ROUGHNESS")):
        img = bpy.data.images.new("%s_%s" % (obj.name, kind), res, res)
        if kind != "color":
            img.colorspace_settings.name = "Non-Color"
        for node in nodes:
            node.image = img
        if bake_type == "DIFFUSE":
            bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"}, margin=8)
        elif bake_type == "NORMAL":
            bpy.ops.object.bake(type="NORMAL", normal_space="TANGENT", margin=8)
        else:
            bpy.ops.object.bake(type="ROUGHNESS", margin=8)
        img.filepath_raw = os.path.join(tex_dir, "box_%s_%s.png" % (obj.name, kind))
        img.file_format = "PNG"
        img.save()
        images[kind] = img
    for m, node in zip(bake_mats, nodes):
        m.node_tree.nodes.remove(node)
    for i, m in enumerate(bake_mats):
        mat = bpy.data.materials.new("box_%s_%s_%d" % (obj.name, m["kind"], i))
        mat.use_nodes = True
        mt = mat.node_tree
        bsdf = mt.nodes["Principled BSDF"]
        bsdf.inputs["Metallic"].default_value = EXPORT_METALLIC[m["kind"]]
        tc = mt.nodes.new("ShaderNodeTexImage")
        tc.image = images["color"]
        mt.links.new(tc.outputs["Color"], bsdf.inputs["Base Color"])
        tr = mt.nodes.new("ShaderNodeTexImage")
        tr.image = images["rough"]
        sep = mt.nodes.new("ShaderNodeSeparateColor")
        mt.links.new(tr.outputs["Color"], sep.inputs["Color"])
        mt.links.new(sep.outputs["Green"], bsdf.inputs["Roughness"])
        tn = mt.nodes.new("ShaderNodeTexImage")
        tn.image = images["normal"]
        nm = mt.nodes.new("ShaderNodeNormalMap")
        mt.links.new(tn.outputs["Color"], nm.inputs["Color"])
        mt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
        obj.material_slots[i].material = mat
    for o in scene.objects:
        o.hide_render = False
    print("[box_model] baked", obj.name)


# --- 导出与预览 -------------------------------------------------------------

def export(obj, path):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_format="GLB",
                              export_apply=True, export_yup=True, export_image_format="AUTO")


def setup_preview():
    scene = bpy.context.scene
    for engine in ("BLENDER_EEVEE_NEXT", "BLENDER_EEVEE"):
        try:
            scene.render.engine = engine
            break
        except TypeError:
            continue
    scene.view_settings.view_transform = "Standard"
    scene.render.resolution_x = 1600
    scene.render.resolution_y = 1000
    world = bpy.data.worlds.new("bg")
    world.use_nodes = True
    world.node_tree.nodes["Background"].inputs["Color"].default_value = (0.05, 0.045, 0.04, 1.0)
    world.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.8
    scene.world = world
    sun = bpy.data.objects.new("sun", bpy.data.lights.new("sun", "SUN"))
    sun.data.energy = 2.6
    sun.rotation_euler = (math.radians(50), math.radians(10), math.radians(35))
    scene.collection.objects.link(sun)
    fill = bpy.data.objects.new("fill", bpy.data.lights.new("fill", "AREA"))
    fill.data.energy = 120.0
    fill.data.size = 3.0
    fill.location = (-1.5, -2.0, 1.5)
    scene.collection.objects.link(fill)
    bpy.ops.mesh.primitive_plane_add(size=8, location=(0.8, -0.4, -0.001))
    table = bpy.context.active_object
    tmat = bpy.data.materials.new("table")
    tmat.use_nodes = True
    tmat.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (0.08, 0.06, 0.045, 1)
    give(table, tmat)
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    target = bpy.data.objects.new("target", None)
    scene.collection.objects.link(target)
    con = cam.constraints.new("TRACK_TO")
    con.target = target
    con.track_axis = "TRACK_NEGATIVE_Z"
    con.up_axis = "UP_Y"
    return cam, target


def render(path, cam, target, cam_loc, look_at, lens=50):
    cam.location = cam_loc
    target.location = look_at
    cam.data.lens = lens
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    os.makedirs(OUT_DIR, exist_ok=True)
    tex_dir = PREVIEW_DIR or os.path.join(bpy.app.tempdir, "box_tex")
    os.makedirs(tex_dir, exist_ok=True)
    global RAW_MAT
    RAW_MAT = body_material("raw_break", "X", 1.7, finish="wood")
    gold = gold_material("gold_line")
    metal = metal_material("old_brass")
    def bodies(tag, tone):
        # Godot 木纹方向 → Blender 物体坐标轴
        return {g: body_material("body_%s_%s" % (tag, g), b, tone) for g, b in (("x", "X"), ("y", "Z"), ("z", "Y"))}

    objs = {
        "base": (make_base(bodies("base", 0.75), gold, metal), BASE_TEX_RES),
        "left": (make_wall("left", bodies("left", 1.0), gold, metal), TEX_RES),
        "right": (make_wall("right", bodies("right", 0.95), gold, metal), TEX_RES),
        "lid": (make_lid(bodies("lid", 0.92), gold, metal), TEX_RES),
    }
    for name, (obj, res) in objs.items():
        bake_piece(obj, res, tex_dir)
        export(obj, os.path.join(OUT_DIR, "box_%s.glb" % name))
        print("[box_model] exported", name, len(obj.data.polygons), "faces")
    if PREVIEW_DIR:
        o = {k: v[0] for k, v in objs.items()}
        cam, target = setup_preview()
        center = Vector((0.8, -0.4, 0.55))
        render(os.path.join(PREVIEW_DIR, "box_assembled.png"), cam, target,
               center + Vector((1.9, -2.9, 1.7)), center)
        render(os.path.join(PREVIEW_DIR, "box_closeup.png"), cam, target,
               Vector((0.35, -2.0, 1.25)), Vector((0.6, -0.8, 0.9)), lens=55)
        o["lid"].location += Vector((0.15, -0.25, 0.55))
        o["left"].location += Vector((-0.55, -0.2, 0.0))
        o["right"].location += Vector((0.55, -0.2, 0.0))
        render(os.path.join(PREVIEW_DIR, "box_exploded.png"), cam, target,
               center + Vector((2.3, -3.4, 2.0)), center + Vector((0, 0, 0.15)))
        render(os.path.join(PREVIEW_DIR, "box_exploded_back.png"), cam, target,
               center + Vector((-2.3, 3.0, 1.6)), center + Vector((0, 0, 0.15)))
        print("[box_model] previews in", PREVIEW_DIR)


main()
