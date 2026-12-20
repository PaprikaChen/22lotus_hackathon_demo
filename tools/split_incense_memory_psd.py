"""Split the two incense-memory PSDs into per-layer PNGs.

Each layer is cropped to its non-transparent bounds at the original
resolution (no scaling, layer opacity NOT baked) and a layout JSON records
the PSD canvas position so the pieces can be re-stacked in Godot.

Usage: python -I tools/split_incense_memory_psd.py <project_root> <香炉回忆画面总.psd> <香炉回忆地图.psd> [--overwrite]

Without --overwrite the script refuses to replace files that already exist.
"""
import json
import os
import sys

from psd_tools import PSDImage

OVERWRITE = "--overwrite" in sys.argv
sys.argv = [a for a in sys.argv if a != "--overwrite"]
ROOT = sys.argv[1]
FRAMES_PSD = sys.argv[2]
MAP_PSD = sys.argv[3]

BG = "assets/art/backgrounds/incense_memory"
AMB = "assets/art/sprites/ambient/incense_memory"
INT = "assets/art/sprites/interactables/incense_memory"
LN = "assets/art/sprites/liniang"
CG = "assets/art/cg/incense_memory"

# key: "group/.../layer#occurrence" (occurrence counts duplicate paths, from bottom)
MAP_FILES = {
    "背景#0": f"{BG}/background_white_hidden.png",
    "背景#1": f"{BG}/background.png",
    "远景-栏杆倒影#0": f"{BG}/far_railing_reflection.png",
    "远景水面#0": f"{BG}/far_water.png",
    "远景-鱼/图层 27#0": f"{AMB}/fish_01.png",
    "远景-鱼/图层 28#0": f"{AMB}/fish_02.png",
    "远景-鱼/图层 29#0": f"{AMB}/fish_03.png",
    "远景-鱼/图层 30#0": f"{AMB}/fish_04.png",
    "远景-鱼/图层 31#0": f"{AMB}/fish_05.png",
    "远景-水面波光#0": f"{BG}/far_water_sparkle.png",
    "远景-墙面#0": f"{BG}/far_wall.png",
    "布条花窗#0": f"{INT}/window_prayer_cloth.png",
    "木马花窗#0": f"{INT}/window_wooden_horse.png",
    "香炉花窗#0": f"{INT}/window_incense_burner.png",
    "丽娘#0": f"{LN}/incense_memory_pose.png",
    "中景-云雾（可运动#0": f"{AMB}/mid_cloud.png",
    "前景-栏杆#0": f"{BG}/front_railing.png",
    "前景-屋檐#0": f"{BG}/front_eaves.png",
    "云雾（可安骨骼运动/6#0": f"{AMB}/cloud_06.png",
    "云雾（可安骨骼运动/4#0": f"{AMB}/cloud_04.png",
    "云雾（可安骨骼运动/3#0": f"{AMB}/cloud_03.png",
    "云雾（可安骨骼运动/2#0": f"{AMB}/cloud_02.png",
    "云雾（可安骨骼运动/云雾1#0": f"{AMB}/cloud_01.png",
    "覆盖滤镜#0": f"{BG}/overlay_filter.png",
}

PC = f"{CG}/prayer_cloth"
WH = f"{CG}/wooden_horse"
IB = f"{CG}/incense_burner"
FRAME_FILES = {
    "背景#0": f"{CG}/background_white.png",
    # 布条记忆 -> PrayerClothMemory (岁安绦)
    "布条记忆/背景#0": f"{PC}/background.png",
    "布条记忆/树枝#0": f"{PC}/branch.png",
    "布条记忆/木条#0": f"{PC}/wood_strip_01.png",
    "布条记忆/木条2#0": f"{PC}/wood_strip_02.png",
    "布条记忆/丽娘脚底凳子#0": f"{PC}/liniang_footstool.png",
    "布条记忆/小凳子#0": f"{PC}/small_stool.png",
    "布条记忆/丽娘左腿#0": f"{PC}/liniang_leg_left.png",
    "布条记忆/春香内手臂#0": f"{PC}/chunxiang_arm_inner.png",
    "布条记忆/丽娘右腿#0": f"{PC}/liniang_leg_right.png",
    "布条记忆/丽娘身体#0": f"{PC}/liniang_body.png",
    "布条记忆/春香内腿#0": f"{PC}/chunxiang_leg_inner.png",
    "布条记忆/春香外腿#0": f"{PC}/chunxiang_leg_outer.png",
    "布条记忆/春香身体#0": f"{PC}/chunxiang_body.png",
    "布条记忆/春香外胳膊#0": f"{PC}/chunxiang_arm_outer.png",
    "布条记忆/布条花窗#0": f"{PC}/window_frame.png",
    # 木马记忆 -> WoodenHorseMemory
    "木马记忆/背景#0": f"{WH}/background.png",
    "木马记忆/丽娘腿#0": f"{WH}/liniang_legs.png",
    "木马记忆/丽娘左胳膊#0": f"{WH}/liniang_arm_left.png",
    "木马记忆/丽娘身体#0": f"{WH}/liniang_body.png",
    "木马记忆/丽娘右胳膊#0": f"{WH}/liniang_arm_right.png",
    "木马记忆/木马#0": f"{WH}/wooden_horse.png",
    "木马记忆/木马完整的#0": f"{WH}/wooden_horse_whole.png",
    "木马记忆/春香头#0": f"{WH}/chunxiang_head.png",
    "木马记忆/春香身体#0": f"{WH}/chunxiang_body.png",
    "木马记忆/花窗#0": f"{WH}/window_frame.png",
    # 香炉记忆 -> IncenseMemory
    "香炉记忆/背景#0": f"{IB}/background.png",
    "香炉记忆/春香#0": f"{IB}/chunxiang.png",
    "香炉记忆/丽娘内腿#0": f"{IB}/liniang_leg_inner.png",
    "香炉记忆/凳子#0": f"{IB}/stool.png",
    "香炉记忆/外腿脚#0": f"{IB}/liniang_foot_outer.png",
    "香炉记忆/丽娘外腿#0": f"{IB}/liniang_leg_outer.png",
    "香炉记忆/丽娘身体#0": f"{IB}/liniang_body.png",
    "香炉记忆/桌子#0": f"{IB}/table.png",
    "香炉记忆/香炉#0": f"{IB}/incense_burner.png",
    "香炉记忆/丽娘外胳膊#0": f"{IB}/liniang_arm_outer.png",
    "香炉记忆/花窗#0": f"{IB}/window_frame.png",
}


def blend_key(layer) -> str:
    value = layer.blend_mode.value
    return value.decode("ascii").strip() if isinstance(value, bytes) else str(value)


def collect(psd):
    """Yield (key, layer, groups, group_visible) bottom-to-top."""
    seen: dict[str, int] = {}
    out = []

    def walk(layers, groups, groups_visible):
        for layer in layers:
            if layer.is_group():
                if layer.opacity != 255:
                    raise SystemExit(f"group {layer.name!r} has opacity {layer.opacity}; not handled")
                walk(layer, groups + [layer.name], groups_visible and layer.visible)
                continue
            path = "/".join(groups + [layer.name])
            n = seen.get(path, 0)
            seen[path] = n + 1
            out.append((f"{path}#{n}", layer, groups, groups_visible))

    walk(psd, [], True)
    return out


def export(psd_path, files, layout_rel, note, mark_above_player):
    psd = PSDImage.open(psd_path)
    items = collect(psd)
    keys = [k for k, *_ in items]
    missing = [k for k in keys if k not in files]
    extra = [k for k in files if k not in keys]
    if missing or extra:
        raise SystemExit(f"mapping mismatch for {psd_path}: missing={missing} extra={extra}")
    targets = list(files.values())
    if len(set(targets)) != len(targets):
        raise SystemExit("duplicate output paths")
    for rel in targets + [layout_rel]:
        if not OVERWRITE and os.path.exists(os.path.join(ROOT, rel)):
            raise SystemExit(f"refusing to overwrite existing file: {rel}")

    player_index = None
    if mark_above_player:
        player_index = keys.index(mark_above_player)

    entries = []
    empty = []
    for stack_index, (key, layer, groups, groups_visible) in enumerate(items):
        img = layer.topil()
        if img is None:
            empty.append(key)
            continue
        left, top = layer.left, layer.top
        if img.mode == "RGBA":
            bbox = img.getchannel("A").getbbox()
        else:
            bbox = (0, 0, img.width, img.height)
        if bbox is None:
            empty.append(key)
            continue
        crop = img.crop(bbox)
        rel = files[key]
        dst = os.path.join(ROOT, rel)
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        crop.save(dst, "PNG")
        entry = {
            "file": "res://" + rel,
            "psd_layer": layer.name,
            "groups": groups,
            "stack_index": stack_index,
            "source_visible": bool(layer.visible),
            "group_visible": bool(groups_visible),
            "psd_opacity": layer.opacity / 255.0,
            "opacity_baked": False,
            "blend_mode": blend_key(layer),
            "canvas_pos": [left + bbox[0], top + bbox[1]],
            "size": [crop.width, crop.height],
        }
        if player_index is not None:
            entry["above_player"] = stack_index > player_index
        entries.append(entry)
        print(f"{stack_index:2d} {key:28s} -> {rel} {entry['canvas_pos']} {entry['size']} {crop.mode}")

    layout = {
        "source": os.path.basename(psd_path),
        "canvas": [psd.width, psd.height],
        "texture_scale": 1.0,
        "coordinate_system": "Top-left of the original PSD canvas, in unscaled pixels. Stack index increases from bottom to top.",
        "note": note,
        "entries": entries,
        "empty_layers": empty,
    }
    with open(os.path.join(ROOT, layout_rel), "w", encoding="utf-8", newline="\n") as fh:
        json.dump(layout, fh, ensure_ascii=False, indent=2)
        fh.write("\n")
    print("layout ->", layout_rel, len(entries), "entries", "empty:", empty)


export(
    MAP_PSD,
    MAP_FILES,
    f"{BG}/incense_memory_map_layout.json",
    "香炉回忆关卡地图。图层透明度未烘焙，按 psd_opacity 设 modulate.a；"
    "blend_mode=over 的覆盖滤镜需要叠加（Overlay）shader 才能还原。"
    "above_player=true 表示在 PSD 里压在丽娘图层上面。",
    "丽娘#0",
)
export(
    FRAMES_PSD,
    FRAME_FILES,
    f"{CG}/incense_memory_frames_layout.json",
    "香炉回忆三段回忆画面（布条=岁安绦/PrayerClothMemory、木马/WoodenHorseMemory、香炉/IncenseMemory）。"
    "PSD 里木马、香炉两组整组隐藏（group_visible=false），只是画师一次只显示一段；"
    "木马完整的 图层本身隐藏（source_visible=false）。图层透明度未烘焙。",
    None,
)
