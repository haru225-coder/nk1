extends RefCounted
## 从 Main.gd 原样搬出（Wave 2A 拆解控制器）。
## SiegeController：守城页、城防账、守城战况 / 解围与城破结算、守城岸带小笺与城门。
## 自 Main.gd 搬出，Main 留同名同签名的一行转发（传 self 作 main）；状态与节点仍归 Main，经 main 取；这里不存状态。


static func on_siege_card(main: Control, card_id: String) -> void:
	match card_id:
		main.CARD_SIEGE_MUSTER:
			main._siege_muster()
		main.CARD_SIEGE_GRAIN:
			main._siege_buy_grain()
		main.CARD_SIEGE_WALL:
			main._siege_repair_wall()
		main.CARD_SIEGE_ENVOY:
			main._siege_envoy()
		main.CARD_SIEGE_NANGSHAN:
			main._siege_nangshan()
		main.CARD_SIEGE_NUNNERY:
			main._show_notice_dialog(
				"福州尼寺", "你什么也做不了",
				"母亲黄氏和幼子璥被扣在福州一座尼寺里。\n城里有人说，只要开门，当天就放回来。\n\n你在城头上站了很久。这件事没有选项。"
			)
		main.CARD_SIEGE_ENTER:
			# 兴化海口 → 兴化城：短途陆路，当天就到（同一座城的两个节点，不过海图、不走日子）
			main.log_msg(main.SIEGE_ENTER_LOG); main._SFX.play(main, &"siege_gate")  # lane w54-audio：城门合上（同行接，行号不挪）
			main.load_scene("xinghua")


static func setup_siege_port(main: Control) -> void:
	main.port_title.text = main._UI_TRANSITION.siege_title()
	main._fit_port_title()
	# 云端港口页没有左右栏，守城的账与五张卡都走岸带：卡以 siege_* 身份全部上岸（不受「今日只开三处」），
	# 城防账是岸带上方一方墨笺；福州尼寺本就不可操作，岸带一行也放不下六扇门，写成账里一行
	var cards: Array = []
	for fac in main._siege_cards():
		if str(fac.get("id", "")) != main.CARD_SIEGE_NUNNERY:
			cards.append(fac)
	main._shore_mode = "siege"
	main._shore_facilities = cards
	main._refresh_shore()
	main.update_status_panel()


## 守城城防账：马善政泥金题「城头白布八字」，一行 16px 兵粮城墙士气，缺粮时一枚朱砂「急」字小印领朱字告警
static func siege_stat_slip(main: Control) -> Control:
	var parts: Array = main._band_slip("SiegeStat")
	var slip: PanelContainer = parts[0]
	var col: VBoxContainer = parts[1]
	var grain: int = GameState.siege_get("grain")
	var rounds_left: int = grain / GameState.SIEGE_GRAIN_PER_ROUND
	var fought: int = GameState.siege_get("round")
	main._band_head(col, "城头白布八字　生为宋臣　死为宋鬼", "城",
		"三阵・尚未接战" if fought <= 0 else "三阵・已守%s阵" % main._cn_num(fought, true))
	main._band_line(col, "兵 %d（%s）　粮 %d・%s　城墙 %d / %d　士气 %d%s" % [
		GameState.siege_get("troops"), "已募满" if GameState.siege_get("troops") >= GameState.siege_troop_cap() else "募兵上限 %d" % GameState.siege_troop_cap(),
		grain, "一阵也不够" if rounds_left <= 0 else "够打%s阵" % main._cn_num(rounds_left, true),
		GameState.siege_get("wall"), GameState.SIEGE_WALL_MAX,
		GameState.siege_get("morale"),
		"　石手军在城" if str(GameState.siege.get("shishou", "")) == "kept" else "",
	], UiTheme.TEXT, 16)
	var warn := ""
	if rounds_left < 1:
		warn = "粮已不够打下一阵。此时出战即城破。"
	elif rounds_left == 1 and fought < GameState.SIEGE_ROUNDS_MAX - 1:
		warn = "粮只够再打一阵。要守满三阵，还得屯粮。"
	if warn != "":
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 8)
		col.add_child(row)
		row.add_child(main._seal_mark("急"))
		var wl: Label = main._band_line(row, warn, UiTheme.CINNABAR if rounds_left < 1 else UiTheme.HONEY, 16)
		wl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	# 城破前约十日起告急：候日这些天城防账不能一个字都不变，玩家得知道再候下去就是城破
	var dire: String = main._siege_dire_warning()
	if dire != "":
		var drow := HBoxContainer.new()
		drow.name = "SiegeDire"
		drow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		drow.add_theme_constant_override("separation", 8)
		col.add_child(drow)
		drow.add_child(main._seal_mark("急"))
		var dl: Label = main._band_line(drow, dire, UiTheme.CINNABAR, 16)
		dl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for fac in main._siege_cards():
		if str(fac.get("id", "")) == main.CARD_SIEGE_NUNNERY:
			main._band_line(col, "%s：%s。这件事没有选项。" % [str(fac.get("title", "福州尼寺")), str(fac.get("subtitle", ""))], UiTheme.TEXT_DIM, 16)
	return slip


## 城防账的告急行：离首守城破时点不足 SIEGE_DIRE_DAYS 日时给一句，其余日子空串
static func siege_dire_warning(main: Control) -> String:
	var fp: Dictionary = main._siege_fall_point()
	if fp.is_empty():
		return ""
	var left: int = int(fp["abs"]) - Calendar.absolute_day()
	if left <= 0 or left > main.SIEGE_DIRE_DAYS:
		return ""
	return "援兵音信断绝。城中都说，捱不过%s。" % str(fp["month"])


## 兴化海口「入城」卡副题：平日一句提醒；城破前 SIEGE_DIRE_DAYS 日起换告急口吻（同城防账告急行一个判据，月名同样倒推）
static func siege_enter_subtitle(main: Control) -> String:
	if main._siege_dire_warning() == "":
		return "城被围了。你该在城里"
	return "援兵断了。城中捱不过%s" % str(main._siege_fall_point()["month"])


## 首守城破时点那一天（该月初一）的历法写法：{abs 绝对日, era 「景炎元年」, month 「腊月」}；表里没有返回空表。
## 借 Calendar 自己的写法算（临时拨到那一天、算完拨回），年号月名和顶栏同一套
static func siege_fall_point(main: Control) -> Dictionary:
	var ym: String = main._first_siege_fall_ym()
	if ym == "":
		return {}
	var p := ym.split("-")
	var keep: Dictionary = Calendar.to_dict()
	Calendar.from_dict({"year": int(p[0]), "month": int(p[1]), "day": 1})
	var out := {"abs": Calendar.absolute_day(), "era": Calendar.get_era_year_string(), "month": Calendar.get_month_name()}
	Calendar.from_dict(keep)
	return out


static func siege_active(main: Control) -> bool:
	# 守城页只在兴化城里开：海口在城外（底图是商港、城破正文写「你在城楼上」），海口只给一张「入城」卡（_special_cards）
	if main.current_scene_id != "xinghua":
		return false
	if not main._siege_due():
		return false
	GameState.siege_begin()
	return true


## 该不该守城（不看人在哪、不开城防记录）：士人线改了名、1276 年、兴化正被围。海口「入城」卡与守城页共用这一判据。
static func siege_due(main: Control) -> bool:
	if GameState.is_ended() or not GameState.has_flag("renamed_wenlong"):
		return false
	if GameState.has_flag("late_defection"):
		return false
	# 陈文龙守的是 1276 冬那一次；1277 秋唆都再围是陈瓒的城
	if Calendar.year != 1276:
		return false
	return Economy.war_status("xinghua") == "besieged"


## 兴化战况表里每段 besieged 结束、转成别的战况的那个月（"YYYY-MM"），按时间排。
## 数据现为 [1276-12 首守城破, 1277-11 唆都再陷]。
static func xinghua_fall_yms(main: Control) -> Array:
	var war: Dictionary = GameManager.get_port_by_id("xinghua").get("war", {})
	var keys: Array = war.keys()
	keys.sort()
	var out := []
	var in_siege := false
	for ym in keys:
		if str(war[ym]) == "besieged":
			in_siege = true
		elif in_siege:
			out.append(str(ym))
			in_siege = false
	return out


## 兴化首守的城破时点：第一段 besieged 的尽头。
## 只认第一段——1277 秋唆都再围是第二段 besieged，那是陈瓒的城，不是陈文龙的。表里没有就返回 ""。
static func first_siege_fall_ym(main: Control) -> String:
	var falls: Array = main._xinghua_fall_yms()
	return str(falls[0]) if not falls.is_empty() else ""


## 陈瓒还在不在：他死于兴化再陷（唆都回师来攻，城破被执车裂），即第二段 besieged 的尽头。表里没有再陷就不设上限。
static func chen_zan_alive(main: Control) -> bool:
	var falls: Array = main._xinghua_fall_yms()
	if falls.size() < 2:
		return true
	return "%04d-%02d" % [Calendar.year, Calendar.month] < str(falls[1])


## 城防记录还开着、日历却已过首守城破时点（守城页「再候一日」候过去，或这样留下的旧档）：
## 走城破结算，不许回寻常港页接着跑商、躲掉结局。结算了返回 true。
static func settle_overdue_siege(main: Control) -> bool:
	if not main._siege_overdue():
		return false
	main._siege_fall("援绝")
	return true


## 城防记录还开着、日历已到首守城破时点（含当月）：该按「援绝」结算了
static func siege_overdue(main: Control) -> bool:
	if GameState.is_ended() or not GameState.siege_open():
		return false
	var fall: String = main._first_siege_fall_ym()
	return fall != "" and "%04d-%02d" % [Calendar.year, Calendar.month] >= fall


## 第三阵打完先出战报册页（城防记录里记 pending_fall），玩家按「回城」回到兴化、排岸带之前才走城破。
## 存档里留着这个记号的（战报册页开着时不能存档，保险起见也认），读进任何港都照样结算。结算了返回 true。
static func settle_pending_siege_fall(main: Control) -> bool:
	if GameState.is_ended() or not GameState.siege_open():
		return false
	var pend := str(GameState.siege.get("pending_fall", ""))
	if pend == "":
		return false
	main._siege_fall(pend)
	return true


## 进港排岸带之前的守城结算：第三阵战报后待结的城破、城防开着却已过城破时点的旧档。
## 先清岸带再结算，城破过场淡出前露的是空岸带，不先闪一下带「看风」的寻常港页。结算了返回 true。
static func settle_siege_before_shore(main: Control) -> bool:
	if GameState.is_ended() or not GameState.siege_open():
		return false
	if str(GameState.siege.get("pending_fall", "")) == "" and not main._siege_overdue():
		return false
	main._clear_shore()
	if main.current_scene_id == "xinghua":
		main.port_title.text = main._UI_TRANSITION.siege_title()
		main._fit_port_title()
	if not main._settle_pending_siege_fall():
		main._settle_overdue_siege()
	return true


static func siege_buy_grain(main: Control) -> void:
	main._enter_panel_mode()
	main.scene_title.text = "兴化・市场"
	main.body_text.text = "牙行闭着，只有米在动。米价跟着仗走，打一阵涨一截。\n粮就是守城的日子：每打一阵，耗粮 %d。" % GameState.SIEGE_GRAIN_PER_ROUND

	# 围城米价：随已打轮次上涨（候日不涨，文案照这个写）
	var unit: int = 12 + GameState.siege_get("round") * 8
	for n in [40, 120]:
		var cost: int = n * unit
		var b := Button.new()
		b.text = "屯粮 %d（%d 钱・每石 %d）" % [n, cost, unit]
		b.disabled = GameState.money < cost
		b.pressed.connect(func():
			if GameState.spend_money(cost):
				GameState.siege_add("grain", n)
				main.log_msg("买进粮 %d。再打一阵，米价还要涨一截。" % n)
			main.load_scene(main.current_scene_id)
		)
		main.choices_container.add_child(b); b.set_meta("no_enter", true)

	main.choices_label.visible = true
	main._siege_page_foot(main.CARD_SIEGE_GRAIN)


static func siege_cards(main: Control) -> Array:
	var out := []
	out.append({"id": main.CARD_SIEGE_MUSTER, "title": "衙门", "subtitle": "募兵・石手军"})
	out.append({"id": main.CARD_SIEGE_GRAIN, "title": "市场", "subtitle": "屯粮（粮即守城日）"})
	out.append({"id": main.CARD_SIEGE_WALL, "title": "船屋", "subtitle": "把修船的料改修城墙"})
	if not (GameState.siege.get("envoy_wang", false) and GameState.siege.get("envoy_kin", false)):
		out.append({"id": main.CARD_SIEGE_ENVOY, "title": "酒馆", "subtitle": "城下有使者求见"})
	var short_of_grain: bool = GameState.siege_get("grain") < GameState.SIEGE_GRAIN_PER_ROUND
	out.append({
		"id": main.CARD_SIEGE_NANGSHAN, "title": "囊山",
		"subtitle": "粮尽・出战即城破" if short_of_grain else "设伏迎敌・第%s阵" % main._cn_num(GameState.siege_get("round") + 1),
	})
	out.append({"id": main.CARD_SIEGE_NUNNERY, "title": "福州尼寺", "subtitle": "母亲与璥儿在那里"})
	return out


static func siege_envoy(main: Control) -> void:
	main._enter_panel_mode()
	main.scene_title.text = "兴化・城下使者"

	if not GameState.siege.get("envoy_wang", false):
		main.body_text.text = "知福州王刚中派了两个使者来，带着一封劝降书。正使在城下念。念到第三句时，你让人从城上缒下绳去，把两个人吊了上来。"
		var kill := Button.new()
		kill.text = "斩正使，放副使回去，带一封信给王刚中"
		kill.pressed.connect(func():
			GameState.siege_set("envoy_wang", true)
			GameState.siege_add("morale", 10)
			GameState.add_fame(5)
			GameState.add_ledger_note("斩王刚中使")
			main.log_msg("信只有一句：「世强、刚中负国，文龙不负。」副使走的时候没敢回头。")
			main.load_scene(main.current_scene_id)
		)
		main.choices_container.add_child(kill); kill.set_meta("no_enter", true)
		var keep := Button.new()
		keep.text = "收下书信，不回话"
		keep.pressed.connect(func():
			GameState.siege_set("envoy_wang", true)
			GameState.siege_add("morale", -8)
			GameState.scholar_tendency -= 3
			GameState.set_flag("hesitated_once")
			main.log_msg("书信放在案上三天。第三天你把它烧了。城里有人看见你收信，也有人看见你烧信。两种人都在。")
			main.load_scene(main.current_scene_id)
		)
		main.choices_container.add_child(keep); keep.set_meta("no_enter", true)
	elif not GameState.siege.get("envoy_kin", false):
		main.body_text.text = "第二封劝降书是你的姻家送来的。他跪在城下，说福州那边答应了：只要你出城，老夫人和璥儿当天放回。\n城头上有人在看你。"
		var burn := Button.new()
		burn.text = "焚书，斩使"
		burn.pressed.connect(func():
			GameState.siege_set("envoy_kin", true)
			GameState.siege_add("morale", 12)
			GameState.add_fame(8)
			GameState.hometown_tendency -= 5
			GameState.add_ledger_note("焚姻家书")
			main.log_msg("火盆里那封信烧得很快。城头上没有人说话。")
			main.load_scene(main.current_scene_id)
		)
		main.choices_container.add_child(burn); burn.set_meta("no_enter", true)
		var spare := Button.new()
		spare.text = "焚书，放他走"
		spare.pressed.connect(func():
			GameState.siege_set("envoy_kin", true)
			GameState.siege_add("morale", 6)
			GameState.add_fame(4)
			GameState.add_ledger_note("焚姻家书")
			main.log_msg("信烧了，人放了。他走出三十步又回头看了一眼，你没有再看他。")
			main.load_scene(main.current_scene_id)
		)
		main.choices_container.add_child(spare); spare.set_meta("no_enter", true)
	else:
		main.body_text.text = "城下没有人了。"

	main.choices_label.visible = true
	main._add_leave_button("xinghua")


static func siege_fall(main: Control, reason: String) -> void:
	# 援绝是候过城破时点才结算的（S3 候日、旧档、停在别港的旧档）：题头写城破那个月，落款拉回城破时点；
	# 粮尽、力竭是当场打破的：落款照当日，题头只写到「冬」，不和同屏顶栏的冬月日期打架
	var overdue: bool = main._siege_overdue()
	var word := str(main.SIEGE_FALL_WORD.get(reason, reason))
	var betrayal := ""
	if GameState.has_flag("cao_opened"):
		# 第三阵前没放林华出侦、关了城门：史实照旧——林华降、曹澄孙开门，两件事都发生了（《宋史·陈文龙传》）
		betrayal = "林华是夜里缒城出去的，出去就降了。他领着元兵回到城下的那天夜里，通判曹澄孙开了东门。他后来说，是城里的人求他开的。这话可能是真的。"
	elif GameState.has_flag("lin_hua_reminded"):
		betrayal = "林华出去两天。第三天早上他回来了，后面跟着一万人。他在城下抬头看了你一眼，很快低下去。那个结松了。"
	else:
		betrayal = "林华出去两天。第三天早上他回来了，后面跟着一万人。"

	var text := "%s\n城破的时候你在城楼上。白布还挂着。\n\n他们没有动手，把你和家人押去了福州。董文炳的军帐里点着很多灯。他们让你跪，你不跪。有人来扯你的胳膊，有人骂，有人试着往你脸上打。\n\n你用手指着自己的肚子：「此皆节义文章也。可相逼邪？」\n\n从兴化出来那天起，你就没有吃东西。合沙渡口，你要了纸笔——\n\n斗垒孤危势不支，书生守志定难移。\n自经沟渎非吾事，臣死封疆是此时。\n须信累囚堪衅鼓，未闻烈士竖降旗。\n一门百指沦胥尽，唯有丹衷天地知。\n\n杭州是正月到的。你说想去一个地方，他们允了。西湖边，岳飞的庙，庙门前的石阶有二十几级。你走到第十几级的时候，腿停了。\n不是跌倒。是坐下来，然后靠着石阶。\n\n福州的尼寺里，老夫人听完杭州的消息，很久没有说话。然后说：「吾与吾儿同死，又何恨哉。」\n寺里的人后来说：有斯母，宜有是儿。\n\n——\n一百多年后，福州台江，泗洲。江边起了一座庙，匾上四个字：水部尚书。\n渔民不知道尚书是什么官。他们只知道出海前拜一拜，海上会平安。\n官船出洋，头号船请妈祖，二号船请尚书公。\n\n供在里面的那个人，一辈子没出过海。" % betrayal

	var head := "兴化・景炎元年十二月"
	if not overdue:
		head = "兴化・景炎元年冬"
	if word != "":
		head += "・" + word
	GameState.siege = {}
	# 先落定结局再改落款、记大题（finish 只认第一次，_show_notice_dialog 里那次不再改写）
	GameState.finish("忠肃", text)
	var signoff: String = main._siege_fall_signoff() if overdue else ""
	if signoff != "":
		GameState.ended_at = signoff
	# 大题那截存档：重读结局、航海札记照它写，城破原因不只在初读册页露一次
	GameState.ended_head = head
	main._SFX.play(main, &"siege_fall"); main._show_notice_dialog("忠肃", head, text, "忠肃")  # lane w54-audio：城破（同行接，行号不挪）


## 忠肃落款的城破时点：「景炎元年　腊月・兴化」——年号、月名从兴化战况表首守城破那个月推（_siege_fall_point），不写死
static func siege_fall_signoff(main: Control) -> String:
	var fp: Dictionary = main._siege_fall_point()
	if fp.is_empty():
		return ""
	return "%s　%s・%s" % [str(fp["era"]), str(fp["month"]), GameManager.get_port_name("xinghua")]


static func siege_lin_hua(main: Control) -> void:
	main._enter_panel_mode()
	main.scene_title.text = "兴化・城头"
	# 当面见过他：人物志里记为已识（没雇过他的士人线玩家也一样；记进 GameState.met_ids 随存档，同酒馆见卡）
	main._CHAR_ART.note_met("lin_hua")
	var known := "lin_hua" in GameState.crew_history
	main.body_text.text = "部将林华上来请命：「大人，元兵在江口。我带五十人出去看看虚实。」"
	if known:
		main.body_text.text += "\n\n你认得这张脸。二十年前他在林阿舶的船上系缆，后来在你的船上把过舵。缆绳系得很好。"

	if known:
		var remind := Button.new()
		remind.text = "「你的缆绳系得好。你系的结，从来不松。」让他去"
		remind.pressed.connect(func():
			GameState.siege_set("lin_hua_sent", true)
			GameState.siege_add("morale", 5)
			GameState.set_flag("lin_hua_reminded")
			main.log_msg("他愣了一下，说大人还记得。城头的人见你叫得出自家旧舵工的名字，士气加 5。")
			main.load_scene(main.current_scene_id)
		)
		main.choices_container.add_child(remind); remind.set_meta("no_enter", true)

	var go := Button.new()
	go.text = "让他去"
	go.pressed.connect(func():
		GameState.siege_set("lin_hua_sent", true)
		main.log_msg("林华带着五十人出了北门。")
		main.load_scene(main.current_scene_id)
	)
	main.choices_container.add_child(go); go.set_meta("no_enter", true)

	var stay := Button.new()
	# 「谁也不出」先不写：关了城门，囊山第三阵照样能出城设伏（禁不禁第三阵待策划定）
	stay.text = "不去。关城门"
	stay.pressed.connect(func():
		# 落闸当下城里一乱，官仓丢粮：上屏照实际扣掉的数写，城防账少了多少、日志就交代多少
		# （林华请命只在囊山有粮打下一阵时出，粮总够扣；mini 只防别处调进来）
		var lost: int = mini(30, GameState.siege_get("grain"))
		GameState.siege_set("lin_hua_sent", true)
		GameState.siege_add("grain", -lost)
		GameState.set_flag("cao_opened")
		# 只作铺垫，城还在、林华也还在：缒城出降、曹澄孙开东门都是城破那夜的事（_siege_fall 按 cao_opened 写，过场第 2 镜同旗换句）。
		# 不写天数、不写「当夜」，日历没动，玩家这一天还能接着打第三阵。顶栏一行约容 57 字，这句压在 52 字内，曹澄孙那半句不被截掉
		main.log_msg("城门落了闸，人心一乱，官仓前挤抢，丢了%s石米。林华在垛口缒绳边站了一会儿。东门下，通判曹澄孙转了几回。" % main._cn_num(lost, true)); main._SFX.play(main, &"siege_gate")  # lane w54-audio：落闸
		main.load_scene(main.current_scene_id)
	)
	main.choices_container.add_child(stay); stay.set_meta("no_enter", true)

	main.choices_label.visible = true
	main._add_leave_button("xinghua")


static func siege_muster(main: Control) -> void:
	main._enter_panel_mode()
	main.scene_title.text = "兴化・衙门"
	main.body_text.text = "案上摊着户籍。能拿动东西的都登了记，登完还是不满千。"

	var cap := GameState.siege_troop_cap()
	var room := cap - GameState.siege_get("troops")
	if room > 0:
		for n in ([50, 200] if room > 50 else [room]):  # 余量不过小档只排一枚：两档都截到余量会出两枚一样的「募兵 N 人」
			var take: int = mini(n, room)
			if take <= 0:
				continue
			var cost: int = take * GameState.SIEGE_TROOP_COST
			var b := Button.new()
			b.text = "募兵 %d 人（%d 钱）" % [take, cost]
			b.disabled = GameState.money < cost
			b.pressed.connect(func():
				if GameState.spend_money(cost):
					GameState.siege_add("troops", take)
					main.log_msg("募得 %d 人。倾家所有，招的是义兵，不是官军。" % take)
				main.load_scene(main.current_scene_id)
			)
			main.choices_container.add_child(b); b.set_meta("no_enter", true)
	else:
		var l := Label.new()
		l.text = "名声所及，能招的都招了。" + ("城中兵不满千。" if GameState.siege_get("troops") < 1000 else "")
		main.choices_container.add_child(l)

	# 石手军一次性抉择
	if str(GameState.siege.get("shishou", "")) == "":
		var sep := Label.new()
		sep.text = "── 石手军 ──"
		# 分节小题同册页眉题：泥金小题样式，字号 16（本作岸带与册页的下限）
		UiTheme.style_section_label(sep)
		sep.add_theme_font_size_override("font_size", 16)
		main.choices_container.add_child(sep)
		var info := Label.new()
		info.text = "两百个能把石头掷中人头的乡兵站在木兰陂上。朝廷议者说「不足用」，把他们裁了。他们说：不是反朝廷，是朝廷不要我们。"
		info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info.add_theme_color_override("font_color", Color(1.0, 0.85, 0.6))
		main.choices_container.add_child(info)

		var keep := Button.new()
		keep.text = "重编石手军，归你麾下（兵 +200，囊山战力 ×1.5）"
		keep.pressed.connect(func():
			GameState.siege_set("shishou", "kept")
			GameState.siege_add("troops", 200)
			GameState.siege_add("morale", 8)
			GameState.hometown_tendency += 5
			main.log_msg("他们把石头放下了，没有走。从这天起，城头上多了两百个不领饷的人。")
			main.load_scene(main.current_scene_id)
		)
		main.choices_container.add_child(keep); keep.set_meta("no_enter", true)

		var disband := Button.new()
		disband.text = "按律解散，不追究"
		disband.pressed.connect(func():
			GameState.siege_set("shishou", "disbanded")
			GameState.scholar_tendency += 2
			main.log_msg("他们把石头放下了，走了。有些人后来在囊山又出现过一次，不是站在你这边。")
			main.load_scene(main.current_scene_id)
		)
		main.choices_container.add_child(disband); disband.set_meta("no_enter", true)

	main.choices_label.visible = true
	main._siege_page_foot(main.CARD_SIEGE_MUSTER)


static func siege_nangshan(main: Control) -> void:
	if GameState.siege_get("grain") < GameState.SIEGE_GRAIN_PER_ROUND:
		main._siege_fall("粮尽")
		return

	var rd := GameState.siege_get("round") + 1

	# 第三阵前的林华事件
	if rd == GameState.SIEGE_ROUNDS_MAX and not GameState.siege.get("lin_hua_sent", false):
		main._siege_lin_hua()
		return

	GameState.siege_set("round", rd)
	GameState.set_flag("siege_fought")
	GameState.siege_add("grain", -GameState.SIEGE_GRAIN_PER_ROUND)

	var power := GameState.siege_power()
	var fight: Dictionary = main._SIEGE_MELEE.nangshan(rd, power, main._siege_raid_cut(rd))
	var won: bool = fight["won"]; main._SFX.play(main, &"siege_win" if won else &"siege_lose")  # lane w54-audio：一阵鼓，随后胜负那几记磬（同行接，行号不挪）

	var txt := ""
	if won:
		GameState.siege_add("morale", main._SIEGE_MELEE.WIN_MORALE)
		GameState.add_fame(main._SIEGE_MELEE.WIN_FAME)
		var killed: int = main._SIEGE_MELEE.casualties(GameState.siege_get("troops"), true)
		GameState.siege_add("troops", -killed)
		txt = "山道两边全是石头。%s元兵退了。\n城里有人开始说：也许能守。\n\n折损 %d 人。" % [
			"石手军在山上，石头落下去的时候不用弓。" if str(GameState.siege.get("shishou", "")) == "kept" else "",
			killed,
		]
	else:
		GameState.siege_add("morale", main._SIEGE_MELEE.LOSE_MORALE)
		var killed2: int = main._SIEGE_MELEE.casualties(GameState.siege_get("troops"), false)
		GameState.siege_add("troops", -killed2)
		GameState.siege_add("wall", main._SIEGE_MELEE.LOSE_WALL)
		txt = "伏没设成。元兵从背面上了山脊，石头砸下去砸的是自己人。\n退回城里的时候少了 %d 人。" % killed2

	# 战报册页：不是结局，眉题「战报」、钮「回城」（重读结局同一个 kicker / ok_text 口子）；大题中文数字，胜负不再重复「囊山」
	var head := "囊山・第%s阵　%s" % [main._cn_num(rd), "退敌" if won else "失利"]
	if GameState.siege_get("round") >= GameState.SIEGE_ROUNDS_MAX:
		# 第三阵：先出战报，玩家按「回城」回到兴化、排岸带之前才走城破（_settle_siege_before_shore），
		# 战报停多久由玩家定，不再被结局过场当帧吞掉
		GameState.siege_set("pending_fall", "三阵毕")
		main._show_siege_report(head, txt + "\n\n粮快尽了。这是最后一阵。")
		return

	main._show_siege_report(head, txt)


## 囊山一阵的战报册页（ChapterSheet 的了结版式，眉题、钮字换成战报口吻；不 finish、不演过场）
static func show_siege_report(main: Control, head: String, text: String) -> void:
	main._show_chapter_dialog({"title": head, "text": text, "resolved": true, "scene": "", "kicker": "战报", "ok_text": "回城"})


static func siege_repair_wall(main: Control) -> void:
	main._enter_panel_mode()
	main.scene_title.text = "兴化・船屋"
	main.body_text.text = "船料还剩一些。修船是为了走，修墙是为了不走。"

	var room: int = GameState.siege_wall_room()
	if room <= 0:
		var done := Label.new()
		done.text = "城墙已加到 %d——再堆料也无非是墙。守城守的是人。" % GameState.SIEGE_WALL_MAX
		done.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		done.add_theme_color_override("font_color", Color(0.7, 0.75, 0.7))
		main.choices_container.add_child(done)
	else:
		for n in ([20, 60] if room > 20 else [room]):  # 余量不过小档只排一枚：两档都截到余量会出两枚一样的「加 N」
			var add: int = mini(n, room)
			if add <= 0:
				continue
			var cost: int = add * 15
			var b := Button.new()
			b.text = "加固城墙　加 %d（%d 钱・上限 %d）" % [add, cost, GameState.SIEGE_WALL_MAX]
			b.disabled = GameState.money < cost
			b.pressed.connect(func():
				if GameState.spend_money(cost):
					GameState.siege_add("wall", add)
					main.log_msg("把修船的料改了修墙。木匠没问为什么。")
				main.load_scene(main.current_scene_id)
			)
			main.choices_container.add_child(b); b.set_meta("no_enter", true)

	main.choices_label.visible = true
	main._siege_page_foot(main.CARD_SIEGE_WALL)


## 某月初一的历法写法：{abs 绝对日, era 「景炎元年」, month 「腊月」}；ym 为空返回空表（同 _siege_fall_point 的取法：
## 借 Calendar 自己的写法算，临时拨到那一天、算完拨回，年号月名和顶栏同一套）
static func siege_ym_point(main: Control, ym: String) -> Dictionary:
	if ym == "":
		return {}
	var p := ym.split("-")
	var keep: Dictionary = Calendar.to_dict()
	Calendar.from_dict({"year": int(p[0]), "month": int(p[1]), "day": 1})
	var out := {"abs": Calendar.absolute_day(), "era": Calendar.get_era_year_string(), "month": Calendar.get_month_name()}
	Calendar.from_dict(keep)
	return out


## 守城行事表（开关 siege_schedule，lane w53-p5-siege）：元军进度全从兴化战况表与首守城破时点推，不另立时间线——
## 围城那天（战况表第一段 besieged 的月初）前锋到囊山、福州的使者到城下（囊山、酒馆两扇门围城当天就开着）；
## 城破前 SIEGE_DIRE_DAYS 日援兵断绝（城防账告急行同一判据）；城破那天即 _siege_fall_point。
## 返回 [[绝对日, 事由], …] 按日子排；战况表推不出就返回空表，不写行事表。
static func siege_schedule(main: Control) -> Array:
	var start: Dictionary = main._siege_ym_point(main._first_siege_start_ym())
	var fall: Dictionary = main._siege_fall_point()
	if start.is_empty() or fall.is_empty():
		return []
	var fall_abs: int = int(fall["abs"])
	return [
		[int(start["abs"]), "前锋到囊山・使者到城下"],
		[fall_abs - main.SIEGE_DIRE_DAYS, "援兵断绝"],
		[fall_abs, "城破"],
	]


## 守城岸带头一排：城防账；行事表开着时右边并一方「元军行事」小笺（方案 §九「城防账旁边加行事表」）。
## 并排放、不往下接：岸带定高 360，城防账最挤时（缺粮、城破两行告急）已占 180，再接一行就把动作行挤出画面。
## 小笺没有可写的（开关关、战况表推不出）就只回城防账本身，岸带同 f443e6e8
static func siege_band_row(main: Control) -> Control:
	var slip: Control = main._siege_stat_slip()
	var side: Control = main._siege_schedule_slip()
	main._siege_notes(side)  # lane w54-polish：守城页头一回露面出「守城」旁注，行事表在就再出「元军行事」
	if side == null:
		return slip
	var row := HBoxContainer.new()
	row.name = "SiegeRow"
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	slip.size_flags_vertical = Control.SIZE_SHRINK_END
	side.size_flags_vertical = Control.SIZE_SHRINK_END
	row.add_child(slip)
	row.add_child(side)
	return row


## 「元军行事」小笺：泥金小题一行，三件事各一行（「冬月初一　前锋到囊山・使者到城下」，已过的淡写），
## 末行「今日冬月初三・还有二十八日」（城破前 SIEGE_DIRE_DAYS 日起蜜色）；外援用过的另记一行（开关 siege_relief）。
## 行事表关了、外援也没用过（或战况表推不出）返回 null；只剩外援一行时小笺改叫 SiegeRelief。
## story_check 按子串在岸带里找告急行「援兵音信断绝」、阵数「二阵」「三阵・」、兵粮行「兵 」「粮 」，小笺都不写这几样
static func siege_schedule_slip(main: Control) -> Control:
	var sched: Array = main._siege_schedule() if main._SIEGE_SWITCHES.on("siege_schedule") else []
	var relief: String = main._siege_relief_line()
	if sched.is_empty() and relief == "":
		return null
	var parts: Array = main._band_slip("SiegeSchedule" if not sched.is_empty() else "SiegeRelief")
	var col: VBoxContainer = parts[1]
	if not sched.is_empty():
		main._band_line(col, "元军行事", UiTheme.GOLD_HI, 16, true)
		var today := Calendar.absolute_day()
		for it in sched:
			var when := int(it[0])
			main._band_line(col, "%s　%s" % [main._siege_day_name(when), str(it[1])], UiTheme.TEXT_DIM if when < today else UiTheme.TEXT, 16)
		var left: int = int(sched[sched.size() - 1][0]) - today
		main._band_line(col, "今日%s・还有%s日" % [main._siege_day_name(today), main._cn_num(left, true)],
			UiTheme.HONEY if left <= main.SIEGE_DIRE_DAYS else UiTheme.TEXT, 16).name = "SiegeToday"
	if relief != "":
		main._band_line(col, relief, UiTheme.TEXT_DIM, 16).name = "SiegeReliefLine"
	return parts[0]


## 兴化首守的围城起点：战况表第一段 besieged 的开头（"YYYY-MM"）；表里没有返回 ""
static func first_siege_start_ym(main: Control) -> String:
	var war: Dictionary = GameManager.get_port_by_id("xinghua").get("war", {})
	var keys: Array = war.keys()
	keys.sort()
	for ym in keys:
		if str(war[ym]) == "besieged":
			return str(ym)
	return ""


## 绝对日的月日写法「冬月廿一」（Calendar.absolute_day 的逆；临时拨到那一天取历法名、算完拨回，与顶栏同一套）
static func siege_day_name(main: Control, abs_day: int) -> String:
	var months: int = abs_day / Calendar.DAYS_PER_MONTH
	var keep: Dictionary = Calendar.to_dict()
	Calendar.from_dict({"year": 1255 + months / Calendar.MONTHS_PER_YEAR, "month": months % Calendar.MONTHS_PER_YEAR + 1,
		"day": abs_day % Calendar.DAYS_PER_MONTH + 1})
	var out := Calendar.get_month_name() + Calendar.get_day_name()
	Calendar.from_dict(keep)
	return out


## 岸门副题（_make_shore_door 用）：守城门在行事表开着时副题下多一行耗日（_siege_door_note），别的门照旧只写副题
static func siege_door_sub(main: Control, fac: Dictionary) -> String:
	var sub := str(fac.get("subtitle", ""))
	var note: String = main._siege_door_note(str(fac.get("id", "")))
	return sub if note == "" else "%s\n%s" % [sub, note]


## 守城五扇门的耗日：守城五事都是当日办完、当日接战；门里还有办得成的外援（开关 siege_relief），写「少则当日・多则 N 日」，
## N 取那几样里最费日子的（各钮上另写明）。劫粮道得手、压的正是下一阵时，囊山门添「元兵粮少」（行事表关着时只写这一句）。
## 不是守城门、城防记录没开返回 ""
static func siege_door_note(main: Control, card_id: String) -> String:
	if not GameState.siege_open() or not (card_id in [main.CARD_SIEGE_MUSTER, main.CARD_SIEGE_GRAIN, main.CARD_SIEGE_WALL, main.CARD_SIEGE_ENVOY, main.CARD_SIEGE_NANGSHAN]):
		return ""
	var lean: bool = main._siege_raid_cut(GameState.siege_get("round") + 1) > 0.0
	if not main._SIEGE_SWITCHES.on("siege_schedule"):
		return "元兵粮少" if lean and card_id == main.CARD_SIEGE_NANGSHAN else ""
	if card_id == main.CARD_SIEGE_NANGSHAN:
		return "当日接战・元兵粮少" if lean else "当日接战"
	var most: int = main._siege_relief_days(card_id)
	return "少则当日・多则%s日" % main._cn_num(most, true) if most > 0 else "当日办完"


## 市场 / 衙门 / 船屋三页的末行：外援开着时先排本页的外援一节，再挂「离开」（这一行原先就是 _add_leave_button("xinghua")）
static func siege_page_foot(main: Control, card_id: String) -> void:
	if main._SIEGE_SWITCHES.on("siege_relief"):
		if card_id in [main.CARD_SIEGE_GRAIN, main.CARD_SIEGE_MUSTER, main.CARD_SIEGE_WALL]:
			main._COMBAT_NOTES.offer(main, "siege_relief")  # lane w54-polish：外援一节头一回露面，出一张旁注
		match card_id:
			main.CARD_SIEGE_GRAIN:
				main._siege_relief_convoy_section()
			main.CARD_SIEGE_MUSTER:
				main._siege_relief_levy_section()
			main.CARD_SIEGE_WALL:
				main._siege_relief_timber_section()
				main._siege_relief_raid_section()
	main._add_leave_button("xinghua")


## 再费 days 日还在城破那天之前（推不出城破时点的不拦）
static func siege_days_fit(main: Control, days: int) -> bool:
	var fp: Dictionary = main._siege_fall_point()
	return fp.is_empty() or Calendar.absolute_day() + days < int(fp["abs"])


## 押陈瓒船股换得来的乡兵：至多 SIEGE_LEVY 人，城中兵满千即止——满配仍是募满千再加石手军二百，外援不把兵堆过这个数
static func siege_levy_room(main: Control) -> int:
	return mini(main.SIEGE_LEVY, maxi(0, main.SIEGE_LEVY_CEILING - GameState.siege_get("troops")))


## 舱里能押进城的米：全队米粮减去委办要留着交货的（同牙行卖钮的口径），至多 SIEGE_CONVOY_MAX 石
static func siege_convoy_qty(main: Control) -> int:
	return mini(main.SIEGE_CONVOY_MAX, maxi(0, Fleet.cargo_qty("grain") - GameState.contract_kept("grain")))


## 涵江海口押粮入城（一围一趟）：舱里的米挑进城，城中粮加、舱里米减，费两日。返回押进的石数，没押成 0
static func siege_relief_convoy(main: Control) -> int:
	if not main._SIEGE_SWITCHES.on("siege_relief") or not GameState.siege_open() or GameState.siege_get("convoy") > 0:
		return 0
	var n: int = main._siege_convoy_qty()
	if n <= 0 or not main._siege_days_fit(main.SIEGE_RELIEF_DAYS["convoy"]) or not Fleet.remove_cargo("grain", n):
		return 0
	GameState.siege_add("grain", n)
	GameState.siege_set("convoy", n)
	GameManager.advance_days(main.SIEGE_RELIEF_DAYS["convoy"])
	main.log_msg("船上的米从涵江海口趁夜挑进了城，%d 石。挑夫走了两夜。" % n)
	return n


## 把陈瓒的船股押出去换乡兵（一围一回；要有陈瓒的船股、城中兵未满千）：兵加，费三日。返回换来的人数，没换成 0
static func siege_relief_levy(main: Control) -> int:
	if not main._SIEGE_SWITCHES.on("siege_relief") or not GameState.siege_open() or GameState.siege_get("levy") > 0:
		return 0
	if not GameState.has_flag("chen_zan_stake"):
		return 0
	var n: int = main._siege_levy_room()
	if n <= 0 or not main._siege_days_fit(main.SIEGE_RELIEF_DAYS["levy"]):
		return 0
	GameState.siege_add("troops", n)
	GameState.siege_set("levy", n)
	GameState.add_ledger_note("押陈瓒船股换乡兵")
	GameManager.advance_days(main.SIEGE_RELIEF_DAYS["levy"])
	main.log_msg("陈瓒的船股押进了祠堂。三天后，玉湖、涵江几个村子来了 %d 个乡兵，扁担上挑着自家的干粮。" % n)
	return n


## 拆第 i 条船的帆桅料修城墙：那条船帆降一档（只剩一档的拆不得），城墙加至多 SIEGE_TIMBER_WALL、不过上限，费一日。
## 返回城墙加了几，没拆成 0
static func siege_relief_timber(main: Control, i: int) -> int:
	if not main._SIEGE_SWITCHES.on("siege_relief") or not GameState.siege_open() or Fleet.sail_level(i) < 2:
		return 0
	var add := mini(main.SIEGE_TIMBER_WALL, GameState.siege_wall_room())
	if add <= 0 or not main._siege_days_fit(main.SIEGE_RELIEF_DAYS["timber"]):
		return 0
	Fleet.ships[i]["sail_level"] = Fleet.sail_level(i) - 1
	GameState.siege_add("wall", add)
	GameState.siege_add("timber", add); main._SFX.play(main, &"siege_timber")  # lane w54-audio：帆桅拆下来扛上城头（同行接）
	GameManager.advance_days(main.SIEGE_RELIEF_DAYS["timber"])
	main.log_msg("「%s」的帆桅拆下来扛上了城头，城墙加 %d。木匠说，这条船往后跑不快了。" % [Fleet.display_name(i), add])
	return add


## 劫粮道这会儿劫不劫得成：空串 = 劫得成；否则是上屏的一句缘由
static func siege_raid_block(main: Control) -> String:
	match str(GameState.siege.get("raid", "")):
		"won":
			return "粮道劫过一回了，得了手。"
		"lost":
			return "粮道劫过一回了，没得手。"
	if "%04d-%02d" % [Calendar.year, Calendar.month] != main._first_siege_start_ym():
		return "入围那个月一过，元军的粮道就立稳了。"
	if GameState.siege_get("round") >= GameState.SIEGE_ROUNDS_MAX - 1:
		return "第三阵来的是元军大队，粮草随军，劫不着了。"
	if not Fleet.can_sail():
		return "船上人手不够，开不出去。"
	# 船上战力（人手 × 将领 × 士气，同 _siege_relief_raid 掷骰那一式）不到押粮兵最少的那一档（RAID_LO）：一枚骰也赢不了，
	# 出去只白丢四日水粮与城中六点士气——开局小艍六人战力约七，原先照样给按、必败（lane w54-siege）
	if main._SIEGE_MELEE.raid_power(Fleet.total_crew(), Fleet.captain_power(), Fleet.morale_factor()) < main._SIEGE_MELEE.RAID_LO:
		return "船上 %d 人，打不过押粮的兵船，劫不动。" % Fleet.total_crew()
	if Fleet.supply_days() < main.SIEGE_RELIEF_DAYS["raid"]:
		return "水粮撑不过四日，出不了海。"
	if not main._siege_days_fit(main.SIEGE_RELIEF_DAYS["raid"]):
		return "城破之前赶不回来了。"
	return ""


## 入围那个月出海劫一次粮道（一围一回）：先掷骰（SiegeMelee.raid，与囊山同一种结算），再耗四日水粮、过四日。
## 得手记下压低的是哪一阵（只会是第一、二阵）；失手城中士气减 6。返回 {won, power, enemy, round}，没劫成返回空表
static func siege_relief_raid(main: Control) -> Dictionary:
	if not main._SIEGE_SWITCHES.on("siege_relief") or not GameState.siege_open() or main._siege_raid_block() != "":
		return {}
	var rd := GameState.siege_get("round") + 1
	var power: float = main._SIEGE_MELEE.raid_power(Fleet.total_crew(), Fleet.captain_power(), Fleet.morale_factor())
	var r: Dictionary = main._SIEGE_MELEE.raid(power)
	var days: int = main.SIEGE_RELIEF_DAYS["raid"]
	Fleet.add_supply_pair(-days * Fleet.daily_supply_use())
	GameManager.advance_days(days); main._SFX.play(main, &"siege_win" if bool(r["won"]) else &"siege_lose")  # lane w54-audio：劫粮道一仗（同行接）
	if bool(r["won"]):
		GameState.siege_set("raid", "won")
		GameState.siege_set("raid_round", rd)
		main.log_msg("夜里在外海截住元军的粮船，烧了三条。囊山第%s阵的元兵要饿着肚子来。" % main._cn_num(rd))
	else:
		GameState.siege_add("morale", main._SIEGE_MELEE.RAID_LOSE_MORALE)
		GameState.siege_set("raid", "lost")
		main.log_msg("粮船有兵船护着，你的船吃了亏退回来，城里人都看见了。城中士气减 %d。" % -main._SIEGE_MELEE.RAID_LOSE_MORALE)
	return {"won": bool(r["won"]), "power": power, "enemy": float(r["enemy"]), "round": rd}


## 囊山第 rd 阵的敌军上限压低多少：劫粮道得手、压的正是这一阵才压（开关关、没劫、失手、别的阵都是 0）
static func siege_raid_cut(main: Control, rd: int) -> float:
	if not main._SIEGE_SWITCHES.on("siege_relief") or str(GameState.siege.get("raid", "")) != "won" \
			or GameState.siege_get("raid_round") != rd:
		return 0.0
	return main._SIEGE_MELEE.RAID_CUT


## 某扇守城门里眼下还办得成的外援最多费几日（门上耗日「少则当日・多则 N 日」用）；没有可办的、开关关是 0
static func siege_relief_days(main: Control, card_id: String) -> int:
	if not main._SIEGE_SWITCHES.on("siege_relief"):
		return 0
	var most := 0
	match card_id:
		main.CARD_SIEGE_GRAIN:
			if GameState.siege_get("convoy") <= 0 and main._siege_convoy_qty() > 0 and main._siege_days_fit(main.SIEGE_RELIEF_DAYS["convoy"]):
				most = main.SIEGE_RELIEF_DAYS["convoy"]
		main.CARD_SIEGE_MUSTER:
			if GameState.siege_get("levy") <= 0 and GameState.has_flag("chen_zan_stake") and main._siege_levy_room() > 0 \
					and main._siege_days_fit(main.SIEGE_RELIEF_DAYS["levy"]):
				most = main.SIEGE_RELIEF_DAYS["levy"]
		main.CARD_SIEGE_WALL:
			if main._siege_raid_block() == "":
				most = main.SIEGE_RELIEF_DAYS["raid"]
			elif main._siege_timber_ships().size() > 0 and GameState.siege_wall_room() > 0 and main._siege_days_fit(main.SIEGE_RELIEF_DAYS["timber"]):
				most = main.SIEGE_RELIEF_DAYS["timber"]
	return most


## 帆还拆得动的船（帆二档起）的序号
static func siege_timber_ships(main: Control) -> Array:
	var out := []
	for i in Fleet.ships.size():
		if Fleet.sail_level(i) >= 2:
			out.append(i)
	return out


## 外援用过哪几样（「元军行事」小笺末行）：「外援　押米・乡兵・拆船料・劫粮道得手」；开关关、一样没用过返回 ""。
## 各样添的数已在城防账的兵、粮、城墙、士气里，这一行只记用过哪几样；劫粮道得手压低的那一阵另写在囊山门上（元兵粮少）
static func siege_relief_line(main: Control) -> String:
	if not main._SIEGE_SWITCHES.on("siege_relief"):
		return ""
	var parts := PackedStringArray()
	if GameState.siege_get("convoy") > 0:
		parts.append("押米")
	if GameState.siege_get("levy") > 0:
		parts.append("乡兵")
	if GameState.siege_get("timber") > 0:
		parts.append("拆船料")
	match str(GameState.siege.get("raid", "")):
		"won":
			parts.append("劫粮道得手")
		"lost":
			parts.append("劫粮道失手")
	return "" if parts.is_empty() else "外援　" + "・".join(parts)


## 内页外援一节的抬头：泥金分节小题（同衙门页「── 石手军 ──」）+ 一句说明
static func siege_relief_head(main: Control, title: String, info: String) -> void:
	var sep := Label.new()
	sep.text = "── %s ──" % title
	UiTheme.style_section_label(sep)
	sep.add_theme_font_size_override("font_size", 16)
	main.choices_container.add_child(sep)
	var l := Label.new()
	l.text = info
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_color_override("font_color", UiTheme.TEXT_DIM)
	main.choices_container.add_child(l)


## 外援钮：费日子的钮回车不替人按（no_enter，同玉湖陈宅跑腿）；城破前办不完的灰掉、钮上写明
static func siege_relief_button(main: Control, text: String, days: int, act: Callable) -> void:
	var b := Button.new()
	var fit: bool = main._siege_days_fit(days)
	b.text = text if fit else text + "・城破前办不完"
	b.disabled = not fit
	b.set_meta("no_enter", true)
	b.pressed.connect(func():
		act.call()
		main.load_scene(main.current_scene_id)
	)
	main.choices_container.add_child(b)


## 市场页：涵江海口押粮
static func siege_relief_convoy_section(main: Control) -> void:
	var done := GameState.siege_get("convoy")
	var qty: int = main._siege_convoy_qty()
	var info := "涵江海口离城不远。船上的米趁夜挑进城，一围只走得了一趟。"
	if done > 0:
		info = "涵江海口的米已经押进城了，%d 石。" % done
	elif qty <= 0:
		info = "船上没有米。要押粮入城，得先在别港装了米来。"
	main._siege_relief_head("涵江海口", info)
	if done <= 0 and qty > 0:
		main._siege_relief_button("从涵江海口押米 %d 石入城（费 %d 日）" % [qty, main.SIEGE_RELIEF_DAYS["convoy"]],
			main.SIEGE_RELIEF_DAYS["convoy"], main._siege_relief_convoy)


## 衙门页：押陈瓒船股换乡兵
static func siege_relief_levy_section(main: Control) -> void:
	var done := GameState.siege_get("levy")
	var room: int = main._siege_levy_room()
	var stake := GameState.has_flag("chen_zan_stake")
	var info := "族叔陈瓒那一分船股押回祠堂，乡里的人就肯来守城。"
	if done > 0:
		info = "陈瓒的船股押出去了。乡兵 %d 人在城上。" % done
	elif not stake:
		info = "陈瓒的船股不在你账上，乡里的人请不动。"
	elif room <= 0:
		info = "城中兵已满千，乡兵不必来了。"
	main._siege_relief_head("陈瓒船股", info)
	if done <= 0 and stake and room > 0:
		main._siege_relief_button("把陈瓒的船股押出去，换乡兵 %d 人（费 %d 日）" % [room, main.SIEGE_RELIEF_DAYS["levy"]],
			main.SIEGE_RELIEF_DAYS["levy"], main._siege_relief_levy)


## 船屋页：拆船料修墙（帆二档起的船各一钮）
static func siege_relief_timber_section(main: Control) -> void:
	var ships: Array = main._siege_timber_ships()
	var room := GameState.siege_wall_room()
	var info := "船上的帆桅拆下来就是好木料。拆一回，那条船的帆降一档。"
	if ships.is_empty():
		info = "船上的帆都只剩一档，拆不得了。"
	elif room <= 0:
		info = "城墙已加到 %d，船料不必再拆。" % GameState.SIEGE_WALL_MAX
	main._siege_relief_head("拆船料", info)
	if room <= 0:
		return
	var add := mini(main.SIEGE_TIMBER_WALL, room)
	for i in ships:
		main._siege_relief_button("拆「%s」的帆桅修墙（帆降一档，城墙加 %d，费 %d 日）" % [Fleet.display_name(i), add, main.SIEGE_RELIEF_DAYS["timber"]],
			main.SIEGE_RELIEF_DAYS["timber"], main._siege_relief_timber.bind(i))


## 船屋页：出海劫粮道
static func siege_relief_raid_section(main: Control) -> void:
	var block: String = main._siege_raid_block()
	var rd := GameState.siege_get("round") + 1
	var info := "元军的粮船走外海往囊山运。船上 %d 人，劫得手，囊山第%s阵元兵来得少；失手，城中士气减 %d。" % [
		Fleet.total_crew(), main._cn_num(rd), -main._SIEGE_MELEE.RAID_LOSE_MORALE]
	if block != "":
		info = block
	main._siege_relief_head("出海劫粮道", info)
	if block == "":
		main._siege_relief_button("出海劫粮道（费 %d 日・耗水粮四日份）" % main.SIEGE_RELIEF_DAYS["raid"],
			main.SIEGE_RELIEF_DAYS["raid"], main._siege_relief_raid)


## 守城页的旁注小笺（lane w54-polish，_siege_band_row 排城防账那一拍调）：城防账一露面出「守城」（三阵、五扇门），
## 行事表那方小笺也在（不是只剩外援一行的 SiegeRelief）再出「元军行事」。看过的、开关关着的 CombatNotes 自己挡
static func siege_notes(main: Control, side: Control) -> void:
	main._COMBAT_NOTES.offer(main, "siege")
	if side != null and side.name == "SiegeSchedule":
		main._COMBAT_NOTES.offer(main, "siege_schedule")
