extends StoryDirector
## interior_01 的剧情编排入口。
##
## 目前编排：书案（画中画里点药碗 / 打开的药包 / 没打开的药包）；案上的线索全看过 → 失焦 → 丽娘的一句判断 → 黑幕过渡 →
## 定格 CG 回忆片段 → 黑底解说文字 → 回到书案前；铜镜画中画（看完才放开架子解谜）；
## 架子解谜解开之后露出的那封信；屋里看完之后梦奁里那块木头「醒了」→ 娘的黑屏独白 → 坠墙真相 + 灵堂
## → 安静几秒 → 和离书下闪现的香炉（进皮影戏关的入口）。
## 表现件（FocusBlur / ScreenFade /
## CGSequence / NarrationOverlay）各自只管画面，
## 「什么时候发生什么」全部写在这里（AGENTS.md §5.5）。

signal enter_finished ## 翻窗进屋的黑幕亮完、操作已交还（测试钩子）

const SPEAKER_LINIANG := "丽娘"
## 从 courtyard_04 翻窗进来：那边黑着屏切过来并写下这个 Flag，这里进关先黑、
## 再慢慢亮起；亮完清掉再存档，读档不会重演。
## 与 courtyard_04_story_director.gd 的 FLAG_INTERIOR_ENTER_FADE 必须一致。
const FLAG_ENTER_FADE_PENDING := &"interior_01.enter_fade_pending"
const ENTER_LOCK := &"interior_01_enter"
## 书案：一个大调查点，点开是案面近景的画中画。药碗、打开的药包、没打开的药包各再点开一张细看。
## 案上四处线索（碗里、碗底、打开的药包、撕开药签的药包）全看过才接回忆。
## 三处一次只开放一处：打开的药包 → 没打开的药包 → 药碗（2026-12-24 用户定），见 `_open_next_desk_hotspot()`。
## 回忆看过之后落这个 Flag：之后再调查只出文字，不重播回忆。
const FLAG_MEDICINE_MEMORY_SEEN := &"interior_01.medicine_memory_seen"
## 两种药包都看过。
const FLAG_MEDICINE_PACKETS_SEEN := &"interior_01.medicine_packets_seen"
const FLAG_OPEN_PACKET_SEEN := &"interior_01.open_packet_seen"
## 没打开的药包：“安神花”药签撕下来了，之后再看一直是底下那张“浮游花”。
const FLAG_SEALED_PACKETS_SEEN := &"interior_01.sealed_packets_seen"
const FLAG_BOWL_INSIDE_SEEN := &"interior_01.bowl_inside_seen"
const FLAG_BOWL_BOTTOM_SEEN := &"interior_01.bowl_bottom_seen"
const MEMORY_LOCK := &"medicine_memory"
## 键 = DeskInspectView 里 Hotspots 的节点名。
const DESK_BOWL := &"Bowl"
const DESK_OPEN_PACKET := &"OpenPacket"
const DESK_SEALED_PACKETS := &"SealedPackets"
const BOWL_TEXT := "一只长期盛药的瓷碗。"
## 键 = BowlInspectView 里 Hotspots / Details 的节点名。
const BOWL_INSIDE := &"Inside"
const BOWL_BOTTOM := &"Bottom"
const BOWL_DETAIL_TEXTS := {
	BOWL_INSIDE: "药汁早已干涸，只剩一层暗褐色的药渣。\n药渣间混着细长的花茎与卷曲的叶片，与窗外的浮游花一模一样。",
	BOWL_BOTTOM: "碗底刻着一个“杜”字，是只有府中贵人才能使用的碗。",
}
const OPEN_PACKET_TEXT := "未知的药渣，好像与旁边的药包是同一种。"
const SEALED_PACKETS_TEXT := "贴有“安神花”药签的药包。\n药签下似乎还有东西。"
const SEALED_PACKETS_THOUGHT := "“浮游花”……为何后来又贴上了“安神花”的药签？"
## 屏风后那卷画（母亲画像）：合上的画卷 → 点开 → 簪子 / 衣服 / 落款三处可细看。
const PORTRAIT_LOCK := &"screen_portrait"
## 第一次看画像（2026-12-24 用户定稿）：先出两个选项 → 选第二个多一句过渡 → 画卷缓慢垂下 →
## 三句旁白 → 画像局部调查。之后再看直接是展开的画，不再问。
const PORTRAIT_OPTIONS: Array[String] = ["伸手揭开", "先绕到画前仔细观察"]
const PORTRAIT_OPTION_UNROLL := 0
const PORTRAIT_OUTLINE_TEXT := "画卷装裱用心，保养得当，哪怕此处尘封多年依旧完好如新。"
const PORTRAIT_FACE_TEXT := "画卷中的女子五官清秀，眉眼间透着一股神采奕奕之态。\n看着像极了幼年时梦中陪伴之人。\n往常梦中之人眉眼总是模糊不清，如今终是看清其真实模样。"
## 点开画像上某一处时，下黑边里的说明文字。键 = PortraitInspectView 里 Hotspots / Details 的节点名；
## 一行一屏，空格翻页。
const PORTRAIT_DETAIL_TEXTS := {
	&"Hairpin": "发间戴着一支山鸟簪。\n簪头的山鸟，和前院墙根上刻着的那只很像。",
	&"Clothes": "服饰为便于外出的型制。",
	&"Inscription": "“怀瑾绘云岫于江州初遇之后”。\n这幅画由父亲亲手所绘。\n他们曾经一起在杜府之外的地方生活过。",
}
## 旁白念完丽娘接的话（题字那处第一次另有 PORTRAIT_LINES，不在这里）。
const PORTRAIT_DETAIL_THOUGHTS := {
	&"Clothes": "阿娘好像并非父亲所说的那般缠绵病榻，不出远门。",
}
const LINIANG_LINE := "这碗里是浮游花的药渣。"
## 窗边的石头：点哪一块说哪一块的来处。键 = StonesInspectView 里 Hotspots 的节点名（从左到右），
## Note 是压在小石头底下的纸条，点开换成纸条的近景。
const STONES_LOCK := &"stones_inspect"
const STONE_TEXTS := {
	&"Stone1": "一块来自岷山的石头。",
	&"Stone2": "一块来自江州的石头。",
	&"Stone3": "一块来自雁门关的石头。",
	&"Stone4": "一块来自西岭的石头。",
	&"Note": "纸上写着：【丽娘最喜欢这块。她说这块石头的花纹像一座山脉。】",
}
## 定格动画之后压在黑底上的三段解说。空行 = 分页（NarrationOverlay 的约定），
## 每页各等一次空格。
const EPILOGUE_TEXT := """浮游花者，徒有其艳。将其入药有养心安神之效。

然久服入药，却暗损元气，体渐虚羸，终至沉疴不起。

单恃此药，犹未必致此；然若朝夕相伴、日日亲之……"""

## 铜镜：第一次走近时镜面闪一道反光（MirrorGlint 自己管、自己落 Flag）；调查铜镜 →
## 画中画两帧（镜中的人，第二帧看向右下）交叉淡化 → 一句字幕 → 收起。
## 第一次看完落这个 Flag，架子解谜那个探索点才开放；读档照此恢复。
const FLAG_MIRROR_MEMORY_SEEN := &"interior_01.mirror_memory_seen"
const MIRROR_LOCK := &"mirror_memory"
const MIRROR_LINE := "她好像看向了右下方。过去看看有什么。"

## 架子挪开之后露出的那封信。同样是空行分页，每段各等一次空格。
const FLAG_SHELF_PUZZLE_SOLVED := &"interior_01.shelf_puzzle_solved"
const LETTER_LOCK := &"letter_reading"
const LETTER_INTRO := "架子挪开后出现了一个暗格，里面放着一封信。\n信上的墨迹有深有浅，看上去像是很多个日子慢慢写的。"
const LETTER_TEXT := """

怀瑾亲启：

忆初入杜府，亦雨。君立阶下相候，发梢尽湿，犹先为妾拂雨。彼时便觉，得君如此，云岫之幸。

两载以来，君之待妾，不敢忘，亦不忍忘。此生所爱，来世所念，唯君一人。

妾生于商贾，幼习书算，酬接人事非不通；中馈庶务，亦自信可任。杜门主母，妾非不堪。正以知之，愈知宅院之深。妾尝见市舶司外帆樯如林，闻行商道江海风浪，心辄驰于其间。两载如履薄冰，恐终此身只“杜家主母”四字。

思之再三，有一言积于胸，今日终须告君——"""

## 信的最后一段，先存着、不显示（用户定）：现在信断在“今日终须告君——”，像没写完。
## 要恢复时接回 LETTER_TEXT 末尾（中间空一行），并重新考虑 LETTER_CLOSING。
const LETTER_WITHHELD_ENDING := "妾仍爱君，愿与君相守；愿君许妾，于主母之外，仍得为云岫。"

## 信读完之后压在整屏上的最后两句，各按一次空格，然后收掉信。
const LETTER_CLOSING := "信的最后没写完。"
const LETTER_HIDDEN_NOTE := "纸张保存得很好，看起来放在这个暗格中有很久了。"
## 信收掉之后丽娘说的（只在第一次读完时）。
const LETTER_THOUGHT := "“这难道是阿娘藏起来的和离书……为什么没有写完？”"
## 信读完之后落这个 Flag。
const FLAG_LETTER_READ := &"interior_01.letter_read"

## 木头 → 坠墙真相 → 灵堂（2026-12-23 用户定）。屋里该看的都看过（信、画像、药碗）→
## 梦奁里那块木头进入阶段 4（写着箱子的来历）、响一声、人身上透出金光 → 玩家打开梦奁，在这块木头那页按
## 「拿出来看」→ 箱盖缺口 → 娘的黑屏独白（Cutscenes/MotherMonologue，台词在那个脚本里）→
## 坠墙真相 + 灵堂（Cutscenes/WallTruth）→ 回到屋里。
## 下面的台词终稿归用户。
const MEMORY_TRUNK_FRAGMENT := &"travel_trunk_fragment"
const TRUNK_STAGE_AWAKE := 4
const MEMORY_HAIRPIN := &"mountain_bird_hairpin"
const HAIRPIN_STAGE_MOTHER := 1
## 画卷已经展开过（再看不用重新选、重新展开）；看过题字、认出是娘。
const FLAG_PORTRAIT_UNROLLED := &"interior_01.portrait_unrolled"
const FLAG_PORTRAIT_SEEN := &"interior_01.portrait_seen"
## 簪子、衣服各看过；三处都看过、丽娘也想明白了。
const FLAG_PORTRAIT_HAIRPIN_SEEN := &"interior_01.portrait_hairpin_seen"
const FLAG_PORTRAIT_CLOTHES_SEEN := &"interior_01.portrait_clothes_seen"
const FLAG_PORTRAIT_EXPLORED := &"interior_01.portrait_explored"
const FLAG_FRAGMENT_AWAKE := &"interior_01.fragment_awake"
const FLAG_WALL_TRUTH_SEEN := &"interior_01.wall_truth_seen"
const FRAGMENT_LOCK := &"fragment_awake"
const TRUTH_LOCK := &"wall_truth"
## 看到题字才认出是娘：题字那三句旁白念完，丽娘接着说这句（2026-12-24 用户定，原来是离开时说）。
## 认出之前只开放题字这一处；看衣服时丽娘直接叫“阿娘”，认出之后才开放簪子和衣服。
const PORTRAIT_INSCRIPTION := &"Inscription"
const PORTRAIT_LINES := "“怀瑾绘云岫……”云岫是阿娘的字。"
## 三处都看完之后，还在画前说（只说一次；不看完也不挡后面的进度）。
const PORTRAIT_EXPLORED_LINES := "云岫……云游……原来我娘就是云游。\n这是阿娘的院子……但怎会如此破败？\n阿娘也曾是这般意气飞扬的人，后来怎就一病不起了……"
## 信读完了，画像或药碗还没看过。
const MORE_TO_SEE_LINE := "“这屋里，还有我没看过的东西。”"
const FRAGMENT_WAKE_TEXT := "刚刚捡起的碎片好像有了新的动静。\n（按 Tab 打开梦奁。）"
const FRAGMENT_REMINDER := "按 Tab 打开梦奁"
const FRAGMENT_ACTION := "拿出来看  ▸"
## 娘的独白放完、还黑着的时候。用惊恐立绘（2026-12-24 用户定）。
const MONOLOGUE_AFTER_LINE := "阿娘……"
const LINIANG_SCARED := preload("res://assets/art/sprites/liniang/liniang_portrait_scared.png")
const INCENSE_SCENT_LINE := "“……香的味道。是架子那边。”"

## 和离书下的香炉（2026-12-22 用户定；2026-12-23 改到灵堂之后才出现）：香炉闪现 → 调查 → 丽娘两句 →
## 「是否点燃香炉」→ 点燃、烟起 →「是否进入浮烟回忆」→ 烟漫成白幕、沉成黑 →
## 切到皮影戏关（interior_02）。**它顶替了原来屏风后面那个出口**（用户定），屏风
## 不再能进、也不再有「屏风那里好像有声音」的提示。两处选「否」都只是收框，
## 再调查从没答应的那一步接着问。
const FLAG_INCENSE_LIT := &"interior_01.incense_lit"
const INCENSE_LOCK := &"incense_burner"
const INCENSE_LINES := "“这香炉，何时出现在这里的？”\n“这一次……又是与娘有关的回忆吗？”"
const INCENSE_LIGHT_QUESTION := "是否点燃香炉？"
const INCENSE_ENTER_QUESTION := "是否进入浮烟回忆？"
const YES_NO := ["是", "否"]

@export var dialogue_box_path: NodePath = ^"../DialogueBox"
@export var focus_blur_path: NodePath = ^"../FocusBlur"
## 回忆片段进出、翻窗进屋用的黑幕（ScreenFade 默认就是黑的）。
@export var memory_fade_path: NodePath = ^"../MemoryFade"
@export var cg_sequence_path: NodePath = ^"../CGSequence"
## 定格动画之后那三段黑底文字用的白幕件（底色已在场景里改成黑）。
@export var narration_overlay_path: NodePath = ^"../MemoryNarration"
## 信件用的整屏文字件（底色在场景里调成了纸色）。
@export var letter_overlay_path: NodePath = ^"../LetterOverlay"
@export var medicine_point_path: NodePath = ^"../Props/medicine"
## 书案的画中画，和从它里面点开的三张：药碗（还能点碗里 / 碗底）、打开的药包、没打开的药包（药签能撕）。
@export var desk_view_path: NodePath = ^"../DeskInspectView"
@export var bowl_view_path: NodePath = ^"../BowlInspectView"
@export var packets_view_path: NodePath = ^"../PacketsInspectView"
@export var sealed_view_path: NodePath = ^"../SealedPacketView"
@export var portrait_point_path: NodePath = ^"../Props/ScreenPortrait"
@export var portrait_view_path: NodePath = ^"../PortraitInspectView"
## 屋里屏风上那幅画的两个样子：卷着（没展开过）/ 垂开（展开过）。跟画中画里看到的一致。
@export var portrait_rolled_art_path: NodePath = ^"../Background/Room/PortraitScreen/PortraitRolled"
@export var portrait_unrolled_art_path: NodePath = ^"../Background/Room/PortraitScreen/PortraitUnrolled"
@export_range(0.0, 3.0, 0.05, "suffix:s") var portrait_art_fade: float = 0.6
@export var stones_path: NodePath = ^"../Props/stones"
@export var stones_view_path: NodePath = ^"../StonesInspectView"
## 铜镜调查点、它的画中画（scenes/ui/keyframe_inset_view.tscn）和走近时的反光。
@export var mirror_point_path: NodePath = ^"../Props/MirrorPoint"
@export var mirror_view_path: NodePath = ^"../MirrorInsetView"
@export var mirror_glint_path: NodePath = ^"../Props/MirrorGlint"
## 架子解谜。解开后才放出信件那个探索点。
@export var shelf_puzzle_path: NodePath = ^"../ShelfPuzzle/Puzzle"
## 「查看架子」那个探索点。看过铜镜之前是关掉的。
@export var shelf_trigger_path: NodePath = ^"../ShelfPuzzle/ShelfTrigger"
## 信件探索点。解谜之前它是关掉的（不给提示、不吃交互、不参与碰撞）。
@export var letter_point_path: NodePath = ^"../Props/LetterPoint"
## 和离书下的香炉：画面（incense_burner_art.gd）和调查点。
@export var incense_art_path: NodePath = ^"../Props/IncenseBurner"
@export var incense_point_path: NodePath = ^"../Props/IncenseBurnerPoint"
## 屏风右边原来那只香炉和它的烟（布景）。和离书下那只闪现的同时它们消失，像是香炉自己挪了过去。
@export var screen_censer_paths: Array[NodePath] = [
	^"../Background/Room/PortraitScreen/Censer",
	^"../Background/Room/PortraitScreen/CenserSmoke",
]
## 进浮烟回忆用的幕（ScreenFade，场景里调成白色）。
@export var incense_fade_path: NodePath = ^"../IncenseFade"
## 「进入浮烟回忆」去的那一关：皮影戏。
@export_file("*.tscn") var shadow_play_scene: String = "res://scenes/levels/interior_02.tscn"
## 从灵堂退出来、屋里开始亮起之后多久香炉闪现。留一点，是因为头半秒画面还几乎全黑，闪了也看不见。
@export_range(0.0, 20.0, 0.1, "suffix:s") var incense_appear_delay: float = 0.8
## 人离香炉多远以内算看得见它（手里烛光照得到的地方）。更远的话香炉照样出现，还操作后丽娘说一句闻到了香来指路。
@export_range(50.0, 1400.0, 10.0, "suffix:px") var incense_notice_distance: float = 200.0
## 选「是」进回忆：烟漫成白幕的用时；白幕再沉成黑的用时（皮影戏关从黑里亮起，
## 黑对黑接上，不会白一下硬切成黑）。
@export_range(0.0, 5.0, 0.05, "suffix:s") var incense_to_white_duration: float = 1.6
@export_range(0.0, 5.0, 0.05, "suffix:s") var incense_to_black_duration: float = 0.9
@export var player_path: NodePath = ^"../Player"

@export_group("Wall Truth")
@export var wall_truth_path: NodePath = ^"../Cutscenes/WallTruth"
@export var monologue_path: NodePath = ^"../Cutscenes/MotherMonologue"
@export var lid_gap_view_path: NodePath = ^"../LidGapView"
## 箱盖缺口的金光亮起来之后停多久再接独白（这里没有台词，2026-12-24 用户删掉）。
@export_range(0.0, 5.0, 0.1, "suffix:s") var lid_gap_hold: float = 1.0
## 木头醒来时人身上的金光和木头轻响。
@export var keepsake_glow_path: NodePath = ^"../Player/KeepsakeGlow"
## 木头醒之前要不要先看过画像 / 药碗（信一定要）。
@export var require_portrait: bool = true
@export var require_medicine: bool = true
## 最后一样东西看完之后，停这么久木头才响。
@export_range(0.0, 10.0, 0.1, "suffix:s") var fragment_wake_delay: float = 1.6
## 响到第几声开始，每响一声右上角再提示一次按 Tab。
@export_range(1, 10) var reminder_from_knock: int = 2
## 灵堂沉黑之后再黑多久、用多久亮回屋里。
@export_range(0.0, 5.0, 0.05, "suffix:s") var truth_black_hold: float = 1.2
@export_range(0.0, 5.0, 0.05, "suffix:s") var truth_back_duration: float = 2.4

@export_group("Letter")
## 读信用竖排信笺（VerticalLetterView，占位版）；关掉则回到旧的整屏逐段文字（LetterOverlay）。
@export var use_vertical_letter: bool = true

@export_group("BGM")
## 屋内的常规 BGM。回忆片段期间让位给 MemoryBgm，放完再淡回来。
@export var room_bgm_path: NodePath = ^"../Bgm"
## 定格动画专用的那条音轨。它 autoplay_on_ready = false，只由这里点。
@export var memory_bgm_path: NodePath = ^"../MemoryBgm"
## 木头回忆的音乐：点「拿出来看」就起，箱盖、独白一路放下去，到真相里第一次花屏为止，之后全程没有音乐。
@export var truth_bgm_path: NodePath = ^"../TruthBgm"
## 解释字幕结束之后，这条音轨还要拖多久才开始淡出。
## 字幕一收音乐就停会显得断，留一口气让这段回忆自己散掉。
@export_range(0.0, 10.0, 0.1, "suffix:s") var memory_bgm_tail: float = 3.0

@export_group("Fade Timing")
## 翻窗进屋：黑屏先停这么久，再慢慢亮起。
@export_range(0.0, 5.0, 0.05, "suffix:s") var enter_hold_duration: float = 0.4
## 翻窗进屋：黑幕退开、露出屋内。
@export_range(0.0, 5.0, 0.05, "suffix:s") var enter_fade_in_duration: float = 1.2
## 「渐进黑幕」：刻意比常规过渡慢，让画面一点点沉下去。
@export_range(0.0, 5.0, 0.05, "suffix:s") var to_black_duration: float = 1.6
## 黑幕退开、露出 CG。
@export_range(0.0, 5.0, 0.05, "suffix:s") var reveal_cg_duration: float = 0.8
## 回忆放完，再次沉黑。
@export_range(0.0, 5.0, 0.05, "suffix:s") var cg_out_duration: float = 0.9
## 黑幕退开、露出黑底文字。
@export_range(0.0, 5.0, 0.05, "suffix:s") var reveal_text_duration: float = 0.8
## 文字读完，再次沉黑。
@export_range(0.0, 5.0, 0.05, "suffix:s") var text_out_duration: float = 0.9
## 黑幕退开、回到屋内。
@export_range(0.0, 5.0, 0.05, "suffix:s") var back_to_room_duration: float = 1.2

@onready var _interior: Node = get_node_or_null(level_path)
@onready var _dialogue: Node = get_node_or_null(dialogue_box_path)
@onready var _focus_blur: FocusBlur = get_node_or_null(focus_blur_path) as FocusBlur
@onready var _memory_fade: ScreenFade = get_node_or_null(memory_fade_path) as ScreenFade
@onready var _cg: CGSequence = get_node_or_null(cg_sequence_path) as CGSequence
@onready var _narration: NarrationOverlay = get_node_or_null(narration_overlay_path) as NarrationOverlay
@onready var _letter: NarrationOverlay = get_node_or_null(letter_overlay_path) as NarrationOverlay
@onready var _medicine_point: Interactable = get_node_or_null(medicine_point_path) as Interactable
@onready var _desk_view: CanvasLayer = get_node_or_null(desk_view_path) as CanvasLayer
@onready var _bowl_view: CanvasLayer = get_node_or_null(bowl_view_path) as CanvasLayer
@onready var _packets_view: CanvasLayer = get_node_or_null(packets_view_path) as CanvasLayer
@onready var _sealed_view: CanvasLayer = get_node_or_null(sealed_view_path) as CanvasLayer
@onready var _portrait_point: Interactable = get_node_or_null(portrait_point_path) as Interactable
@onready var _portrait_view: CanvasLayer = get_node_or_null(portrait_view_path) as CanvasLayer
@onready var _portrait_rolled_art: CanvasItem = get_node_or_null(portrait_rolled_art_path) as CanvasItem
@onready var _portrait_unrolled_art: CanvasItem = get_node_or_null(portrait_unrolled_art_path) as CanvasItem
@onready var _stones: Interactable = get_node_or_null(stones_path) as Interactable
@onready var _stones_view: CanvasLayer = get_node_or_null(stones_view_path) as CanvasLayer
@onready var _mirror_point: Interactable = get_node_or_null(mirror_point_path) as Interactable
@onready var _mirror_view: CanvasLayer = get_node_or_null(mirror_view_path) as CanvasLayer
@onready var _mirror_glint: Node2D = get_node_or_null(mirror_glint_path) as Node2D
@onready var _shelf_puzzle: SequencePuzzle = get_node_or_null(shelf_puzzle_path) as SequencePuzzle
@onready var _shelf_trigger: Interactable = get_node_or_null(shelf_trigger_path) as Interactable
@onready var _letter_point: Interactable = get_node_or_null(letter_point_path) as Interactable
@onready var _incense_art: Node2D = get_node_or_null(incense_art_path) as Node2D
@onready var _incense_point: Interactable = get_node_or_null(incense_point_path) as Interactable
@onready var _incense_fade: ScreenFade = get_node_or_null(incense_fade_path) as ScreenFade
@onready var _wall_truth: Cutscene = get_node_or_null(wall_truth_path) as Cutscene
@onready var _monologue: Node = get_node_or_null(monologue_path)
@onready var _lid_gap_view: CanvasLayer = get_node_or_null(lid_gap_view_path) as CanvasLayer
@onready var _keepsake_glow: Node = get_node_or_null(keepsake_glow_path)
@onready var _room_bgm: LevelBgm = get_node_or_null(room_bgm_path) as LevelBgm
@onready var _memory_bgm: LevelBgm = get_node_or_null(memory_bgm_path) as LevelBgm
@onready var _truth_bgm: LevelBgm = get_node_or_null(truth_bgm_path) as LevelBgm
@onready var _player: Node = get_node_or_null(player_path)

## 演出进行中：期间再次触发直接忽略，别让两段演出叠在一起。
var _playing: bool = false
var _stones_playing: bool = false
var _portrait_playing: bool = false
var _mirror_playing: bool = false
var _incense_playing: bool = false
## 木头正要醒（等停顿、等玩家空下来）；真相正在演。
var _waking_fragment: bool = false
var _truth_playing: bool = false
## 竖排信笺：代码里建，不进 .tscn（占位阶段方便整体撤换）。
var _letter_view: VerticalLetterView = null


func _connect_actors() -> void:
	if _medicine_point != null:
		_medicine_point.interacted.connect(_on_medicine_desk_examined)
	if _desk_view != null:
		_desk_view.connect(&"hotspot_pressed", _on_desk_hotspot_pressed)
	if _bowl_view != null:
		_bowl_view.connect(&"detail_shown", _on_bowl_detail_shown)
	if _stones != null:
		_stones.interacted.connect(_on_stones_examined)
	if _stones_view != null:
		_stones_view.connect(&"hotspot_pressed", _on_stone_pressed)
		_stones_view.connect(&"detail_shown", _on_stone_pressed)
	if _portrait_point != null:
		_portrait_point.interacted.connect(_on_portrait_examined)
	if _portrait_view != null:
		_portrait_view.connect(&"detail_shown", _on_portrait_detail_shown)
		_portrait_view.connect(&"cover_pressed", _on_portrait_cover_pressed)
	if _mirror_point != null:
		_mirror_point.interacted.connect(_on_mirror_examined)
	if _shelf_puzzle != null:
		_shelf_puzzle.solved.connect(_on_shelf_puzzle_solved)
	if _letter_point != null:
		_letter_point.interacted.connect(_on_letter_examined)
	if _incense_point != null:
		_incense_point.interacted.connect(_on_incense_examined)
	if _keepsake_glow != null:
		_keepsake_glow.connect(&"knocked", _on_keepsake_knocked)
	if use_vertical_letter:
		_letter_view = VerticalLetterView.new()
		_letter_view.name = "VerticalLetter"
		add_child(_letter_view)


## 信件探索点跟着解谜 Flag 走：读档进关和现场解开都经过同一个函数。
func _restore_story_state() -> void:
	_apply_medicine_desk_unread()
	_apply_portrait_unread()
	_apply_portrait_art(0.0)
	_apply_mirror_availability()
	_apply_shelf_trigger_availability()
	_apply_letter_point_availability()
	_apply_incense_burner()
	# 第一帧就要是黑的，不然切过来会先闪一下屋内。
	if StoryFlagManager.has_flag(FLAG_ENTER_FADE_PENDING) and _memory_fade != null:
		_memory_fade.set_opaque(true)


func _on_story_ready() -> void:
	if StoryFlagManager.has_flag(FLAG_ENTER_FADE_PENDING):
		_play_enter()
		return
	# 读档：木头已经醒了、还没去看 → 接着发光（先不响）；该醒没来得及醒就退出了 → 补上。
	if StoryFlagManager.has_flag(FLAG_FRAGMENT_AWAKE):
		if not StoryFlagManager.has_flag(FLAG_WALL_TRUTH_SEEN):
			_arm_fragment(false)
	else:
		_try_wake_fragment()
	if _interior != null and _interior.has_method("autosave"):
		_interior.call("autosave")


## 翻窗进屋：黑屏停一拍 → 慢慢亮起。全程锁输入，亮完清 Flag、存档、还输入。
func _play_enter() -> void:
	_lock_player_with(ENTER_LOCK)
	if enter_hold_duration > 0.0:
		await get_tree().create_timer(enter_hold_duration, true, false, true).timeout
	if _memory_fade != null:
		await _memory_fade.fade_in(enter_fade_in_duration)
	StoryFlagManager.clear_flag(FLAG_ENTER_FADE_PENDING)
	if _interior != null and _interior.has_method("autosave"):
		_interior.call("autosave")
	_unlock_player_with(ENTER_LOCK)
	enter_finished.emit()


# --- 窗边的石头 -----------------------------------------------------------------

## 总述由 TextInteractable 已经放进对白框；这里配上大图，字关掉后可以点每块石头和纸条。
func _on_stones_examined(_player_node: Node) -> void:
	if _stones_playing or _stones_view == null:
		return
	_stones_playing = true
	_lock_player_with(STONES_LOCK)
	_stones_view.call("open", false)
	await _wait_dialogue_closed()
	await _inspect_until_leave(_stones_view)
	_unlock_player_with(STONES_LOCK)
	_stones_playing = false


func _on_stone_pressed(id: StringName) -> void:
	await _say_in_view(_stones_view, STONE_TEXTS[id])


## 细看中途插一段话：说的时候不收点击和离开键，说完接着看。
func _say_in_view(view: CanvasLayer, text: String, speaker: String = "") -> void:
	view.call("pause_inspecting")
	await _say(text, speaker)
	view.call("begin_inspecting")


# --- 书案：药碗、药包 → 浮游花回忆 --------------------------------------------------

## 案面近景的画中画，一直开着直到玩家离开；药碗、药包从里面点开，看完回到案前。
func _on_medicine_desk_examined(_player_node: Node) -> void:
	if _playing or _desk_view == null:
		return
	_playing = true
	_lock_player()
	_open_next_desk_hotspot()
	_desk_view.call("open", false)
	await _inspect_until_leave(_desk_view)
	_apply_medicine_desk_unread()
	_unlock_player()
	_playing = false
	_try_wake_fragment()


func _on_desk_hotspot_pressed(id: StringName) -> void:
	_desk_view.call("pause_inspecting")
	match id:
		DESK_BOWL:
			await _examine_bowl()
		DESK_OPEN_PACKET:
			await _examine_open_packet()
		DESK_SEALED_PACKETS:
			await _examine_sealed_packet()
	if _is_desk_explored() and not StoryFlagManager.has_flag(FLAG_MEDICINE_MEMORY_SEEN):
		await _play_desk_memory()
	_open_next_desk_hotspot()
	_desk_view.call("begin_inspecting")


## 案上只留现在轮到的那一处能点，没看完就一直是它；回忆放过之后三处全部开放，随便重看。
func _open_next_desk_hotspot() -> void:
	var only: Array[StringName] = []
	if not StoryFlagManager.has_flag(FLAG_MEDICINE_PACKETS_SEEN):
		only = [DESK_SEALED_PACKETS if StoryFlagManager.has_flag(FLAG_OPEN_PACKET_SEEN) else DESK_OPEN_PACKET]
	elif not StoryFlagManager.has_flag(FLAG_MEDICINE_MEMORY_SEEN):
		only = [DESK_BOWL]
	_desk_view.call("limit_hotspots", only)


func _is_desk_explored() -> bool:
	return StoryFlagManager.has_flag(FLAG_BOWL_INSIDE_SEEN) \
		and StoryFlagManager.has_flag(FLAG_BOWL_BOTTOM_SEEN) \
		and StoryFlagManager.has_flag(FLAG_MEDICINE_PACKETS_SEEN)


## 最后一样线索收起、回到案前之后：失焦 → 丽娘一句 → 回忆，放完还在案前。
func _play_desk_memory() -> void:
	if _focus_blur != null:
		await _focus_blur.pulse()
	await _say(LINIANG_LINE, SPEAKER_LINIANG)
	await _play_memory()
	StoryFlagManager.set_flag(FLAG_MEDICINE_MEMORY_SEEN)
	if _interior != null and _interior.has_method("autosave"):
		_interior.call("autosave")


## 碗的大图和一句旁白同时出；文字关闭后可以点碗里 / 碗底细看，各有各的字，两处都看过才算看全。
func _examine_bowl() -> void:
	if _bowl_view != null:
		_bowl_view.call("open", false)
	await _say(BOWL_TEXT)
	await _inspect_until_leave(_bowl_view)


func _on_bowl_detail_shown(id: StringName) -> void:
	await _say_in_view(_bowl_view, BOWL_DETAIL_TEXTS[id])
	StoryFlagManager.set_flag(FLAG_BOWL_INSIDE_SEEN if id == BOWL_INSIDE else FLAG_BOWL_BOTTOM_SEEN)


## 摊开的药纸和旁白同时出，文字关闭后收起。
func _examine_open_packet() -> void:
	if _packets_view != null:
		_packets_view.call("open", false)
	await _say(OPEN_PACKET_TEXT)
	_mark_packet_seen(FLAG_OPEN_PACKET_SEEN)
	if _packets_view != null:
		await _packets_view.call("close")


## 旁白念完，玩家自己把“安神花”药签撕下来，露出“浮游花”，丽娘才说那句。没撕就离开不算看过。
func _examine_sealed_packet() -> void:
	if _sealed_view == null:
		return
	var peeled := StoryFlagManager.has_flag(FLAG_SEALED_PACKETS_SEEN)
	_sealed_view.call("set_peeled", peeled)
	_sealed_view.call("open", false)
	if not peeled:
		await _say(SEALED_PACKETS_TEXT)
		peeled = await _sealed_view.call("wait_for_peel")
	if peeled:
		_mark_packet_seen(FLAG_SEALED_PACKETS_SEEN)
		await _say(SEALED_PACKETS_THOUGHT, SPEAKER_LINIANG)
	await _sealed_view.call("close")


func _mark_packet_seen(flag: StringName) -> void:
	StoryFlagManager.set_flag(flag)
	if StoryFlagManager.has_flag(FLAG_OPEN_PACKET_SEEN) and StoryFlagManager.has_flag(FLAG_SEALED_PACKETS_SEEN):
		StoryFlagManager.set_flag(FLAG_MEDICINE_PACKETS_SEEN)


## 看过书案、但案上的线索还没看全：调查点继续提示「还有东西」（写法同画像）。
func _apply_medicine_desk_unread() -> void:
	if _medicine_point == null:
		return
	var seen := int(StoryFlagManager.get_value(_medicine_point.inspected_flag, -1))
	if seen >= 0 and not (StoryFlagManager.has_flag(FLAG_MEDICINE_MEMORY_SEEN)
			and StoryFlagManager.has_flag(FLAG_MEDICINE_PACKETS_SEEN)):
		_medicine_point.set_content_revision(seen + 1)


## 黑幕过渡 + 定格 CG。CG 件低于黑幕层，所以顺序是：先全黑 → 让 CG 把底色铺上
## → 黑幕退开露出 CG → 放完 → 再全黑 → 收掉 CG → 黑幕退开回到屋内。
func _play_memory() -> void:
	if _cg == null:
		return
	# 音乐和画面同时开始交接：屋内 BGM 跟着黑幕一起沉下去，回忆的音轨
	# 在还全黑的时候就已经浮起来了，CG 露出来时它正好到位。
	if _room_bgm != null:
		_room_bgm.fade_out(to_black_duration)
	if _memory_bgm != null:
		_memory_bgm.fade_in()
	if _memory_fade != null:
		await _memory_fade.fade_out(to_black_duration)
	# 刻意不 await：play() 会先同步把 CG 的底色和第一张图铺上，
	# 黑幕这时才敢退开，否则中间会闪一下屋内画面。
	_cg.play()
	if _memory_fade != null:
		await _memory_fade.fade_in(reveal_cg_duration)
	await _cg.finished
	if _memory_fade != null:
		await _memory_fade.fade_out(cg_out_duration)
	_cg.close()
	await _play_epilogue_text()
	# 刻意不 await：音乐的尾巴要盖过「回到屋内」这个动作，玩家已经能动了
	# 音还没散完。await 会把回屋硬生生卡住三秒。
	_end_memory_bgm_after_tail()
	if _memory_fade != null:
		await _memory_fade.fade_in(back_to_room_duration)


## 定格动画之后的三段解说：黑底居中文字，空格逐段推进。
## 复用 NarrationOverlay（原本是白幕文字演出件），底色在场景里改成了黑，
## 所以它和前面的 CG、黑幕连成同一块黑。
##
## 进来时画面已经全黑（调用方刚 fade_out），所以先把这块底铺好再让黑幕退开，
## 中间不会闪一下屋内画面——和 CG 那段同一个道理。
func _play_epilogue_text() -> void:
	if _narration == null:
		return
	await _narration.begin_session()
	if _memory_fade != null:
		await _memory_fade.fade_in(reveal_text_duration)
	await _narration.show_line(EPILOGUE_TEXT)
	if _memory_fade != null:
		await _memory_fade.fade_out(text_out_duration)
	await _narration.end_session()


## 解释字幕结束之后再拖 `memory_bgm_tail` 秒，才把回忆音轨交还给屋内 BGM。
## 和 `_play_memory()` 并行跑，不挡回屋的流程。
func _end_memory_bgm_after_tail() -> void:
	if _memory_bgm == null:
		return
	if memory_bgm_tail > 0.0:
		# 最后一个参数 = 忽略 time_scale：DreamGap 的慢时间不该把音乐尾巴拉长。
		await get_tree().create_timer(memory_bgm_tail, true, false, true).timeout
	_memory_bgm.fade_out()
	if _room_bgm != null and not _truth_playing:
		_room_bgm.fade_in()


# --- 屏风后的母亲画像 -----------------------------------------------------------

## 开画中画、锁输入，第一次先选、再展开。看过题字才算认出是娘（见 `_on_portrait_detail_shown()`），
## 离开时结算：手里有山鸟簪的话，簪子进入「母亲佩戴过」那一阶段；存档；看木头该不该醒。
## 没看题字就离开：不算数，调查点继续提示还有东西没看。
func _on_portrait_examined(_player_node: Node) -> void:
	if _portrait_playing or _portrait_view == null:
		return
	_portrait_playing = true
	_lock_player_with(PORTRAIT_LOCK)
	var known := StoryFlagManager.has_flag(FLAG_PORTRAIT_SEEN)
	var explored := StoryFlagManager.has_flag(FLAG_PORTRAIT_EXPLORED)
	var rolled := not known and not StoryFlagManager.has_flag(FLAG_PORTRAIT_UNROLLED)
	var open_first: Array[StringName] = []
	if not known:
		open_first.append(PORTRAIT_INSCRIPTION)
	_portrait_view.call("limit_hotspots", open_first)
	_portrait_view.call("open", false, rolled)
	if rolled:
		if await _ask_options("", PORTRAIT_OPTIONS) == 1:
			await _say(PORTRAIT_OUTLINE_TEXT)
		await _portrait_view.call("open_cover")
		await _say(PORTRAIT_FACE_TEXT)
		StoryFlagManager.set_flag(FLAG_PORTRAIT_UNROLLED)
		_apply_portrait_art(portrait_art_fade)
	await _inspect_until_leave(_portrait_view)
	var recognized := not known and StoryFlagManager.has_flag(FLAG_PORTRAIT_SEEN)
	if recognized and MemoryManager.has_memory(MEMORY_HAIRPIN) \
			and MemoryManager.get_current_stage(MEMORY_HAIRPIN) < HAIRPIN_STAGE_MOTHER:
		MemoryManager.set_memory_stage(MEMORY_HAIRPIN, HAIRPIN_STAGE_MOTHER)
	_apply_portrait_unread()
	_unlock_player_with(PORTRAIT_LOCK)
	_portrait_playing = false
	if recognized or explored != StoryFlagManager.has_flag(FLAG_PORTRAIT_EXPLORED):
		if _interior != null and _interior.has_method("autosave"):
			_interior.call("autosave")
	if recognized:
		_try_wake_fragment()


## 鼠标点合着的画卷 = 揭开：还在选就等于选「伸手揭开」；已经在念过渡句就等于念完了。
## 展开那一步仍由 `_on_portrait_examined()` 接着走。
func _on_portrait_cover_pressed() -> void:
	if _dialogue == null:
		return
	if _dialogue.call("is_choosing"):
		_dialogue.call("select_choice", PORTRAIT_OPTION_UNROLL)
	else:
		_dialogue.call("advance")


## 点开一处特写：旁白 → 丽娘接的话，说完才能点别处或离开，免得跳过去。
## 第一次看到题字认出是娘，说完再开放簪子和衣服；三处都看过，再说一段（只一次）。
func _on_portrait_detail_shown(id: StringName) -> void:
	_portrait_view.call("pause_inspecting")
	await _say(PORTRAIT_DETAIL_TEXTS[id])
	if PORTRAIT_DETAIL_THOUGHTS.has(id):
		await _say(PORTRAIT_DETAIL_THOUGHTS[id], SPEAKER_LINIANG)
	match id:
		PORTRAIT_INSCRIPTION:
			if not StoryFlagManager.has_flag(FLAG_PORTRAIT_SEEN):
				await _say(PORTRAIT_LINES, SPEAKER_LINIANG)
				StoryFlagManager.set_flag(FLAG_PORTRAIT_SEEN)
				var all_open: Array[StringName] = []
				_portrait_view.call("limit_hotspots", all_open)
		&"Hairpin":
			StoryFlagManager.set_flag(FLAG_PORTRAIT_HAIRPIN_SEEN)
		&"Clothes":
			StoryFlagManager.set_flag(FLAG_PORTRAIT_CLOTHES_SEEN)
	if not StoryFlagManager.has_flag(FLAG_PORTRAIT_EXPLORED) \
			and StoryFlagManager.has_flag(FLAG_PORTRAIT_SEEN) \
			and StoryFlagManager.has_flag(FLAG_PORTRAIT_HAIRPIN_SEEN) \
			and StoryFlagManager.has_flag(FLAG_PORTRAIT_CLOTHES_SEEN):
		await _say(PORTRAIT_EXPLORED_LINES, SPEAKER_LINIANG)
		StoryFlagManager.set_flag(FLAG_PORTRAIT_EXPLORED)
	_portrait_view.call("begin_inspecting")


## 画展开过、但三处还没看全：调查点的眼睛提示继续表示「还有东西」（写法同 courtyard_01 的香炉）。
func _apply_portrait_unread() -> void:
	if _portrait_point != null and StoryFlagManager.has_flag(FLAG_PORTRAIT_UNROLLED) \
			and not StoryFlagManager.has_flag(FLAG_PORTRAIT_EXPLORED):
		_portrait_point.set_content_revision(
			int(StoryFlagManager.get_value(_portrait_point.inspected_flag, -1)) + 1)


## 屋里屏风上的画跟着 Flag 走：展开过就换成垂开的样子。现场（画中画还开着时）慢慢换，读档直接摆好。
func _apply_portrait_art(fade_seconds: float) -> void:
	if _portrait_rolled_art == null or _portrait_unrolled_art == null:
		return
	var unrolled := StoryFlagManager.has_flag(FLAG_PORTRAIT_UNROLLED) \
		or StoryFlagManager.has_flag(FLAG_PORTRAIT_SEEN)
	if not unrolled or fade_seconds <= 0.0:
		_portrait_rolled_art.visible = not unrolled
		_portrait_unrolled_art.visible = unrolled
		return
	_portrait_unrolled_art.visible = true
	_portrait_unrolled_art.modulate.a = 0.0
	var tween := create_tween().set_parallel(true)
	tween.tween_property(_portrait_unrolled_art, ^"modulate:a", 1.0, fade_seconds)
	tween.tween_property(_portrait_rolled_art, ^"modulate:a", 0.0, fade_seconds)
	await tween.finished
	_portrait_rolled_art.visible = false
	_portrait_rolled_art.modulate.a = 1.0


## 已经 open() 的点选细看画中画：放开鼠标操作，等玩家离开，收起。
func _inspect_until_leave(view: CanvasLayer) -> void:
	if view == null:
		return
	view.call("begin_inspecting")
	await Signal(view, &"leave_requested")
	await view.call("close")


# --- 铜镜 → 画中画 → 放开架子解谜 ----------------------------------------------

## 两帧画中画自己按时间换（先第一帧，停一会儿交叉淡化成第二帧），换完才出字幕；
## 字幕关掉再收画中画。全程锁输入。第一次看完才落 Flag、放开架子解谜、存档；
## 之后再调查照样重播，但不再重复这些后果。
func _on_mirror_examined(_player_node: Node) -> void:
	if _mirror_playing:
		return
	_mirror_playing = true
	_lock_player_with(MIRROR_LOCK)
	# 调查过了，走近时的反光就没必要了（比如读档在镜子右边、还没路过触发区）。
	if _mirror_glint != null and _mirror_glint.has_method("cancel"):
		_mirror_glint.call("cancel")
	if _mirror_view != null:
		await _mirror_view.call("play")
	if _dialogue != null and _dialogue.has_method("show_text"):
		_dialogue.call("show_text", MIRROR_LINE)
		await _wait_dialogue_closed()
	if _mirror_view != null:
		await _mirror_view.call("close")
	_unlock_player_with(MIRROR_LOCK)
	_mirror_playing = false
	if StoryFlagManager.has_flag(FLAG_MIRROR_MEMORY_SEEN):
		return
	StoryFlagManager.set_flag(FLAG_MIRROR_MEMORY_SEEN)
	_apply_shelf_trigger_availability()
	if _interior != null and _interior.has_method("autosave"):
		_interior.call("autosave")


## 铜镜跟着架子走：架子解开后整组挪走、淡没，镜子也不在了。
func _apply_mirror_availability() -> void:
	var shelf_gone := StoryFlagManager.has_flag(FLAG_SHELF_PUZZLE_SOLVED)
	_set_area_enabled(_mirror_point, not shelf_gone)
	if (shelf_gone or StoryFlagManager.has_flag(FLAG_MIRROR_MEMORY_SEEN)) \
			and _mirror_glint != null and _mirror_glint.has_method("cancel"):
		_mirror_glint.call("cancel")


## 「查看架子」只在看过铜镜、架子还没解开时开放。解开之后 SequencePuzzle
## 自己会关掉它；解谜进行中它也自己关着，这里只在读档和看完铜镜时摆一次。
func _apply_shelf_trigger_availability() -> void:
	_set_area_enabled(_shelf_trigger,
		StoryFlagManager.has_flag(FLAG_MIRROR_MEMORY_SEEN)
		and not StoryFlagManager.has_flag(FLAG_SHELF_PUZZLE_SOLVED))


# --- 架子解谜 → 信件 -----------------------------------------------------------

func _on_shelf_puzzle_solved() -> void:
	_apply_mirror_availability()
	_apply_letter_point_availability()


func _apply_letter_point_availability() -> void:
	_set_area_enabled(_letter_point, StoryFlagManager.has_flag(FLAG_SHELF_PUZZLE_SOLVED))


## 读信：先一句旁白说明这是什么，再逐段放信文，空格推进。
## 竖排信笺版：段落浮现在信纸上、不消失，最后一句旁白落在信纸下方。
func _on_letter_examined(_player_node: Node) -> void:
	if _letter_view != null:
		if _letter_view.is_showing():
			return
		_lock_player_with(LETTER_LOCK)
		await _letter_view.open()
		await _letter_view.show_caption(LETTER_INTRO)
		await _letter_view.show_letter(LETTER_TEXT)
		await _letter_view.show_caption(LETTER_CLOSING)
		await _letter_view.show_caption(LETTER_HIDDEN_NOTE)
		await _letter_view.close()
	else:
		if _letter == null or _letter.is_showing():
			return
		_lock_player_with(LETTER_LOCK)
		await _letter.show_line(LETTER_INTRO)
		await _letter.show_line(LETTER_TEXT)
		await _letter.show_line(LETTER_CLOSING)
		await _letter.show_line(LETTER_HIDDEN_NOTE)
		await _letter.end_session()
	_unlock_player_with(LETTER_LOCK)
	_on_letter_finished()


func get_letter_view() -> VerticalLetterView:
	return _letter_view


## 信收掉之后：丽娘先说一句；屋里都看过了就轮到梦奁里那块木头；还差画像或药碗就提一句。
## 重复读信不会重复触发。
func _on_letter_finished() -> void:
	if StoryFlagManager.has_flag(FLAG_LETTER_READ):
		return
	StoryFlagManager.set_flag(FLAG_LETTER_READ)
	if _interior != null and _interior.has_method("autosave"):
		_interior.call("autosave")
	await _say(LETTER_THOUGHT, SPEAKER_LINIANG)
	if _is_room_explored():
		_try_wake_fragment()
	else:
		await _say(MORE_TO_SEE_LINE, SPEAKER_LINIANG)


# --- 梦奁里的木头 → 坠墙真相 → 灵堂 ----------------------------------------------

func _is_room_explored() -> bool:
	return StoryFlagManager.has_flag(FLAG_LETTER_READ) \
		and (not require_portrait or StoryFlagManager.has_flag(FLAG_PORTRAIT_SEEN)) \
		and (not require_medicine or StoryFlagManager.has_flag(FLAG_MEDICINE_MEMORY_SEEN))


## 信、画像、药碗哪一样最后看完，就由哪一样接到这里。条件不够、已经醒过都直接返回。
func _try_wake_fragment() -> void:
	if _waking_fragment or StoryFlagManager.has_flag(FLAG_FRAGMENT_AWAKE) or not _is_room_explored():
		return
	_waking_fragment = true
	if fragment_wake_delay > 0.0:
		await get_tree().create_timer(fragment_wake_delay, false).timeout
	# 玩家可能马上又去看别的了：等他空下来。
	while _is_player_locked():
		await get_tree().process_frame
	_lock_player_with(FRAGMENT_LOCK)
	StoryFlagManager.set_flag(FLAG_FRAGMENT_AWAKE)
	_arm_fragment(true)
	await get_tree().create_timer(0.7, false).timeout
	var box := _find_memory_box()
	if box != null:
		box.call(&"open_through_dialogue", _dialogue)  # 字一出来就能直接按 Tab
	await _say(FRAGMENT_WAKE_TEXT)
	_unlock_player_with(FRAGMENT_LOCK)
	_waking_fragment = false
	if _interior != null and _interior.has_method("autosave"):
		_interior.call("autosave")


## 木头醒着：信物停在阶段 4，梦奁那一页有「拿出来看」，人身上发光、隔一阵响一声。
## 现场和读档都走这里。
func _arm_fragment(knock_now: bool) -> void:
	if MemoryManager.get_current_stage(MEMORY_TRUNK_FRAGMENT) < TRUNK_STAGE_AWAKE \
			or not MemoryManager.has_memory(MEMORY_TRUNK_FRAGMENT):
		MemoryManager.set_memory_stage(MEMORY_TRUNK_FRAGMENT, TRUNK_STAGE_AWAKE)
	var box := _find_memory_box()
	if box != null:
		box.call(&"set_entry_action", MEMORY_TRUNK_FRAGMENT, FRAGMENT_ACTION)
		if not box.is_connected(&"entry_action_pressed", _on_memory_box_action):
			box.connect(&"entry_action_pressed", _on_memory_box_action)
	if _keepsake_glow != null:
		_keepsake_glow.call(&"start", knock_now)


func _on_keepsake_knocked(count: int) -> void:
	if count < reminder_from_knock or _interior == null:
		return
	var toast := _interior.get_node_or_null(^"MemoryToast")
	if toast != null:
		toast.call(&"push_message", FRAGMENT_REMINDER)


func _on_memory_box_action(memory_id: StringName) -> void:
	if memory_id == MEMORY_TRUNK_FRAGMENT:
		_play_wall_truth()


## 箱盖缺口 → 沉黑，娘的独白 → 坠墙真相 + 灵堂 → 黑一会儿 → 亮回屋里 → 香炉。
func _play_wall_truth() -> void:
	if _truth_playing or StoryFlagManager.has_flag(FLAG_WALL_TRUTH_SEEN):
		return
	_truth_playing = true
	_lock_player_with(TRUTH_LOCK)
	if _keepsake_glow != null:
		_keepsake_glow.call(&"stop")
	var box := _find_memory_box()
	if box != null:
		box.call(&"clear_entry_action", MEMORY_TRUNK_FRAGMENT)
	if _room_bgm != null:
		_room_bgm.fade_out()
	if _truth_bgm != null:
		_truth_bgm.fade_in()
	if _lid_gap_view != null:
		await _lid_gap_view.call(&"play")
		await _lid_gap_view.call(&"glow_to", 0.75, 1.4)
		if lid_gap_hold > 0.0:
			await get_tree().create_timer(lid_gap_hold, false).timeout
		await _lid_gap_view.call(&"glow_to", 1.0, 0.5)
	if _monologue != null:
		await _monologue.call(&"play")
		await _say(MONOLOGUE_AFTER_LINE, SPEAKER_LINIANG, _scared_portrait())
	if _wall_truth != null:
		# 演出从独白那块黑里亮起来；演完停在全黑，同一帧换成黑幕接住。音乐也交给它：花屏时卡住、停掉。
		if _truth_bgm != null:
			_wall_truth.call(&"use_music", _truth_bgm)
		_wall_truth.play()
		await _wall_truth.finished
	if _memory_fade != null:
		_memory_fade.set_opaque(true)
	if _lid_gap_view != null:
		_lid_gap_view.call(&"close")
	if _monologue != null:
		_monologue.call(&"close")
	StoryFlagManager.set_flag(FLAG_WALL_TRUTH_SEEN)
	if _interior != null and _interior.has_method("autosave"):
		_interior.call("autosave")
	if truth_black_hold > 0.0:
		await get_tree().create_timer(truth_black_hold, false).timeout
	_bring_incense()  # 不等它：屋里一边亮，香炉一边出现
	if _memory_fade != null:
		await _memory_fade.fade_in(truth_back_duration)
	_unlock_player_with(TRUTH_LOCK)
	_truth_playing = false
	if not _is_near_incense():
		await _say(INCENSE_SCENT_LINE, SPEAKER_LINIANG)


## 一退出回忆香炉就在和离书下闪现，屋里的音乐也跟着回来，不管人站在哪。
## 进度在这之前已经存过（看过真相）；中途退出，读档时香炉直接在。
func _bring_incense() -> void:
	if _room_bgm != null:
		_room_bgm.fade_in()
	if incense_appear_delay > 0.0:
		await get_tree().create_timer(incense_appear_delay, false).timeout
	_set_screen_censer_visible(false)
	if _incense_art != null and _incense_art.has_method("flash_in"):
		await _incense_art.call("flash_in")
	_apply_incense_burner()


func _is_near_incense() -> bool:
	var player := _player as Node2D
	return player == null or _incense_point == null \
		or absf(player.global_position.x - _incense_point.global_position.x) <= incense_notice_distance


## 梦奁界面由 LevelBase 在独立运行时现装，所以用的时候才找。
func _find_memory_box() -> Node:
	return _interior.get_node_or_null(^"MemoryBoxUI") if _interior != null else null


# --- 和离书下的香炉 → 浮烟回忆（皮影戏关） ---------------------------------------

## 香炉跟着 Flag 走：看过坠墙真相才在（在那之前是屏风右边那只，屋里始终只有一只）；点过就是点着的样子。它是去皮影戏关的入口，
## 出现之后一直能调查（进去就离开本关了）。
func _apply_incense_burner() -> void:
	var shown := StoryFlagManager.has_flag(FLAG_WALL_TRUTH_SEEN)
	var lit := shown and StoryFlagManager.has_flag(FLAG_INCENSE_LIT)
	# 只在画面和终态对不上时才摆（读档）；现场闪现、点燃完已经是这个样子，
	# 再摆一次会让烟从头跳进循环。
	if _incense_art != null and (_incense_art.call("is_shown") != shown
			or _incense_art.call("is_lit") != lit):
		_incense_art.call("set_state", shown, lit)
	_set_screen_censer_visible(not shown)
	_set_area_enabled(_incense_point, shown)


func _set_screen_censer_visible(shown: bool) -> void:
	for path in screen_censer_paths:
		var item := get_node_or_null(path) as CanvasItem
		if item != null:
			item.visible = shown


## 第一次调查先放丽娘两句；之后从还没答应的那一步接着问。
## 选「进入」就不还输入了：画面沉到黑、切关，本关连同玩家一起卸掉。
func _on_incense_examined(_player_node: Node) -> void:
	if _incense_playing or _dialogue == null:
		return
	_incense_playing = true
	_lock_player_with(INCENSE_LOCK)
	if not _incense_point.is_revisit():
		_dialogue.call("show_text", INCENSE_LINES, null, SPEAKER_LINIANG)
		await _wait_dialogue_closed()
	var enter := false
	if not StoryFlagManager.has_flag(FLAG_INCENSE_LIT):
		if await _ask_yes_no(INCENSE_LIGHT_QUESTION):
			if _incense_art != null:
				await _incense_art.call("light")
			StoryFlagManager.set_flag(FLAG_INCENSE_LIT)
			enter = await _ask_yes_no(INCENSE_ENTER_QUESTION)
	else:
		enter = await _ask_yes_no(INCENSE_ENTER_QUESTION)
	if enter:
		await _enter_shadow_play()
		return
	_unlock_player_with(INCENSE_LOCK)
	_incense_playing = false
	if _interior != null and _interior.has_method("autosave"):
		_interior.call("autosave")


## 问题和「是 / 否」同时出现（用户要的是一块选择 UI，不是先读一句再按空格出选项）：
## ask() 先把问题铺上，紧接着 advance() 让它直接进选择态，问题文字留在框里。
func _ask_yes_no(question: String) -> bool:
	return await _ask_options(question, YES_NO) == 0


## 返回选中的下标；没有对话框时返回 -1。`question` 留空 = 只出选项。
func _ask_options(question: String, options: Array) -> int:
	if _dialogue == null or not _dialogue.has_method("ask"):
		return -1
	var chosen := Signal(_dialogue, &"choice_selected")
	_dialogue.ask(question, PackedStringArray(options))
	_dialogue.advance()
	var index: int = await chosen
	return index


## 烟漫成白幕 → 白幕沉成黑 → 切到皮影戏关（它进关先黑、再亮起）。
## 「怎么走」照旧交给关卡的 go_to_next_level()：离关存档、只走一次。
func _enter_shadow_play() -> void:
	if _incense_fade != null:
		await _incense_fade.fade_out(incense_to_white_duration)
		if incense_to_black_duration > 0.0:
			var tween := create_tween()
			tween.tween_property(_incense_fade, ^"color", Color.BLACK, incense_to_black_duration)
			await tween.finished
		else:
			_incense_fade.color = Color.BLACK
	if _interior != null and _interior.has_method("go_to_next_level"):
		_interior.call("go_to_next_level", shadow_play_scene)


## 开关一个探索点：提示、交互、碰撞一起开关。不 queue_free，保持可逆。
func _set_area_enabled(area: Area2D, enabled: bool) -> void:
	if area == null:
		return
	area.monitoring = enabled
	area.monitorable = enabled
	area.input_pickable = enabled
	area.collision_layer = 1 if enabled else 0
	area.visible = enabled
	# 只改碰撞层 / monitorable，物理服务器不会为**已经重叠着**的检测区补建配对：
	# 玩家站在范围里时启用，get_overlapping_areas() 一直没有它，要走出去再进来才有
	# （实测：看完铜镜不离开、直接走到架子中间，「查看架子」不出现）。
	# 把形状摘下再挂回去，它会重新进宽相，已重叠的检测区照常收到 area_entered。
	for child in area.get_children():
		if child is CollisionShape2D or child is CollisionPolygon2D:
			child.set_deferred(&"disabled", not enabled)
	# 玩家可能正站在范围内；Godot 不保证为运行时改碰撞层补发 area_exited。
	if _player != null:
		for child in _player.get_children():
			if child is InteractionDetector:
				child.call_deferred("refresh_overlaps")


# --- 工具 ----------------------------------------------------------------------

## `portrait` 留空就用说话人的默认立绘。
func _say(text: String, speaker: String = "", portrait: Texture2D = null) -> void:
	if _dialogue == null or not _dialogue.has_method("show_text"):
		return
	_dialogue.call("show_text", text, portrait, speaker)
	await _wait_dialogue_closed()


## 惊恐脸沿用默认立绘的裁切区域，和追逐关那几句一致。
func _scared_portrait() -> Texture2D:
	var normal := _dialogue.get(&"liniang_portrait") as AtlasTexture if _dialogue != null else null
	if normal == null:
		return LINIANG_SCARED
	var portrait := AtlasTexture.new()
	portrait.atlas = LINIANG_SCARED
	portrait.region = normal.region
	return portrait


func _is_player_locked() -> bool:
	return _player != null and _player.has_method("is_input_locked") and _player.call("is_input_locked")


func _wait_dialogue_closed() -> void:
	if _dialogue == null or not _dialogue.has_method("is_showing"):
		return
	if not _dialogue.call("is_showing"):
		return
	await Signal(_dialogue, &"closed")


func _lock_player() -> void:
	_lock_player_with(MEMORY_LOCK)


func _unlock_player() -> void:
	_unlock_player_with(MEMORY_LOCK)


func _lock_player_with(source: StringName) -> void:
	if _player != null and _player.has_method("begin_interaction"):
		_player.call("begin_interaction", source)


func _unlock_player_with(source: StringName) -> void:
	if _player != null and _player.has_method("end_interaction"):
		_player.call("end_interaction", source)
