extends Control

@onready var background: TextureRect = $Background
## 当前底图文件名（_set_background_file 写入），供门禁核对
var _bg_file := ""
@onready var left_panel: PanelContainer = $HBoxContainer/LeftPanel
@onready var status_label: RichTextLabel = $HBoxContainer/LeftPanel/MarginContainer/VBoxContainer/StatusLabel
@onready var message_label: RichTextLabel = $HBoxContainer/LeftPanel/MarginContainer/VBoxContainer/MessageLabel

@onready var title_mode: Control = $HBoxContainer/CenterArea/TitleMode
@onready var main_title: Label = $HBoxContainer/CenterArea/TitleMode/VBoxContainer/MainTitle
@onready var sub_title: Label = $HBoxContainer/CenterArea/TitleMode/VBoxContainer/SubTitle
@onready var start_button: Button = $HBoxContainer/CenterArea/TitleMode/VBoxContainer/StartButton

@onready var investigation_mode: PanelContainer = $HBoxContainer/CenterArea/InvestigationMode
@onready var scene_title: Label = $HBoxContainer/CenterArea/InvestigationMode/MarginContainer/Scroll/VBoxContainer/SceneTitle
@onready var body_text: RichTextLabel = $HBoxContainer/CenterArea/InvestigationMode/MarginContainer/Scroll/VBoxContainer/BodyText
@onready var interactive_label: Label = $HBoxContainer/CenterArea/InvestigationMode/MarginContainer/Scroll/VBoxContainer/InteractiveLabel
@onready var interactive_container: HFlowContainer = $HBoxContainer/CenterArea/InvestigationMode/MarginContainer/Scroll/VBoxContainer/InteractiveContainer
@onready var choices_container: VBoxContainer = $HBoxContainer/CenterArea/InvestigationMode/MarginContainer/Scroll/VBoxContainer/ChoicesContainer
@onready var choices_label: Label = $HBoxContainer/CenterArea/InvestigationMode/MarginContainer/Scroll/VBoxContainer/ChoicesLabel

@onready var port_mode: Control = $HBoxContainer/CenterArea/PortMode
@onready var left_facilities: VBoxContainer = $HBoxContainer/CenterArea/PortMode/LeftFacilities
@onready var right_facilities: VBoxContainer = $HBoxContainer/CenterArea/PortMode/RightFacilities
@onready var port_title: Label = $HBoxContainer/CenterArea/PortMode/PortTitle

@onready var npc_mode: Control = $HBoxContainer/CenterArea/NPCMode
@onready var npc_name_lbl: Label = $HBoxContainer/CenterArea/NPCMode/HBox/DialogPanel/NPCName
@onready var npc_dialog_lbl: RichTextLabel = $HBoxContainer/CenterArea/NPCMode/HBox/DialogPanel/NPCDialog
@onready var npc_actions: VBoxContainer = $HBoxContainer/CenterArea/NPCMode/HBox/DialogPanel/NPCActions
@onready var npc_portrait: TextureRect = $HBoxContainer/CenterArea/NPCMode/HBox/PortraitRect

var current_scene_id: String = ""
var previous_scene_id: String = ""  # 死胡同场景兜底用：只记一层，不做完整历史栈
var title_button_connected: bool = false
## 牙行当前选中的船 index（多船分装用）。进牙行时重置为旗舰；
## 同页换船或买卖后刷新时保留，否则选中会被 load_scene 清掉。
var _market_ship: int = 0
var _market_hold: bool = false
## 牙行委办「细则」展开与否（会话内 UI 状态，不入存档；买卖刷新页面时保留）
var _contract_detail_open := false
## 船屋升级 / 修船 / 购船过场未落时挡住二次点按（会话内 UI 状态，不入存档）
var _upgrade_busy := false
## 账条暂时写入的容器。酒馆募人收进内滚，离开钮留在外面。
var _slip_host: Node = null
var _ledger_layer: Control
var _status_strip: PanelContainer
var _status_line: RichTextLabel
var _status_note: Label
## 船籍簿记事：最近 LOG_KEEP 条（会话内，不入存档）。原先整串无限拼接，空时是一块空墨框
var _log_lines: PackedStringArray = PackedStringArray()
const LOG_KEEP := 8
## 月初通告连着进来、多到要把下面那句（候一日之类的结果句）顶出 LOG_KEEP 时，整串收成一行（lane fx7）；
## 折叠的写法与海图船况札记共用 scripts/core/LogFold.gd（lane w19-g9），下面四个字段的口径见那边头注。会话内，不入存档
var _log_folds: Dictionary = {}
var _log_fold_open := ""
var _notice_run := 0
var _notice_when: Array = []
var _page_footer: HBoxContainer
## 内页滚动区（_split_page_footer 摘出来的 Scroll）
var _page_scroll: ScrollContainer
## 当前是对白条（画留在上头，文案只占底下一条）：点画面任意处只在全是翻页时续读
var _cg_dialogue := false
## 画上的可点物事。挂在中栏，不进文稿，鼠标只吃到钮上
var _stage_spots: Control
## 见面册页上的话。原 RichTextLabel 在这栏里排不出行，改用能折行的 Label。
var _npc_speech: RichTextLabel
## 航海日志册页。系统对话框会把三卷撑出 1280 宽的窗口。
var _save_host: Control
## 升章 / 了结册页。同一理由，不用系统对话框。
var _chapter_host: Control
var _chapter_next_scene: String = ""
## 本次册页是否晋升（非了结/结局）。UI 态，不入存档；确认「承此一路」时走翻页题签。
var _chapter_advanced := false
## 本次晋升跳年数（展示题签用）；确认后清零。不改 skip_years 数值。
var _chapter_years := 0
## 今日岸上开着的去处。再候一日之前这一手不变。
var shore_hand: PackedStringArray = PackedStringArray()
var _shore_facilities: Array = []
## 本港的设施表（进港时从场景数据记下；守城 / 终局页不用它，「再候一日」回寻常岸带时要用）
var _port_scene_facilities: Array = []
## 岸带页型：port 寻常 / siege 兴化守城 / ended 终局后港口。UI 状态，不入存档。
var _shore_mode := "port"
## 守城 / 终局岸带的纪实题签本会话已演过哪几种（siege / ended）：只首次进岸带时演一次，「再候一日」、
## 进出设施、重读结局都不重播。UI 状态，不入存档；headless 下 play_transition 当帧直通。
var _shore_title_seen := {}
## 今日柜上的三样货。明日再看之前这一手不变。
var broker_hand: PackedStringArray = PackedStringArray()

## 过场接线（cinematics 线）：开场 / 章节卡 / 结局过场 / 抵港横幅 / 活背景 / 标题演出。
## headless（门禁）下全部旁路：Cinematics.live() 为假，当帧照原逻辑走，不延迟。会话状态在 Cinematics 静态变量里，不进存档。
const _CINE := preload("res://scripts/cutscene/Cinematics.gd")
## 港口节拍（E-10 / G1014，lane w20-c2）：进港节拍演出账。开关 nk1/port_beats_runtime 关 = 留档不读
const _BEATS := preload("res://scripts/core/PortBeats.gd")
const _CS_PLAYER := preload("res://scripts/cutscene/CutscenePlayer.gd")
const _CS_CARD := preload("res://scripts/cutscene/ChapterCard.gd")
const _CS_BANNER := preload("res://scripts/cutscene/PortBanner.gd")
const _CS_BACKDROP := preload("res://scripts/cutscene/LivingBackdrop.gd")
const _TITLE_STAGE := preload("res://scripts/cutscene/TitleStage.gd")
## 工席成功态的短过渡（淡入墨幕 + 题签 + 淡出），见 play_transition
const _UI_TRANSITION := preload("res://scripts/ui/UiTransition.gd")
const _SFX := preload("res://scripts/audio/SfxCues.gd")
## 工席纸条小件（卡身 / 题签 / 旁注 / 钮行 / chip）；Main 里 _slip_* 同名转发到这里
const _SLIP := preload("res://scripts/ui/SlipKit.gd")
## 船籍簿整页（顶上状态匾 + 浮层 + 正文 / 记事栏）的实现在 scripts/ui/LedgerPage.gd（Lane mz 第二刀拆出）；
## 这里的 _dress_ledger / _mount_status_strip / _lift_ledger / _show_strip / _toggle_ledger / _close_ledger /
## _on_ledger_dim_input / _refresh_strip / _render_log / update_status_panel / _roster_head / _set_status_text /
## _append_progress_line 都是同名同签名一行转发，调用点与信号目标不变。
const _LEDGER := preload("res://scripts/ui/LedgerPage.gd")
## 升章 / 了结册页（晋升摘要 + 跳年代价 + 翻页题签、了结 / 结局册页、册页前过场、正文估高）的实现在 scripts/ui/ChapterSheet.gd
## （Lane ms2 第三刀拆出）；这里的 _era_summary_lines / _show_chapter_dialog / _chapter_body_height / _cinema_before_sheet /
## _ending_cinema_key / _confirm_chapter_sheet 都是同名同签名一行转发，调用点与信号目标不变。
const _CHAPTER := preload("res://scripts/ui/ChapterSheet.gd")
## 酒馆 / 旅店页（酒馆工席、旧事挑签、募人人物卡、人物卡小件、旅店歇息）的实现在 scripts/ui/TavernPage.gd
## （Lane main4 第四刀拆出）；这里的 _setup_tavern / _setup_story_hooks / _on_story_hook / _on_gather_intel / _setup_hiring /
## _person_slip / _person_foot / _seal_chip / _setup_inn 都是同名同签名一行转发，调用点与信号目标不变。
const _TAVERN := preload("res://scripts/ui/TavernPage.gd")
## 见面页（_ready 装的见面册页版面、设施页「在侧」人物卡与「见」钮、见面页本身与打听 / 疏通 / 离开回调）的实现在
## scripts/ui/NpcPage.gd（Lane main5 第五刀拆出）；这里的 _frame_portrait / _dress_npc_sheet / _mount_npc_profile / _fill_npc_profile /
## _add_npc_button / _on_meet_npc / _show_npc_mode / _set_npc_speech / _on_npc_intel / _on_npc_bribe / _on_npc_leave 都是同名同签名
## 一行转发，调用点与信号目标不变；招呼常量 NPC_GREETING 随簇搬走。
const _NPC := preload("res://scripts/ui/NpcPage.gd")
## 航海日志册页（三卷工席 + 合上、暗幕点下即合、港名匾让开、记录 / 翻阅两个回调）的实现在 scripts/ui/SaveSheet.gd
## （Lane main6 第六刀拆出）；Main 保留同名一行转发，调用点与信号目标不变，状态 _save_host 仍在这里。
const _SAVE := preload("res://scripts/ui/SaveSheet.gd")
## 行会 / 贡院页（行会行情抄本 + 会籍 / 入行工席与入行回调、贡院誊录 / 赴试工席与两个回调）的实现在 scripts/ui/GuildExamPage.gd
## （Lane main7 第七刀拆出）；这里的 _guild_port_id / _setup_guild / _add_guild_join_slip / _guild_join_block / _on_guild_join / _setup_exam /
## _exam_slip / _on_exam_copy / _exam_sat_flag / _on_exam_sit 都是同名同签名一行转发，调用点与信号目标不变；GUILD_* / EXAM_* 常量与
## play_transition 仍在这里。
const _GUILD := preload("res://scripts/ui/GuildExamPage.gd")
## 市舶司页（货引 / 抽解 / 违禁 / 蒲家留意工席与请领回调、未呈报发现的「呈报」工席与呈报回调、职衔与修埠工席和投钱回调、蒲家留意档位）
## 的实现在 scripts/ui/MaritimeOfficePage.gd（Lane main8 第八刀拆出）；这里的 _setup_yamen / _on_apply_permit / _setup_reporting /
## _on_report_discovery / _setup_title_and_invest / _on_invest_port / _attention_desc 都是同名同签名一行转发，调用点与信号目标不变；
## _setup_quanzhou_standoff、_duty_per_hundred 仍在这里。
const _MARITIME := preload("res://scripts/ui/MaritimeOfficePage.gd")
## 住处 / 寺观页（住处边记 / 歇息工席、寺观近侧旧迹工席与细看 / 拓碑回调、拓记字样小件、玉湖陈宅）的实现在 scripts/ui/ResidencePage.gd
## （Lane main9 第九刀拆出；玉湖陈宅 _setup_residence_chen 是 lane w20-a9 第十三刀二追加搬入）；这里的 _setup_residence / _setup_temple /
## _setup_residence_chen / _temple_rub_note / _has_temple_rub / _on_temple_look / _on_temple_rub 都是同名同签名一行转发，调用点与信号目标不变；
## HOME_RATE / TEMPLE_* / CHEN_ZAN_* 常量、_on_rest 仍在这里。
const _RESIDENCE := preload("res://scripts/ui/ResidencePage.gd")
## 船屋页（坞位 / 补给 / 蕃商赊贷 / 坞外待售四张工席与各钮回调、船屋成功题签，外加酒馆「雇入」「辞退」两支回调）的实现在
## scripts/ui/ShipyardPage.gd（Lane main10 第十刀拆出）；这里的 _yard_port_name / _yard_success_transition / _setup_shipyard / _yard_offer /
## _on_berth_switch / _on_repair_hull / _on_hire_to_min / _on_borrow / _on_repay / _on_buy_ship / _on_dismiss_crew / _on_hire_candidate /
## _on_hire_crew / _on_upgrade / _on_buy_supplies 都是同名同签名一行转发，调用点与信号目标不变；_upgrade_busy、_fit_rank /
## _sail_fit_phrase / _armor_fit_phrase 仍在这里。
const _YARD := preload("res://scripts/ui/ShipyardPage.gd")
## 标题页 / 开场（卷首标题页与四方沙盘的版面、「开卷 / 翻页」路由与序章题签、三个副钮显隐、开场过场起播与演完重演标题演出）的实现在
## scripts/ui/TitlePage.gd（Lane main11 第十一刀拆出）；这里的 _play_opening / _on_opening_finished / _on_rewatch_opening /
## _setup_title_mode / _on_start_game_pressed 都是同名同签名一行转发，调用点与信号目标不变；start_game、title_button_connected 仍在这里。
const _TITLE := preload("res://scripts/ui/TitlePage.gd")
## 调试钩子（F11 跳港、F12 预览了结册页）的实现在 scripts/ui/DebugHooks.gd（Lane main12 第十二刀拆出）；这里的 _debug_jump_port /
## _debug_preview_ending 都是同名同签名一行转发，F11 / F12 键位判断仍在 _unhandled_input。
const _DEBUG := preload("res://scripts/ui/DebugHooks.gd")
## 浮页（人物志 / 名册 / 伙伴草案预览 / 市舶纪事）的实现在 scripts/ui/FloatPages.gd（Lane w21-d20 第十四刀拆出）；这里的
## _open_codex … _close_vision_stage 八支都是同名同签名一行转发，四个浮页句柄仍在这里。
const _FLOAT_PAGES := preload("res://scripts/ui/FloatPages.gd")
## Wave 2A 拆出 7 控制器（SceneRunner / PortSessionController / MarketController / ShoreController / SiegeController / ChapterFlowController / HudStatusBar）
const _SCENE_RUNNER := preload("res://scripts/controllers/SceneRunner.gd")
const _PORT_SESSION := preload("res://scripts/controllers/PortSessionController.gd")
const _MARKET := preload("res://scripts/controllers/MarketController.gd")
const _SHORE := preload("res://scripts/controllers/ShoreController.gd")
const _SIEGE := preload("res://scripts/controllers/SiegeController.gd")
const _CHAPTER_FLOW := preload("res://scripts/controllers/ChapterFlowController.gd")
const _HUD_BAR := preload("res://scripts/controllers/HudStatusBar.gd")
## 活背景幅度：比引擎默认再收一档（正文底下的画不能晃得人头晕）
const BACKDROP_OPTS := {"breath": 0.018, "period": 52.0, "pan": 0.35, "vignette": 0.26, "grain": 0.028}
## 本次 load_scene 是海图回港的真正抵港：_on_enter_port 据此出横幅（读档、设施间来回为假）
var _arrival_banner := false
## 本局节拍演出账（入档在 GameState.beats_seen）。开关关掉时本表留空、行为照旧
var _beats = null
## 本次进港排的岸带页型（port / siege / ended，_build_shore 当帧定）：守城 / 终局页不出太平时节的抵港挂签。UI 状态，不入存档
var _shore_kind_now := ""
## 本次进港在排岸带之前就按城破结算了（_settle_siege_before_shore）：_on_enter_port 不再记港、不再出横幅。UI 状态，不入存档
var _siege_fell_on_entry := false
## 起始标题页的「重看开场」
var _rewatch_button: Button
## 起始标题页的「续卷」（有存档才显示）
var _resume_button: Button

## 人物系统（characters 线）：立绘 / 五维 / 特技 / 人物志。只作展示，不入存档
const _CHAR_ART := preload("res://scripts/ui/CharacterArt.gd")
const _CODEX := preload("res://scripts/ui/CharacterCodex.gd")
## chars 线薄接入：岸上「名册」浮页（CharRoster + CharPortraitPanel）
const _CHARS_WIRE := preload("res://scripts/chars/CharsShoreOverlay.gd")
## Lane N：接舷题签岸上预览（调试 F9；真实路径仍是海图遇盗→WorldMap 按 G）
const _COMBAT_SHORE := preload("res://scripts/combat/CombatShoreHook.gd")
## Lane L：市舶纪事册页薄接入（岸带「市舶纪事」/ 调试 F8；叠层，不入存档）
const _VISION_STAGE := preload("res://scenes/vision/VisionStage.tscn")
## Lane Q：酒馆墙上市井札薄（宣纸条；无新闻不上墙）
const _TAVERN_NEWS_WALL := preload("res://scripts/ui/TavernNewsWall.gd")
## Lane Z3：伙伴草案预览浮页（调试 F7；只读剪影卡，不接招募）
const _COMPANION_PREVIEW := preload("res://scripts/companions/CompanionPreview.gd")
## 酒馆人物卡上的小立绘（逻辑像素，4:5）
const HIRE_PIC := Vector2i(84, 105)
## 船籍簿职事列表的小头像
const ROSTER_HEAD := 24
var _codex: Control
var _chars_wire: Control
var _vision_stage: Control
var _companion_preview: Control
var _codex_title_button: Button
var _npc_courtesy: Label
var _npc_faction: HBoxContainer
var _npc_profile: VBoxContainer
var _npc_codex_btn: Button
var _npc_codex_id := ""

const FACILITY_SUFFIXES := [
	"_market", "_yamen", "_shipyard", "_tavern", "_inn",
	"_guild", "_exam", "_residence", "_temple",
]
## 港卡 id 是 city_*，动态设施页是 {港}_{后缀}。city_inn / city_guild
## 也会 ends_with 对应后缀，load_scene 必须跳过 city_ 前缀，否则收成
## _setup_inn("city")、并盖掉兴化序章调查页。
const REMAPPED_FACILITIES := [
	"city_market", "city_yamen", "city_shipyard", "city_tavern", "city_inn",
	"city_guild", "city_exam", "city_residence", "city_temple",
]
## 兴化序章仍进 scenes.json 调查页；游戏港改走动态设施。
const PROLOGUE_ONLY_FACILITIES := ["city_guild", "city_exam", "city_residence"]

## 无剧情场景的港口使用的通用设施。卡序与泉州/兴化港卡一致（九卡），
## 避免博多缺行会行情或寺观勘见。
const GENERIC_FACILITIES := [
	{"id": "city_shipyard", "title": "船屋", "subtitle": "修舱・上水・雇手"},
	{"id": "city_guild", "title": "行会", "subtitle": "议价・立籍"},
	{"id": "city_tavern", "title": "酒馆", "subtitle": "闻讯・募人"},
	{"id": "city_market", "title": "牙行", "subtitle": "过秤・买卖"},
	{"id": "city_inn", "title": "旅店", "subtitle": "歇息・候风"},
	{"id": "city_exam", "title": "贡院", "subtitle": "誊录・观礼"},
	{"id": "city_residence", "title": "住处", "subtitle": "账本・歇息"},
	{"id": "city_temple", "title": "寺观", "subtitle": "勘见・拓碑"},
	{"id": "city_yamen", "title": "市舶司", "subtitle": "验引・抽解"},
]

## 岸门悬停提示：论文纪实短注，不写「点击进入」类 UI 腔。key 去 city_ 前缀。
const DOOR_TIP := {
	# 买价已含市舶抽解（同页脚注「含抽解・扣佣」）；出港验引另按舱货纳一次（GameState.customs_duty）
	"market": "牙人过秤开票。市舶抽解另计。",
	"guild": "行会议价、立行籍。入行另有行用。",
	"tavern": "酒桌边听市井动静，也可雇水手。",
	"shipyard": "坞上修舱、上水、雇手。船开不出去时必开此门。",
	"inn": "借宿候风。日数照过。",
	"exam": "贡院誊录与观礼。兴化、泉州可赴试。",
	"residence": "下处歇息，翻看账册。",
	"temple": "寺观细看遗迹，可拓碑。",
	"yamen": "市舶司验引、抽解。违禁货过不了关。",
	"siege_muster": "衙门募兵。石手军听调。",
	"siege_grain": "市集屯粮。粮即守城日。",
	"siege_wall": "船屋料改修城墙。",
	"siege_envoy": "城下使者求见。",
	"siege_nangshan": "囊山下设伏。",
	"siege_nunnery": "福州尼寺。母亲与璥儿在那里。",
	"special_hanjiang_escape": "涵江海口旧避风澳。",
	"special_resign_1275": "临安辞呈批语。",
	"special_yashan": "崖山。宋军船阵相连。",
	"special_gangshou_end": "市舶司新册。封面换了，名字还在。",
}

func _ready() -> void:
	UiTheme.apply(self)
	_mount_veil()
	# 活背景：呼吸推拉 + 暗角 + 细颗粒；顺带把过场 / 章节卡 / 横幅的 shader 管线预热掉。headless 下不做事
	_CS_BACKDROP.attach(background, BACKDROP_OPTS)
	_inset_stage()
	message_label.text = ""
	status_label.bbcode_enabled = true
	message_label.bbcode_enabled = true
	message_label.meta_clicked.connect(_on_log_meta)
	scene_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_text.fit_content = true
	body_text.scroll_active = false
	body_text.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	# 防御：异常路径可能残留未清理的海战上下文，回港时清空
	GameManager.pending_battle = {}
	GameManager.monthly_notice.connect(_on_monthly_notice)
	SaveLoad.stale_notice.connect(_on_stale_notice)
	# 「绢本墨笔」：面板不透底图，后加的按钮由 hook 自动带样式
	left_panel.add_theme_stylebox_override("panel", UiTheme.panel())
	investigation_mode.add_theme_stylebox_override("panel", UiTheme.panel())
	UiTheme.style_button(start_button, true)
	start_button.add_theme_font_size_override("font_size", UiTheme.SIZE_CARD)
	if UiTheme.IS_JUANBEN:
		# 大主钮：马善政 28、字间加宽，196×52 的印面不再显空（第 1 轮评审 minor 4）
		start_button.add_theme_font_size_override("font_size", 28)
		start_button.add_theme_font_override("font", UiTheme.seal_font(8))
	UiTheme.hook_buttons(choices_container, true)
	choices_container.add_theme_constant_override("separation", 6)
	UiTheme.hook_buttons(right_facilities)
	UiTheme.hook_buttons(npc_actions)
	UiTheme.style_heading(scene_title)
	UiTheme.style_body(body_text)
	UiTheme.style_body(status_label)
	UiTheme.style_body(message_label)
	message_label.add_theme_stylebox_override("normal", UiTheme.log_well())
	_render_log()
	UiTheme.style_section_label(choices_label)
	UiTheme.style_section_label(interactive_label)
	UiTheme.style_heading(port_title, true)
	UiTheme.style_heading(npc_name_lbl)
	UiTheme.style_body(npc_dialog_lbl)
	_dress_ledger()
	_dress_title()
	_mount_port_plaque()
	_frame_portrait()
	_dress_npc_sheet()
	_mount_status_strip()
	_lift_ledger()
	_split_page_footer(); _a11y_mount()  # lane w54-a11y：只用键盘走各页的小节点（文件尾）
	($HBoxContainer/CenterArea as Control).gui_input.connect(_on_stage_click)
	investigation_mode.gui_input.connect(_on_stage_click)
	update_status_panel()
	call_deferred("start_game"); _SFX.prepare_bank(self)  # lane sfx-rec：真机装按钮声与环境底声

func _mount_veil() -> void:
	_HUD_BAR.mount_veil(self)

func _inset_stage() -> void:
	_HUD_BAR.inset_stage(self)

func _dress_ledger() -> void:
	_LEDGER.dress(self)

func _mount_status_strip() -> void:
	_LEDGER.mount_strip(self)

func _lift_ledger() -> void:
	_LEDGER.lift(self)

## 内页滚动区下面留一条，离开钉在这里，不跟工席一起滚出画面。
func _split_page_footer() -> void:
	_HUD_BAR.split_page_footer(self)

func _clear_page_footer() -> void:
	_HUD_BAR.clear_page_footer(self)

func _show_strip(show: bool) -> void:
	_LEDGER.show_strip(self, show)

func _toggle_ledger() -> void:
	_LEDGER.toggle(self)

## 离开港页（进设施、开船籍簿 / 人物志 / 航海日志）时抵港横幅快速淡去，不压在内页上（第 2 轮 UX M1）
func _dismiss_banner() -> void:
	_HUD_BAR.dismiss_banner(self)

func _show_port_layer(show: bool, dur := 0.2, plate_only := false) -> void:
	_PORT_SESSION.show_port_layer(self, show, dur, plate_only)

func _close_ledger() -> void:
	_LEDGER.close(self)

func _on_ledger_dim_input(event: InputEvent) -> void:
	_LEDGER.on_dim_input(self, event)

func _monsoon_short() -> String:
	return _HUD_BAR.monsoon_short(self)

func _latest_log() -> String:
	return _HUD_BAR.latest_log(self)

func _chapter_hint() -> String:
	return _HUD_BAR.chapter_hint(self)

func _refresh_strip() -> void:
	_LEDGER.refresh_strip(self)

func _dress_title() -> void:
	_HUD_BAR.dress_title(self)

func _mount_port_plaque() -> void:
	_HUD_BAR.mount_port_plaque(self)

func _frame_portrait() -> void:
	_NPC.frame_portrait(self)

func _dress_npc_sheet() -> void:
	_NPC.dress_npc_sheet(self)

func _mount_npc_profile(dialog: Node) -> void:
	_NPC.mount_npc_profile(self, dialog)

func _fill_npc_profile(ch: Dictionary) -> void:
	_NPC.fill_npc_profile(self, ch)

## 调查页平时铺满中栏；卷首 cg_ 收成居中的册页，顶栏让开。
## dialogue=true：收成画面底下一条。正文限高，多出来的在条里滚；决断钉在条底，不跟正文滚走。画留在上头。
func _frame_sheet(floating: bool, dialogue := false) -> void:
	_HUD_BAR.frame_sheet(self, floating, dialogue)

const DIALOGUE_BODY_CAP := 112.0

func _fit_dialogue() -> void:
	_HUD_BAR.fit_dialogue(self)

func _on_monthly_notice(text: String) -> void:
	LogFold.push_notice(self, UiTheme.plain_log(text), LOG_KEEP, LOG_KEEP)
	_render_log()
	_refresh_strip()
	update_status_panel()

## 读档勾稽的一声（lane w25-j3）：旧卷里没法再往本版名册图籍对上的口径（港 / 船式 / 勘见 / 名姓 / 行年）
## 由 SaveLoad.stale_notice 一线递来；只用 log_msg，与「翻开日志……」同格。未落空不出（SaveLoad 已拦）。
func _on_stale_notice(line: String, slot: int) -> void:
	log_msg("第%s卷%s" % [_cn_num(slot), line])

func start_game() -> void:
	if GameState.has_flag("return_to_port"):
		GameState.flags.erase("return_to_port")
		# 海图回港：出过港且走了日子 / 换了港才算真正抵港，入港时出抵港横幅（原路折回、读档、设施间来回都不出）
		_arrival_banner = _CINE.take_arrival(GameState.last_port, Calendar.absolute_day())
		load_scene(GameState.last_port)
		_arrival_banner = false
	else:
		var start_id = GameManager.scenes_data.get("start_scene", "cg_title")
		# 新开一局：先演开场（从全黑起播，起始场景在黑幕底下就位，演完揭开）。本会话只自动演一次；headless 不演
		if _CINE.want_opening():
			_CINE.opening_seen = true
			_play_opening(true)
		load_scene(start_id)

func _play_opening(from_black := false) -> void:
	_TITLE.play_opening(self, from_black)

## 开场演完（此刻全黑）：还停在标题页就把标题演出从头再来，黑幕退去时正好看见题名写出、印落下
func _on_opening_finished() -> void:
	_TITLE.on_opening_finished(self)

func _on_rewatch_opening() -> void:
	_TITLE.on_rewatch_opening(self)

## 人物志：一层浮页盖在当前画面上（港口页底、标题页进）。focus_id 非空直接开此人详页。不入存档。
func _open_codex(focus_id := "") -> void:
	_FLOAT_PAGES.open_codex(self, focus_id)

## chars 线：岸上名册浮页（CharRoster + CharPortraitPanel）。与人物志互斥；不入存档。
func _open_chars_wire(focus_id := "") -> void:
	_FLOAT_PAGES.open_chars_wire(self, focus_id)

func _close_chars_wire() -> void:
	_FLOAT_PAGES.close_chars_wire(self)

## Lane Z3：伙伴草案预览浮页（只读剪影六卡）。F7 开关；不入存档、不接招募。
func _toggle_companion_preview() -> void:
	_FLOAT_PAGES.toggle_companion_preview(self)

func _open_companion_preview() -> void:
	_FLOAT_PAGES.open_companion_preview(self)

func _close_companion_preview() -> void:
	_FLOAT_PAGES.close_companion_preview(self)

## Lane L：叠一层 VisionStage（立像裱框 + 海战定格）。B/Esc 合上；不入存档、不过日子。
func _open_vision_stage() -> void:
	_FLOAT_PAGES.open_vision_stage(self)

func _close_vision_stage() -> void:
	_FLOAT_PAGES.close_vision_stage(self)

func log_msg(text: String) -> void:
	LogFold.push_line(self, UiTheme.plain_log(text), LOG_KEEP); if text.contains("钱不够"): _SFX.play(self, &"ui_no_money")  # lane sfx-rec：钱不够提示
	_render_log()
	_refresh_strip()

func _render_log() -> void:
	_LEDGER.render_log(self)

## 记事栏里点折起的月初通告那一行（或点开后按月分组的某月）：就地展开 / 收起（LogFold.toggle）
func _on_log_meta(meta: Variant) -> void:
	if LogFold.toggle(self, meta):
		_render_log()

# ══════════════════════════════════════════════════════
#  状态面板
# ══════════════════════════════════════════════════════

func update_status_panel() -> void:
	_LEDGER.update_panel(self)

## 富文本里的小头像记号（控制符，正文里不会出现）
const HEAD_MARK := "\u0001"

func _roster_head(crew_id: String) -> Texture2D:
	return _LEDGER.roster_head(self, crew_id)

func _set_status_text(t: String, heads: Array) -> void:
	_LEDGER.set_status_text(self, t, heads)

func _append_progress_line(text: String, it: Dictionary) -> String:
	return _LEDGER.append_progress_line(text, it)

## 船体改装是一等、二等、三等。职事品级另用初习 / 谙熟 / 老练，两套词不混。
func _fit_rank(n: int) -> String:
	return _HUD_BAR.fit_rank(self, n)

func _cheng_phrase(percent: int) -> String:
	return _HUD_BAR.cheng_phrase(self, percent)

func _sail_fit_phrase(level: int) -> String:
	return _HUD_BAR.sail_fit_phrase(self, level)

func _armor_fit_phrase(level: int) -> String:
	return _HUD_BAR.armor_fit_phrase(self, level)

func _duty_per_hundred(factor: float) -> int:
	return _HUD_BAR.duty_per_hundred(self, factor)

func _interior_title(scene_id: String) -> String:
	return _HUD_BAR.interior_title(self, scene_id)

func _interior_lead(scene_id: String) -> String:
	return _HUD_BAR.interior_lead(self, scene_id)

func load_scene(scene_id: String) -> void:
	_SCENE_RUNNER.load_scene(self, scene_id)

func _load_scene_inner(scene_id: String) -> void:
	_SCENE_RUNNER.load_scene_inner(self, scene_id)

const PORT_BG := {
	"quanzhou": "bg_quanzhou_harbor.jpg",
	"xinghua": "bg_xinghua_study.jpg",
	"xinghua_harbor": "bg_xinghua_harbor.jpg",
	"fuzhou": "bg_fuzhou_yamen.jpg",
	"zhangzhou": "bg_zhangzhou.jpg",
	"wenzhou": "bg_wenzhou.jpg",
	"mingzhou": "bg_mingzhou.jpg",
	"jeju": "bg_jeju.jpg",
	"hakata": "bg_hakata.jpg",
	"ryukyu": "bg_ryukyu.jpg",
	"penghu": "bg_penghu.jpg",
	"kagoshima": "bg_kagoshima.jpg",
	"champa": "bg_champa.jpg",
	"guangzhou": "bg_guangzhou.jpg",
}

## 2026-10-05：琉球 / 澎湖 / 萨摩 / 广州 四港收专属图（原先借 bg_reef_bay / bg_beacon_tower / bg_arab_mosque）

## H2 港页变体：同港同机位的战况 / 年份 / 季节档，文件名 bg_<港 id>_<后缀>.jpg（港 id 即 ports.json 的 id，不是 PORT_BG 原图名）。
## 找图顺序见 _port_bg：战况（非 loyal）→ 年份 → 季节 → PORT_BG 原图，每档都要文件在才用——图没进库时画面与原图一样，收一张生效一张。
## 守城页就是兴化港页（_siege_active），bg_xinghua_besieged.jpg 进库即生效，不另写代码；这一档只在城防记录开着时取（PORT_STATUS_BG_SIEGE_ONLY）。
## check_assets 查拼写：assets/bg_<港 id>_<后缀>.jpg 的后缀须是非 loyal 战况（Economy.WAR_LABEL）、下面的季节，或本表登记的年份。
## 年份档：取不大于当年的最大一档；年份档压过季节档（博多 1276 年起的防塁档画了石垒，季节图里没有，季节优先会倒退回防塁以前）。
const PORT_YEAR_BG := {"hakata": [1276]}
## 季节按月（和 monsoon 的口径不同）：春 3—4、夏 5—8、秋 9—11、冬 12—2。下标 = 月 - 1
const PORT_SEASON_BY_MONTH := [
	"winter", "winter", "spring", "spring", "summer", "summer",
	"summer", "summer", "autumn", "autumn", "autumn", "winter",
]
## 某港某季借别季的图：博多原图樱花红叶同框，夏季用春版、冬季用秋版
const PORT_SEASON_BORROW := {"hakata": {"summer": "spring", "winter": "autumn"}}
## 门禁注入的「文件在不在」表：设成 Dictionary 时 _port_bg 只认表里的文件名、不查盘（godot_story_check 测找图顺序）；平时为 null
var _port_bg_probe = null
## 只给守城页用的战况档：bg_xinghua_besieged.jpg 画的是 1276 年冬陈文龙守城（城头白布八字）。寻常港页没有题签，
## 别的身份线、1277 秋陈瓒那一围进港看见整匹无字白布会读成降旗，所以城防记录没开时跳过这一档（09-28）
const PORT_STATUS_BG_SIEGE_ONLY := {"xinghua": "besieged"}

## 设施后缀 → 背景图
const FACILITY_BG := {
	"_market": "bg_yahang.jpg",
	"_shipyard": "cutscene/cs_yard_inside.jpg",
	"_yamen": "bg_customs_room.jpg",
	"_tavern": "bg_xinghua_wine_shed.jpg",
	"_inn": "bg_relay_post.jpg",
	"_guild": "cutscene/cs_guild_hall.jpg",
	"_exam": "bg_academy.jpg",
	"_residence": "bg_xinghua_study.jpg",
	"_temple": "bg_temple_library.jpg",
}

## 酒馆内景按港换。邻港共用一间：闽南、浙闽雨棚、岛石屋、九州湾口、占城、广州各一张。
## 没登记的港仍用上面的酒棚。check_assets 查这张表的文件在不在。
const TAVERN_BG := {
	"xinghua": "cutscene/cs_kurosawa_shed.jpg",
	"xinghua_harbor": "cutscene/cs_kurosawa_shed.jpg",
	"quanzhou": "cutscene/cs_tavern_quanzhou.jpg",
	"zhangzhou": "cutscene/cs_tavern_quanzhou.jpg",
	"fuzhou": "cutscene/cs_tavern_fuzhou.jpg",
	"mingzhou": "cutscene/cs_tavern_fuzhou.jpg",
	"wenzhou": "cutscene/cs_tavern_fuzhou.jpg",
	"penghu": "cutscene/cs_tavern_penghu.jpg",
	"ryukyu": "cutscene/cs_tavern_penghu.jpg",
	"jeju": "cutscene/cs_tavern_penghu.jpg",
	"hakata": "cutscene/cs_tavern_hakata.jpg",
	"kagoshima": "cutscene/cs_tavern_hakata.jpg",
	"champa": "cutscene/cs_tavern_champa.jpg",
	"guangzhou": "cutscene/cs_tavern_guangzhou.jpg",
}

## 旅店内景。沿海小店、蕃坊客舍、岛上火塘、占城纱帐各一张。没登记的港用上面的驿铺。
const INN_BG := {
	"xinghua": "cutscene/cs_inn_xinghua.jpg",
	"xinghua_harbor": "cutscene/cs_inn_xinghua.jpg",
	"fuzhou": "cutscene/cs_inn_xinghua.jpg",
	"mingzhou": "cutscene/cs_inn_xinghua.jpg",
	"wenzhou": "cutscene/cs_inn_xinghua.jpg",
	"hakata": "cutscene/cs_inn_xinghua.jpg",
	"kagoshima": "cutscene/cs_inn_xinghua.jpg",
	"quanzhou": "cutscene/cs_inn_quanzhou.jpg",
	"zhangzhou": "cutscene/cs_inn_quanzhou.jpg",
	"guangzhou": "cutscene/cs_inn_quanzhou.jpg",
	"penghu": "cutscene/cs_inn_penghu.jpg",
	"ryukyu": "cutscene/cs_inn_penghu.jpg",
	"jeju": "cutscene/cs_inn_penghu.jpg",
	"champa": "cutscene/cs_inn_champa.jpg",
}

## 住处内景。书案、蚵壳巷、石屋、占城小院各一张。没登记的港用上面的书房。
const ROOM_BG := {
	"xinghua": "cutscene/cs_room_xinghua.jpg",
	"xinghua_harbor": "cutscene/cs_room_xinghua.jpg",
	"fuzhou": "cutscene/cs_room_xinghua.jpg",
	"mingzhou": "cutscene/cs_room_xinghua.jpg",
	"wenzhou": "cutscene/cs_room_xinghua.jpg",
	"hakata": "cutscene/cs_room_xinghua.jpg",
	"kagoshima": "cutscene/cs_room_xinghua.jpg",
	"quanzhou": "cutscene/cs_room_quanzhou.jpg",
	"zhangzhou": "cutscene/cs_room_quanzhou.jpg",
	"guangzhou": "cutscene/cs_room_quanzhou.jpg",
	"penghu": "cutscene/cs_room_penghu.jpg",
	"ryukyu": "cutscene/cs_room_penghu.jpg",
	"jeju": "cutscene/cs_room_penghu.jpg",
	"champa": "cutscene/cs_room_champa.jpg",
}

## 兜底底图：任何背景文件缺失时都回落到它，不让画面黑屏
const FALLBACK_BG := "bg_sea_route.jpg"
## 序章酒棚（cg_narrate / veteran / wine_shed / ana / servant / decision / choice 各页）
const PROLOGUE_BG := "bg_xinghua_wine_shed.jpg"
## H4 序章分页底图：页 id → assets/ 下的文件（可带子目录，_set_background_file 前面拼 res://assets/）。
## 不在表里的页照旧：title 型压 bg_world_map.jpg，其余压 PROLOGUE_BG（油画原色，不压夜色）；在表里而文件缺，也回落这两张（不回落海路图）。
## check_assets 查表值与键，所以一页一行、跟着一张图进，不写指向不存在文件的行。cg_title 不进表：godot_story_check 断言标题屏用 bg_world_map.jpg。
const PROLOGUE_PAGE_BG := {
	# 四方沙盘：每方一张新的定格，不复用开场过场那一镜。字在底栏，画留在上半。
	"cg_world_north": "cutscene/cs_card_north.jpg",
	"cg_world_south": "cutscene/cs_card_south.jpg",
	"cg_world_west": "cutscene/cs_card_west.jpg",
	"cg_world_east": "cutscene/cs_card_east.jpg",
	# 酒棚一幕：油画原色，灰雨，不打夜色，不用闪电暗黑稿
	"cg_narrate_table": "cutscene/cs_kurosawa_shed.jpg",
	"cg_narrate_table_2": "cutscene/cs_after_sit.jpg",
	"cg_narrate_table_3": "cutscene/cs_table_draft.jpg",
	"cg_narrate_table_4": "cutscene/cs_table_letter.jpg",
	"cg_narrate_table_5": "cutscene/cs_open_insert.jpg",
	"cg_veteran": "cutscene/cs_after_veteran.jpg",
	"cg_veteran_2": "cutscene/cs_after_veteran.jpg",
	"cg_veteran_3": "cutscene/cs_after_veteran.jpg",
	"cg_veteran_3a": "cutscene/cs_after_veteran.jpg",
	"cg_veteran_4": "cutscene/cs_after_bowl.jpg",
	"cg_veteran_5": "cutscene/cs_after_bowl.jpg",
	"cg_veteran_6": "cutscene/cs_after_back.jpg",
	"cg_wine_shed": "cutscene/cs_after_quiet.jpg",
	"cg_wine_shed_2": "cutscene/cs_after_hands.jpg",
	"cg_wine_shed_3": "cutscene/cs_after_sit.jpg",
	"cg_wine_shed_4": "cutscene/cs_after_sit.jpg",
	"cg_wine_shed_5": "cutscene/cs_after_tide.jpg",
	"cg_ana_enter": "bg_prologue_ana_oil.jpg",
	"cg_ana_speak": "bg_prologue_ana_oil.jpg",
	"cg_ana_speak_2": "cutscene/cs_after_ana.jpg",
	"cg_ana_speak_3": "cutscene/cs_after_ana.jpg",
	"cg_servant_enter": "cutscene/cs_after_servant.jpg",
	"cg_servant_speak": "cutscene/cs_after_servant.jpg",
	"cg_decision": "cutscene/cs_kurosawa_fork.jpg",
	"cg_choice_sea": "cutscene/cs_kurosawa_sea.jpg",
	"cg_choice_land": "bg_prologue_land_oil.jpg",
}

## 画上可点的物事。键是底图文件名。点了只换对白条里的一句，不离这一页。
const STAGE_SPOTS := {
	"cutscene/cs_kurosawa_shed.jpg": [
		{"label": "草帘", "x": 0.30, "y": 0.28, "text": "帘被风吹着。灯在这边，天在那边。", "result": "你掀开一条缝。雨星打在手上，船还在外头。"},
		{"label": "灯", "x": 0.48, "y": 0.42, "text": "灯只有一盏。", "result": "你看了看那盏灯。棚里亮着，天是宽的。"},
	],
	"cutscene/cs_kurosawa_fork.jpg": [
		{"label": "官道", "x": 0.22, "y": 0.48, "text": "左边那条路往城门去。", "result": "你看了看左边。路是湿的，门还开着。"},
		{"label": "海船", "x": 0.66, "y": 0.52, "text": "右边海里泊着一条船。", "result": "你看了看右边。船在风里，人还在棚里。"},
	],
	"cutscene/cs_kurosawa_sea.jpg": [
		{"label": "栈桥", "x": 0.42, "y": 0.42, "text": "桥是一条线，通向那条船。", "result": "你顺着桥走。风从侧面来。"},
		{"label": "灯", "x": 0.64, "y": 0.32, "text": "船上只有一盏灯。", "result": "你看着那盏灯。天还很宽。"},
	],
	"cutscene/cs_table_draft.jpg": [
		{"label": "镇纸", "x": 0.26, "y": 0.42, "text": "镇纸压着一叠空白的纸。", "result": "你按了按镇纸。纸还是空白的。"},
	],
	"cutscene/cs_open_insert.jpg": [
		{"label": "朱印", "x": 0.66, "y": 0.64, "text": "红印是圆的，上面没有字。", "result": "你看过那枚印。红的，没有字。"},
	],
	"cutscene/cs_open_fork.jpg": [
		{"label": "官道", "x": 0.30, "y": 0.34, "text": "左边那条路往城门去。", "result": "你看了看左边。路是湿的，门还开着。"},
		{"label": "海船", "x": 0.72, "y": 0.38, "text": "右边泥滩上泊着船。", "result": "你看了看右边。船在泥上，潮还没来。"},
	],
	"cutscene/cs_after_sit.jpg": [
		{"label": "灯", "x": 0.50, "y": 0.40, "text": "灯在桌边，纸在灯下。", "result": "你看了看那盏灯。三样东西都亮着。"},
		{"label": "窗外", "x": 0.76, "y": 0.30, "text": "门外是雨，桅杆还在。", "result": "你看向门外。船没有走。"},
	],
	"cutscene/cs_after_veteran.jpg": [
		{"label": "陶碗", "x": 0.56, "y": 0.42, "text": "粗陶碗在他手下。", "result": "你看了看那只碗。他没让你碰。"},
		{"label": "檐雨", "x": 0.78, "y": 0.20, "text": "檐口的雨是一条线。", "result": "你看了看檐雨。棚外比棚里亮。"},
	],
	"cutscene/cs_after_bowl.jpg": [
		{"label": "空袖", "x": 0.16, "y": 0.42, "text": "袖子是空的，叠在柜上。", "result": "你看了一眼那截袖子，把眼睛移开。"},
		{"label": "陶碗", "x": 0.58, "y": 0.34, "text": "碗扣在木头上。", "result": "你听见碗碰木头。他没再说话。"},
	],
	"cutscene/cs_after_back.jpg": [
		{"label": "檐雨", "x": 0.18, "y": 0.16, "text": "雨还在檐上。", "result": "你听着雨。他没有抬头。"},
		{"label": "陶碗", "x": 0.30, "y": 0.40, "text": "碗还在柜上。", "result": "你没去动那只碗。"},
	],
	"cutscene/cs_after_quiet.jpg": [
		{"label": "酒瓮", "x": 0.52, "y": 0.40, "text": "瓮上冒着气。棚里没有第二个人出声。", "result": "你看了看那只瓮。气还在冒，你没喝。"},
		{"label": "草帘", "x": 0.28, "y": 0.26, "text": "帘子后面是灯。", "result": "你掀开一条缝。雨和潮气进来。"},
	],
	"cutscene/cs_after_hands.jpg": [
		{"label": "短札", "x": 0.52, "y": 0.42, "text": "纸被按平了，还是空白的。", "result": "你按了按。纸是凉的。"},
		{"label": "灯", "x": 0.08, "y": 0.28, "text": "灯在手边。", "result": "你看了看灯。光只够照见这叠纸。"},
	],
	"cutscene/cs_after_tide.jpg": [
		{"label": "搁浅", "x": 0.18, "y": 0.42, "text": "船搁在泥上。", "result": "你看了看那条船。潮还没把它托起来。"},
		{"label": "城门", "x": 0.70, "y": 0.30, "text": "右边的路通往城门。", "result": "你看了看城门。门还开着。"},
	],
	"cutscene/cs_after_ana.jpg": [
		{"label": "红巾", "x": 0.28, "y": 0.16, "text": "红布被雨打湿了。", "result": "你没问那块红布。"},
		{"label": "刀", "x": 0.36, "y": 0.42, "text": "刀在腰上。", "result": "你只看了眼刀柄。他的手没离开。"},
	],
	"cutscene/cs_after_servant.jpg": [
		{"label": "油伞", "x": 0.22, "y": 0.20, "text": "伞还举着，人已经跪下来了。", "result": "你没接那把伞。雨还在打伞面。"},
		{"label": "马", "x": 0.78, "y": 0.38, "text": "马在门外的雨里。", "result": "你看了看那匹马。城门那头还开着。"},
	],
	"cutscene/cs_after_sea.jpg": [
		{"label": "栈桥", "x": 0.40, "y": 0.42, "text": "桥是湿的，通向那条船。", "result": "你踩上栈桥。灯在船头。"},
		{"label": "灯", "x": 0.62, "y": 0.34, "text": "船上只有一盏灯。", "result": "你看着那盏灯。人还没叫你。"},
	],
	"bg_prologue_shed_oil.jpg": [
		{"label": "草帘", "verb": "掀开", "x": 0.08, "y": 0.18, "text": "帘子是芦席编的。缝里漏进灰白天光，外头是港，不是黑夜。", "result": "你把草帘掀开一条缝。灰光和潮气一起进来，雨星打在手上。"},
		{"label": "酒瓮", "verb": "摇一摇", "x": 0.40, "y": 0.40, "text": "瓮口结着一层薄灰。酒气混着潮气，棚里没有第二个人。", "result": "你摇了摇酒瓮。里头轻轻响了一下，还剩一点，你没喝。"},
		{"label": "门外", "verb": "探头", "x": 0.62, "y": 0.22, "text": "门外泥滩上泊着船。雨是白的，没有闪电。", "result": "你探出门外。泥滩、船、白雨，没有人叫你。"},
	],
	"bg_prologue_table_oil.jpg": [
		{"label": "白绫短札", "verb": "展开", "x": 0.10, "y": 0.20, "text": "母亲的字折得齐整，催你秋分前赶到福州。", "result": "你把短札展开，又折好，塞回袖里。字还是那几行。"},
		{"label": "货引", "verb": "按平", "x": 0.42, "y": 0.36, "text": "泉州货引揉皱了，黑墨押字还在，比短札沉。", "result": "你把揉皱的货引按平。押字糊了一点，还能认。"},
		{"label": "汤碗", "verb": "端起", "x": 0.64, "y": 0.42, "text": "碗沿有一道缺口。汤已经凉了，没人再劝你喝。", "result": "你端起碗。汤是凉的，你又放下了。"},
	],
	"bg_prologue_veteran_oil.jpg": [
		{"label": "空袖", "verb": "看袖口", "x": 0.18, "y": 0.28, "text": "他左袖空着，掖进腰带。右手按在粗陶碗上。", "result": "你看清袖口塞进腰带，里头没有手臂。你把眼睛移开。"},
		{"label": "旧疤", "verb": "别过脸", "x": 0.48, "y": 0.16, "text": "眉骨上那道疤是旧的。他说话时也不遮。", "result": "你别过脸，没有盯着那道疤。"},
		{"label": "陶碗", "verb": "推回去", "x": 0.62, "y": 0.42, "text": "碗是粗陶，酒只剩一层。他没让你碰。", "result": "你把碗往他那边推了推。他按住了，还是没让你碰。"},
	],
	"bg_prologue_rain_oil.jpg": [
		{"label": "泥滩", "verb": "踩一脚", "x": 0.16, "y": 0.44, "text": "退了潮的泥滩陷脚，船底全是黑泥。", "result": "你踩下去。黑泥没过鞋帮。"},
		{"label": "茅棚", "verb": "扶檐", "x": 0.40, "y": 0.16, "text": "棚是茅草和芦席。雨从檐口成线往下滴。", "result": "你扶住檐口。雨水顺着腕子往下淌。"},
		{"label": "海船", "verb": "拉缆", "x": 0.64, "y": 0.30, "text": "船还在，缆没解，等人把话说完。", "result": "你拉了拉缆。船动了一下，人还在棚里。"},
	],
	"bg_prologue_ana_oil.jpg": [
		{"label": "红巾", "verb": "别问", "x": 0.36, "y": 0.14, "text": "头上那块红布被雨打湿了，贴着额。", "result": "你没问那块红布。他自己扯了扯，雨水顺着额角下去。"},
		{"label": "刀", "verb": "只看柄", "x": 0.58, "y": 0.32, "text": "刀插在腰侧，柄磨得发亮，不是摆设。", "result": "你只看了眼刀柄。他的手没离开。"},
		{"label": "赤脚", "verb": "让开", "x": 0.14, "y": 0.44, "text": "他赤着脚站在湿板上，并不躲雨。", "result": "你往边上让了让。湿板很滑。"},
	],
	"bg_prologue_servant_oil.jpg": [
		{"label": "油纸伞", "verb": "接伞", "x": 0.22, "y": 0.14, "text": "伞是油纸，裂了一道缝。雨还是打在他肩上。", "result": "你伸手去接伞。他摇头，伞还举在你头顶外。"},
		{"label": "家书", "verb": "接信", "x": 0.46, "y": 0.36, "text": "他跪着把信递上来。信封是家里的。", "result": "你接过信。信封是家里的，你还没拆。"},
		{"label": "马", "verb": "抚马颈", "x": 0.66, "y": 0.24, "text": "马在身后喷着白气。官道那头还看得见城门。", "result": "你抚了抚马颈。马把气喷在你手上。城门还开着。"},
	],
	"bg_prologue_sea_oil.jpg": [
		{"label": "跳板", "verb": "踏上", "x": 0.30, "y": 0.40, "text": "跳板又窄又滑，一头搭在船舷上。", "result": "你踏上跳板。板子一沉，船舷在另一头。"},
		{"label": "舱灯", "verb": "望舱", "x": 0.58, "y": 0.22, "text": "船舱点着灯。子时的潮已经在退。", "result": "你往舱里看。灯还亮着。潮在退，还没人叫你下去。"},
	],
	"bg_prologue_land_oil.jpg": [
		{"label": "石板路", "verb": "走两步", "x": 0.18, "y": 0.42, "text": "石板被雨浇黑，一路通向城门。", "result": "你在石板上走了两步。鞋底打滑，你又停住。"},
		{"label": "蓑衣", "verb": "抖水", "x": 0.42, "y": 0.24, "text": "蓑衣还在滴水，是从海口穿回来的。", "result": "你抖了抖蓑衣。水珠砸在石板上。"},
		{"label": "城门", "verb": "望门内", "x": 0.64, "y": 0.16, "text": "城门开着。里头是灯，是母亲，是没写完的策问。", "result": "你望向门里的灯。人还站在门外。"},
	],
	"bg_ch1_study.jpg": [
		{"label": "策问", "verb": "按下笔", "x": 0.34, "y": 0.34, "text": "策问写了一半。写到边防，笔尖就停住。", "result": "你把笔按在「边防」旁边，没写下去。"},
		{"label": "短札", "verb": "塞回案角", "x": 0.58, "y": 0.22, "text": "族老催你去临安补试的短札压在案角，边角已经软了。", "result": "你把短札塞回案角。边角更软了。"},
		{"label": "窗", "verb": "推窗", "x": 0.10, "y": 0.16, "text": "窗缝里往屋里钻咸风。雨还没有停。", "result": "你推开一条窗缝。咸风灌进来，雨点打在案上。"},
	],
	"bg_ch1_kaiyuan.jpg": [
		{"label": "经卷", "verb": "压住", "x": 0.16, "y": 0.28, "text": "竹匾上的经卷叫海风吹得打卷，墨还没干透。", "result": "你按住被风吹卷的纸角。墨还没干。"},
		{"label": "镇纸", "verb": "挪开", "x": 0.44, "y": 0.38, "text": "镇纸底下压着半张黄麻纸，细笔勾着断断续续的岸线。", "result": "你挪开镇纸。底下那张黄麻纸露出来。"},
		{"label": "拓包", "verb": "收进袖", "x": 0.64, "y": 0.20, "text": "拓包、薄宣纸、半截墨。净海说石头不骗人。", "result": "你把拓包、宣纸和半截墨收进袖里。"},
	],
	"bg_ch1_fanfang.jpg": [
		{"label": "藤篮", "verb": "侧身过", "x": 0.22, "y": 0.52, "text": "门槛外堆着藤篮和铅封的瓷箱，进出都得侧身。", "result": "你侧着身子从藤篮和瓷箱中间挤过去。"},
		{"label": "算盘", "verb": "别出声", "x": 0.48, "y": 0.50, "text": "柜里算盘珠子响个不停。这一页账还没算完。", "result": "你没打断。算盘珠子还在响。"},
		{"label": "油布", "verb": "拧一把", "x": 0.82, "y": 0.26, "text": "几领刚淋过雨的油布摊在竹竿上，还在滴水。", "result": "你拧了拧油布角。水滴在门槛上。"},
	],
	"bg_ch1_deck.jpg": [
		{"label": "缆绳", "verb": "勒紧", "x": 0.14, "y": 0.36, "text": "缆绳是湿的，勒在掌心里发白。", "result": "你把湿缆又勒紧一圈。掌心发白。"},
		{"label": "帆", "verb": "看看风", "x": 0.46, "y": 0.14, "text": "帆还没全张开。风已经从船尾过来了。", "result": "帆还没满。风从船尾来，你没喊升帆。"},
		{"label": "舱口", "verb": "按住席", "x": 0.60, "y": 0.40, "text": "舱口盖着席。货不能潮，这句话你记得。", "result": "你按住舱口的席。底下的货不能见潮。"},
	],
	"bg_ch1_cove.jpg": [
		{"label": "礁", "verb": "对照", "x": 0.62, "y": 0.28, "text": "北口外头那道礁，官图上没有，船家管它叫旧避风澳。", "result": "你对着那道礁看了一眼。官图上确实没有。"},
		{"label": "锚", "verb": "踢一脚", "x": 0.28, "y": 0.42, "text": "锚吃进沙里。今晚这湾是你的。", "result": "你踢了踢锚索。锚吃得很死。"},
		{"label": "岸线", "verb": "比对", "x": 0.10, "y": 0.20, "text": "岸线断断续续，和净海那张黄麻纸对得上。", "result": "你在心里把这道岸线和黄麻纸对上了。"},
	],
	"bg_ch1_hakata.jpg": [
		{"label": "唐房", "verb": "敲门", "x": 0.58, "y": 0.22, "text": "唐房的门关着。寄物要亲手交，不能撂在阶上。", "result": "你敲了两下。门没开，里头应了一声。"},
		{"label": "码头", "verb": "站定", "x": 0.18, "y": 0.40, "text": "码头上的人看你的船，不看你的脸。", "result": "你在码头上站定。看过来的是船，不是脸。"},
	],
	"bg_ch2_letter.jpg": [
		{"label": "信", "verb": "展开", "x": 0.34, "y": 0.50, "text": "信没落款。纸是开元寺里那种薄宣，折过很多次。", "result": "你把信展开。没有落款，折痕很深。"},
		{"label": "火漆", "verb": "捏碎", "x": 0.49, "y": 0.47, "text": "火漆已经裂了。你拆开之前，它就不是密信了。", "result": "你把裂开的火漆捏成红渣。"},
	],
	"bg_ch2_alley.jpg": [
		{"label": "巷口", "verb": "侧身", "x": 0.22, "y": 0.36, "text": "巷子窄，两个人侧身才能过。墙根是潮的。", "result": "你侧过身。墙根的潮气沾上衣襟。"},
		{"label": "屋檐", "verb": "避水", "x": 0.58, "y": 0.14, "text": "檐水滴在青石上，一声一声，盖过脚步。", "result": "你靠进檐下。水还是滴到肩上。"},
	],
	"bg_ch2_temple.jpg": [
		{"label": "香", "verb": "站一会儿", "x": 0.40, "y": 0.40, "text": "香燃到一半。灰落在石阶上，没人扫。", "result": "你在香前站了一会儿。灰自己往下掉。"},
		{"label": "匾", "verb": "抬头", "x": 0.36, "y": 0.12, "text": "匾上的字你认得。这不是泉州那一座。", "result": "你抬头看匾。字认得，寺不是泉州那座。"},
	],
	"bg_ch2_sulfur.jpg": [
		{"label": "麻袋", "verb": "勒一勒", "x": 0.30, "y": 0.38, "text": "麻袋口用绳勒死。硫黄的气味隔着布也冲。", "result": "你又勒紧了袋口。硫黄味更冲。"},
		{"label": "账", "verb": "合上", "x": 0.56, "y": 0.22, "text": "旧账上这一笔写得很轻，像不想让第二个人看见。", "result": "你把那一页合上。这笔不想让第二个人看见。"},
	],
	"bg_ch2_hakata_temple.jpg": [
		{"label": "寺社", "verb": "推门", "x": 0.48, "y": 0.20, "text": "寺社的门开一条缝。里头有人，不出来迎。", "result": "你把那条缝又推开一点。里头的人还是不出来。"},
		{"label": "短札", "verb": "掏出来", "x": 0.18, "y": 0.40, "text": "净海的短札还在袖里。到了这里才拿得出来。", "result": "你从袖里掏出净海的短札。"},
	],
	"bg_ch2_champa.jpg": [
		{"label": "港", "verb": "扶住船舷", "x": 0.20, "y": 0.38, "text": "港水是温的。船身轻轻撞着堤，不像兴化的冬潮。", "result": "你扶住船舷。港水是温的，船轻轻撞着堤。"},
		{"label": "香料", "verb": "闻一闻", "x": 0.58, "y": 0.22, "text": "岸上有香料的气味，混在潮腥里，分得开。", "result": "你吸了一口气。香料和潮腥分得开。"},
	],
	"bg_ch3_register.jpg": [
		{"label": "名册", "verb": "按住", "x": 0.40, "y": 0.34, "text": "名册翻到你这一页。名字后头新添的两个字，墨还没干。", "result": "你按住那两个还没干的字。墨沾了一点在指上。"},
		{"label": "廊下", "verb": "回头", "x": 0.14, "y": 0.22, "text": "廊下有人等你。不是来道喜的。", "result": "你往廊下看了一眼。等你的人没有道喜。"},
	],
	"bg_ch4_banquet.jpg": [
		{"label": "漆案", "verb": "点一下", "x": 0.42, "y": 0.55, "text": "漆案上的酒画到一半就断了。再往南，谁也没去过。", "result": "你用指头在断掉的那截酒线上点了一下。再往南是空的。"},
		{"label": "酒", "verb": "放下杯", "x": 0.74, "y": 0.54, "text": "酒还温着。席散得很慢，笑声发虚。", "result": "你把杯放下。酒还温，席还没散。"},
	],
	"bg_ch4_yashan.jpg": [
		{"label": "晚潮", "verb": "退开", "x": 0.16, "y": 0.42, "text": "晚潮漫上青石阶，水是温的，带一股腥。", "result": "潮漫上石阶。你往上退了半步。"},
		{"label": "焦痕", "verb": "摩一摩", "x": 0.48, "y": 0.30, "text": "舱板上有一道被火星烫焦的旧痕。你用手摩过。", "result": "你又摩过那道焦痕。火星是旧的。"},
	],
	"bg_ch4_register.jpg": [
		{"label": "火漆", "verb": "拨开", "x": 0.47, "y": 0.60, "text": "火漆印是你亲手捏碎的。红渣还在案上。", "result": "你把案上的红渣拨到一边。印是你捏碎的。"},
		{"label": "号旗", "verb": "按住箱盖", "x": 0.17, "y": 0.36, "text": "旧号旗叠进樟木箱底，不必再挂出来。", "result": "你按住樟木箱盖。号旗不必再拿出来。"},
	],
	"bg_ch4_refugees.jpg": [
		{"label": "灯", "verb": "拨灯芯", "x": 0.55, "y": 0.24, "text": "蕃坊的灯一盏一盏灭了。港里只剩潮声。", "result": "你拨了拨灯芯。外面的灯仍一盏盏灭。"},
		{"label": "册子", "verb": "合上", "x": 0.28, "y": 0.40, "text": "册子边角磨花了。你合上它，又拨了拨灯芯。", "result": "你把册子合上。边角磨手。"},
	],
	"bg_ch4_ledger.jpg": [
		{"label": "算盘", "verb": "拨回去", "x": 0.38, "y": 0.36, "text": "黄杨木算盘还在原处。最后一颗算珠拨回去，声音很轻。", "result": "你把最后一颗算珠拨回梁下。声音很轻。"},
		{"label": "风灯", "verb": "没再点", "x": 0.17, "y": 0.18, "text": "廊下的风灯熄了大半。对账的人已经散了。", "result": "你看了看熄掉的风灯，没有再点。"},
	],
	"bg_ch4_chart.jpg": [
		{"label": "海图", "verb": "吹一吹", "x": 0.42, "y": 0.57, "text": "私家边记摊在膝上。刚添的一行小字，墨还没干。", "result": "你对着没干的墨吹了吹。字还在。"},
		{"label": "北面", "verb": "望北", "x": 0.25, "y": 0.25, "text": "北面海天是黑的。兴化书斋那盏灯，你还记得。", "result": "你望向北面。海天是黑的。书斋那盏灯只在记性里。"},
	],
	"bg_quanzhou_harbor.jpg": [
		{"label": "大船", "x": 0.10, "y": 0.28, "text": "左边那条大船帆还张着。", "result": "你看了看左边的大船。帆还张着，人在甲板上，你没上去。"},
		{"label": "货摊", "x": 0.66, "y": 0.34, "text": "石阶右边摆着摊，筐和瓮堆在路边。", "result": "你在摊边停了一停。筐和瓮让开一条路，人从中间过。"},
	],
	"bg_xinghua_harbor.jpg": [
		{"label": "渔船", "x": 0.36, "y": 0.36, "text": "近处一条渔船半搁在泥滩上。", "result": "你看了看那条渔船。潮还没把它托起来。"},
		{"label": "鱼筐", "x": 0.08, "y": 0.40, "text": "石板上的鱼筐还在滴水。", "result": "你看了一眼鱼筐。水还在滴，没人催你。"},
	],
	"bg_glory_depart.jpg": [
		{"label": "红旗", "x": 0.70, "y": 0.16, "text": "桅上那面旗是素的，没有字。", "result": "风把旗拉开。船在金光里，你还站在石上。"},
		{"label": "缆", "x": 0.38, "y": 0.42, "text": "缆是湿的，从桩上牵到船头。", "result": "你握住湿缆。船在外头等着。"},
	],
	"bg_glory_eve.jpg": [
		{"label": "灯笼", "x": 0.10, "y": 0.28, "text": "灯笼顺着岸排成一串。", "result": "光是暖的。这一船已经装满了。"},
		{"label": "船舷", "x": 0.52, "y": 0.40, "text": "水瓮和米袋都上了船。", "result": "你按住船舷。这一船是你的。"},
	],
	"bg_glory_return.jpg": [
		{"label": "招手", "x": 0.30, "y": 0.40, "text": "岸上有人抬起手。", "result": "不是送行。是认你回来了。"},
		{"label": "货箱", "x": 0.10, "y": 0.34, "text": "油布下的箱子还是齐的。", "result": "你看过封口。货还在。"},
	],
	"bg_glory_gangshou.jpg": [
		{"label": "名册", "x": 0.40, "y": 0.46, "text": "册子摊开，新墨还亮。", "result": "你的手按在册边上。名字已经写下了。"},
		{"label": "庭中", "x": 0.12, "y": 0.30, "text": "庭里有光，人站着等。", "result": "没有人下跪。光从院子里进来。"},
	],
	"bg_glory_fleet.jpg": [
		{"label": "主帆", "x": 0.20, "y": 0.30, "text": "主帆吃满了风。", "result": "这一纲是齐的。浪头上有光。"},
		{"label": "后船", "x": 0.62, "y": 0.34, "text": "后面两条船跟着。", "result": "你没有落下它们。"},
	],
}

## 序章页专属底图（H4）：表里有、文件也在才给，否则 ""（调用方回落酒棚或标题海图）。table 可注入，门禁测缺图回落用
func _prologue_page_bg(scene_id: String, table: Dictionary = PROLOGUE_PAGE_BG) -> String:
	return _SCENE_RUNNER.prologue_page_bg(self, scene_id, table)

const ENDING_BG := {
	"忠肃": "bg_end_temple.jpg",
	"未归": "bg_end_siege.jpg",
	"海上宋鬼": "bg_end_yashan.jpg",
	"泉州蒲氏的船": "bg_end_pu.jpg",
	"纲首": "bg_end_pu.jpg",
	"岸上的根": "bg_end_root.jpg",
	"城里": "bg_end_siege.jpg",
}

func _apply_background(type: String, loc: String) -> void:
	_SCENE_RUNNER.apply_background(self, type, loc)

func _port_bg(loc: String) -> String:
	return _SCENE_RUNNER.port_bg(self, loc)

func _port_bg_has(file_name: String) -> bool:
	return _SCENE_RUNNER.port_bg_has(self, file_name)

func _refresh_port_bg() -> void:
	_SCENE_RUNNER.refresh_port_bg(self)

func _set_background_file(file_name: String) -> void:
	_SCENE_RUNNER.set_background_file(self, file_name)

func _grade_backdrop(file_name: String) -> void:
	_CS_BACKDROP.set_grade(background, "dusk" if ENDING_BG.values().has(file_name) else "neutral")

func _drop_children(box: Node) -> void:
	_SCENE_RUNNER.drop_children(self, box)

func _enter_panel_mode() -> void:
	_SCENE_RUNNER.enter_panel_mode(self)

func _show_investigation_chrome(show: bool) -> void:
	_SCENE_RUNNER.show_investigation_chrome(self, show)

func _unescape_scene_text(s: String) -> String:
	return _SCENE_RUNNER.unescape_scene_text(self, s)

const FACILITY_PLACEHOLDER := {
	"city_exam": {
		"title": "贡院",
		"body": "贡院朱门紧闭。今科未开，阶下只有几个背着书箧的士子在张望。\n你想起叔父留下的那笔债，又摸了摸袖中那份还没押字的货单——科举与海路，眼下还容不得你两头都要。",
	},
	"city_guild": {
		"title": "行会",
		"body": "行首正与几名蕃商核对舱位与脚钱。墙上钉着一张抄来的远港价目。",
	},
	"city_residence": {
		"title": "住处",
		"body": "一间租来的下处，屋角堆着几卷未拆的旧账。",
	},
}

func _setup_missing_scene(scene_id: String) -> void:
	_SCENE_RUNNER.setup_missing_scene(self, scene_id)

func _setup_dynamic_scene(scene_id: String, suffix: String) -> void:
	_SCENE_RUNNER.setup_dynamic_scene(self, scene_id, suffix)

func _setup_market(port_id: String) -> void:
	_MARKET.setup_market(self, port_id)

const MARKET_SIDE_DOOR := "牙人开了侧门，只收先前订下的委办货。"

## 牙行上了门闸的那一句。海口不是城，不写「城中」，也不借城里的战况名（海口跟着城一起闭门）。
## page 为真是牙行页正文，否则是岸上「未开」一排的悬停 / 点按提示。
func _market_shut_line(port_id: String, page: bool) -> String:
	return _MARKET.market_shut_line(self, port_id, page)

func _contract_due_here(port_id: String) -> bool:
	return _MARKET.contract_due_here(self, port_id)

func _broker_held_id(port_id: String) -> String:
	return _MARKET.broker_held_id(self, port_id)

func _on_broker_wait() -> void:
	_MARKET.on_broker_wait(self)

func _on_broker_shut() -> void:
	_MARKET.on_broker_shut(self)

func _add_contract_panel(port_id: String) -> void:
	_MARKET.add_contract_panel(self, port_id)

func _on_accept_contract(offer: Dictionary) -> void:
	_MARKET.on_accept_contract(self, offer)

func _on_deliver_contract(port_id: String) -> void:
	_MARKET.on_deliver_contract(self, port_id)

func _on_abandon_contract() -> void:
	_MARKET.on_abandon_contract(self)

func _make_market_row(port_id: String, good_id: String) -> Control:
	return _MARKET.make_market_row(self, port_id, good_id)

const GOOD_ICON_PATH := "res://assets/goods/good_%s.png"
const GOOD_ICON_SIZE := 96
const GOOD_ICON_SRC := 192
var _good_icon_cache: Dictionary = {}

## 船舱条目前的货图：写进正文的 [img]，不进职事头像记号。
## 记号会把 status_label.text 清空再 add_image，船舱探针读的是 .text，品名就丢了。
## [img] 跟正文一起赋值；无职事时整页仍是 .text，有职事时 append_text 一样能画出图。
## 缺图不加标签，品名与「×数量」仍紧挨着，和没图时同一句。标签写在 nobreak 外面。
func _with_good_icon(gid: String, label: String) -> String:
	return _MARKET.with_good_icon(self, gid, label)

func _good_icon_tex(good_id: String) -> Texture2D:
	return _MARKET.good_icon_tex(self, good_id)

func _market_good_icon(good_id: String) -> TextureRect:
	return _MARKET.market_good_icon(self, good_id)

func _affordable_qty(port_id: String, good_id: String, cap: int) -> int:
	return _MARKET.affordable_qty(self, port_id, good_id, cap)

func _market_buy_tip(port_id: String, good_id: String, amount: int, ship_index: int) -> String:
	return _MARKET.market_buy_tip(self, port_id, good_id, amount, ship_index)

func _market_sell_tip(port_id: String, good_id: String, amount: int, held: int) -> String:
	return _MARKET.market_sell_tip(self, port_id, good_id, amount, held)

func _on_buy(port_id: String, good_id: String, amount: int, ship_index: int) -> void:
	_MARKET.on_buy(self, port_id, good_id, amount, ship_index)

func _on_buy_max(port_id: String, good_id: String, ship_index: int) -> void:
	_MARKET.on_buy_max(self, port_id, good_id, ship_index)

func _on_sell(port_id: String, good_id: String, amount: int, ship_index: int) -> void:
	_MARKET.on_sell(self, port_id, good_id, amount, ship_index)

func _setup_yamen(port_id: String) -> void:
	_MARITIME.setup_yamen(self, port_id)

func _on_apply_permit() -> void:
	_MARITIME.on_apply_permit(self)

## 上报发现：航中或寺观记下的东西要回市舶司呈报才换得赏格与名声
func _setup_reporting() -> void:
	_MARITIME.setup_reporting(self)

func _on_report_discovery(did: String) -> void:
	_MARITIME.on_report_discovery(self, did)

func _setup_title_and_invest(port_id: String) -> void:
	_MARITIME.setup_title_and_invest(self, port_id)

func _on_invest_port(port_id: String) -> void:
	_MARITIME.on_invest_port(self, port_id)

func _attention_desc() -> String:
	return _MARITIME.attention_desc()

# ── 工席 ────────────────────────────────────────────
## 设施页里一桩事一张潮玻璃。和岸门同一块材料，横排放，放不下就换行。

func _begin_benches(host: Node = null) -> void:
	_SHORE.begin_benches(self, host)

func _end_benches() -> void:
	_SHORE.end_benches(self)

func _center_benches() -> void:
	_SHORE.center_benches(self)

func _uncenter_benches() -> void:
	_SHORE.uncenter_benches(self)

func _lock_slip_wrap(lbl: Label) -> void:
	_SLIP.lock_wrap(lbl, _slip_host is HFlowContainer)

func _slip_body() -> VBoxContainer:
	return _SLIP.card_body(_slip_host, choices_container)

func _slip_title(body: VBoxContainer, title: String, aside := "") -> Label:
	return _SLIP.add_title(body, title, aside, _slip_host is HFlowContainer)

func _slip_note(body: VBoxContainer, text: String, color: Color = UiTheme.TEXT_DIM) -> Label:
	return _SLIP.add_note(body, text, color, _slip_host is HFlowContainer)

## 钮行上方留一道空，旁注不贴钮。pin：空档可伸，钮行压到卡底——同排卡被拉高时两枚钮齐平。
func _slip_row(body: VBoxContainer, pin := false) -> HFlowContainer:
	return _SLIP.add_row(body, pin)

func _slip_chip(row: Node, text: String, cb: Callable, accent := false) -> Button:
	return _SLIP.add_chip(row, text, cb, accent)

## 只读态的钮：同一块 chip 皮，disabled、不聚焦、箭头光标。
func _slip_stamp(row: Node, text: String) -> Button:
	return _SLIP.add_stamp(row, text)

## 工席上只有这一个动作时，整张卡都可点（照 _make_shore_door）。
func _slip_whole(btn: Button) -> void:
	_SLIP.whole_card(btn)

# ── 船屋 ────────────────────────────────────────────

## 船屋页港名（题签用）。scene_id 形如 quanzhou_shipyard。
func _yard_port_name() -> String:
	return _YARD.yard_port_name(self)

## 船屋成功题签：港名・事由 + 历法日期；朱印见 UiTransition.drydock_seal。失败路径不走这里。
func _yard_success_transition(act: String) -> void:
	await _YARD.yard_success_transition(self, act)

func _setup_shipyard(port_id: String) -> void:
	_YARD.setup_shipyard(self, port_id)

func _yard_offer(catalog: Array, sid: String) -> Dictionary:
	return _YARD.yard_offer(catalog, sid)

func _on_berth_switch(ship_index: int) -> void:
	await _YARD.on_berth_switch(self, ship_index)

func _on_repair_hull(cost: int) -> void:
	await _YARD.on_repair_hull(self, cost)

func _on_hire_to_min(cost: int) -> void:
	_YARD.on_hire_to_min(self, cost)

func _on_borrow(amt: int) -> void:
	_YARD.on_borrow(self, amt)

func _on_repay(pay: int) -> void:
	_YARD.on_repay(self, pay)

func _on_buy_ship(type_id: String, price: int) -> void:
	await _YARD.on_buy_ship(self, type_id, price)

func _on_dismiss_crew(role_id: String) -> void:
	_YARD.on_dismiss_crew(self, role_id)

func _on_hire_candidate(crew_id: String) -> void:
	_YARD.on_hire_candidate(self, crew_id)

func _on_hire_crew(ship_index: int, hire_n: int, hire_cost: int) -> void:
	_YARD.on_hire_crew(self, ship_index, hire_n, hire_cost)

func _on_upgrade(ship_index: int, kind: String, shown_cost: int) -> void:
	await _YARD.on_upgrade(self, ship_index, kind, shown_cost)

func _on_buy_supplies(n: int, wp: int, gp: int) -> void:
	_YARD.on_buy_supplies(self, n, wp, gp)

# ── 玉湖陈宅（兴化住宅）────────────────────────────

const CHEN_ZAN_STAKE := 3000
const CHEN_ZAN_FROM_YEAR := 1270
const CHEN_ZAN_MIN_FAME := 15

## 本地 main 的兴化玉湖陈宅（1268 殿试前的乡土写入点、陈瓒船股）；云端 7f92 的通用「住处」在下面。
## 合并时按云端为准保留通用住处，兴化一港改走陈宅（陈文龙的家在兴化玉湖）。
## （lane w20-a9 第十三刀二：本支追加进 scripts/ui/ResidencePage.gd，真身在那边；这里留同名同签名一行转发）
func _setup_residence_chen(port_id: String) -> void:
	_RESIDENCE.setup_residence_chen(self, port_id)

## 陈瓒入船股只在兴化第一段 besieged 起点之前出（从战况表推，不写死月份）：
## 围城起他在城里募兵守城、倾家财起兵，不再拿钱入你的船股。生死另归 _chen_zan_alive 管。
func _chen_zan_stake_open() -> bool:
	return _PORT_SESSION.chen_zan_stake_open(self)

func _setup_tavern(port_id: String) -> void:
	_TAVERN.setup_tavern(self, port_id)

## 酒馆墙上：市井札薄（_TAVERN_NEWS_WALL）。最近投放新闻，新的在前；无则不上墙。
func _setup_news_wall() -> void:
	_TAVERN_NEWS_WALL.mount(choices_container, 3)

func _setup_story_hooks(port_id: String) -> void:
	_TAVERN.setup_story_hooks(self, port_id)

func _on_story_hook(hook: Dictionary, port_id: String) -> void:
	_TAVERN.on_story_hook(self, hook, port_id)

func _on_gather_intel(port_id: String) -> void:
	_TAVERN.on_gather_intel(self, port_id)

func _setup_hiring(port_id: String) -> void:
	_TAVERN.setup_hiring(self, port_id)

func _person_slip(ch: Dictionary, title: String, aside: String, level := 0) -> VBoxContainer:
	return _TAVERN.person_slip(self, ch, title, aside, level)

func _person_foot(info: VBoxContainer, note: String) -> HBoxContainer:
	return _TAVERN.person_foot(info, note)

func _seal_chip(btn: Button) -> void:
	_TAVERN.seal_chip(btn)

## 职事品级。数据里只有 1–3，不再用星号。
func _skill_rank(n: int) -> String:
	return _HUD_BAR.skill_rank(self, n)

func _setup_inn(port_id: String) -> void:
	_TAVERN.setup_inn(self, port_id)

const INN_RATE := 15
const HOME_RATE := 5
const EXAM_COPY_DAYS := 3
const EXAM_STIPEND := 30
const GUILD_CREDIT_WIDE := 8
const GUILD_JOIN_PORTS := ["quanzhou", "hakata", "guangzhou"]
const GUILD_JOIN_FEE := 2000
const GUILD_JOIN_CREDIT := 8
const GUILD_JOIN_CREDIT_GAIN := 4
const GUILD_JOIN_NETWORK_GAIN := 2
const EXAM_SIT_DAYS := 15
## 赴试只兴化、泉州（P7 §贡院）；别港贡院只剩誊录。port_id 是 {港}_exam 去后缀后的基港 id。
const EXAM_SIT_PORTS := ["xinghua", "quanzhou"]
## 贡院只两张卡，按内容高只占上半页、离开钮下一大片空；卡压到这个高，钮行压卡底。
const EXAM_SLIP_MIN_H := 220

## 行会页 id 是港卡 city_guild 按 current_scene_id 改写的 {港}_guild；入行港判定与 guild_<港> 旗标一律记在基港 id 上。
## 尾部 _guild 剥尽（{港}_guild_guild 也收回基港），否则三港在实际页 id 下认不出，或同港旗标记成两份、会费扣两次。
func _guild_port_id(page_id: String) -> String:
	return _GUILD.guild_port_id(page_id)

## 行会：出港行情抄本。酒馆打听仍费一日只吐一条；这里钉在墙上，不耗日。
func _setup_guild(port_id: String) -> void:
	_GUILD.setup_guild(self, port_id)

## 入行：只泉州 / 博多 / 广州。已入行只看账；条件不足按钮仍在，按下只说缘由。
func _add_guild_join_slip(port_id: String) -> void:
	_GUILD.add_guild_join_slip(self, port_id)

## 返回不收的缘由；空串即可入行。
func _guild_join_block(port_id: String) -> String:
	return _GUILD.guild_join_block(self, port_id)

func _on_guild_join(port_id: String) -> void:
	await _GUILD.on_guild_join(self, port_id)

## 可复用的短过渡：淡入墨幕 → 题签擦出（title + 小朱印 seal）、副题浮起 → 停一拍 → 淡出，约 2.4 秒。
## at_black 在全黑时调（通常是 load_scene，页面在黑幕底下换好）；await 到过渡结束才返回。
## headless / -s 工具脚本 / 巡检关闭（Cinematics.live() 为假）时不演：当帧调 at_black 就返回，不 await、不延迟。
func play_transition(title: String, subtitle := "", at_black := Callable(), seal := "") -> void:
	await _SCENE_RUNNER.play_transition(self, title, subtitle, at_black, seal)

func _setup_exam(port_id: String) -> void:
	_GUILD.setup_exam(self, port_id)

func _exam_slip() -> VBoxContainer:
	return _GUILD.exam_slip(self)

## 誊录：与赴试同一时序——工钱与学者倾向先落袋，再 advance_days。
## 三月末誊录会跨入四月，月初 _settle_history 按倾向锁 1268 身份、pay_wages 按现银发饷。
func _on_exam_copy(_port_id: String) -> void:
	_GUILD.on_exam_copy(self, _port_id)

func _exam_sat_flag() -> String:
	return _GUILD.exam_sat_flag()

## 赴试：只兴化、泉州，每章一次，费 15 日。不发钱、不跳章、不改船。
## 身份相关旗标/倾向必须写在 advance_days 之前：三月下旬赴试会跨入四月，
## 月初 _settle_history 会按 exam_sat 与倾向锁 1268 身份。
func _on_exam_sit(port_id: String) -> void:
	await _GUILD.on_exam_sit(self, port_id)

## 住宅：看边记、便宜歇息。候风仍去旅店——下处等不到风向。
func _setup_residence(port_id: String) -> void:
	_RESIDENCE.setup_residence(self, port_id)

const TEMPLE_LOOK_DAYS := 1
const TEMPLE_RUB_DAYS := 1

## 寺观：上陆勘见近侧旧迹。记入册子，拓纸入边记；赏格仍回市舶司呈报——不在这里发名声。
func _setup_temple(port_id: String) -> void:
	_RESIDENCE.setup_temple(self, port_id)

func _temple_rub_note(name: String, hook: String) -> String:
	return _RESIDENCE.temple_rub_note(name, hook)

func _has_temple_rub(name: String) -> bool:
	return _RESIDENCE.has_temple_rub(name)

func _on_temple_look(did: String, name: String) -> void:
	_RESIDENCE.on_temple_look(self, did, name)

func _on_temple_rub(did: String, name: String, hook: String) -> void:
	_RESIDENCE.on_temple_rub(self, did, name, hook)

## 提示下一次季风转向还有多久
func _monsoon_forecast() -> String:
	return _PORT_SESSION.monsoon_forecast(self)

func _contract_rest_mark(days: int) -> String:
	return _PORT_SESSION.contract_rest_mark(self, days)

func _on_rest(days: int, port_id: String, rate: int = INN_RATE, place: String = "店中") -> void:
	_PORT_SESSION.on_rest(self, days, port_id, rate, place)

func _collect_spreads(port_id: String, limit: int = 3) -> Array:
	return _PORT_SESSION.collect_spreads(self, port_id, limit)

func _gather_price_intel(port_id: String) -> String:
	return _PORT_SESSION.gather_price_intel(self, port_id)

func _add_npc_button(npc_id: String, fallback_name: String) -> void:
	_NPC.add_npc_button(self, npc_id, fallback_name)

func _on_meet_npc(npc_id: String, fallback_name: String) -> void:
	_NPC.on_meet_npc(self, npc_id, fallback_name)

func _show_npc_mode(npc_id: String, fallback_name: String) -> void:
	_NPC.show_npc_mode(self, npc_id, fallback_name)

func _set_npc_speech(text: String) -> void:
	_NPC.set_npc_speech(self, text)

func _on_npc_intel(n_name: String) -> void:
	_NPC.on_npc_intel(self, n_name)

func _on_npc_bribe(n_name: String) -> void:
	_NPC.on_npc_bribe(self, n_name)

func _on_npc_leave() -> void:
	_NPC.on_npc_leave(self)

# ══════════════════════════════════════════════════════
#  标题 / 港口 / 调查
# ══════════════════════════════════════════════════════

func _setup_title_mode(scene_data: Dictionary) -> void:
	_TITLE.setup_title_mode(self, scene_data)

func _on_start_game_pressed(next_scene: String) -> void:
	await _TITLE.on_start_game_pressed(self, next_scene)

func _setup_port_mode(scene_data: Dictionary) -> void:
	_PORT_SESSION.setup_port_mode(self, scene_data)

func _build_shore() -> void:
	_SHORE.build_shore(self)

func _clear_shore() -> void:
	_SHORE.clear_shore(self)

func _shore_title_once(kind: String, build: Callable) -> void:
	_SHORE.shore_title_once(self, kind, build)

func _fit_port_title() -> void:
	_SHORE.fit_port_title(self)

func _shore_pin_shipyard() -> bool:
	return _SHORE.shore_pin_shipyard(self)

func _refresh_shore() -> void:
	_SHORE.refresh_shore(self)

func _on_reread_ending() -> void:
	_PORT_SESSION.on_reread_ending(self)

func _band_slip(slip_name: String) -> Array:
	return _SHORE.band_slip(self, slip_name)

func _band_head(col: Node, title: String, seal := "", aside := "") -> HBoxContainer:
	return _SHORE.band_head(self, col, title, seal, aside)

func _band_line(col: Node, text: String, color: Color, px := 16, title := false) -> Label:
	return _SHORE.band_line(self, col, text, color, px, title)

func _shore_band() -> VBoxContainer:
	return _SHORE.shore_band(self)

func _shore_action(label: String, size: Vector2, accent: bool, callback: Callable) -> Button:
	return _SHORE.shore_action(self, label, size, accent, callback)

func _make_shore_door(fac: Dictionary, pinned_yard: bool) -> Control:
	return _SHORE.make_shore_door(self, fac, pinned_yard)

const SPECIAL_ICON := {
	"siege_muster": "yamen", "siege_grain": "market", "siege_wall": "shipyard",
	"siege_envoy": "tavern", "siege_nangshan": "yamen", "siege_nunnery": "temple",
	"special_hanjiang_escape": "hanjiang", "special_resign_1275": "exam",
	"special_yashan": "shipyard", "special_gangshou_end": "yamen",
	"siege_enter": "yamen",
}
const DOOR_MARK := {
	"market": "牙", "exam": "贡", "guild": "会", "shipyard": "船", "tavern": "酒", "inn": "店",
	"residence": "宅", "temple": "寺", "yamen": "舶",
	"siege_muster": "兵", "siege_grain": "粮", "siege_wall": "城", "siege_envoy": "使", "siege_nangshan": "伏",
	"special_hanjiang_escape": "帆", "special_resign_1275": "辞", "special_yashan": "崖", "special_gangshou_end": "纲",
	"siege_enter": "城",
}

func _door_watermark(fac: Dictionary) -> Control:
	return _SHORE.door_watermark(self, fac)

func _make_shore_shut(fac: Dictionary) -> Button:
	return _SHORE.make_shore_shut(self, fac)

func _on_shore_shut() -> void:
	_SHORE.on_shore_shut(self)

func _on_shore_wait() -> void:
	_SHORE.on_shore_wait(self)

func _on_set_sail() -> void:
	_PORT_SESSION.on_set_sail(self)

func _show_save_dialog(read_only := false) -> void:
	_SAVE.show_save_dialog(self, read_only)

func _on_save_dim_input(event: InputEvent) -> void:
	_SAVE.on_save_dim_input(self, event)

func _close_save_sheet() -> void:
	_SAVE.close_save_sheet(self)

func _on_save_slot(slot: int) -> void:
	_SAVE.on_save_slot(self, slot)

func _on_load_slot(slot: int) -> void:
	_SAVE.on_load_slot(self, slot)

# ══════════════════════════════════════════════════════
#  章节推进
# ══════════════════════════════════════════════════════

## 入港结算：记下走过的港口，够条件就开下一章。
## 只有 ports.json 里登记的港口算数——剧情场景不是港口。
func _on_enter_port(port_id: String) -> void:
	_PORT_SESSION.on_enter_port(self, port_id)

func _beats_book():
	return _SCENE_RUNNER.beats_book(self)

func _note_beat_scene(scene_id: String) -> void:
	_SCENE_RUNNER.note_beat_scene(self, scene_id)

func _beat_scene_chosen(scene_id: String) -> bool:
	return _SCENE_RUNNER.beat_scene_chosen(self, scene_id)

func _era_summary_lines(years: int) -> Array:
	return _CHAPTER.era_summary_lines(self, years)

func _show_chapter_dialog(res: Dictionary) -> void:
	_CHAPTER.show_dialog(self, res)

func _chapter_body_height(text: String, body_w := 560) -> int:
	return _CHAPTER.body_height(self, text, body_w)

func _cinema_before_sheet(res: Dictionary) -> bool:
	return _CHAPTER.cinema_before_sheet(self, res)

func _ending_cinema_key(res: Dictionary) -> String:
	return _CHAPTER.ending_cinema_key(res)

func _confirm_chapter_sheet() -> void:
	await _CHAPTER.confirm_sheet(self)

func _select_market_ship(idx: int) -> void:
	_MARKET.select_market_ship(self, idx)

func _cn_chapter(n: int) -> String:
	return _CHAPTER_FLOW.cn_chapter(self, n)

func _on_facility_pressed(fac: Dictionary) -> void:
	_PORT_SESSION.on_facility_pressed(self, fac)

func _setup_investigation_mode(scene_data: Dictionary) -> void:
	_SCENE_RUNNER.setup_investigation_mode(self, scene_data)

func _add_fallback_return_button() -> void:
	_SCENE_RUNNER.add_fallback_return_button(self)

func _add_leave_button(port_id: String) -> void:
	_SCENE_RUNNER.add_leave_button(self, port_id)

func _on_investigate_pressed(inv_data: Dictionary, btn: Button) -> void:
	_SCENE_RUNNER.on_investigate_pressed(self, inv_data, btn)

func show_choices(choices: Array) -> void:
	_SCENE_RUNNER.show_choices(self, choices)

func _choice_host() -> Node:
	return _SCENE_RUNNER.choice_host(self)

func _dialogue_choice_buttons() -> Array:
	return _SCENE_RUNNER.dialogue_choice_buttons(self)

func _ensure_stage_spots() -> Control:
	return _SCENE_RUNNER.ensure_stage_spots(self)

func _clear_stage_spots() -> void:
	_SCENE_RUNNER.clear_stage_spots(self)

const _SPOT_ANCHOR: Array[Vector2] = [Vector2(0.07, 0.16), Vector2(0.56, 0.22), Vector2(0.28, 0.42)]

func _mount_stage_spots(file: String, investigations: Array) -> void:
	_SCENE_RUNNER.mount_stage_spots(self, file, investigations)

func _place_stage_spot(btn: Button, index: int, spot: Dictionary) -> void:
	_SCENE_RUNNER.place_stage_spot(self, btn, index, spot)

func _stage_spot_button(label: String) -> Button:
	return _SCENE_RUNNER.stage_spot_button(self, label)

func _on_stage_look(spot: Dictionary, btn: Button) -> void:
	_SCENE_RUNNER.on_stage_look(self, spot, btn)

func _is_page_turn(label: String) -> bool:
	return _SCENE_RUNNER.is_page_turn(self, label)

func _on_choice_pressed(choice_data: Dictionary) -> void:
	_SCENE_RUNNER.on_choice_pressed(self, choice_data)

func apply_effects(effects: Dictionary) -> void:
	_SCENE_RUNNER.apply_effects(self, effects)

func _apply_cargo_loss(token: String) -> void:
	_SCENE_RUNNER.apply_cargo_loss(self, token)

func _discovery_id_for(token: String) -> String:
	return _SCENE_RUNNER.discovery_id_for(self, token)

func _on_stage_click(event: InputEvent) -> void:
	if not _cg_dialogue or not investigation_mode.visible:
		return
	if not (event is InputEventMouseButton):
		return
	var mb := event as InputEventMouseButton
	if not mb.pressed or mb.button_index != MOUSE_BUTTON_LEFT:
		return
	var first: Button = null
	for c in _dialogue_choice_buttons():
		var b := c as Button
		if not b.has_meta(&"page_turn"):
			return
		if first == null and not b.disabled:
			first = b
	if first != null:
		accept_event()
		first.pressed.emit()

func _gui_input(event: InputEvent) -> void:
	_on_stage_click(event)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_accept"):
		if is_instance_valid(_chapter_host):
			_confirm_chapter_sheet()
			get_viewport().set_input_as_handled()
		elif is_instance_valid(_save_host):
			_close_save_sheet()
			get_viewport().set_input_as_handled()
		elif _activate_first_choice():
			get_viewport().set_input_as_handled()
	elif OS.is_debug_build() and event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F12:
			_debug_preview_ending()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_F11:
			_debug_jump_port()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_F9:
			# Lane N：岸上预览接舷题签（不入存档、不改舰队）
			_COMBAT_SHORE.preview_boarding(self, true)
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_F7:
			# Lane Z3：伙伴草案预览浮页（只读剪影卡；再按关闭）
			_toggle_companion_preview()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_F8:
			# Lane L：岸上叠 VisionStage（立像裱框）；B/Esc 合上
			_open_vision_stage()
			get_viewport().set_input_as_handled()

func _activate_first_choice() -> bool:
	var hosts: Array = []
	if _cg_dialogue and _page_footer != null:
		var box := _page_footer.get_node_or_null("StageChoices")
		if box != null:
			hosts.append(box)
	hosts.append(choices_container)
	for host in hosts:
		for child in host.get_children():
			if child is Button and not (child as Button).disabled and not child.has_meta("no_enter") and (child as Control).is_visible_in_tree():  # no_enter：花钱花日子 / 立旗的钮要点，回车不替人按；is_visible_in_tree：收起的页（海战 / 过场一层铺在上面时整页收起、钮还挂着）上的门按不得
				(child as Button).pressed.emit()
				return true
	if title_mode.visible and start_button.visible and not start_button.disabled:
		start_button.pressed.emit()
		return true
	return false

## 调试局跳港。第一次泉州（剧情九卡），再按福州（通用九卡），再按兴化回访。
## 设施页 current_scene_id 是 {港}_guild，要剥后缀，否则会误跳回泉州。
func _debug_jump_port() -> void:
	_DEBUG.debug_jump_port(self)

## 调试局预览了结弹窗。沙盒攒到八万+占城太慢，云电脑点验用。
func _debug_preview_ending() -> void:
	_DEBUG.debug_preview_ending(self)

# ══ 以下为本地 main 的新增函数，合并时因所在区块让位云端而被丢，按「本地纯新增保留」原样补回（2026-09-25） ══
const CARD_HANJIANG := "special_hanjiang_escape"
const CARD_SIEGE_MUSTER := "siege_muster"      # 衙门・募兵 / 石手军
const CARD_SIEGE_GRAIN := "siege_grain"        # 市场・屯粮
const CARD_SIEGE_WALL := "siege_wall"          # 船厂・修城墙
const CARD_SIEGE_ENVOY := "siege_envoy"        # 酒馆・使者
const CARD_SIEGE_NANGSHAN := "siege_nangshan"  # 囊山设伏
const CARD_SIEGE_NUNNERY := "siege_nunnery"    # 福州尼寺（不可操作）
const CARD_SIEGE_ENTER := "siege_enter"        # 兴化海口・入城（守城页只在城里开）
## 从兴化海口进城那一句（「入城」卡与海口旧档自动入城共用）
const SIEGE_ENTER_LOG := "你从海口进了城。城门在身后合上。"
const CARD_RESIGN := "special_resign_1275"
const CARD_YASHAN := "special_yashan"
const CARD_GANGSHOU := "special_gangshou_end"

func _check_absent_from_xinghua() -> bool:
	return _CHAPTER_FLOW.check_absent_from_xinghua(self)

func _make_facility_card(fac: Dictionary) -> Control:
	return _PORT_SESSION.make_facility_card(self, fac)

func _on_gangshou_end() -> void:
	_CHAPTER_FLOW.on_gangshou_end(self)

const HANJIANG_DAYS := 7
const HANJIANG_END_PLACE := "旧避风澳"
## 兴化再陷前一月的这一日起，涵江卡的副题改成催促（城破月从战况表推，不写死）
const HANJIANG_URGENT_DAY := 20

func _on_hanjiang_escape() -> void:
	_CHAPTER_FLOW.on_hanjiang_escape(self)

func _on_resign_1275() -> void:
	_CHAPTER_FLOW.on_resign_1275(self)

func _on_siege_card(card_id: String) -> void:
	_SIEGE.on_siege_card(self, card_id)

func _on_yashan() -> void:
	_CHAPTER_FLOW.on_yashan(self)

func _resign_decided() -> bool:
	return _CHAPTER_FLOW.resign_decided(self)

func _setup_ended_port() -> void:
	_PORT_SESSION.setup_ended_port(self)

func _ended_port_base() -> String:
	return _PORT_SESSION.ended_port_base(self)

func _epilogue_slip() -> Control:
	return _PORT_SESSION.epilogue_slip(self)

func _setup_quanzhou_standoff(port_id: String) -> void:
	_CHAPTER_FLOW.setup_quanzhou_standoff(self, port_id)

func _setup_siege_port() -> void:
	_SIEGE.setup_siege_port(self)

func _siege_stat_slip() -> Control:
	return _SIEGE.siege_stat_slip(self)

const SIEGE_DIRE_DAYS := 10

## 城防账的告急行：离首守城破时点不足 SIEGE_DIRE_DAYS 日时给一句，其余日子空串
func _siege_dire_warning() -> String:
	return _SIEGE.siege_dire_warning(self)

func _siege_enter_subtitle() -> String:
	return _SIEGE.siege_enter_subtitle(self)

func _siege_fall_point() -> Dictionary:
	return _SIEGE.siege_fall_point(self)

func _seal_mark(ch: String) -> Control:
	return _HUD_BAR.seal_mark(self, ch)

func _cn_num(n: int, liang := false) -> String:
	return _HUD_BAR.cn_num(self, n, liang)

func _show_notice_dialog(title: String, head: String, text: String, ending: String = "", aside: String = "") -> void:
	_HUD_BAR.show_notice_dialog(self, title, head, text, ending, aside)

func _hanjiang_miss(before_ym: String, here: String) -> String:
	return _CHAPTER_FLOW.hanjiang_miss(self, before_ym, here)

func _hanjiang_miss_death(here: String) -> void:
	_CHAPTER_FLOW.hanjiang_miss_death(self, here)

func _hanjiang_miss_letter() -> void:
	_CHAPTER_FLOW.hanjiang_miss_letter(self)

func _siege_active() -> bool:
	return _SIEGE.siege_active(self)

func _siege_due() -> bool:
	return _SIEGE.siege_due(self)

func _xinghua_fall_yms() -> Array:
	return _SIEGE.xinghua_fall_yms(self)

func _first_siege_fall_ym() -> String:
	return _SIEGE.first_siege_fall_ym(self)

func _chen_zan_alive() -> bool:
	return _SIEGE.chen_zan_alive(self)

func _settle_overdue_siege() -> bool:
	return _SIEGE.settle_overdue_siege(self)

func _siege_overdue() -> bool:
	return _SIEGE.siege_overdue(self)

func _settle_pending_siege_fall() -> bool:
	return _SIEGE.settle_pending_siege_fall(self)

func _settle_siege_before_shore() -> bool:
	return _SIEGE.settle_siege_before_shore(self)

func _siege_buy_grain() -> void:
	_SIEGE.siege_buy_grain(self)

func _siege_cards() -> Array:
	return _SIEGE.siege_cards(self)

func _siege_envoy() -> void:
	_SIEGE.siege_envoy(self)

const SIEGE_FALL_WORD := {"援绝": "援绝", "粮尽": "粮尽", "三阵毕": "力竭"}

func _siege_fall(reason: String) -> void:
	_SIEGE.siege_fall(self, reason)

func _siege_fall_signoff() -> String:
	return _SIEGE.siege_fall_signoff(self)

func _siege_lin_hua() -> void:
	_SIEGE.siege_lin_hua(self)

func _siege_muster() -> void:
	_SIEGE.siege_muster(self)

func _siege_nangshan() -> void:
	_SIEGE.siege_nangshan(self)

func _show_siege_report(head: String, text: String) -> void:
	_SIEGE.show_siege_report(self, head, text)

func _siege_repair_wall() -> void:
	_SIEGE.siege_repair_wall(self)

func _special_cards() -> Array:
	return _CHAPTER_FLOW.special_cards(self)

func _hanjiang_card_subtitle() -> String:
	return _CHAPTER_FLOW.hanjiang_card_subtitle(self)

func _yashan_turn_back() -> void:
	_CHAPTER_FLOW.yashan_turn_back(self)

func _attach_quiet(parent: Node, block: Node) -> void:
	_HUD_BAR.attach_quiet(self, parent, block)

func _lift_texts(n: Node, stash: Array) -> void:
	_HUD_BAR.lift_texts(self, n, stash)

func _epilogue_rows(text: String, width := 724.0) -> int:
	return _PORT_SESSION.epilogue_rows(self, text, width)

var _shore_pin_hand := ""

func _shore_pin_today() -> bool:
	return _SHORE.shore_pin_today(self)

func _market_held_text(good_id: String, held: int) -> String:
	return _MARKET.market_held_text(self, good_id, held)

func _market_sell_short(good_id: String, amount: int, held: int, n: int) -> String:
	return _MARKET.market_sell_short(self, good_id, amount, held, n)

func _market_kept_note(good_id: String, head: String) -> String:
	return _MARKET.market_kept_note(self, good_id, head)

func _mount_price_row(info: VBoxContainer, price_lbl: Label, port_id: String, good_id: String) -> void:
	_MARKET.mount_price_row(self, info, price_lbl, port_id, good_id)

const _SIEGE_MELEE := preload("res://scripts/combat/SiegeMelee.gd")
## 守城行事表、外援两样新玩法的开关（CombatSwitches，默认开；关掉守城页逐字回旧）
const _SIEGE_SWITCHES := preload("res://scripts/combat/CombatSwitches.gd")
## 一到六期新概念的旁注小笺（lane w54-polish，开关 combat_notes）：守城页、外援、牙行战时价头一回露面各出一张
const _COMBAT_NOTES := preload("res://scripts/ui/CombatNotes.gd")

## 某月初一的历法写法：{abs 绝对日, era 「景炎元年」, month 「腊月」}；ym 为空返回空表（同 _siege_fall_point 的取法：
## 借 Calendar 自己的写法算，临时拨到那一天、算完拨回，年号月名和顶栏同一套）
func _siege_ym_point(ym: String) -> Dictionary:
	return _SIEGE.siege_ym_point(self, ym)

func _siege_schedule() -> Array:
	return _SIEGE.siege_schedule(self)

func _siege_band_row() -> Control:
	return _SIEGE.siege_band_row(self)

func _siege_schedule_slip() -> Control:
	return _SIEGE.siege_schedule_slip(self)

func _first_siege_start_ym() -> String:
	return _SIEGE.first_siege_start_ym(self)

func _siege_day_name(abs_day: int) -> String:
	return _SIEGE.siege_day_name(self, abs_day)

func _siege_door_sub(fac: Dictionary) -> String:
	return _SIEGE.siege_door_sub(self, fac)

func _siege_door_note(card_id: String) -> String:
	return _SIEGE.siege_door_note(self, card_id)

func _siege_page_foot(card_id: String) -> void:
	_SIEGE.siege_page_foot(self, card_id)

const SIEGE_CONVOY_MAX := 120
const SIEGE_LEVY := 150
const SIEGE_LEVY_CEILING := 1000
const SIEGE_TIMBER_WALL := 40

## 各样外援费几日：米从涵江海口挑进城两日、乡兵从乡里赶来三日、帆桅拆下扛上城头一日、出海劫粮道来回四日
const SIEGE_RELIEF_DAYS := {"convoy": 2, "levy": 3, "timber": 1, "raid": 4}

## 再费 days 日还在城破那天之前（推不出城破时点的不拦）
func _siege_days_fit(days: int) -> bool:
	return _SIEGE.siege_days_fit(self, days)

func _siege_levy_room() -> int:
	return _SIEGE.siege_levy_room(self)

func _siege_convoy_qty() -> int:
	return _SIEGE.siege_convoy_qty(self)

func _siege_relief_convoy() -> int:
	return _SIEGE.siege_relief_convoy(self)

func _siege_relief_levy() -> int:
	return _SIEGE.siege_relief_levy(self)

func _siege_relief_timber(i: int) -> int:
	return _SIEGE.siege_relief_timber(self, i)

func _siege_raid_block() -> String:
	return _SIEGE.siege_raid_block(self)

func _siege_relief_raid() -> Dictionary:
	return _SIEGE.siege_relief_raid(self)

func _siege_raid_cut(rd: int) -> float:
	return _SIEGE.siege_raid_cut(self, rd)

func _siege_relief_days(card_id: String) -> int:
	return _SIEGE.siege_relief_days(self, card_id)

func _siege_timber_ships() -> Array:
	return _SIEGE.siege_timber_ships(self)

func _siege_relief_line() -> String:
	return _SIEGE.siege_relief_line(self)

func _siege_relief_head(title: String, info: String) -> void:
	_SIEGE.siege_relief_head(self, title, info)

func _siege_relief_button(text: String, days: int, act: Callable) -> void:
	_SIEGE.siege_relief_button(self, text, days, act)

func _siege_relief_convoy_section() -> void:
	_SIEGE.siege_relief_convoy_section(self)

func _siege_relief_levy_section() -> void:
	_SIEGE.siege_relief_levy_section(self)

func _siege_relief_timber_section() -> void:
	_SIEGE.siege_relief_timber_section(self)

func _siege_relief_raid_section() -> void:
	_SIEGE.siege_relief_raid_section(self)

func _yashan_breakout_button(p_known_here: bool) -> void:
	_CHAPTER_FLOW.yashan_breakout_button(self, p_known_here)

func _yashan_breakout(p_known_here: bool) -> void:
	_CHAPTER_FLOW.yashan_breakout(self, p_known_here)

func _on_yashan_battle(outcome: String, data: Dictionary) -> void:
	_CHAPTER_FLOW.on_yashan_battle(self, outcome, data)

func _yashan_ending_sheet(p_out: bool) -> void:
	_CHAPTER_FLOW.yashan_ending_sheet(self, p_out)

func _yashan_fleet_power() -> float:
	return _CHAPTER_FLOW.yashan_fleet_power(self)

func _siege_notes(side: Control) -> void:
	_SIEGE.siege_notes(self, side)

func _no_enter(btns: Array) -> void:
	_PORT_SESSION.no_enter(self, btns)

func _fork_no_enter(btn: Button, choices: Array) -> void:
	_PORT_SESSION.fork_no_enter(self, btn, choices)

const RESIGN_FROM_YM := 1275 * 12 + 12

func _resign_due() -> bool:
	return _CHAPTER_FLOW.resign_due(self)

const YASHAN_END_PLACE := "崖山"

func _yashan_signoff() -> void:
	_CHAPTER_FLOW.yashan_signoff(self)

var _broker_hand_key := ""
var _broker_hand_kept: PackedStringArray = PackedStringArray()
var _broker_hand_fleet: Array = []

func _broker_today(port_id: String, fresh: PackedStringArray) -> PackedStringArray:
	return _MARKET.broker_today(self, port_id, fresh)

const _KEY_NAV := preload("res://scripts/ui/KeyNav.gd")
var _key_nav: Node = null

func _a11y_mount() -> void:
	_HUD_BAR.a11y_mount(self)

func _ended_place(port_base: String) -> String:
	return _PORT_SESSION.ended_place(self, port_base)

const _PORT_LIFE := preload("res://scripts/core/PortLife.gd")

func _shore_life() -> void:
	_SHORE.shore_life(self)

const LATE_LINES := {
	"merchant_lin": [
		["林阿舶把一只油布包推过案来，没有解绳。", "林阿舶已经不在了。林家账房的人把一只油布包推过案来，没有解绳，说是林老爹生前交代下的。"],
		["林阿舶在廊下等你，没有道喜，只说广州那边有人问过你的船。", "林阿舶已经不在了。林家账房的人在廊下等你，没有道喜，只说广州那边有人问过你的船。"],
	],
}

func _late_text(text: String) -> String:
	return _SHORE.late_text(self, text)

const _TUTORIAL := preload("res://scripts/ui/TutorialNotes.gd")

## 寻常港页排好：出「靠港」；蒲家已经记上一笔（无引塞钱出过港、夹带违禁过关）再出「货引」；头一回跑完一程靠港（到过两港了）、
## 本机还一卷没记过，再出「航海日志」（没有自动存档）。守城、终局页不出。离了港页（进门、换页）还没轮到的撤下，下回进港页再出
func _tutorial_shore() -> void:
	_SHORE.tutorial_shore(self)

func _tutorial_market() -> void:
	_MARKET.tutorial_market(self)

func _tutorial_yamen() -> void:
	_SHORE.tutorial_yamen(self)

const _DISTRICT_PAGE := preload("res://scripts/ui/DistrictPage.gd")
const _DISTRICT_BOOK := preload("res://scripts/core/Districts.gd")

## 寻常港页、且这港在 data/districts.json 里有城区时，岸上多一枚「城中各处」。守城、终局、没写城区的港不出。
func _mount_districts() -> void:
	_SHORE.mount_districts(self)

func _open_districts() -> void:
	_DISTRICT_PAGE.open_index(self, current_scene_id)

## lane tut2：头一回在牙行买卖一样随节令涨落的货（SEASONAL_MUL 本月不为 1），出一张「节令行情」旁注。
## 挂在成交之后而不在柜面排货时：进牙行那一刻让给新手小笺「牙行」，老档进门也不平白多排一张。
func _offer_season_note(good_id: String) -> void:
	_MARKET.offer_season_note(self, good_id)

func _mount_credit_chip(sell_row: HBoxContainer, port_id: String, good_id: String, held: int) -> void:
	_MARKET.mount_credit_chip(self, sell_row, port_id, good_id, held)

func _on_credit_sell(port_id: String, good_id: String, amount: int) -> void:
	_MARKET.on_credit_sell(self, port_id, good_id, amount)

func _seam_fit_phrase(level: int) -> String:
	return _HUD_BAR.seam_fit_phrase(self, level)

const _TREASURE_SHOP := preload("res://scripts/ui/TreasureShop.gd")

func _on_buy_treasure(tid: String, port_id: String) -> void:
	_TREASURE_SHOP.on_buy(self, tid, port_id)

func _on_appraise_treasure(tid: String) -> void:
	_TREASURE_SHOP.on_appraise(self, tid)

func _on_donate_treasure(tid: String) -> void:
	_TREASURE_SHOP.on_donate(self, tid)

func _setup_treasure_rumors(port_id: String) -> void:
	_TREASURE_SHOP.setup_rumors(self, port_id)

func _on_hear_treasure_rumor(tid: String, port_id: String) -> void:
	_TREASURE_SHOP.on_hear_rumor(self, tid, port_id)

const _COMPANION_DECK := preload("res://scripts/ui/CompanionDeckPage.gd")
var _companion_deck: Control

## 伙伴舱单浮页（CompanionDeckPage）：浏览名册、五维与港务/海战被动，调派上船/下船。
func _open_companion_deck(focus_id := "") -> void:
	_close_companion_preview()
	_close_ledger()
	_dismiss_banner()
	_close_chars_wire()
	_close_vision_stage()
	if is_instance_valid(_codex) and not bool(_codex.get("_closing")):
		_codex.call("close_codex")
	if is_instance_valid(_companion_deck) and not bool(_companion_deck.get("_closing")):
		_companion_deck.call("refresh")
		return
	var ov: Control = _COMPANION_DECK.new()
	add_child(ov)
	ov.call("open_page", focus_id)
	_companion_deck = ov
	ov.connect("formation_changed", func(_ids: Array) -> void:
		if is_instance_valid(self):
			update_status_panel()
	)
	ov.tree_exited.connect(func() -> void:
		if _companion_deck == ov:
			_companion_deck = null
	)

func _close_companion_deck() -> void:
	if is_instance_valid(_companion_deck) and not bool(_companion_deck.get("_closing")):
		_companion_deck.call("close_overlay")


# ── 泉州鸟瞰坊市双轨薄接入（M3，置尾不挪动前文行号，无单行转发）──
const _TOWN_MAP_VIEW := preload("res://scripts/ui/TownMapView.gd")
const _TOWN_RT := preload("res://scripts/town/TownRuntime.gd")
const _TOWN_FLAVOR := preload("res://scripts/town/TownFlavor.gd")
var _town_map_view: Control = null
var _town_map_port := ""
var _town_map_return_pending := false
var _town_map_return_landmark := ""
var _town_map_data_cache: Dictionary = {}
var _town_last_resolved: Dictionary = {}
var _town_npc_active_id := ""
var _town_npc_pinned := false


func _has_town_map(port_id: String) -> bool:
	if port_id == "":
		return false
	return _TOWN_RT.has_town_map(port_id)


func _should_auto_open_town_map(port_id: String) -> bool:
	if GameState.is_ended() or GameState.siege_open() or _siege_active() or _shore_mode != "port":
		return false
	if not _has_town_map(port_id):
		return false
	if _town_map_return_pending and _town_map_port == port_id:
		return true
	return _TOWN_RT.is_default_enabled()


func _enrich_town_ctx(port_id: String, ctx: Dictionary) -> Dictionary:
	var ap_left := int(ctx.get("tokens", 3))
	var month := int(ctx.get("month", Calendar.month))
	var day := int(ctx.get("day", Calendar.day))
	var monsoon := str(ctx.get("monsoon", "calm"))
	var slot: String = _TOWN_FLAVOR.resolve_time_slot(ap_left)
	var preset: String = _TOWN_FLAVOR.resolve_ambient_preset(port_id, month, day, monsoon, slot)
	ctx["time_slot"] = slot
	ctx["ambient_preset"] = preset
	ctx["has_districts"] = not _DISTRICT_BOOK.districts_of(port_id).is_empty()
	ctx["open_world_roam"] = (DisplayServer.get_name() != "headless")
	return ctx


func _open_town_map(focus_lm: String = "", notice: String = "") -> void:
	var port_id := current_scene_id
	if not _has_town_map(port_id):
		if _town_map_port != "" and _has_town_map(_town_map_port):
			port_id = _town_map_port
		else:
			return
	if GameState.is_ended() or GameState.siege_open() or _siege_active():
		return
	_close_companion_deck()
	_close_companion_preview()
	_close_ledger()
	_dismiss_banner()
	_close_chars_wire()
	_close_vision_stage()
	if is_instance_valid(_codex) and not bool(_codex.get("_closing")):
		_codex.call("close_codex")

	_town_map_return_pending = false
	_town_map_port = port_id
	var map_data: Dictionary = _TOWN_RT.load_map_data(port_id)
	if map_data.is_empty():
		return
	_town_map_data_cache = map_data
	var target_lm := focus_lm
	if target_lm == "" and _town_map_return_landmark != "":
		target_lm = _town_map_return_landmark
	var show_back: bool = true
	var ctx: Dictionary = _enrich_town_ctx(port_id, _TOWN_RT.build_ctx(port_id, target_lm, notice, show_back, true))
	var resolved: Dictionary = _TOWN_RT.resolve_schedule(port_id, ctx)
	_town_last_resolved = resolved
	var meta_labels: Dictionary = _TOWN_RT.build_meta_labels(port_id, map_data, ctx)

	if not is_instance_valid(_town_map_view):
		var v: Control = _TOWN_MAP_VIEW.new()
		v.name = "TownMapView"
		v.set_anchors_preset(Control.PRESET_FULL_RECT)
		add_child(v)
		v.connect("facility_requested", _on_town_facility_requested)
		v.connect("district_requested", _on_town_district_requested)
		v.connect("errand_requested", _on_town_errand_requested)
		v.connect("npc_requested", _on_town_npc_requested)
		v.connect("special_event_requested", _on_town_special_event_requested)
		v.connect("leave_port_requested", _on_town_leave_port)
		v.connect("wait_day_requested", _on_town_wait_day)
		v.connect("directory_requested", _on_town_directory)
		v.connect("ledger_requested", _on_town_ledger_requested)
		v.connect("companions_requested", _on_town_companions_requested)
		v.connect("save_requested", _on_town_save_requested)
		v.connect("codex_requested", _on_town_codex_requested)
		v.connect("return_shore_requested", _on_town_return_shore)
		v.connect("landmark_arrived", _on_town_landmark_arrived)
		v.connect("leave_port_3d_requested", _on_town_leave_port_3d)
		_town_map_view = v

	_town_map_view.call("setup", map_data, resolved, ctx, meta_labels)
	var init_lm := str(ctx.get("current_landmark", map_data.get("entry_landmark", "houzhu_dock")))
	GameState.town_landmark = init_lm
	_town_map_return_landmark = init_lm
	_town_map_view.visible = true
	_town_map_view.move_to_front()


func _close_town_map(clear_return: bool = true) -> void:
	if clear_return:
		_town_map_return_pending = false
	if is_instance_valid(_town_map_view):
		_town_map_view.visible = false


func _return_to_town_map_if_pending(port_id: String) -> bool:
	if not _town_map_return_pending or _town_map_port == "" or _town_map_port != port_id:
		return false
	if GameState.is_ended() or GameState.siege_open() or _siege_active():
		_town_map_return_pending = false
		return false
	npc_mode.visible = false
	investigation_mode.visible = false
	port_mode.visible = true
	current_scene_id = port_id
	_set_background_file(_port_bg(port_id))
	_open_town_map(_town_map_return_landmark)
	return true


func _on_town_landmark_arrived(lm_id: String) -> void:
	if lm_id != "":
		GameState.town_landmark = lm_id
		_town_map_return_landmark = lm_id
		var kind := "lane"
		for lm in _town_map_data_cache.get("landmarks", []):
			if lm is Dictionary and str(lm.get("id", "")) == lm_id:
				kind = str(lm.get("icon_kind", "lane"))
				break
		if kind == "port":
			_SFX.play(self, &"dist_water")
		elif kind == "temple":
			_SFX.play(self, &"dist_bell")
		elif kind == "office" or kind == "market":
			_SFX.play(self, &"dist_door")
		else:
			_SFX.play(self, &"dist_air")


func _on_town_facility_requested(fid: String, lm_id: String) -> void:
	var port_id := _town_map_port if _town_map_port != "" else current_scene_id
	_town_map_return_pending = true
	_town_map_return_landmark = lm_id
	GameState.town_landmark = lm_id
	if is_instance_valid(_town_map_view):
		_town_map_view.visible = false
	var target := fid
	if port_id == "xinghua" and target in PROLOGUE_ONLY_FACILITIES and not ("quanzhou" in GameState.visited_ports):
		load_scene(target)
		return
	if target in REMAPPED_FACILITIES:
		target = port_id + "_" + target.trim_prefix("city_")
	load_scene(target)


func _on_town_district_requested(did: String, lm_id: String) -> void:
	var port_id := _town_map_port if _town_map_port != "" else current_scene_id
	_town_map_return_pending = true
	_town_map_return_landmark = lm_id
	GameState.town_landmark = lm_id
	if is_instance_valid(_town_map_view):
		_town_map_view.visible = false
	_DISTRICT_PAGE.open_district(self, port_id, did)


func _on_town_npc_requested(npc_id: String, lm_id: String) -> void:
	var port_id := _town_map_port if _town_map_port != "" else current_scene_id
	_town_map_return_pending = true
	_town_map_return_landmark = lm_id
	GameState.town_landmark = lm_id
	_town_npc_pinned = _TOWN_RT.is_npc_pinned_in_schedule(_town_last_resolved, npc_id)
	var fallback_name := npc_id
	var ch: Dictionary = GameManager.character_for_npc(npc_id)
	if not ch.is_empty() and str(ch.get("name", "")) != "":
		fallback_name = str(ch.get("name", npc_id))
	if is_instance_valid(_town_map_view):
		_town_map_view.visible = false
	port_mode.visible = false
	_town_map_port = port_id
	_show_npc_mode(npc_id, fallback_name)


func _on_town_special_event_requested(lm_id: String) -> void:
	var port_id := _town_map_port if _town_map_port != "" else current_scene_id
	var ctx_now: Dictionary = _enrich_town_ctx(port_id, _TOWN_RT.build_ctx(port_id, lm_id, "", true, true))
	var res: Dictionary = _TOWN_RT.apply_special_event(port_id, lm_id, _town_map_data_cache, ctx_now)
	var msg := str(res.get("msg", ""))
	if bool(res.get("ok", false)):
		_SFX.play(self, &"cs_seal")
	if msg != "":
		log_msg(msg)
	update_status_panel()
	if is_instance_valid(_town_map_view) and _town_map_view.visible:
		var next_ctx: Dictionary = _enrich_town_ctx(port_id, _TOWN_RT.build_ctx(port_id, lm_id, UiTheme.plain_log(msg), true, true))
		var next_resolved: Dictionary = _TOWN_RT.resolve_schedule(port_id, next_ctx)
		var next_meta: Dictionary = _TOWN_RT.build_meta_labels(port_id, _town_map_data_cache, next_ctx)
		_town_last_resolved = next_resolved
		_town_map_view.call("refresh_state", next_resolved, next_ctx, next_meta)


func _on_town_wait_day() -> void:
	var port_id := _town_map_port if _town_map_port != "" else current_scene_id
	_town_map_return_pending = true
	_town_map_return_landmark = GameState.town_landmark
	if is_instance_valid(_town_map_view):
		_town_map_view.visible = false
	current_scene_id = port_id
	_on_shore_wait()


func _on_town_leave_port() -> void:
	var port_id := _town_map_port if _town_map_port != "" else current_scene_id
	var note := ""
	if GameState.is_ended():
		note = "此局已终，不再出港。"
	elif not Fleet.can_sail():
		note = "水手不足，先去船屋雇人。"
	elif Fleet.supply_days() < 2:
		note = "水粮撑不过两日，先补给再启航。"
	if note != "":
		_on_set_sail()
		if is_instance_valid(_town_map_view) and _town_map_view.visible:
			var ctx_warn: Dictionary = _enrich_town_ctx(port_id, _TOWN_RT.build_ctx(port_id, GameState.town_landmark, note, true, true))
			_town_map_view.call("refresh_state", _town_last_resolved, ctx_warn)
		return
	var owed: int = GameState.permit_topup(port_id)
	if owed > 0 and GameState.money < owed:
		_on_set_sail()
		if is_instance_valid(_town_map_view) and _town_map_view.visible:
			var ctx_due: Dictionary = _enrich_town_ctx(port_id, _TOWN_RT.build_ctx(port_id, GameState.town_landmark, "补抽解 %d 钱不足，暂不能出港。" % owed, true, true))
			_town_map_view.call("refresh_state", _town_last_resolved, ctx_due)
		return
	_close_town_map(true)
	_on_set_sail()


func _on_town_directory() -> void:
	var port_id := _town_map_port if _town_map_port != "" else current_scene_id
	_town_map_return_pending = true
	_town_map_return_landmark = GameState.town_landmark
	if is_instance_valid(_town_map_view):
		_town_map_view.visible = false
	_DISTRICT_PAGE.open_index(self, port_id)


func _on_town_return_shore() -> void:
	_close_town_map(true)
	if current_scene_id != "" and current_scene_id == _town_map_port:
		port_mode.visible = true
		update_status_panel()


func _on_tavern_toast_intel(port_id: String) -> void:
	var res: Dictionary = _TOWN_RT.apply_tavern_toast_intel(self, port_id)
	if not bool(res.get("ok", false)):
		var msg := str(res.get("msg", ""))
		if msg != "":
			log_msg(msg)
	update_status_panel()
	load_scene(current_scene_id)


func _town_npc_can_deep(npc_id: String) -> bool:
	var ok: bool = _TOWN_RT.npc_can_deep(npc_id, _town_npc_pinned)
	return ok


func _town_npc_block_reason(npc_id: String) -> String:
	var reason: String = _TOWN_RT.npc_block_reason(npc_id, _town_npc_pinned)
	return reason


func _town_npc_consume_deep(npc_id: String) -> void:
	var pinned := _town_npc_pinned
	_TOWN_RT.npc_consume_deep(npc_id, pinned)


func _on_npc_deep_talk(npc_id: String, n_name: String) -> void:
	var res: Dictionary = _TOWN_RT.apply_npc_deep_talk(npc_id, n_name, _town_npc_pinned)
	update_status_panel()
	_set_npc_speech(str(res.get("speech", "")))
	if bool(res.get("ok", false)):
		_show_npc_mode(npc_id, n_name)


func _on_npc_gift(npc_id: String, n_name: String) -> void:
	var port_id := _town_map_port if _town_map_port != "" else GameState.last_port
	var res: Dictionary = _TOWN_RT.apply_npc_gift(npc_id, n_name, port_id, _town_npc_pinned)
	update_status_panel()
	_set_npc_speech(str(res.get("speech", "")))
	if bool(res.get("ok", false)):
		_show_npc_mode(npc_id, n_name)


func _on_town_facility_leave_hook() -> bool:
	var port_id := _town_map_port
	return _return_to_town_map_if_pending(port_id)


# ── 3D 开放海疆主流程入口（置尾，严禁写成单行转发）──
const _OPEN_SEA_ENTRY := preload("res://scripts/sea3d/OpenSeaEntry.gd")


func _on_set_sail_3d(allow_scene_change: bool = true) -> Dictionary:
	var res: Dictionary = _OPEN_SEA_ENTRY.depart_to_open_sea(self, allow_scene_change)
	return res


func _on_town_leave_port_3d() -> void:
	var port_id := _town_map_port if _town_map_port != "" else current_scene_id
	var gate: Dictionary = _OPEN_SEA_ENTRY.check_depart_gate(self)
	if not bool(gate.get("ok", false)):
		var note := str(gate.get("short", "暂不能出港。"))
		if is_instance_valid(_town_map_view) and _town_map_view.visible:
			var ctx_warn: Dictionary = _enrich_town_ctx(port_id, _TOWN_RT.build_ctx(port_id, GameState.town_landmark, note, true, true))
			_town_map_view.call("refresh_state", _town_last_resolved, ctx_warn)
		return
	var owed: int = GameState.permit_topup(port_id)
	if owed > 0 and GameState.money < owed:
		_OPEN_SEA_ENTRY.depart_to_open_sea(self, false)
		if is_instance_valid(_town_map_view) and _town_map_view.visible:
			var ctx_due: Dictionary = _enrich_town_ctx(port_id, _TOWN_RT.build_ctx(port_id, GameState.town_landmark, "补抽解 %d 钱不足，暂不能出港。" % owed, true, true))
			_town_map_view.call("refresh_state", _town_last_resolved, ctx_due)
		return
	_close_town_map(true)
	_OPEN_SEA_ENTRY.depart_to_open_sea(self, true)


func _on_town_ledger_requested() -> void:
	if is_instance_valid(_town_map_view):
		_town_map_view.call("close_brief")
	_toggle_ledger()
	if is_instance_valid(_ledger_layer) and _ledger_layer.visible:
		move_child(_ledger_layer, get_child_count() - 1)


func _on_town_companions_requested() -> void:
	if is_instance_valid(_town_map_view):
		_town_map_view.call("close_brief")
	_open_companion_deck("")
	if is_instance_valid(_companion_deck):
		_companion_deck.move_to_front()


func _on_town_save_requested() -> void:
	if is_instance_valid(_town_map_view):
		_town_map_view.call("close_brief")
	_show_save_dialog(false)
	if is_instance_valid(_save_host):
		_save_host.move_to_front()


func _on_town_codex_requested() -> void:
	if is_instance_valid(_town_map_view):
		_town_map_view.call("close_brief")
	_open_codex("")
	if is_instance_valid(_codex):
		_codex.move_to_front()


func _on_town_errand_requested(lm_id: String, ix_id: String, opt_id: String) -> void:
	var port_id := _town_map_port if _town_map_port != "" else current_scene_id
	var ctx_now: Dictionary = _enrich_town_ctx(port_id, _TOWN_RT.build_ctx(port_id, lm_id, "", true, true))
	var res: Dictionary = _TOWN_RT.apply_landmark_errand(port_id, lm_id, ix_id, opt_id, _town_map_data_cache, ctx_now)
	var msg := str(res.get("msg", ""))
	if bool(res.get("ok", false)):
		_SFX.play(self, &"cs_seal")
	if msg != "":
		log_msg(msg)
	update_status_panel()
	if is_instance_valid(_town_map_view) and _town_map_view.visible:
		var next_ctx: Dictionary = _enrich_town_ctx(port_id, _TOWN_RT.build_ctx(port_id, lm_id, UiTheme.plain_log(msg), true, true))
		var next_resolved: Dictionary = _TOWN_RT.resolve_schedule(port_id, next_ctx)
		var next_meta: Dictionary = _TOWN_RT.build_meta_labels(port_id, _town_map_data_cache, next_ctx)
		_town_last_resolved = next_resolved
		_town_map_view.call("refresh_state", next_resolved, next_ctx, next_meta)
