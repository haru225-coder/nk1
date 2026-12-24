extends RefCounted
## 从 Main.gd 原样搬出（Wave 2A 拆解控制器）。
## ChapterFlowController：章目 / 终局分支流转、崖山与降元线、特殊卡片与章节数字。
## 自 Main.gd 搬出，Main 留同名同签名的一行转发（传 self 作 main）；状态与节点仍归 Main，经 main 取；这里不存状态。


static func cn_chapter(main: Control, n: int) -> String:
	var cn := ["", "一", "二", "三", "四", "五", "六"]
	return cn[n] if n < cn.size() else str(n)


## 调试局预览了结弹窗。沙盒攒到八万+占城太慢，云电脑点验用。
static func check_absent_from_xinghua(main: Control) -> bool:
	if GameState.is_ended() or not GameState.has_flag("renamed_wenlong"):
		return false
	# 晚投海商没去知兴化军，人物志按不守城写；这一支不走「未归」
	if GameState.has_flag("late_defection"):
		return false
	if GameState.siege_open() or GameState.has_flag("siege_fought"):
		return false
	# 按日期判，不按当前战况：1277-02 至 08 陈瓒复城时兴化会回 loyal（09 起唆都再围），
	# 若看当前战况，士人线玩家在那几个月入港就躲过了这个结局。城破发生过就是发生过。
	if not (Calendar.year > 1276 or (Calendar.year == 1276 and Calendar.month >= 12)):
		return false

	# 在兴化海口结算的（海口候进腊月、腊月进了海口）：人就在城外，消息不是「在别处听到的」。
	# 立 weigui_at_harbor 旗，结局过场第 1 镜同句按旗换（cutscenes.json ending_weigui 的 if_flag / unless_flag）
	var at_harbor: bool = main.current_scene_id == "xinghua_harbor"
	if at_harbor:
		GameState.set_flag("weigui_at_harbor")
	var lead := "消息是从城里传出来的。你就在城外的海口。" if at_harbor else "消息是在别处听到的。"
	main._show_notice_dialog(
		"未归", "兴化・景炎元年十二月",
		"%s\n\n兴化城破了。城中兵不满千，守了一个多月。城头上挂过一幅白布，八个字，来往的人都说见过。\n部将林华出去侦敌，回来时后面跟着一万人。通判曹澄孙开的东门。\n\n母亲黄氏和幼子璥被扣在福州一座尼寺里。有人说，只要城里那个人肯出来，当天就放。\n福州的信送到城下时，城里本就没有那个人。\n\n你姓陈，名文龙，字君贲，咸淳四年殿试第一，御笔改的名。这些年你走的是另一条路。\n史书上后来写：是年，兴化陷，守臣不知所终。\n\n——\n一百多年后，福州台江，泗洲。江边没有庙。\n渔民出海前拜妈祖，只拜妈祖。官船出洋，二号封舟空着。\n\n这个世界少了一位海神。也没有多出几条回来的船。" % lead,
		"未归"
	)
	return true


static func on_gangshou_end(main: Control) -> void:
	var pu := GameState.has_flag("sided_pu")
	var head := "泉州・至元二十二年"
	var text := ""
	if pu:
		text = "市舶司的册子换了封面。你的名字还在，「纲首」两字旁边加了一个蒙古官名，你不认得。\n蒲家的账房说，明年起船去占城不用再走暗关了——「都是一家人」。\n\n"
	else:
		text = "市舶司的册子换了封面。你的名字还在，只是排在很后面。\n那些当年站错队的，名字已经不在册上了。你还在。\n\n"
	text += "你活过了至元二十年。泉州比从前更大，港里有波斯人、大食人、高丽人，还有从前不敢来的北方人。\n有一年你雇的一个兴化水手在船上说：他们村口有一座小祠，供一个叫陈瓒的。\n你问，有没有一个叫陈文龙的。\n他说没听过。\n\n——\n一百多年后，福州台江，江边没有庙。渔船只拜妈祖。二号封舟，空着。\n世上少了一尊水部尚书，海上多了几条归船。"
	main._show_notice_dialog("纲首" if not pu else "泉州蒲氏的船", head, text, "泉州蒲氏的船" if pu else "纲首")


static func on_hanjiang_escape(main: Control) -> void:
	if Fleet.supply_days() < main.HANJIANG_DAYS:
		# 直接进本港船屋补水粮：船屋平时靠轮转，不一定在今日三门里；船屋页「离开」回到带卡的港页
		# 门槛只按自家船队日耗算七日（族人的四条船各带水粮，不吃你的）：文案照机制写，不说族人吃你船上的粮
		main.log_msg("【水粮不足】族里四条船各带了水粮；你船上的，也得够七日。")
		main.load_scene(main.current_scene_id + "_shipyard")
		return
	# 七日航程：借 at_sea 让 Fleet.on_day_passed 按海上日子扣水粮，推完复位（仍在港页上结算）
	var was_at_sea: bool = Fleet.at_sea
	Fleet.at_sea = true
	GameManager.advance_days(main.HANJIANG_DAYS)
	Fleet.at_sea = was_at_sea
	# 路上月初翻牌的通告（冬月初一兴化城破等）照常记进船籍簿；状态条最上面留出海这一句——城破时人已在海上
	main.log_msg("四条船出了涵江海口，没有回头。")
	GameState.set_flag("ending_root_sea")
	GameState.add_fame(10)
	GameState.hometown_tendency += 10
	GameState.add_ledger_note("北礁可泊")
	var stake_line := "陈瓒没有上船。他说他姓陈，在这里出生，就死在这里。" if GameState.has_flag("chen_zan_stake") else "陈瓒没有上船。"
	main._show_notice_dialog(
		"岸上的根",
		"旧避风澳・景炎二年",
		"四条船。\n族里能走的都在船上，老夫人也在，她把箧底那叠策论草稿带上了船，说是「%s的东西」。\n%s\n\n出海口的时候元兵已经围了城。海上没有人追。你看水色。北礁可泊。\n二十二年前，一个舵工教过你。\n\n船在旧避风澳泊了六天，避了一场风。第七天早晨，老夫人把那叠草稿拿出来晒。\n纸都黄了，字还在。她一张一张看，看完了放回去。\n「%s，」她说，「往南走吧。」\n\n——\n一百多年后，福州台江，江边没有庙。渔船只拜妈祖。二号封舟，空着。\n世上少了一尊水部尚书，海上多了几条归船。" % [
			"子龙", stake_line, "子龙",
		],
		"岸上的根"
	)
	# finish 取 last_port 落款（兴化 / 兴化海口）；这一局是在旧避风澳收的，落款改写成到岸的地方
	if GameState.ended == "岸上的根":
		GameState.ended_at = "%s・%s" % [Calendar.get_date_string(), main.HANJIANG_END_PLACE]


static func on_resign_1275(main: Control) -> void:
	main._enter_panel_mode()
	main._set_background_file("bg_linan.jpg")  # 1275 冬临安：终局抉择节点专属底图
	main.scene_title.text = "临安・嘉会门"
	main.body_text.text = "辞呈是三天前批的。批语只有两个字：「依奏。」\n车出嘉会门时是卯时，守门的兵在跺脚取暖。车里放着一只书箧，箧里是那本《论语》，书页里夹着二十年前兴化海口那枚货引。\n\n车过江头。钱塘江的水是灰的，和兴化海口一个颜色。车夫问：过了江往南，走陆路还是走海路？"

	var again := Button.new()
	again.text = "回头。再上一疏求还。"
	again.pressed.connect(func():
		GameState.set_flag("petitioned_return")
		GameState.scholar_tendency += 4
		GameState.add_ledger_note("复上疏不报")
		GameManager.advance_days(7)
		var regret_body := "你在江边客店里写了一夜。天亮时奏疏送进城去。\n等了六天。没有回音。第七天，客店掌柜小心地问你还住不住。\n你付了钱，上了去明州的船。奏疏后来有没有人拆过，你一辈子不知道。"
		main._show_notice_dialog("出国门而悔", "钱塘江畔", regret_body)
	)
	main.choices_container.add_child(again)

	var quiet := Button.new()
	quiet.text = "不回头。走海路回兴化。"
	quiet.pressed.connect(func():
		GameState.set_flag("quiet_return")
		GameState.set_flag("no_official_title")
		GameState.sea_tendency += 2
		GameState.hometown_tendency += 4
		GameManager.advance_days(11)
		var sea_body := "船在明州换了一次，在温州又换了一次。海上十一天，你大部分时候在看水色。\n二十年前阿那教过你怎么看，你以为早忘了。\n没忘。"
		main._show_notice_dialog("不回头", "海上十一日", sea_body)
	)
	main.choices_container.add_child(quiet)

	var defect := Button.new()
	defect.text = "车转向南，去泉州找林阿舶（撕三张纸，断士人路）"
	defect.disabled = GameState.money < 500
	defect.tooltip_text = "县学籍册、名流举荐信、宗祠联名担保——撕这三张纸要钱，也要名声。"
	defect.pressed.connect(func():
		if not GameState.spend_money(500):
			return
		GameState.set_flag("late_defection")
		GameState.add_fame(-10)
		GameState.sea_tendency += 6
		GameState.identity = "merchant"
		GameState.merchant_credit += 10
		GameState.add_ledger_note("一铺之地")
		GameManager.advance_days(9)
		var shop_body := "泉州。二十年。\n码头比你记得的大了一倍，桅杆密得像一片死掉的林子。你问林阿舶的账房在哪，被问的人看了看你的官袍，指了指城南。\n\n账房里坐着的不是林阿舶。是一个和你差不多年纪的人，算盘打得比林阿舶还快。他抬头：「陈大人？林老爹去年走了。他说过要是有个姓陈的读书人来，账上给留了一铺之地。」\n\n他推过来一张纸。上面是二十年前你叔父那笔债的余数——早清了，用红笔划掉的。红笔底下另起一行：「陈子龙，船股一分。」\n\n你还叫陈文龙。可这张纸上写的是另一个名字。"
		main._show_notice_dialog("一铺之地", "泉州・城南账房", shop_body)
	)
	main.choices_container.add_child(defect)

	main.choices_label.visible = true; main._no_enter([again, quiet, defect])
	main._add_leave_button(main.current_scene_id)


static func on_yashan(main: Control) -> void:
	main._enter_panel_mode()
	main.scene_title.text = "崖山外海"
	var known_here := GameState.has_flag("sided_zhang")
	main.body_text.text = "祥兴二年二月。张世杰的船连成一片，船和船之间用铁索。\n陈瓒的船不在。前年兴化再破，他没有出城。\n"
	if known_here:
		main.body_text.text += "书吏翻册子翻到一半停住了：「泉州借船的那位。少保记着。」\n他没有再问你叫什么。"
	else:
		main.body_text.text += "一个书吏在册子上记你的名字。他问：「哪个陈？」"

	var join := Button.new()
	join.text = "把粮与硫黄交上去，船留在外围"
	join.pressed.connect(func():
		GameState.add_fame(12)
		GameState.merchant_credit -= 30
		GameManager.advance_days(5)
		# 泉州借过船的，崖山有人替你留了外围的位置——砍缆的门槛低一截
		var speed_ok := Fleet.fleet_speed() > (70.0 if known_here else 90.0)
		var tail := ""
		if speed_ok and known_here:
			tail = "有人在铁索那头替你留了一道口子。你砍断自己的缆，从那道口子出去。\n阿那要是还活着，会告诉你这时候该往哪边走。你自己看了水色。往南。"
		elif speed_ok:
			tail = "你砍断了自己的缆。阿那要是还活着，会告诉你这时候该往哪边走。你自己看了水色。往南。"
		else:
			tail = "你砍缆砍晚了。火从上风头卷过来，烧了半条船。人捞上来一半。往南走的时候，船比来时轻得多。"
		if not speed_ok:
			Fleet.damage_fleet(60.0)
			Fleet.lose_cargo_ratio(0.5); GameState.set_flag("yashan_cut_late")  # 结局过场第 2 镜按这枚旗补「砍晚了」那一句（lane w54-ending）
		main._show_notice_dialog("海上宋鬼", "崖山・祥兴二年二月",
			"战到午后，铁索连着的船开始烧。\n%s\n\n——\n一百多年后，福州台江，江边没有庙。渔船只拜妈祖。二号封舟，空着。\n世上少了一尊水部尚书，海上多了几条归船。" % tail,
			"海上宋鬼"); main._yashan_signoff()
	)
	main.choices_container.add_child(join)

	var pass_by := Button.new()
	pass_by.text = "不上前。远远看着，掉头往南"
	pass_by.pressed.connect(func():
		GameState.add_fame(-6)
		Fleet.morale = maxi(0, Fleet.morale - 10)
		main._yashan_turn_back()
		GameManager.advance_days(3)
		main.log_msg("你在十里外看着那片火。水手们没有说话。掉头往南的时候，风是顺的。")
		main.load_scene(main.current_scene_id)
	)
	main.choices_container.add_child(pass_by)

	main.choices_label.visible = true; main._no_enter([join, pass_by])
	main._yashan_breakout_button(known_here); main._add_leave_button(main.current_scene_id)


static func resign_decided(main: Control) -> bool:
	return GameState.has_flag("petitioned_return") \
		or GameState.has_flag("quiet_return") \
		or GameState.has_flag("late_defection")


static func setup_quanzhou_standoff(main: Control, port_id: String) -> void:
	if port_id != "quanzhou" or Economy.war_status("quanzhou") != "contested":
		return
	if GameState.has_flag("sided_zhang") or GameState.has_flag("sided_pu") or GameState.has_flag("fled_quanzhou"):
		return

	var sep := Label.new()
	sep.text = "── 征船名册 ──"
	UiTheme.style_section_label(sep, 16)  # 同围城页「石手军」：泥金分节小题、16（原钉 13 默认宣纸色，低过字阶下限几乎看不见）
	main.choices_container.add_child(sep)

	var info := Label.new()
	var who: String = GameState.player_name if GameState.has_flag("renamed_wenlong") else "陈纲首"
	info.text = "牙行门口钉着一张纸，第四行是你的船。小吏低声说：「%s。张少保要船，蒲提举说泉州的船蒲家说了算。您站哪边？」" % who
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_theme_color_override("font_color", Color(1.0, 0.85, 0.6))
	main.choices_container.add_child(info)

	var zhang := Button.new()
	if Fleet.ships.size() > 1:
		zhang.text = "船借张世杰——拨出最小一条船（名声 +8，海商信用 −15）"
	else:
		zhang.text = "船借张世杰——只此一条，以粮代船（名声 +8，海商信用 −15，水粮减半）"
	zhang.pressed.connect(func():
		if Fleet.ships.size() > 1:
			var idx := 0
			for i in range(Fleet.ships.size()):
				if Fleet.ship_capacity(i) < Fleet.ship_capacity(idx):
					idx = i
			var sname: String = Fleet.ships[idx].get("name", "一船")
			if idx == GameState.berth_index:
				GameState.berth_index = 0
			elif idx < GameState.berth_index:
				GameState.berth_index -= 1  # 交出的是坞位之前的船：坞位序号跟顺（待拍板 20h）
			Fleet.ships.remove_at(idx)
			main.log_msg("「%s」挂了宋旗，编进张少保的船队。蒲家的人在码头上看着，没说话。" % sname)
		else:
			Fleet.water = Fleet.water / 2
			Fleet.food = Fleet.food / 2
			main.log_msg("船没给，水粮分了一半过去。蒲家的人在码头上看着，没说话。")
		GameState.add_fame(8)
		GameState.merchant_credit -= 15
		GameState.pu_attention = 0
		GameState.set_flag("sided_zhang")
		GameState.add_ledger_note("借船张世杰")
		main.load_scene(main.current_scene_id)
	)
	main.choices_container.add_child(zhang)

	var pu := Button.new()
	pu.text = "跟蒲家——泉州抽解永久八折（海商信用 +10，名声 −8）"
	pu.pressed.connect(func():
		GameState.merchant_credit += 10
		GameState.add_fame(-8)
		GameState.set_flag("sided_pu")
		GameState.add_ledger_note("蒲家账房的茶")
		main.log_msg("蒲家的账房请你喝了茶。茶很好。他说泉州不会有事，「提举心里有数」。你问有数是什么数。他笑，没答。")
		main.load_scene(main.current_scene_id)
	)
	main.choices_container.add_child(pu)

	var flee := Button.new()
	flee.text = "今夜出港，谁也不给——泉州对你封港至降元"
	flee.pressed.connect(func():
		GameState.set_flag("fled_quanzhou")
		GameState.ban_port("quanzhou", "1276-11")
		GameState.add_ledger_note("澎湖避祸")
		main.log_msg("夜潮。港外张世杰的船队像一座漂着的城。没有人拦你——他们不知道你是谁，这时候这是好事。泉州的门，年内不要再敲。")
		main.load_scene(main.current_scene_id)
	)
	main.choices_container.add_child(flee); main._no_enter([zhang, pu, flee])


## 涵江卡开过、人没走，日历跨进兴化再陷那一月。人在兴化或海口：死亡结算。
## 乡土线人在别处：只给一封族中来信。海上抵港不走这里。返回 "death" / "letter" / ""。
static func hanjiang_miss(main: Control, before_ym: String, here: String) -> String:
	if GameState.is_ended() or GameState.has_flag("hanjiang_miss_told") or GameState.has_flag("ending_root_sea"):
		return ""
	if GameState.has_flag("renamed_wenlong") or not GameState.has_found("nameless_shelter_bay"):
		return ""
	var falls: Array = main._xinghua_fall_yms()
	if falls.size() < 2:
		return ""
	var fall := str(falls[1])
	var now := "%04d-%02d" % [Calendar.year, Calendar.month]
	if before_ym >= fall or now < fall:
		return ""
	if here in ["xinghua", "xinghua_harbor"]:
		return "death"
	if GameState.identity == "hometown":
		return "letter"
	return ""


static func hanjiang_miss_death(main: Control, here: String) -> void:
	GameState.set_flag("hanjiang_miss_told")
	var place := GameManager.get_port_name(here)
	main._show_notice_dialog(
		"城里",
		"%s・%s%s" % [place, Calendar.get_era_year_string(), Calendar.get_month_name()],
		"你还在%s。涵江那条船，你没有上。\n\n城破了。巷战从早打到天黑。你没有走出这条巷。" % place,
		"城里",
		"陈瓒被执，车裂于市。"
	)


static func hanjiang_miss_letter(main: Control) -> void:
	GameState.set_flag("hanjiang_miss_told")
	GameState.add_ledger_note("族中来信")
	main._show_notice_dialog(
		"族中来信",
		"%s・%s%s" % [GameManager.get_port_name(GameState.last_port), Calendar.get_era_year_string(), Calendar.get_month_name()],
		"兴化有人托船带来一封信。信很短：城破了，族里走得动的都上了船，你不在。",
		"",
		"陈瓒被执，车裂于市。"
	)


static func special_cards(main: Control) -> Array:
	var out := []
	# 涵江海口 → 旧避风澳：1277 年九十月唆都再围兴化（福建通志「九月來攻……逾月」城破），且第一章复核过旧泊地
	if main.current_scene_id in ["xinghua", "xinghua_harbor"] \
			and Calendar.year == 1277 and Calendar.month in [9, 10] \
			and Economy.war_status("xinghua") == "besieged" \
			and not GameState.has_flag("renamed_wenlong") \
			and GameState.has_found("nameless_shelter_bay") \
			and not GameState.has_flag("ending_root_sea"):
		out.append({"id": main.CARD_HANJIANG, "title": "涵江海口", "subtitle": main._hanjiang_card_subtitle()})

	# 士人线：辞呈已批，出不出国门（1275-12 起，未决则一直挂着）
	if GameState.has_flag("vice_councillor") and not main._resign_decided() and main._resign_due():
		out.append({"id": main.CARD_RESIGN, "title": "临安・辞呈批语", "subtitle": "依奏。车已备在门外"})

	# 海商线：崖山（1279 正月至三月，须在广州）；「不上前」掉过头的不再挂（_yashan_turn_back）
	if main.current_scene_id == "guangzhou" and GameState.identity == "merchant" \
			and Calendar.year == 1279 and Calendar.month <= 3 and not GameState.has_flag("yashan_turned_back"):
		out.append({"id": main.CARD_YASHAN, "title": "崖山", "subtitle": "宋军的船连成一片"})

	# 海商线收官：1285 年后，一局跑到底（乡土线同样收在这里）
	if GameState.identity != "scholar" and Calendar.year >= 1285:
		out.append({"id": main.CARD_GANGSHOU, "title": "市舶司・新册", "subtitle": "封面换了，名字还在"})

	# 士人线守城：守城页只在兴化城里开，兴化海口在该守城的月份给一张「入城」卡（siege_ 前缀，走 _on_siege_card）
	if main.current_scene_id == "xinghua_harbor" and main._siege_due():
		out.append({"id": main.CARD_SIEGE_ENTER, "title": "入城", "subtitle": main._siege_enter_subtitle()})

	return out


## 涵江卡副题：兴化再陷前一月的下旬（HANJIANG_URGENT_DAY 起）改成催促，其余日子写去处。
## 城破月取战况表里 besieged 段的尽头（_xinghua_fall_yms），不写死十月。
static func hanjiang_card_subtitle(main: Control) -> String:
	var ny := Calendar.year + (1 if Calendar.month == 12 else 0)
	var nm := 1 if Calendar.month == 12 else Calendar.month + 1
	if Calendar.day >= main.HANJIANG_URGENT_DAY and ("%04d-%02d" % [ny, nm]) in main._xinghua_fall_yms():
		return "城撑不过这个月了"
	return "带族人走旧避风澳"


## 崖山「不上前。远远看着，掉头往南」：记边记、立旗。人已在十里外看过那片火，广州港页不再挂崖山卡——
## 不然回港页转身还能再点进去「把粮与硫黄交上去」落「海上宋鬼」，航海札记里与「崖山外海掉头」同列。「离开」不算掉头，卡照挂。
static func yashan_turn_back(main: Control) -> void:
	GameState.set_flag("yashan_turned_back")
	GameState.add_ledger_note("崖山外海掉头")


## 崖山卡上的第三扇门（开关关 = 不挂这道门，页面上只有原来的两个选项）
static func yashan_breakout_button(main: Control, p_known_here: bool) -> void:
	if not YashanBattle.enabled():
		return
	var btn := Button.new()
	btn.text = "上船同去"
	btn.tooltip_text = "上船跟着冲出去——雾里有火船，冲得出去冲不出去，关乎你的船活不活。"
	btn.pressed.connect(main._yashan_breakout.bind(p_known_here))
	main.choices_container.add_child(btn); main._no_enter([btn])


## 上船同去：置好这一场的 context（pending_battle），叠一层海战场上去开打。
## 打完照现有崖山流程走，只换「船活没活」那一句。
static func yashan_breakout(main: Control, p_known_here: bool) -> void:
	if not YashanBattle.enabled() or GameState.is_ended():
		return  # 已经落定过结局（收战那拍就落了「海上宋鬼」）：这一仗只打一次，页上不再开第二回
	GameManager.pending_battle = YashanBattle.setup(main._yashan_fleet_power(), p_known_here)
	var wm := preload("res://scenes/WorldMap.tscn").instantiate()
	if not wm.has_signal("battle_finished"):
		GameManager.pending_battle = {}
		wm.queue_free()
		main.log_msg("崖山海上雾重，这一仗没能开打。")
		return
	wm.battle_finished.connect(main._on_yashan_battle)
	# 海战一层是全屏 Node2D，铺在港页上面会挡住船和 HUD：本页的 CanvasItem 先收起（与 SeaChart 同一手）
	for c in main.get_children():
		if c is CanvasItem:
			c.visible = false
	main.add_child(wm)
	wm.visible = true


## 崖山这一仗打完：收起海战场，把「冲出 / 没冲出」记进结局那一句，再回崖山页（结局册页照旧弹）。
## outcome 是 WorldMap 发的那一族（win / lose / flee / disengaged），data 是它的收战账。
static func on_yashan_battle(main: Control, outcome: String, data: Dictionary) -> void:
	GameManager.pending_battle = {}
	# 海战场自己已 queue_free；把开打时收起的本页显回来（不然结局册页背后是一片空）
	for c in main.get_children():
		if c is CanvasItem:
			c.visible = true
	var out := YashanBattle.broke_out(outcome, data)
	# 没冲出来的账（船被打残、烧了半条）：照旧法记一笔折损——货抛一半、船队掉耐久。
	# 冲出来了就只记损伤（WorldMap 收战已按这一场算过 player_damage 并落进舰队账）
	if not out:
		Fleet.damage_fleet(40.0)
		Fleet.lose_cargo_ratio(0.35)
	main._yashan_ending_sheet(out)


## 结局那一句：只换「你的船活没活」这一句，其余结局走向、六个结局、九条剧情锚点一字不动。
## tail 走 YashanBattle.tail_text（冲出 / 没冲出两式），外面那一圈文字与原来「把粮与硫黄交上去」
## 那条路逐字相同——同一场崖山、同一个「海上宋鬼」。
static func yashan_ending_sheet(main: Control, p_out: bool) -> void:
	main._show_notice_dialog("海上宋鬼", "崖山・祥兴二年二月",
		"战到午后，铁索连着的船开始烧。\n%s\n\n——\n一百多年后，福州台江，江边没有庙。渔船只拜妈祖。二号封舟，空着。\n世上少了一尊水部尚书，海上多了几条归船。" % YashanBattle.tail_text(p_out),
		"海上宋鬼"); main._yashan_signoff()


## 玩家船队的战力（照 SeaChart._fleet_power 同一式：耐久一半 + 水手每人四 + 炮位每门二十五 + 甲一档三十，
## 再乘士气系数）。本场只用来定元军船阵的厚薄，冲不冲得出还是看玩家自己划。
static func yashan_fleet_power(main: Control) -> float:
	var cannons := 0
	for s in Fleet.ships:
		cannons += int(Fleet.ship_def(s.get("type", "")).get("cannon_slots", 0))
	return (Fleet.total_durability() * 0.5 + Fleet.total_crew() * 4.0 + cannons * 25.0 + Fleet.fleet_armor_level() * 30.0) * Fleet.morale_factor()


static func resign_due(main: Control) -> bool:
	return Calendar.year * 12 + Calendar.month >= main.RESIGN_FROM_YM


static func yashan_signoff(main: Control) -> void:
	if GameState.ended == "海上宋鬼":
		GameState.ended_at = "%s・%s" % [Calendar.get_date_string(), main.YASHAN_END_PLACE]
