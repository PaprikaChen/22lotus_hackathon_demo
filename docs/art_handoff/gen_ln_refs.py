# Builds ln_boss_refs.html: a local reference board that hotlinks Little Nightmares wiki images (nothing is downloaded).
import html
B = "https://static.wikia.nocookie.net/littlenightmares/images/"
G = "https://littlenightmares.fandom.com/wiki/"
groups = [
 ("看门人 Janitor（一代）", "盲眼、超长手臂、伸进缝里摸索；身体不动，手先过来", G+"The_Janitor/Gallery", [
  ("2/21/Janitor_Concept_art.png","设定图"),
  ("4/43/Creep.png","设定图：在巢穴里"),
  ("f/f2/JanitorChaseStaircase.png","设定图：楼梯追逐"),
  ("e/ec/Janitor_model_ref_by_thecreatorseye.jpg","模型三视图（同人整理）"),
  ("b/b9/TheJanitor2.jpg","游戏截图：靠听觉找人"),
  ("b/b3/TheJanitor3.jpg","游戏截图：追逐"),
  ("5/5b/Lairjanitorreach.png","游戏截图：伸手摸索"),
  ("8/8b/Janitorinthedark.jpg","游戏截图：暗处剪影"),
 ]),
 ("双胞胎厨师（一代）", "下人制服、脸像蒙了一层皮、步态笨重摇晃", G+"Concept_Art_for_Little_Nightmares", [
  ("5/56/Chefs-Concept-Art.png","设定图"),
  ("0/00/ThreeChefs.png","设定图：三个厨师"),
  ("0/0f/KitchenConceptArt_%281%29.png","设定图：厨房"),
 ]),
 ("老师 Teacher（二代）", "脖子极长、探过来找人", G+"The_Teacher/Gallery", [
  ("d/d3/EarlyTeacher.jpg","早期设定图"),
  ("7/7a/TeacherConceptArt.jpg","设定图"),
  ("d/d3/H3RPxOLx1v8.jpg","设定图：教室"),
  ("4/45/Little_nightmares_2_the_teacher_ref_sheet_by_thecreatorseye_def3nc0.png","模型三视图（同人整理）"),
  ("2/2a/Teachersilhouette.jpg","游戏截图：第一次出现只见剪影"),
  ("9/9a/Teacherlooking.jpg","游戏截图：伸脖子搜房间"),
  ("f/f0/Teacherlibrary1.jpg","游戏截图：伸脖子抓人"),
  ("f/f7/Teacher%27sShadow.jpg","游戏截图：影子逼近"),
 ]),
 ("医生 Doctor（二代）", "倒挂天花板爬行、在头顶移动", G+"The_Doctor/Gallery", [
  ("9/94/NEwDlaph2S0.jpg","早期设定图"),
  ("4/4e/OFzvoUcaCOQ.jpg","设定图：在家具堆上爬"),
  ("4/46/GMNpJj7UGuI.jpg","设定图：从堆上爬下"),
  ("0/0b/EU90a6pPesc.jpg","设定图：更多姿态"),
  ("2/26/Little_nightmares_2_the_doctor_ref_sheet_by_thecreatorseye_defcuuu.png","模型三视图（同人整理）"),
  ("4/4e/Doctordemo.jpg","游戏截图：倒挂在两排架子间"),
  ("0/05/Doctorvent.jpg","游戏截图：在天花板移动"),
  ("6/61/Doctorchase.jpg","游戏截图：追逐"),
 ]),
 ("瘦长男 Thin Man（二代）", "帽子长外套、看不清脸、闪烁出现；最接近“鬼魂”", G+"The_Thin_Man/Gallery", [
  ("0/05/DjKpoZYuLyo.jpg","设定图：角色与机制"),
  ("c/cb/EFnHyXn22-c.jpg","设定图：追逐"),
  ("b/b1/Qg0pZ6im4Is.jpg","设定图：电梯"),
  ("5/5a/Petrus-johansson-collected-concepts-artstation.jpg","设定图合集（Petrus Johansson）"),
  ("6/6b/87217235-7F73-4CEC-84A4-52F6835FED6A.jpeg","模型三视图（同人整理）"),
  ("e/eb/Thinmanhallway.jpg","游戏截图：走廊里走来"),
  ("a/a4/Thinmanchase.jpg","游戏截图：追逐"),
  ("e/e1/Thin_Man_Exits_TV.gif","游戏动图：从电视里出来"),
 ]),
 ("其他：影子相关", "和墙上影子的设定有关，顺带收进来", G+"Concept_Art_for_Little_Nightmares", [
  ("5/5b/Shadow-Children-Concept-Art.png","设定图：影子孩子"),
  ("c/c0/Geisha%27s_reflection_concept_art.jpg","设定图：夫人镜中倒影"),
 ]),
]
def full(p): return B+p+"/revision/latest"
def thumb(p): return full(p) if p.endswith(".gif") else B+p+"/revision/latest/scale-to-width-down/640"
out = ["""<!doctype html><html lang="zh"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<meta name="referrer" content="no-referrer"><title>家丁鬼魂参考图墙</title><style>
body{margin:0;background:#16151a;color:#e8e4dc;font:15px/1.5 "Microsoft YaHei",sans-serif;padding:24px}
h1{font-size:22px;margin:0 0 4px}p.note{color:#a59f94;margin:0 0 24px;font-size:13px}
h2{font-size:18px;margin:32px 0 2px}h2 a{color:#c9a46a;font-size:13px;margin-left:8px}.why{color:#b8b1a5;margin:0 0 12px}
.grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(280px,1fr));gap:12px}
figure{margin:0;background:#222027;border-radius:6px;overflow:hidden}figure img{width:100%;height:220px;object-fit:contain;background:#0d0c10;display:block}
figcaption{padding:6px 10px;font-size:13px;color:#cfc8bb}</style></head><body>
<h1>家丁鬼魂外观参考 · 小小梦魇 BOSS</h1>
<p class="note">图片直接引用 Little Nightmares Wiki（版权归 Tarsier / Bandai Namco 及各作者），仅作内部灵感参考，不要放进游戏或对外发布。点图看原图。</p>"""]
for name, why, src, items in groups:
    out.append(f'<h2>{html.escape(name)}<a href="{src}" target="_blank">来源图库 ↗</a></h2><p class="why">{html.escape(why)}</p><div class="grid">')
    for p, cap in items:
        out.append(f'<figure><a href="{full(p)}" target="_blank"><img loading="lazy" src="{thumb(p)}" alt="{html.escape(cap)}"></a><figcaption>{html.escape(cap)}</figcaption></figure>')
    out.append('</div>')
out.append('</body></html>')
open(__file__.replace("gen_ln_refs.py","ln_boss_refs.html"),"w",encoding="utf-8").write("\n".join(out))
