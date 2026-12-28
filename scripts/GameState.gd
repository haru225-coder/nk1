extends Node
## 玩家身份状态：钱、名声、章节、旗标、市舶司关系。
## 船与货已迁往 Fleet，时间迁往 Calendar，行情迁往 Economy。

## 主角姓名。开局「陈子龙」；1268 年殿试结算若走士人线则改「陈文龙」。UI 一律读此字段，不写死。
var player_name: String = "陈子龙"

## 身份倾向。序章与剧情 effects 写入（sea_tendency / scholar_tendency）。
## hometown_tendency 由 Main 直接累加：玉湖陈宅跑腿 +3、涵江/木兰陂等乡土场景 +4~10（见 Main.gd 各 `hometown_tendency +=`）。
## 此字段唯一的读点是 1268 年四月的身份结算（resolve_identity_1268 打完即锁）；1268 年以后各处对它的
## 写入只随存档留着、不再有任何读取——后加剧情请知悉：改它已不影响任何结算。
## sea_tendency / scholar_tendency 声明在下方云端账本字段块。
var hometown_tendency: int = 0

## 1268 殿试结算后锁定：undecided | scholar | merchant | hometown
var identity: String = "undecided"
const IDENTITY_YEAR := 1268
const IDENTITY_MONTH := 4

## 本章内的行为累计。章节晋升时结成「数年后」摘要，然后清零。
## 记的是「这几年你在做什么」，不是分数。
var era_trips: int = 0
var era_routes: Dictionary = {}   # {"泉州→博多": 次数}
var era_profit: int = 0

## 已投放过的酒馆新闻 id（news.json）
var news_seen: Array = []

## 曾雇用过的具名水手 id（含已辞退）。终局「林华」伏笔靠它。
var crew_history: Array = []

## 海商信用与人脉（merchant_credit / network）声明在下方云端账本字段块；终局泉州站队（终局系统化 §六）读 merchant_credit。
## 账目备注 / 货损记录（札记）ledger_notes 声明在下方云端账本字段块。不可折算为钱的后果，只记不算。
## 对玩家个人封闭的港口 {port_id: "YYYY-MM"}（到该月为止不可入）。泉州对峙期连夜出港即触发。
var port_bans: Dictionary = {}

## 守城（甲线・兴化 1276-11~12）。空字典 = 未开城防。
## 兵/粮/城墙/士气/已打轮次；粮尽或三轮打完即城破。
var siege: Dictionary = {}

## 终局。空串 = 未结束；否则为结局名（忠肃 / 纲首 / 海上宋鬼 / 岸上的根 / 泉州蒲氏的船）。
## 一旦落定，港口页只剩回顾札记：沙盒不再继续，但存档仍可读回结局前。
var ended: String = ""
## 结局达成时的日期与地点，供札记显示
var ended_at: String = ""
## 结局正文，供札记页回看
var ended_text: String = ""
## 结局册页初读时大题里跟在结局名后面的那截（忠肃：「兴化・景炎元年十二月・援绝」）；空串 = 大题只写结局名。
## 重读结局、航海札记照它写，城破原因（援绝 / 粮尽 / 力竭）不只在初读那一次露面
var ended_head: String = ""

var money: int = 1000
var fame: int = 0
## 主角武力（陈子龙）。白刃战判定输入之一；打赢海盗、夺船等会成长。
var martial: int = 50

## 蕃商赊贷。海商借贷是宋代常态——叔父正是借贷船资、货损未结才留下这笔债。
## 它同时是破产保底：一次查扣把本钱清空后，玩家仍有翻身的路。
var debt: int = 0
const DEBT_CEILING := 3000
const DEBT_MONTHLY_RATE := 0.03

## 剧情章节，决定港口与船种解锁
var chapter: int = 1

## 走私与市舶
var pu_attention: int = 0
var has_customs_permit: bool = false
var last_port: String = "quanzhou"

## 剧情旗标
var flags: Dictionary = {}

## 剧情 choice 早已写出、此前 apply_effects 丢掉的账本字段。
## 不改买卖公式，只供酒馆追问、结局分支与存档对照。
var network: int = 0
var merchant_credit: int = 0
var sea_tendency: int = 0
var scholar_tendency: int = 0
var ledger_notes: Array = []

## 已了结的结局 id。空字符串表示尚未了结。
var ending_id: String = ""

## 已勘见但未上报的发现物 id
var discoveries_found: Array = []
## 已向市舶司上报、领过赏格的发现物 id
var discoveries_reported: Array = []

## 已收的宝物 id（单件收藏，不入货舱）
var treasures_owned: Array = []
## 已请人看过的宝物 id；待鉴宝物鉴定后入此册
var treasures_appraised: Array = []
## 已献纳的宝物 id；献纳后不再在手上，也算已收，避免重复获取
var treasures_donated: Array = []
## 酒馆里听来、尚未寻得的宝物 id；随存档，寻得即移出
var treasure_leads: Array = []

## 走通过的港口 id。章节晋升要看走过多少地方，不只是攒了多少钱。
var visited_ports: Array = []
## 资金历史峰值。用峰值而非当前值判定晋升，否则买条船就把进度买没了。按现银减欠款记（add_money）：赊来的钱不算本钱（lane w54-econ）。
var peak_money: int = 1000
## 晨潮三向的轮转。候风再发加一。旧档没有这个字段时当作 0。
var draft_salt: int = 0
## 岸上门户的轮转。再候一日加一。旧档没有这个字段时当作 0。
var shore_salt: int = 0
## 牙行柜台的轮转。明日再看加一。旧档没有这个字段时当作 0。
var broker_salt: int = 0
## 船坞上正在收拾的那一艘。换船不过日子。旧档没有这个字段时当作 0。
var berth_index: int = 0


# ── 钱 ────────────────────────────────────────────────

## 金钱不落负数——罚没一律以现有资金为上限，欠款走 debt 而非负余额
func add_money(amount: int) -> void:
	money = maxi(0, money + amount)
	peak_money = maxi(peak_money, money - debt)  # 现银减欠款：赊来的不算本钱，借了当场还也顶不高峰值（原先借三千即把峰值抬三千，lane w54-econ）


# ── 赊贷 ──────────────────────────────────────────────

func borrow_limit() -> int:
	return maxi(0, DEBT_CEILING + title_loan_bonus() - debt)


func borrow(amount: int) -> bool:
	if amount <= 0 or amount > borrow_limit():
		return false
	debt += amount
	add_money(amount)
	return true


func repay(amount: int) -> int:
	var actual: int = mini(mini(amount, debt), money)
	if actual <= 0:
		return 0
	debt -= actual
	add_money(-actual)
	return actual


## 每月结息，由 GameManager 在月份翻页时调用
func accrue_interest() -> int:
	if debt <= 0:
		return 0
	var interest := int(ceil(debt * DEBT_MONTHLY_RATE))
	debt += interest
	return interest


func spend_money(amount: int) -> bool:
	if money < amount:
		return false
	money -= amount
	return true


# ── 章节 ──────────────────────────────────────────────

## unlock 形如 "ch2"
func is_chapter_reached(unlock: String) -> bool:
	if not unlock.begins_with("ch"):
		return true
	return chapter >= int(unlock.substr(2))


# ── 发现录 ────────────────────────────────────────────

func has_found(did: String) -> bool:
	return did in discoveries_found or did in discoveries_reported


func record_discovery(did: String) -> bool:
	if did == "" or has_found(did):
		return false
	discoveries_found.append(did)
	return true


## 尚可上报的发现（已勘见、未领赏）
func unreported_discoveries() -> Array:
	return discoveries_found.duplicate()


## 上报一件，返回 {gold, fame, name}
func report_discovery(did: String) -> Dictionary:
	if not (did in discoveries_found):
		return {}
	var d := GameManager.get_discovery_by_id(did)
	var value: int = int(d.get("value", 50))
	discoveries_found.erase(did)
	discoveries_reported.append(did)
	var gold := value
	var fame_gain: int = maxi(1, value / 10)
	add_money(gold)
	var fame_res := add_fame(fame_gain)
	var treasure_names: Array = []
	for t in GameManager.treasures_for_discovery(did):
		var tid := str(t.get("id", ""))
		if add_treasure(tid):
			treasure_names.append(str(t.get("name", tid)))
	return {
		"gold": gold,
		"fame": fame_gain,
		"name": d.get("name", "所见"),
		"promoted": fame_res.get("promoted", false),
		"title": fame_res.get("title", {}),
		"treasure": "、".join(PackedStringArray(treasure_names)),
	}


# ── 宝物录 ────────────────────────────────────────────

## 已收（在手或已献）都算收过，不能再买、不能再从发现里领第二次
func has_treasure(tid: String) -> bool:
	return tid in treasures_owned or tid in treasures_donated


func treasure_appraised(tid: String) -> bool:
	return tid in treasures_appraised


func treasure_donated(tid: String) -> bool:
	return tid in treasures_donated


## 待鉴宝物须先鉴定才能献纳；本来就有名的宝物直接可献
func treasure_ready(tid: String) -> bool:
	var t := GameManager.get_treasure_by_id(tid)
	return not t.is_empty() and (not t.has("unidentified_name") or tid in treasures_appraised)


func treasure_collected_count() -> int:
	return treasures_owned.size() + treasures_donated.size()


func add_treasure(tid: String) -> bool:
	if tid == "" or GameManager.get_treasure_by_id(tid).is_empty() or has_treasure(tid):
		return false
	treasures_owned.append(tid)
	return true


## 唐物铺买入：不占舱位，按标价付钱；已收 / 已献的不能再买
func buy_treasure(tid: String, port_id: String) -> Dictionary:
	var t := GameManager.get_treasure_by_id(tid)
	if t.is_empty() or has_treasure(tid):
		return {"ok": false, "msg": "这件已收。"}
	var on_sale := false
	for src in t.get("sources", []):
		if typeof(src) == TYPE_DICTIONARY and str(src.get("type", "")) == "shop" and str(src.get("port", "")) == port_id:
			on_sale = true
			break
	if not on_sale:
		return {"ok": false, "msg": "这间铺子不卖这件。"}
	var price := int(t.get("value", 0))
	if price <= 0 or not spend_money(price):
		return {"ok": false, "msg": "钱不够。"}
	add_treasure(tid)
	# 待鉴物（有 unidentified_name）上屏用旧名，避免买入日志泄露真名
	var shown := str(t.get("name", tid))
	if t.has("unidentified_name"):
		shown = str(t.get("unidentified_name", shown))
	return {"ok": true, "name": shown, "price": price}


## 鉴定待鉴宝物，费用为标价十分之一
func appraise_treasure(tid: String) -> Dictionary:
	var t := GameManager.get_treasure_by_id(tid)
	if t.is_empty() or not (tid in treasures_owned):
		return {"ok": false, "msg": "这件不在手上。"}
	if tid in treasures_appraised:
		return {"ok": false, "msg": "已经看过了。"}
	if not t.has("unidentified_name"):
		return {"ok": false, "msg": "这件本就有名。"}
	var fee: int = maxi(1, int(t.get("value", 0)) / 10)
	if not spend_money(fee):
		return {"ok": false, "msg": "钱不够。"}
	treasures_appraised.append(tid)
	return {"ok": true, "name": t.get("name", tid), "fee": fee}


## 献纳一件名声宝物：只有鉴定过的待鉴宝物或本就有名的宝物可献；每件一次
func donate_treasure(tid: String) -> Dictionary:
	var t := GameManager.get_treasure_by_id(tid)
	if t.is_empty() or not (tid in treasures_owned):
		return {"ok": false, "msg": "这件不在手上。"}
	if tid in treasures_donated:
		return {"ok": false, "msg": "已经献过了。"}
	if not treasure_ready(tid):
		return {"ok": false, "msg": "还未鉴定。"}
	var eff: Dictionary = t.get("effect", {})
	if str(eff.get("kind", "")) != "fame":
		return {"ok": false, "msg": "这件不宜献纳。"}
	var amount: int = maxi(1, int(eff.get("amount", 0)))
	treasures_owned.erase(tid)
	treasures_appraised.erase(tid)
	treasures_donated.append(tid)
	var fame_res := add_fame(amount)
	return {
		"ok": true,
		"name": t.get("name", tid),
		"fame": amount,
		"promoted": fame_res.get("promoted", false),
		"title": fame_res.get("title", {}),
	}


## 某职事随身职事宝物的加成点数：该职在船，且宝物在手（已献的离手不算）。
## 只读三录与 Crew.hired，不改任何状态；Crew 的四支加成各按此数加一点。
func treasure_duty_bonus(role: String) -> int:
	if role == "" or not Crew.hired.has(role) or str(Crew.hired.get(role, "")) == "":
		return 0
	var total := 0
	for raw in treasures_owned:
		var tid := str(raw)
		if tid in treasures_donated:
			continue
		var t := GameManager.get_treasure_by_id(tid)
		if t.is_empty():
			continue
		var eff: Dictionary = t.get("effect", {})
		if str(eff.get("kind", "")) != "duty" or str(eff.get("role", "")) != role:
			continue
		var bonus := int(eff.get("bonus", 0))
		if bonus > 0:
			total += bonus
	return total


## 在手的职事宝物（已献的不在其中），船籍簿职事栏按此排
func owned_duty_treasures() -> Array:
	var out: Array = []
	for raw in treasures_owned:
		var tid := str(raw)
		if tid in treasures_donated:
			continue
		var t := GameManager.get_treasure_by_id(tid)
		if t.is_empty():
			continue
		if str((t.get("effect", {}) as Dictionary).get("kind", "")) == "duty":
			out.append(t)
	return out


## 酒馆里听来一桩传闻，记下该港所传的那件宝物
func note_treasure_rumor(tid: String, port_id: String = "") -> Dictionary:
	var t := GameManager.get_treasure_by_id(tid)
	if t.is_empty():
		return {"ok": false, "msg": "没这桩传闻。"}
	if has_treasure(tid):
		return {"ok": false, "msg": "这件已在册上。"}
	if tid in treasure_leads:
		return {"ok": false, "msg": "这条线索已经记下了。"}
	var src := GameManager.treasure_rumor_source(tid)
	if src.is_empty():
		return {"ok": false, "msg": "这不是能打听到的东西。"}
	if port_id != "" and str(src.get("port", "")) != port_id:
		return {"ok": false, "msg": "这港里没人提过这件。"}
	treasure_leads.append(tid)
	return {"ok": true, "name": t.get("name", tid), "hint": src.get("hint", "")}


## 循线索寻得宝物：成功才把线索移出；已收的另清掉空线索
func find_treasure_lead(tid: String) -> bool:
	if not (tid in treasure_leads):
		return false
	if has_treasure(tid):
		treasure_leads.erase(tid)
		return false
	if not add_treasure(tid):
		return false
	treasure_leads.erase(tid)
	return true


## 记一趟航行（SeaChart 抵港时调用）。跳年摘要的原料。
func record_trip(from_id: String, to_id: String) -> void:
	era_trips += 1
	if from_id == "" or to_id == "":
		return
	var key := "%s→%s" % [GameManager.get_port_name(from_id), GameManager.get_port_name(to_id)]
	era_routes[key] = int(era_routes.get(key, 0)) + 1


## 本段跑得最多的一条线
func era_main_route() -> String:
	var best := ""
	var best_n := 0
	for k in era_routes.keys():
		if int(era_routes[k]) > best_n:
			best_n = int(era_routes[k])
			best = str(k)
	return best


func clear_era() -> void:
	era_trips = 0
	era_routes = {}
	era_profit = 0


func visit_port(port_id: String) -> void:
	if port_id != "" and not (port_id in visited_ports):
		visited_ports.append(port_id)


func chapter_def(n: int = -1) -> Dictionary:
	var target: int = chapter if n < 0 else n
	for c in GameManager.chapters_data.get("chapters", []):
		if int(c.get("id", 0)) == target:
			return c
	return {}


func _requirement_items(req: Dictionary) -> Array:
	var items := []
	var need_money: int = int(req.get("peak_money", 0))
	if need_money > 0:
		items.append({
			"label": "本钱", "current": peak_money, "need": need_money,
			"done": peak_money >= need_money,
		})

	var need_count: int = int(req.get("visited_count", 0))
	if need_count > 0:
		items.append({
			"label": "走通港口", "current": visited_ports.size(), "need": need_count,
			"done": visited_ports.size() >= need_count,
		})

	for pid in req.get("must_visit", []):
		items.append({
			"label": "亲至　" + GameManager.get_port_name(str(pid)),
			"current": 1 if pid in visited_ports else 0, "need": 1,
			"done": pid in visited_ports,
		})

	# 了结之地（终章 ending_requires.settle_at）：结局册页与结局幕都写在这一港（占城），选项也回这一港。
	# 不在那里就不了结——否则在广州、泉州够了本钱即弹「占城的灯比泉州疏」，按「回占城港上」不过一日就到了占城。
	var settle := str(req.get("settle_at", ""))
	if settle != "":
		items.append({
			"label": "泊在%s" % GameManager.get_port_name(settle),
			"current": 1 if last_port == settle else 0, "need": 1,
			"done": last_port == settle, "settle": settle,
		})
	return items


func _requirements_ready(req) -> bool:
	if req == null or typeof(req) != TYPE_DICTIONARY:
		return false
	for it in _requirement_items(req):
		if not it["done"]:
			return false
	return true


## 当前章节晋升或结局进度。
## 返回 {ready, items, hint, final, ended}
func chapter_progress() -> Dictionary:
	if ending_id != "" or is_ended():  # 剧情终局（finish 落的纲首、忠肃一类）同样了结：终局后不再列章目（待拍板 67）；两得同在取后落的那一个——了结之后又落了剧情终局（占城了过结又跑到至元年间点纲首收官卡），顶匾与船籍簿照旧写那一纲旧了结名
		var edef := ending_def()
		return {
			"ready": false, "items": [], "hint": "", "final": true,
			"ended": true, "ending_title": ended if ended != "" else edef.get("title", ending_id),
		}

	var nxt = chapter_def().get("next_requires", null)
	if nxt != null and typeof(nxt) == TYPE_DICTIONARY:
		return {
			"ready": _requirements_ready(nxt),
			"items": _requirement_items(nxt),
			"hint": nxt.get("hint", ""),
			"final": false,
			"ended": false,
		}

	var end_req = chapter_def().get("ending_requires", null)
	if end_req != null and typeof(end_req) == TYPE_DICTIONARY:
		return {
			"ready": _requirements_ready(end_req),
			"items": _requirement_items(end_req),
			"hint": end_req.get("hint", ""),
			"final": true,
			"ended": false,
		}

	return {"ready": false, "items": [], "hint": "", "final": true, "ended": false}


## 条件达成则进下一章或了结。终局落定（is_ended：未归、忠肃…）之后不开章、不了结——进港即判未归的那一港当时没记，册页合上回港重进才记，凑齐章目就在终局之后开章跳年；守城开着（siege_open）也不开章——跳年会把城防整段跳过，人还没上城就按城破结了「忠肃」。返回 {advanced, resolved, title, text, scene}
func try_advance_chapter() -> Dictionary:
	if ending_id != "" or is_ended() or siege_open():
		return {"advanced": false, "resolved": false}
	var prog := chapter_progress()
	if not prog.get("ready", false):
		return {"advanced": false, "resolved": false}
	if prog.get("final", false):
		return try_resolve_ending()
	var cur := chapter_def()
	chapter += 1
	return {
		"advanced": true,
		"resolved": false,
		"title": cur.get("advance_title", "新的一章"),
		"text": cur.get("advance_text", ""),
		"scene": str(cur.get("advance_scene", "")),
		# 本地 main P1 时间脊柱：晋升跳年（chapters.json advance_years，落点封顶 SKIP_YEAR_CAP），Main._show_chapter_dialog 据此 skip_years
		"years": advance_skip_years(int(cur.get("advance_years", 0))),
	}


## 晋升过场（chapters.json 各章 advance_scene，册页「承此一路」之后接演的那一幕：纲首幕、南海幕）。
## 章在哪一港够条件就在哪一港开，幕里写的港只是戏的所在——Main._on_choice_pressed 据此让幕的「回港上」回脚下这一港。
func is_advance_scene(scene_id: String) -> bool:
	if scene_id == "":
		return false
	for c in GameManager.chapters_data.get("chapters", []):
		if typeof(c) == TYPE_DICTIONARY and str(c.get("advance_scene", "")) == scene_id:
			return true
	return false


func ending_list() -> Array:
	return chapter_def().get("endings", [])


func ending_def(eid: String = "") -> Dictionary:
	var target: String = ending_id if eid == "" else eid
	for e in ending_list():
		if str(e.get("id", "")) == target:
			return e
	return {}


func has_ended() -> bool:
	return ending_id != ""


func ending_title() -> String:
	return str(ending_def().get("title", ending_id))


## 按 endings 数组顺序取第一条旗标条件成立的结局；最后一条无旗标要求作沙盒兜底。
func pick_ending() -> Dictionary:
	for e in ending_list():
		if typeof(e) != TYPE_DICTIONARY:
			continue
		if flag_requirement_met(e):
			return e
	return {}


## 终章条件达成则按旗标了结；终局落定之后、守城开着时不了结（同 try_advance_chapter）。返回 {advanced, resolved, title, text, scene}
func try_resolve_ending() -> Dictionary:
	if ending_id != "" or is_ended() or siege_open() or not chapter_progress().get("ready", false):
		return {"advanced": false, "resolved": false}
	var picked := pick_ending()
	if picked.is_empty():
		return {"advanced": false, "resolved": false}
	ending_id = str(picked.get("id", ""))
	return {
		"advanced": false,
		"resolved": true,
		"title": picked.get("title", "了结"),
		"text": picked.get("text", ""),
		"scene": str(picked.get("scene", "")),
	}


# ── 身份 ──────────────────────────────────────────────

## 新闻/短札取哪一版文案：S（士人）或 M（海商）。1268 前按倾向，之后按锁定身份。
func news_variant() -> String:
	match identity:
		"scholar":
			return "S"
		"merchant", "hometown":
			return "M"
	return "S" if scholar_tendency >= sea_tendency else "M"


## 1268 年四月殿试结算，只结一次。返回 {resolved, title, text}。
## 打平先看贡院赴试（exam_sat → 士人），再按开局第一选择（chose_land_first → 士人），再平则海商。
func resolve_identity_1268() -> Dictionary:
	if identity != "undecided":
		return {"resolved": false}
	# 乡土压过两头：不赴太学补试，也不下海，人留在兴化。名不改，根在岸上。
	if hometown_tendency > scholar_tendency and hometown_tendency > sea_tendency:
		identity = "hometown"
		set_flag("name_unchanged")
		return {
			"resolved": true,
			"title": "咸淳四年・无人登第",
			"text": "族里来信只有一行：今年殿试，兴化无人登第。\n你这些年跑的是族里的事，不是自己的前程。老夫人把策论草稿收进了箧底，没有说什么。",
		}

	var scholar_wins := scholar_tendency > sea_tendency
	if scholar_tendency == sea_tendency:
		scholar_wins = has_flag("exam_sat") or has_flag("chose_land_first")
	if scholar_wins:
		identity = "scholar"
		player_name = "陈文龙"
		set_flag("renamed_wenlong")
		return {
			"resolved": true,
			"title": "咸淳四年・唱第",
			"text": "临安来信：唱第日，御笔易名。你叫陈文龙了，赐字君贲。",
		}
	identity = "merchant"
	set_flag("name_unchanged")
	return {
		"resolved": true,
		"title": "咸淳四年・无人登第",
		"text": "族里来信只有一行：今年殿试，兴化无人登第。老夫人把策论草稿收进了箧底。",
	}


## 尚未投放、且日期已到的新闻，按日期升序。
func pending_news() -> Array:
	var today := "%04d-%02d" % [Calendar.year, Calendar.month]
	var out := []
	for n in GameManager.news_data.get("news", []):
		var nid: String = n.get("id", "")
		if nid == "" or nid in news_seen:
			continue
		if str(n.get("date", "9999-99")) > today:
			continue
		# only: 只发给特定身份的短札（士人线的朝廷文书，海商线永远收不到）
		var only := str(n.get("only", ""))
		if only != "" and only != identity:
			continue
		out.append(n)
	out.sort_custom(func(a, b): return str(a.get("date", "")) < str(b.get("date", "")))
	return out


## 取一条新闻在当前身份下的文案
func news_text(n: Dictionary) -> String:
	var key := "text_" + news_variant()
	var t: String = str(n[key]) if n.has(key) else str(n.get("text", ""))
	# {target_name}：蒲寿庚那句话点的名。世上有陈文龙就点他；没有就点陈瓒。
	var target := player_name if has_flag("renamed_wenlong") else "兴化陈瓒"
	return t.replace("{target_name}", target).replace("{player_name}", player_name)


## 投放时写入旗标（news.json 的可选 flag 字段）
func apply_news_flag(n: Dictionary) -> void:
	var f := str(n.get("flag", ""))
	if f != "":
		set_flag(f)


func mark_news_seen(nid: String) -> void:
	if nid != "" and not (nid in news_seen):
		news_seen.append(nid)


## 最近投放过的 k 条新闻（酒馆墙上贴的），新的在前
func recent_news(k: int = 3) -> Array:
	var out := []
	for i in range(news_seen.size() - 1, -1, -1):
		var n := GameManager.get_news_by_id(news_seen[i])
		if not n.is_empty():
			out.append(n)
		if out.size() >= k:
			break
	return out


func ban_port(port_id: String, until_ym: String) -> void:
	port_bans[port_id] = until_ym


func is_port_banned(port_id: String) -> bool:
	if not port_bans.has(port_id):
		return false
	var now := "%04d-%02d" % [Calendar.year, Calendar.month]
	if now > str(port_bans[port_id]):
		port_bans.erase(port_id)
		return false
	return true


# ── 守城 ──────────────────────────────────────────────

const SIEGE_ROUNDS_MAX := 3
## 城墙上限。没有它，1276 年的富商可以直接用钱把守城买穿——
## 名声、石手军、斩使焚书全部失效（tools/simulate_endgame.py 实测三阵全胜率 100%）。
## 守城要由「有多少人肯跟你」决定，不由账上有多少钱决定。
const SIEGE_WALL_MAX := 200
const SIEGE_TROOP_COST := 10
const SIEGE_GRAIN_PER_ROUND := 40

func siege_open() -> bool:
	return not siege.is_empty()


func siege_begin() -> void:
	if not siege.is_empty():
		return
	siege = {
		"troops": 300, "grain": 120, "wall": 60, "morale": 55,
		"round": 0, "shishou": "", "envoy_wang": false, "envoy_kin": false,
		"lin_hua_sent": false,
	}


func siege_get(key: String, dflt: int = 0) -> int:
	return int(siege.get(key, dflt))


func siege_set(key: String, val) -> void:
	if siege.is_empty():
		return
	siege[key] = val


func siege_add(key: String, delta: int) -> void:
	if siege.is_empty():
		return
	siege[key] = maxi(0, int(siege.get(key, 0)) + delta)


## 募兵上限随名声：城中兵不满千是史实，名声高才募得动人
func siege_troop_cap() -> int:
	return mini(1000, 300 + fame * 12)


## 城墙尚可加固的余量
func siege_wall_room() -> int:
	return maxi(0, SIEGE_WALL_MAX - siege_get("wall"))


## 我方战力：兵 × 士气 × 石手军加成，城墙作底
func siege_power() -> float:
	var t := float(siege_get("troops"))
	var m := float(siege_get("morale")) / 100.0
	var shishou := 1.5 if str(siege.get("shishou", "")) == "kept" else 1.0
	return (t * m * shishou) + float(siege_get("wall")) * 2.0


func is_ended() -> bool:
	return ended != ""


## 落定终局。重复调用只认第一次——历史只走一遍。
func finish(ending_name: String, text: String = "") -> bool:
	if ended != "":
		return false
	ended = ending_name
	ended_text = text
	ended_head = ""
	ended_at = "%s・%s" % [Calendar.get_date_string(), GameManager.get_port_name(last_port)]
	set_flag("game_ended"); record_chronicle_ending(ending_name)
	return true


## 终局札记：把这一局做过的事收成几行，给结局屏与港口页复用（「札记」一行的寺观拓本只记题名，见 epilogue_note）
func epilogue_lines() -> Array:
	var out := []
	out.append("姓名：%s" % player_name)
	out.append("身份：%s" % {
		"scholar": "士人", "merchant": "海商", "hometown": "乡土",
	}.get(identity, "未定"))
	# 记了大题那截（忠肃的时地与城破原因）就照初读册页的大题写；时地落款已在札记抬头旁注，不再括一遍
	if ended_head != "":
		out.append("终局：%s　%s" % [ended, ended_head])
	else:
		out.append("终局：%s（%s）" % [ended, ended_at])
	out.append("本钱峰值 %d 钱・名声 %d・海商信用 %d" % [peak_money, fame, merchant_credit])
	out.append("走通港口 %d 处・勘见 %d 处" % [visited_ports.size(), discoveries_found.size() + discoveries_reported.size()])
	if not ledger_notes.is_empty():
		out.append("札记：" + "、".join(ledger_notes.map(epilogue_note)))
	return out


## 剧情选项写进边记的是令牌（data/scenes.json 各 effects 的 ledger_note、Main._apply_cargo_loss 记下的货损），
## 住处「边记」与终局「航海札记」照 ledger_notes 原样上屏——记账时按此表换成短句，旧档读回时同样换过。
## 表外的（代码里直接写的「北礁可泊」「斩王刚中使」、寺观拓碑）本来就是字，原样留。
## 剧情新加 ledger_note 须在此登记一句，verify_story_data 逐个对账。
const LEDGER_NOTE_TEXT := {
	"lin_cargo_defaulted": "背了林阿舶的货约",
	"tangfang_parcel_and_sulfur_ledger_received": "接下唐房寄物与硫黄旧账",
	"ordinary_porcelain_manifest_signed": "普通瓷货按明账押字",
	"lin_guarantee_for_departure": "林阿舶作保出港",
	"storm_jettison_recorded": "风暴弃货照实入账",
	"cargo_preserved_through_storm": "硬顶风浪护住瓷箱",
	"crew_saved_cargo_wet": "减帆救人货损另记",
	"parcel_stained": "唐房寄物受潮",
	"route_note_shared_with_temple_network": "航路边记换寺社引荐",
	"bay_entrance_kept_off_ledger": "泊澳入口不入明账",
	"lin_account_settled_with_storm_loss": "与林阿舶结清风损",
	"merchant_distance_kept": "只按账面收货款",
	"xinghua_question_noted_off_ledger": "兴化来人记在账外",
	"xinghua_letter_carried_off_manifest": "兴化信不入舱单",
	"refused_unmanifested_letter": "推辞无押之信",
	"letter_delayed_for_account_inquiry": "兴化信压下先问人",
	"temple_cover_for_letter": "寺中短札遮护来信",
	"merchant_risk_priced_as_wet_cargo": "账上只写湿货空箱",
}


func ledger_note_text(note: String) -> String:
	return str(LEDGER_NOTE_TEXT.get(note, note))


func add_ledger_note(note: String) -> void:
	var text := ledger_note_text(note)
	if text != "" and not (text in ledger_notes):
		ledger_notes.append(text)


func record_crew(cand_id: String) -> void:
	if cand_id != "" and not (cand_id in crew_history):
		crew_history.append(cand_id)


# ── 旗标 ──────────────────────────────────────────────

func set_flag(flag_name: String) -> void:
	if flag_name != "":
		flags[flag_name] = true


func has_flag(flag_name: String) -> bool:
	return flags.get(flag_name, false) == true


## 场景 / 选项 / 结局 / 酒馆钩子共用的旗标门槛。
## 认 require_flag、require_any、hide_if_flag、require_chapter。缺省为通过。
func flag_requirement_met(req: Dictionary) -> bool:
	var need := str(req.get("require_flag", ""))
	if need != "" and not has_flag(need):
		return false
	var any_flags = req.get("require_any", [])
	if typeof(any_flags) == TYPE_ARRAY and any_flags.size() > 0:
		var ok := false
		for f in any_flags:
			if has_flag(str(f)):
				ok = true
				break
		if not ok:
			return false
	var hide := str(req.get("hide_if_flag", ""))
	if hide != "" and has_flag(hide):
		return false
	var need_ch: int = int(req.get("require_chapter", 0))
	if need_ch > 0 and chapter < need_ch:
		return false
	return true


func choice_visible(choice: Dictionary) -> bool:
	return flag_requirement_met(choice)


func scene_unlocked(scene_data: Dictionary) -> bool:
	return flag_requirement_met(scene_data)



## 当前港口可出现的一次性剧情追问（data/chapters.json 的 story_hooks）
func story_hooks_at(port_id: String) -> Array:
	var out := []
	for h in GameManager.chapters_data.get("story_hooks", []):
		if typeof(h) != TYPE_DICTIONARY:
			continue
		if str(h.get("port", "")) != port_id:
			continue
		if flag_requirement_met(h):
			out.append(h)
	return out


# ── 名声换爵 ──────────────────────────────────────────

func title_ranks() -> Array:
	var out := []
	for r in GameManager.titles_data.get("ranks", []):
		if typeof(r) == TYPE_DICTIONARY:
			out.append(r)
	out.sort_custom(func(a, b): return int(a.get("min_fame", 0)) < int(b.get("min_fame", 0)))
	return out


func title_rank() -> Dictionary:
	var best := {
		"id": "san_shang", "name": "籍外散商",
		"min_fame": 0, "duty_factor": 1.0, "loan_bonus": 0,
	}
	for r in title_ranks():
		if fame >= int(r.get("min_fame", 0)):
			best = r
	return best


func next_title() -> Dictionary:
	var cur_id := str(title_rank().get("id", ""))
	var seen := false
	for r in title_ranks():
		if seen:
			return r
		if str(r.get("id", "")) == cur_id:
			seen = true
	return {}


func title_duty_factor() -> float:
	return float(title_rank().get("duty_factor", 1.0))


func title_loan_bonus() -> int:
	return int(title_rank().get("loan_bonus", 0))


func title_name() -> String:
	return str(title_rank().get("name", "籍外散商"))


## 名声可负（剧情罚没）。返回 {gained, fame, promoted, title, prev}
func add_fame(amount: int) -> Dictionary:
	var prev := title_rank()
	fame = maxi(0, fame + amount)
	var now := title_rank()
	return {
		"gained": amount,
		"fame": fame,
		"promoted": str(prev.get("id", "")) != str(now.get("id", "")),
		"title": now,
		"prev": prev,
	}


# ── 市舶司 ────────────────────────────────────────────

## 舱内违禁货（宋钱、铁器等）总量
func contraband_units() -> int:
	var n := 0
	for gid in Fleet.cargo.keys():
		if GameManager.get_good_by_id(gid).get("contraband", false):
			n += Fleet.cargo[gid].get("qty", 0)
	return n


## 按当前舱货估算抽解税额（办正规货引的花费）。
## 税率走 Economy.duty_rate：与买价抽解同吃战况、杂事、职衔——降元港「市舶司换了旗，抽解加倍」
## 对货引也作数。计税基数仍是 base_value 定额，不随本港行情。port_id 缺省取 last_port（出港查验同港）。
func customs_duty(port_id: String = "") -> int:
	var rate := Economy.duty_rate(port_id if port_id != "" else last_port)
	var total := 0.0
	for gid in Fleet.cargo.keys():
		var g := GameManager.get_good_by_id(gid)
		if g.get("contraband", false):
			continue  # 违禁货无法报关，不计入
		var qty: int = Fleet.cargo[gid].get("qty", 0)
		total += float(g.get("base_value", 0)) * qty * rate
	return maxi(20, int(round(total)))


## 无引塞钱基数（Hana Wave 2 终审 EA6-1 B + EA6-4 定稿：与抽解挂钩 + 违禁按件重罚）
const BRIBE_DUTY_K := 1.0


func bribe_cost() -> int:
	return maxi(50, int(round(customs_duty() * BRIBE_DUTY_K))) + contraband_units() * 40


## 办理正规货引。返回 {ok, msg}
func apply_for_permit() -> Dictionary:
	var duty := customs_duty()
	if not spend_money(duty):
		return {"ok": false, "msg": "【市舶司】抽解需 %d 钱，你囊中不足，小吏把货单推了回来。" % duty}
	has_customs_permit = true
	permit_base = duty_base()  # 记下这张货引报过的舱货：出港前又装了货，照它补抽解（permit_topup，lane w54-econ）
	pu_attention = maxi(0, pu_attention - 5)  # 走正门会稍微降低蒲氏的疑心
	var msg := "【市舶司验引】按舱货抽解 %d 钱，货引到手。" % duty
	if contraband_units() > 0:
		msg += "\n只是舱底那批违禁货并未报入明账——验引护得了正货，护不了它。"
	return {"ok": true, "msg": msg}


## 出港查验。返回 {passed, msg, confiscated}
func customs_inspection() -> Dictionary:
	var result := {"passed": true, "msg": "", "confiscated": false}
	var contraband := contraband_units()

	# 降元港口缉私加严（Economy.WAR_INSPECTION）
	var war_mul: float = Economy.inspection_factor(last_port)

	if has_customs_permit:
		if contraband > 0:
			# 有引也压不住违禁货，只是查出的概率低一些
			var risk := (0.25 + float(pu_attention) / 400.0) * war_mul
			if randf() < risk:
				result["passed"] = false
				result["confiscated"] = true
				# 罚金以现有资金为比例，不把玩家一次罚到无法翻身
				var fine: int = mini(300, maxi(50, int(money * 0.4)))
				fine = mini(fine, money)
				result["msg"] = "【查扣】货引虽全，抽查却翻到了舱底。%d 件违禁之物当场起获，罚钱 %d，货引作废。" % [contraband, fine]
				_confiscate_contraband()
				add_money(-fine)
				pu_attention += 30
				has_customs_permit = false
				return result
			result["msg"] = "【市舶司验引】货引齐备，小吏草草点过舱面便放行。舱底那批东西没人去翻。"
			pu_attention += 8
			return result
		result["msg"] = "【市舶司验引】出示了泉州货引，缴过抽解，安全放行。"
		return result

	# 无引
	if float(pu_attention) * war_mul > 50.0:
		var fine: int = mini(500, maxi(50, int(money * 0.4)))
		fine = mini(fine, money)
		result["passed"] = false
		result["confiscated"] = true
		result["msg"] = "【严重警告】蒲氏暗桩早已盯上你。市舶司当场查扣所有无证货物，罚钱 %d。" % fine
		Fleet.clear_cargo()
		add_money(-fine)
		return result

	var bribe := bribe_cost()
	if money >= bribe:
		result["passed"] = true
		result["msg"] = "【惊险过关】没有货引，蒲氏眼下还未留意到你。塞了 %d 钱给小吏，强行出港。" % bribe
		add_money(-bribe)
		pu_attention += 20 + contraband * 2
	else:
		result["passed"] = false
		result["msg"] = "【遣返】没有货引，连塞给小吏的 %d 钱都拿不出。小吏毫不客气地把你轰回港内。" % bribe
	return result


## 元军哨船等港外查验也要没收违禁货，公开给 SeaChart 用
func confiscate_contraband() -> void:
	_confiscate_contraband()


func _confiscate_contraband() -> void:
	for gid in Fleet.cargo.keys().duplicate():
		if GameManager.get_good_by_id(gid).get("contraband", false):
			Fleet.remove_cargo(gid, Fleet.cargo_qty(gid))


## 出港后消耗货引（一引一航次）
func consume_permit() -> void:
	has_customs_permit = false


# ── 行情传闻 ──────────────────────────────────────────

## 传闻超过这么多日就作废。一趟近海来回大约这个量级。
const RUMOR_STALE_DAYS := 45

## {port_id: {good_id: {rate, day}}}
var rumors: Dictionary = {}


func note_rumor(port_id: String, good_id: String, rate: float) -> void:
	if port_id == "" or good_id == "":
		return
	if not rumors.has(port_id) or typeof(rumors[port_id]) != TYPE_DICTIONARY:
		rumors[port_id] = {}
	rumors[port_id][good_id] = {
		"rate": clampf(rate, Economy.RATE_MIN, Economy.RATE_MAX),
		"day": Calendar.absolute_day(),
	}


func rumor_of(port_id: String, good_id: String) -> Dictionary:
	var book = rumors.get(port_id, {})
	if typeof(book) != TYPE_DICTIONARY:
		return {}
	var rec = book.get(good_id, {})
	if typeof(rec) != TYPE_DICTIONARY or rec.is_empty():
		return {}
	var age := Calendar.absolute_day() - int(rec.get("day", 0))
	if age > RUMOR_STALE_DAYS:
		return {}
	return rec


func rumor_label(port_id: String, good_id: String) -> String:
	var rec := rumor_of(port_id, good_id)
	if rec.is_empty():
		return ""
	var sell := Economy.price_at_rate(port_id, good_id, float(rec.get("rate", 1.0)), false)
	var age := Calendar.absolute_day() - int(rec.get("day", 0))
	if age <= 0:
		return "传闻约卖 %d" % sell
	return "传闻约卖 %d・%d 日前" % [sell, age]


# ── 牙行委办 ──────────────────────────────────────────

## 酬金 = 目的港逐件卖价（含砸盘推演）+ 基准价的一成二。交货本身不砸盘。
const CONTRACT_PREMIUM := 0.12
## 期限 = 从明日启航起逐日累加的针路静风日数 + 这几天余量。不把今天的风套到全程。
const CONTRACT_SLACK_DAYS := 3
const CONTRACT_QTY_BUDGET := 36.0
const CONTRACT_QTY_MIN := 4
const CONTRACT_QTY_MAX := 16
const CONTRACT_FINE_RATE := 0.15
const CONTRACT_FINE_MIN := 40
const CONTRACT_BASE_MIN := 15

## 空，或 {good_id, qty, remaining, dest, from, purse, unit_purse, due_day, deadline_days, voyage_days, offer_month}
var contract: Dictionary = {}
## 签发港 -> 被拒的年月序号（year * 12 + month）。只挡住签发当月再接，下个月的新单照开。
var contract_ban: Dictionary = {}


func _stable_hash(s: String) -> int:
	var h := 0
	for i in s.length():
		h = int((h * 33 + s.unicode_at(i)) % 1000003)
	return h


func _contract_seed(port_id: String) -> int:
	return _stable_hash(port_id) + Calendar.year * 12 + Calendar.month


## 当前章节能靠岸、且把这货当紧缺货收的港口。按 id 排序，月份种子才稳定。牙行上了门闸（围城 / 封港）的港不开成新单的交货地——新单注定闭门；先前接下的单到了那港走侧门交货（V0928-1 定 A+，lane w53-14）
func _contract_destinations(port_id: String, good_id: String) -> Array:
	var dests: Array = []
	for p in GameManager.unlocked_ports():
		var pid: String = p.get("id", "")
		if pid == port_id or int(p.get("depth", 0)) <= 0:
			continue
		if Economy.get_role(pid, good_id) != "consumer":
			continue
		if not Economy.is_traded(pid, good_id) or not Economy.is_market_open(pid):
			continue
		dests.append(pid)
	dests.sort()
	return dests


## 签发当月已毁约或逾期，则本月此港不再开单。
func contract_port_closed(port_id: String) -> bool:
	return int(contract_ban.get(port_id, -1)) == Calendar.year * 12 + Calendar.month


## 本月此港的委办。同一月内货物与目的地不变；酬金按当下行情现算，接下才冻结。
func contract_offer(port_id: String) -> Dictionary:
	if not contract.is_empty():
		return {}
	if contract_port_closed(port_id):
		return {}
	var goods_ids: Array = []
	for gid in Economy.goods_at(port_id):
		var g := GameManager.get_good_by_id(str(gid))
		if g.is_empty() or not g.get("tradable", false) or g.get("contraband", false):
			continue
		if float(g.get("base_value", 0)) < CONTRACT_BASE_MIN or float(g.get("bulk", 0)) <= 0.0:
			continue
		if Economy.get_role(port_id, str(gid)) == "consumer":
			continue
		if _contract_destinations(port_id, str(gid)).is_empty():
			continue
		goods_ids.append(str(gid))
	goods_ids.sort()
	if goods_ids.is_empty():
		return {}

	var seed := _contract_seed(port_id)
	var gid: String = goods_ids[seed % goods_ids.size()]
	var dests: Array = _contract_destinations(port_id, gid)
	if dests.is_empty():
		return {}
	var known: Array = []
	for pid in dests:
		if Voyage.is_known_route(port_id, pid):
			known.append(pid)
	var pool: Array = known if not known.is_empty() else dests
	var dest: String = pool[int(seed / 7.0) % pool.size()]

	var g := GameManager.get_good_by_id(gid)
	var bulk := float(g.get("bulk", 1.0))
	var qty := clampi(int(CONTRACT_QTY_BUDGET / bulk), CONTRACT_QTY_MIN, CONTRACT_QTY_MAX)
	var trip: Dictionary = Voyage.plan(port_id, dest, Voyage.CourseOrder.RUMB)
	var days: int = int(trip.get("days", 999))
	if days >= 900 or days <= 0:
		return {}
	var sale := Economy.estimate_sell_revenue(dest, gid, qty)
	var premium := int(round(float(qty) * float(g.get("base_value", 0)) * CONTRACT_PREMIUM))
	var purse := sale + premium
	if purse <= 0:
		return {}
	var deadline := days + CONTRACT_SLACK_DAYS
	return {
		"good_id": gid,
		"qty": qty,
		"dest": dest,
		"from": port_id,
		"purse": purse,
		"premium": premium,
		"voyage_days": days,
		"deadline_days": deadline,
		"due_day": Calendar.absolute_day() + deadline,
	}


func accept_contract(offer: Dictionary) -> bool:
	if offer.is_empty() or not contract.is_empty():
		return false
	# 以按下时的现单为准。按钮上的旧酬金、旧期限不能买到一笔新的延期。
	var port := str(offer.get("from", ""))
	var live := contract_offer(port)
	if live.is_empty():
		return false
	if str(live.get("good_id", "")) != str(offer.get("good_id", "")):
		return false
	if str(live.get("dest", "")) != str(offer.get("dest", "")):
		return false
	var qty := int(live.get("qty", 0))
	var purse := int(live.get("purse", 0))
	var dest := str(live.get("dest", ""))
	var gid := str(live.get("good_id", ""))
	if qty <= 0 or purse <= 0 or dest == "" or gid == "":
		return false
	var deadline := int(live.get("deadline_days", 0))
	contract = {
		"good_id": gid,
		"qty": qty,
		"remaining": qty,
		"dest": dest,
		"from": port,
		"purse": purse,
		"unit_purse": float(purse) / float(qty),
		"paid": 0,
		"due_day": Calendar.absolute_day() + deadline,
		"deadline_days": deadline,
		"voyage_days": int(live.get("voyage_days", 0)),
		"offer_month": Calendar.year * 12 + Calendar.month,
	}
	return true


func contract_status() -> Dictionary:
	if contract.is_empty():
		return {}
	var rem := int(contract.get("remaining", 0))
	return {
		"good_id": str(contract.get("good_id", "")),
		"remaining": rem,
		"qty": int(contract.get("qty", rem)),
		"dest": str(contract.get("dest", "")),
		"from": str(contract.get("from", "")),
		"days_left": int(contract.get("due_day", 0)) - Calendar.absolute_day(),
		"pay_left": maxi(0, int(contract.get("purse", 0)) - int(contract.get("paid", 0))),
	}


## 在身委办要的货，舱里留着交货、牙行卖钮不卖的件数：全队舱里件数与委办还欠件数取小；别的货、没有委办都是 0。
## 原先委办货与别的货同卖，交货地的牙行按「全卖」连委办货一起卖掉，交货钮随即发灰、到期误期挨罚（lane w53-3：委办货不上秤，要卖先毁约）。
func contract_kept(good_id: String) -> int:
	if contract.is_empty() or str(contract.get("good_id", "")) != good_id:
		return 0
	return clampi(int(contract.get("remaining", 0)), 0, Fleet.cargo_qty(good_id))


## 在目的港交货。不走牙行砸盘——这是委办相对直接卖掉的好处。允许分批。
func deliver_contract(port_id: String) -> Dictionary:
	if contract.is_empty():
		return {"ok": false, "msg": "没有在身的委办。"}
	if str(contract.get("dest", "")) != port_id:
		return {"ok": false, "msg": "交货地不是这里。"}
	if Calendar.absolute_day() > int(contract.get("due_day", 0)):
		return {"ok": false, "msg": _fail_contract("逾期")}
	if int(contract.get("remaining", 0)) <= 0:
		contract = {}
		return {"ok": false, "msg": "这笔委办已经结了。"}
	var gid := str(contract.get("good_id", ""))
	var have := Fleet.cargo_qty(gid)
	if have <= 0:
		return {"ok": false, "msg": "舱里没有%s。" % GameManager.get_good_name(gid)}
	var n := mini(have, int(contract.get("remaining", 0)))
	var already := int(contract.get("paid", 0))
	var pay := int(round(float(contract.get("unit_purse", 0.0)) * float(n)))
	if int(contract.get("remaining", 0)) - n <= 0:
		pay = maxi(0, int(contract.get("purse", 0)) - already)
	if not Fleet.remove_cargo(gid, n):
		return {"ok": false, "msg": "货卸不下来。"}
	add_money(pay)
	contract["paid"] = already + pay
	contract["remaining"] = int(contract["remaining"]) - n
	if int(contract["remaining"]) <= 0:
		var fame_res := add_fame(1)  # 经 add_fame：跨档改题判在一处（待拍板 29；原先直接 fame += 1，名声 9 交清升了在册舶牙札记不吭声，lane w54-rep）
		contract = {}
		return {
			"ok": true, "done": true, "pay": pay, "qty": n,
			"msg": "委办交清，牙行付了 %d 钱。名声加 1。%s" % [pay, retitle_note(fame_res)],
		}
	return {
		"ok": true, "done": false, "pay": pay, "qty": n,
		"remaining": int(contract["remaining"]),
		"msg": "先交了 %d 件，得 %d 钱。还欠 %d 件。" % [n, pay, int(contract["remaining"])],
	}


func abandon_contract() -> String:
	if contract.is_empty():
		return ""
	return _fail_contract("毁约")


## 此刻毁约（或逾期作废）牙行要扣的钱：酬金一成五、至少 CONTRACT_FINE_MIN，以现银为限。
## _fail_contract 照此扣，牙行「毁约」钮照此写——钮上写的就是按下去扣的（lane w53-3：原先钮上不写数）。
func contract_fine() -> int:
	if contract.is_empty():
		return 0
	var purse := maxi(0, int(contract.get("purse", 0)) - int(contract.get("paid", 0)))  # 只按未交那截的酬金算（待拍板 17）
	return mini(maxi(CONTRACT_FINE_MIN, int(round(float(purse) * CONTRACT_FINE_RATE))), money)


## 日期越过 due_day 的那个早晨作废。due_day 当天仍可交货。
func tick_contract() -> String:
	if contract.is_empty():
		return ""
	if Calendar.absolute_day() <= int(contract.get("due_day", 0)):
		return ""
	return _fail_contract("逾期")


func _fail_contract(reason: String) -> String:
	if contract.is_empty():
		return ""
	var fine := contract_fine()
	if fine > 0:
		spend_money(fine)
	# 名声已到 0 封底时扣不下去，罚条就不写「名声减 1」（lane w53-10 七轮）
	var fame_cut := "，名声减 1" if fame > 0 else ""
	var fame_res := add_fame(-1)  # 经 add_fame 封底 0、跨档改题判在一处（待拍板 29；原先直接写 fame，名声 10 毁约降回籍外散商罚条不吭声，lane w54-rep）
	var good_name := GameManager.get_good_name(str(contract.get("good_id", "")))
	var dest_name := GameManager.get_port_name(str(contract.get("dest", "")))
	var issued := str(contract.get("from", ""))
	var offer_month := int(contract.get("offer_month", Calendar.year * 12 + Calendar.month))
	contract = {}
	if issued != "":
		contract_ban[issued] = offer_month
	if reason == "毁约":
		return "【毁约】%s的委办作废。%s%s。%s" % [good_name, ("牙行扣 %d 钱" % fine) if fine > 0 else "钱匣是空的，牙行没扣着钱", fame_cut, retitle_note(fame_res)]  # 钱匣空了不写「扣 0 钱」（待拍板 62）
	return "【逾期】%s没能送到%s。%s%s。%s" % [good_name, dest_name, ("牙行扣 %d 钱" % fine) if fine > 0 else "钱匣是空的，牙行没扣着钱", fame_cut, retitle_note(fame_res)]


# ── 行情传闻：别港的（牙行柜上用，lane w53-3）────────────────

## 本港牙行柜上 good_id 那张卡行上写的传闻：别港的，「传闻博多唐房约卖 N・d 日前」。多港都有取约卖最高的一港
## （同价取较新的）；过了 RUMOR_STALE_DAYS 的不算（rumor_of 已滤）；本港自己的不在此列；那港牙行眼下上了门闸（围城 / 封港）的也不取——卖不掉（同 Main._collect_spreads，lane w54-port）。
## 原先卡上只写本港自己的传闻（rumor_label），可人到了本港、实价就在卡上，海上「记下这条行情」等于用不上；
## 写在别港同一货的卡上，买进之前就看得到哪里卖得起价。字样与本港那条（rumor_label）同一写法，只在「传闻」后多个港名。
func rumor_elsewhere(here_port: String, good_id: String) -> String:
	var best_port := ""
	var best_sell := 0
	var best_day := 0
	for raw_pid in rumors.keys():
		var pid := str(raw_pid)
		if pid == here_port or not Economy.is_market_open(pid):
			continue
		var rec := rumor_of(pid, good_id)
		if rec.is_empty():
			continue
		var sell := Economy.price_at_rate(pid, good_id, float(rec.get("rate", 1.0)), false)
		var day := int(rec.get("day", 0))
		if best_port == "" or sell > best_sell or (sell == best_sell and day > best_day):
			best_port = pid
			best_sell = sell
			best_day = day
	if best_port == "":
		return ""
	var where := GameManager.get_port_name(best_port)
	var age := Calendar.absolute_day() - best_day
	if age <= 0:
		return "传闻%s约卖 %d" % [where, best_sell]
	return "传闻%s约卖 %d・%d 日前" % [where, best_sell, age]


## 那一行的悬停：原提示、别港传闻、本港自己那条传闻（与卡上实价对照），有几条写几条；两种传闻都没有给 ""。
func rumor_tip(here_port: String, good_id: String, hint: String) -> String:
	var away := rumor_elsewhere(here_port, good_id)
	var own := rumor_label(here_port, good_id)
	if away == "" and own == "":
		return ""
	var lines := PackedStringArray()
	for line in [hint, away, ("本港" + own) if own != "" else ""]:
		if str(line) != "":
			lines.append(str(line))
	return "\n".join(lines)


# ── 人物志「已识」 ────────────────────────────────────

## 见过的人物 id（characters.json）：见面页见过、酒馆里看过画像的候选、守城页当面见过的林华。
## 入存档（save_schema v3）；v2 及更早的档没有这一键，由 SaveLoad._migrate_v2_to_v3 按雇用记录与守城旗回填。
## 人物志「已识」判定见 CharacterArt.is_known（此表之外仍按进度、雇用记录与传闻推）。
var met_ids: Array = []

## 港口节拍演出账（拍板 E-10 / G1014，PortBeats）：已记名的拍 / 开场分解幕 entry 序列。
## 新档从 PortBeats.DEFAULT_SEED 起账（序章沿途已演的戏）：开关打开且本账一笔未记、
## loaded_with_beats=false 时，首次 Main._on_enter_port 把它按下（开关关着 = 本账不动、老档老行为）。
var beats_seen: Array = []
## 这份档拍账 seed 已过（入存档）：seed 只下一回；读带拍账的档天然不再 seed（账非空），
## 读老档（没有本键）开关打开头一回到港下一回、此后这份档就一直跳过
var loaded_with_beats := false


func note_met(id: String) -> void:
	if id != "" and not (id in met_ids):
		met_ids.append(id)


func has_met(id: String) -> bool:
	return id in met_ids


## 港口节拍记名（PortBeats.arrive 的 mark）：拍 entry / 分解开场幕，各记一笔、不重复。
func beat_mark(mark: String) -> void:
	if mark != "" and not (mark in beats_seen):
		beats_seen.append(mark)


## seed 判定帮手：这份档 / 这一局拍账上记没记过一针（读档时账非空即不再 seed）
func beats_touched() -> bool:
	return not beats_seen.is_empty()


## 港口节拍判定用的旗标名表（PortBeats 不回头读 GameState）
func beat_flag_names() -> Array:
	return flags.keys()


# ── 牙人赊销（lane sim4）─────────────────────────────

## 赊销簿。每笔 {id, port, good, qty, unit_price, due_ym}；due_ym = year * 12 + month。
## 与蕃商赊贷 debt 是两本账：不借现钱、不生息；与委办 contract 也是两本账：不押船、不罚款。
var broker_credit: Array = []


## 赊销到期的年月序号。默认两月，由 Economy.CREDIT_TERM_MONTHS 定。
func broker_credit_due_ym(months: int = -1) -> int:
	var term := Economy.CREDIT_TERM_MONTHS if months < 0 else months
	return Calendar.year * 12 + Calendar.month + maxi(1, term)


## 本港赊销的倒账概率：海商信用越高越低，战况越坏越高。按笔用 id 定骰，读档前后同一结果。
func broker_credit_default_chance(port_id: String) -> float:
	var base := maxf(Economy.CREDIT_DEFAULT_FLOOR,
		Economy.CREDIT_BASE_DEFAULT - float(merchant_credit) * Economy.CREDIT_DEFAULT_RELIEF)
	var war_mul := float(Economy.CREDIT_WAR_DEFAULT.get(Economy.war_status(port_id), 1.0))
	return clampf(base * war_mul, 0.0, 0.95)


## 把船上 qty 件货赊给本港牙行。成功返回 {ok, msg, entry}；不改 debt / contract。
func sell_on_credit(port_id: String, good_id: String, qty: int) -> Dictionary:
	if qty <= 0:
		return {"ok": false, "msg": "【赊销】件数不对。"}
	if port_id == "" or not Economy.is_traded(port_id, good_id):
		return {"ok": false, "msg": "【赊销】这件货本港牙行不收。"}
	if not Economy.is_market_open(port_id):
		return {"ok": false, "msg": "【赊销】牙行闭门，赊不出。"}
	if Fleet.cargo_qty(good_id) < qty:
		return {"ok": false, "msg": "【赊销】舱里没有这些货。"}
	var unit := Economy.credit_sale_price(port_id, good_id, qty)
	if unit <= 0:
		return {"ok": false, "msg": "【赊销】牙人开不出价。"}
	if not Fleet.remove_cargo(good_id, qty):
		return {"ok": false, "msg": "【赊销】舱里没有这些货。"}
	var day := Calendar.absolute_day()
	var entry := {
		"id": "bc_%d_%d" % [day, _stable_hash("%s|%s|%d|%d|%d" % [port_id, good_id, day, qty, unit])],
		"port": port_id,
		"good": good_id,
		"qty": qty,
		"unit_price": unit,
		"due_ym": broker_credit_due_ym(),
	}
	broker_credit.append(entry)
	Economy.apply_sell_impact(port_id, good_id, qty)
	var msg := "【赊销】%s ×%d 交与%s牙行，言明每件 %d 钱，%s个月后结。" % [
		GameManager.get_good_name(good_id), qty, GameManager.get_port_name(port_id), unit,
		GameManager.cn_num(Economy.CREDIT_TERM_MONTHS, true),
	]
	return {"ok": true, "msg": msg, "entry": entry}


## 到期赊账逐笔结清：按 id 定骰，倒账则货钱两空，否则按锁价付款。返回本月通告。
func settle_broker_credit() -> Array:
	var lines: Array = []
	var now_ym := Calendar.year * 12 + Calendar.month
	var keep: Array = []
	for raw in broker_credit:
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var rec: Dictionary = raw
		if int(rec.get("due_ym", 0)) > now_ym:
			keep.append(rec)
			continue
		var pid := str(rec.get("port", ""))
		var gid := str(rec.get("good", ""))
		var qty := int(rec.get("qty", 0))
		var amount := qty * int(rec.get("unit_price", 0))
		if amount <= 0:
			continue
		var roll := float(_stable_hash(str(rec.get("id", "")))) / 1000003.0
		if roll < broker_credit_default_chance(pid):
			lines.append("【倒账】%s牙行关了门，%s %d 件赊账没了着落。" % [
				GameManager.get_port_name(pid), GameManager.get_good_name(gid), qty,
			])
		else:
			add_money(amount)
			lines.append("【赊账】%s牙行还了%s %d 件赊账，得 %d 钱。" % [
				GameManager.get_port_name(pid), GameManager.get_good_name(gid), qty, amount,
			])
	broker_credit = keep
	return lines


## 未到期的赊销本金合计（账面数，不含倒账风险）。
func broker_credit_outstanding() -> int:
	var total := 0
	for raw in broker_credit:
		if typeof(raw) == TYPE_DICTIONARY:
			total += int(raw.get("qty", 0)) * int(raw.get("unit_price", 0))
	return total


## 读档归一：坏条目丢掉，id 去重，字段只留定形六格。
func _broker_credit_normalize(raw) -> Array:
	var out: Array = []
	if typeof(raw) != TYPE_ARRAY:
		return out
	var seen := {}
	for item in raw:
		if typeof(item) != TYPE_DICTIONARY:
			continue
		var rec: Dictionary = item
		var id := str(rec.get("id", "")).strip_edges()
		var port_id := str(rec.get("port", "")).strip_edges()
		var good_id := str(rec.get("good", "")).strip_edges()
		var qty := int(rec.get("qty", 0))
		var unit := int(rec.get("unit_price", 0))
		var due := int(rec.get("due_ym", 0))
		if id == "" or port_id == "" or good_id == "" or qty <= 0 or unit <= 0 or due <= 0:
			continue
		if seen.has(id):
			continue
		seen[id] = true
		out.append({
			"id": id, "port": port_id, "good": good_id,
			"qty": qty, "unit_price": unit, "due_ym": due,
		})
	return out


# ── 存档 ──────────────────────────────────────────────

func to_dict() -> Dictionary:
	var out := {
		"money": money,
		"debt": debt,
		"fame": fame,
		"martial": martial,
		"chapter": chapter,
		"pu_attention": pu_attention,
		"has_customs_permit": has_customs_permit,
		"permit_base": permit_base,
		"last_port": last_port,
		"flags": flags,
		"network": network,
		"merchant_credit": merchant_credit,
		"broker_credit": broker_credit,
		"sea_tendency": sea_tendency,
		"scholar_tendency": scholar_tendency,
		"ledger_notes": ledger_notes,
		"ending_id": ending_id,
		"discoveries_found": discoveries_found,
		"discoveries_reported": discoveries_reported,
		"treasures_owned": treasures_owned,
		"treasures_appraised": treasures_appraised,
		"treasures_donated": treasures_donated,
		"treasure_leads": treasure_leads,
		"visited_ports": visited_ports,
		"peak_money": peak_money,
		"draft_salt": draft_salt,
		"shore_salt": shore_salt,
		"broker_salt": broker_salt,
		"berth_index": berth_index,
		"contract": contract,
		"contract_ban": contract_ban,
		"rumors": rumors,
		# 本地 main 的终局线字段（合并时 to_dict 冲突让位云端，此处补回）
		"player_name": player_name,
		"hometown_tendency": hometown_tendency,
		"identity": identity,
		"news_seen": news_seen,
		"era_trips": era_trips,
		"era_routes": era_routes,
		"era_profit": era_profit,
		"crew_history": crew_history,
		"met_ids": met_ids,
		"port_bans": port_bans,
		"siege": siege,
		"ended": ended,
		"ended_at": ended_at,
		"ended_text": ended_text,
		"ended_head": ended_head,
		"beats_seen": beats_seen,
		"loaded_with_beats": loaded_with_beats,
		"districts": districts,
	}
	if town_ap_day >= 0 or town_ap_left != TOWN_AP_MAX or not town_daily_done.is_empty() or town_landmark != "":
		out["town_ap_day"] = town_ap_day
		out["town_ap_left"] = town_ap_left
		out["town_daily_done"] = town_daily_done.duplicate()
		out["town_landmark"] = town_landmark
	return out


func from_dict(d: Dictionary) -> void:
	money = d.get("money", 1000)
	debt = d.get("debt", 0)
	fame = d.get("fame", 0)
	martial = int(d.get("martial", 50))
	chapter = d.get("chapter", 1)
	pu_attention = d.get("pu_attention", 0)
	has_customs_permit = d.get("has_customs_permit", false)
	permit_base = _permit_base_of(d.get("permit_base", -1))
	last_port = d.get("last_port", "quanzhou")
	flags = d.get("flags", {})
	network = int(d.get("network", 0))
	merchant_credit = int(d.get("merchant_credit", 0))
	broker_credit = _broker_credit_normalize(d.get("broker_credit", []))
	sea_tendency = int(d.get("sea_tendency", 0))
	scholar_tendency = int(d.get("scholar_tendency", 0))
	# 旧档里剧情记下的是令牌，读回时照 LEDGER_NOTE_TEXT 换成字（add_ledger_note 同一道，顺带去重）
	ledger_notes = []
	var saved_notes = d.get("ledger_notes", [])
	if typeof(saved_notes) == TYPE_ARRAY:
		for note in saved_notes:
			add_ledger_note(str(note))
	ending_id = str(d.get("ending_id", ""))
	discoveries_found = d.get("discoveries_found", [])
	discoveries_reported = d.get("discoveries_reported", [])
	treasures_owned = d.get("treasures_owned", [])
	treasures_appraised = d.get("treasures_appraised", [])
	treasures_donated = d.get("treasures_donated", [])
	treasure_leads = d.get("treasure_leads", [])
	if typeof(treasure_leads) != TYPE_ARRAY:
		treasure_leads = []
	visited_ports = d.get("visited_ports", [])
	peak_money = d.get("peak_money", money)
	draft_salt = int(d.get("draft_salt", 0))
	shore_salt = int(d.get("shore_salt", 0))
	broker_salt = int(d.get("broker_salt", 0))
	berth_index = int(d.get("berth_index", 0))
	rumors = d.get("rumors", {})
	if typeof(rumors) != TYPE_DICTIONARY:
		rumors = {}
	contract_ban = d.get("contract_ban", {})
	if typeof(contract_ban) != TYPE_DICTIONARY:
		contract_ban = {}
	var saved = d.get("contract", {})
	if typeof(saved) == TYPE_DICTIONARY and str(saved.get("good_id", "")) != "" and int(saved.get("remaining", 0)) > 0:
		contract = saved
		if float(contract.get("unit_purse", 0.0)) <= 0.0 and int(contract.get("qty", 0)) > 0:
			contract["unit_purse"] = float(contract.get("purse", 0)) / float(contract["qty"])
	else:
		contract = {}
	# 本地 main 的终局线字段（合并时 from_dict 冲突让位云端，此处补回）
	player_name = str(d.get("player_name", "陈子龙"))
	hometown_tendency = int(d.get("hometown_tendency", 0))
	identity = str(d.get("identity", "undecided"))
	news_seen = d.get("news_seen", [])
	era_trips = int(d.get("era_trips", 0))
	era_routes = d.get("era_routes", {})
	era_profit = int(d.get("era_profit", 0))
	crew_history = d.get("crew_history", [])
	met_ids = d.get("met_ids", [])
	port_bans = d.get("port_bans", {})
	siege = d.get("siege", {})
	ended = str(d.get("ended", ""))
	ended_at = str(d.get("ended_at", ""))
	ended_text = str(d.get("ended_text", ""))
	ended_head = str(d.get("ended_head", ""))
	beats_seen = d.get("beats_seen", [])
	loaded_with_beats = bool(d.get("loaded_with_beats", false))
	districts = _districts_normalize(d.get("districts", {}))
	var raw_ap_day = d.get("town_ap_day", -1)
	town_ap_day = int(raw_ap_day) if (typeof(raw_ap_day) == TYPE_INT or typeof(raw_ap_day) == TYPE_FLOAT) else -1
	var raw_ap_left = d.get("town_ap_left", TOWN_AP_MAX)
	town_ap_left = clampi(int(raw_ap_left) if (typeof(raw_ap_left) == TYPE_INT or typeof(raw_ap_left) == TYPE_FLOAT) else TOWN_AP_MAX, 0, TOWN_AP_MAX)
	town_daily_done = _town_daily_done_normalize(d.get("town_daily_done", {}))
	var raw_lm = d.get("town_landmark", "")
	town_landmark = str(raw_lm) if typeof(raw_lm) == TYPE_STRING else ""


## 晋升跳年最远跳到这一年（德祐元年）为止。1275 年冬起是时间脊柱的终局段：士人线 1276 兴化守城、海商与乡土线
## 1277 涵江海口、1279 崖山，都要人在场——整段跳过等于把结局跳过（1274 年三月在福州开第四章，原样跳四年落到
## 景炎三年三月，回港当场判「未归」，守城一阵没打）。已在这一年或之后开章，不再跳年。
const SKIP_YEAR_CAP := 1275


## 本次晋升实跳几年：chapters.json 的 advance_years，落点不越过 SKIP_YEAR_CAP 那一年
func advance_skip_years(n: int) -> int:
	return clampi(n, 0, maxi(0, SKIP_YEAR_CAP - Calendar.year))


## 航海札记「札记」一行里的一条边记：寺观拓本只记题名（拓「落漈」）。拓文整段（带句号，见 ResidencePage.temple_rub_note）
## 留在住处边记里翻——整段串进顿号列，读着是「…往流求的航期可缩短数日。、拓「屿寨石垣」…」，十几处拓本还把札记撑成十几行。
func epilogue_note(note: String) -> String:
	var close := note.find("」")
	if note.begins_with("拓") and note.find("「") == 1 and close > 0:
		return note.substr(0, close + 1)
	return note


# ── 货引补抽解（lane w54-econ）────────────────────────
# 放在文件尾：docs/待策划拍板清单 按行号引着本文件前面几处（验引那段在内），往前插行就漂。

## 请领货引那一刻舱里报过的计税基数（duty_base）。-1 = 没记：旧档里带进来的货引，照旧放行、不补。
## 原先货引只是一面布尔，抽解按请领那一刻的舱货算：空舱请领只付地板 20 钱，再去牙行装满一舱，出港照样凭引放行——
## 「按舱货抽解」形同虚设（福船（中）满舱青白瓷该抽近六千，只付了二十）。入存档；缺这一键当 -1，旧档照读，不升 SAVE_SCHEMA。
var permit_base: int = -1


## 舱货的计税基数：customs_duty 那一圈求和去掉税率（base_value × 件数，违禁货不计）
func duty_base() -> int:
	var hold: Dictionary = Fleet.cargo
	var total := 0.0
	for gid in hold.keys():
		var g := GameManager.get_good_by_id(gid)
		if g.get("contraband", false):
			continue
		total += float(g.get("base_value", 0)) * int(hold[gid].get("qty", 0))
	return int(round(total))


## 按这一港现时的税率、这一计税基数该收的抽解（地板 20，与 customs_duty 同）
func _duty_on(base: int, port_id: String) -> int:
	return maxi(20, int(round(float(base) * Economy.duty_rate(port_id))))


## 货引在手、请领之后舱里又添了货：出港要补「现舱货的抽解 − 请领时舱货的抽解」，两头按现时同一税率算（货少了不退）。
## 没有货引、旧档的货引（permit_base = -1）为 0。port_id 缺省取 last_port（同 customs_duty，出港查验同港）。
func permit_topup(port_id: String = "") -> int:
	if not has_customs_permit or permit_base < 0:
		return 0
	var pid := port_id if port_id != "" else last_port
	return maxi(0, _duty_on(duty_base(), pid) - _duty_on(permit_base, pid))


## 出港验放（Main._on_set_sail 调）：要补抽解的先补，补得起记下新舱货、再照 customs_inspection 验放，补了多少写在那句札记的标签后头
## （记事栏 plain_log 只去第一枚【】标签，另起一行会把第二行的标签露出来）；补不起不放行、货引留着（与请领时「囊中不足，
## 小吏把货单推了回来」同一口径）——卖掉些货或凑足了钱再走。不用补的直接走 customs_inspection，札记逐字照旧。
func depart_inspection() -> Dictionary:
	var owed := permit_topup()
	if owed <= 0:
		return customs_inspection()
	if not spend_money(owed):
		return {
			"passed": false, "confiscated": false,
			"msg": "【市舶司】货引是按请领时的舱货开的，后装上船的货要补抽解 %d 钱，你囊中不足，小吏把货单推了回来。" % owed,
		}
	permit_base = duty_base()
	var res := customs_inspection()
	var msg := str(res.get("msg", ""))
	var note := "请领货引之后舱里又添了货，补抽解 %d 钱。" % owed
	var close := msg.find("】")
	res["msg"] = msg.insert(close + 1, note) if msg.begins_with("【") and close > 0 else note + msg
	return res


## 读档：permit_base 只认数字，缺了或坏了当 -1（旧档的货引照旧放行，不补）
func _permit_base_of(raw) -> int:
	if typeof(raw) == TYPE_INT or typeof(raw) == TYPE_FLOAT:
		return int(raw)
	return -1


# ── 名声跨档改题（lane w54-rep）────────────────────────
# 放在文件尾：docs/待策划拍板清单 按行号引着本文件前面几处，往前插行就漂。

## add_fame 回执里职衔换了（升或降，promoted 两向都认）就给「案册改题「新职衔」。」，没换给 ""。
## 名声加减那一句札记照此跟一句——修埠、赴试、呈报、海战胜仗、战后收拾、剿寨、闯封锁、剧情幕原就这样写，
## 委办交清 / 毁约 / 逾期原先直接写 fame、绕过 add_fame，跨档时职衔一声不响就换了。
func retitle_note(fame_res: Dictionary) -> String:
	if not bool(fame_res.get("promoted", false)):
		return ""
	return "案册改题「%s」。" % str((fame_res.get("title", {}) as Dictionary).get("name", ""))


# ── 城中各处（存档形状在这里归一，不预载 Districts，免得和本单例绕圈）──

const _DISTRICT_BUCKETS := ["once", "year", "month", "cool", "invest", "hire", "licence", "favour"]

var districts: Dictionary = {
	"once": {}, "year": {}, "month": {}, "cool": {},
	"invest": {}, "hire": {}, "licence": {}, "favour": {},
}


func _districts_normalize(raw) -> Dictionary:
	var out := {}
	for k in _DISTRICT_BUCKETS:
		out[k] = {}
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	for k in _DISTRICT_BUCKETS:
		var src = raw.get(k, {})
		if typeof(src) != TYPE_DICTIONARY:
			continue
		var clean := {}
		for key in src:
			var name := str(key)
			if name == "":
				continue
			var v = src[key]
			if k == "hire" or k == "licence":
				if v == true:
					clean[name] = true
			elif typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT:
				clean[name] = int(v)
		out[k] = clean
	return out

const _CHRONICLE := preload("res://scripts/core/Chronicle.gd")


## 跨档纪事记入一次结局（真机默认写 user://nk1_chronicle.json；headless 与 -s 探针跳过以免污染玩家纪事，传 chronicle_path 可供单测验证）。
func record_chronicle_ending(ending_name: String, chronicle_path: String = "") -> bool:
	if ending_name.strip_edges() == "":
		return false
	if chronicle_path == "":
		if DisplayServer.get_name() == "headless":
			return false
		var ml := Engine.get_main_loop()
		if ml != null and ml.get_script() != null:
			return false
	var ch: Node = _CHRONICLE.new(chronicle_path if chronicle_path != "" else _CHRONICLE.DEFAULT_PATH)
	var ok: bool = bool(ch.call("record_ending", ending_name, {
		"player_name": player_name,
		"identity": identity,
		"ended_at": ended_at,
		"year": Calendar.year,
		"month": Calendar.month,
		"peak_money": peak_money,
		"fame": fame,
		"chapter": chapter,
	}))
	ch.free()
	return ok


# ── 城镇坊市「3 筹/日」与每日防重（M3，置尾不挪动前文行号）──
const TOWN_AP_MAX := 3
var town_ap_day: int = -1
var town_ap_left: int = TOWN_AP_MAX
var town_daily_done: Dictionary = {}
var town_landmark: String = ""


func _town_daily_done_normalize(raw) -> Dictionary:
	var out := {}
	if typeof(raw) != TYPE_DICTIONARY:
		return out
	for k in raw.keys():
		var key := str(k).strip_edges()
		if key != "" and bool(raw[k]) == true:
			out[key] = true
	return out


func town_sync_day() -> void:
	var today: int = Calendar.absolute_day()
	if town_ap_day >= 0 and town_ap_day != today:
		town_ap_day = today
		town_ap_left = TOWN_AP_MAX
		town_daily_done = {}


func town_on_day_passed() -> void:
	if town_ap_day >= 0 or town_ap_left != TOWN_AP_MAX or not town_daily_done.is_empty():
		town_ap_day = Calendar.absolute_day()
		town_ap_left = TOWN_AP_MAX
		town_daily_done = {}


func town_get_ap() -> int:
	town_sync_day()
	return town_ap_left


func town_can_spend_ap(cost: int = 1) -> bool:
	return town_get_ap() >= cost


func town_spend_ap(cost: int = 1) -> bool:
	town_sync_day()
	if town_ap_left < cost:
		return false
	town_ap_day = Calendar.absolute_day()
	town_ap_left = maxi(0, town_ap_left - cost)
	return true


func town_is_done(key: String) -> bool:
	town_sync_day()
	return bool(town_daily_done.get(key, false))


func town_mark_done(key: String) -> void:
	town_sync_day()
	town_ap_day = Calendar.absolute_day()
	if key != "":
		town_daily_done[key] = true
