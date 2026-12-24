extends Node
## 港口行情。大航海时代 II 式的供需模型：
##   价格 = 基准价 × 产地/消费地系数 × 行情指数 × 战况倍数
## 玩家大量买卖会冲击行情指数，随日期推移向 1.0 回归；战况倍数跟着港口战况走（见下「战时物价」）。

## 产地便宜、消费地昂贵——差价的唯一来源。
const ROLE_MOD := {"origin": 0.65, "normal": 1.0, "consumer": 1.75}

const RATE_MIN := 0.40
const RATE_MAX := 2.20
## 每日向 1.0 回归的比例。0.045 约合 15 日回复一半——跑一趟近海回来行情已缓过大半，
## 否则同一条商路走两次就废了。
const RECOVERY := 0.045
## 围城（besieged）期间米行情每日回归的目标：与月初围城冲击 1.0 + 0.8 同档，围多久米价就撑多久
const SIEGE_GRAIN_TARGET := 1.8

## 市舶司抽解（进口税），随货物与港口可调
var tariff_rate: float = 0.10
## 牙人佣金，卖出时扣
var broker_fee: float = 0.05

## 同港价差地板。通事的议价是双向的（压买价又抬卖价），杂事又同时缩小抽解与佣金，
## 而抽解与佣金正是唯一阻止「原地买入立刻卖出」的价差——10%+5% 的毛价差撑不起满级
## 通事 ±21% 的双向议价，满编时同港卖价会高过买价，站着不动就能无限印钱，且不出港
## 故 customs_inspection 永不触发。与城墙无上限（GameState.SIEGE_WALL_MAX）是同一类错误。
## 这条不靠调参维持、靠结构维持：任何修饰组合下同港买价恒 ≥ 卖价 × 此值。
const PRICE_SPREAD_MIN := 1.08

## {port_id: {good_id: rate}}
var rates: Dictionary = {}
## {port_id: level} 市舶修埠等级，0 表示未投
var investments: Dictionary = {}

## ── 战况 ──────────────────────────────────────────────
## 港口战况是 Calendar 的纯函数：ports.json 每港 `war: {"YYYY-MM": status}`，取 ≤ 当月的最新一条。
## 不入存档；读档后按日期自然复原。状态只改参数（抽解、缉私、开市、可达），不开场景。
const WAR_STATUSES := ["loyal", "contested", "besieged", "fallen", "closed"]
const WAR_LABEL := {
	"loyal": "", "contested": "对峙", "besieged": "围城", "fallen": "已降元", "closed": "封港",
}
## 抽解倍率：降元港口抽解加倍；对峙期两边都要打点
const WAR_TARIFF := {"loyal": 1.0, "contested": 1.2, "besieged": 1.0, "fallen": 2.0, "closed": 1.0}
## 缉私倍率（GameState.customs_inspection 读）
const WAR_INSPECTION := {"loyal": 1.0, "contested": 1.3, "besieged": 1.0, "fallen": 2.0, "closed": 1.0}

var _initialized: bool = false


func _ready() -> void:
	# GameManager 是先注册的 autoload，此时 JSON 已加载
	initialize()


func initialize() -> void:
	if _initialized:
		return
	var ports: Array = GameManager.ports_data.get("ports", [])
	if ports.is_empty():
		return
	for p in ports:
		var pid: String = p.get("id", "")
		var market: Dictionary = p.get("market", {})
		var port_rates := {}
		for gid in market.keys():
			# 开局给每个港口一点随机扰动，避免所有存档行情一致
			port_rates[gid] = randf_range(0.85, 1.15)
		rates[pid] = port_rates
	_initialized = true


# ── 查询 ──────────────────────────────────────────────

func _port_def(port_id: String) -> Dictionary:
	for p in GameManager.ports_data.get("ports", []):
		if p.get("id") == port_id:
			return p
	return {}


func _good_def(good_id: String) -> Dictionary:
	for g in GameManager.goods_data.get("goods", []):
		if g.get("id") == good_id:
			return g
	return {}


## 该港是否交易此货
func is_traded(port_id: String, good_id: String) -> bool:
	var market: Dictionary = _port_def(port_id).get("market", {})
	return market.has(good_id)


## 该港交易的所有货物 id
func goods_at(port_id: String) -> Array:
	var market: Dictionary = _port_def(port_id).get("market", {})
	return market.keys()


func get_role(port_id: String, good_id: String) -> String:
	var market: Dictionary = _port_def(port_id).get("market", {})
	return market.get(good_id, "normal")


func get_rate(port_id: String, good_id: String) -> float:
	return rates.get(port_id, {}).get(good_id, 1.0)


## 杂事压低抽解与佣金；通事在异国港口另有议价之利；职衔再折一层抽解；
## 战况（本地 main）：降元港抽解加倍、站蒲家后泉州八折——走 _base_tariff(port_id)
func _effective_tariff(port_id: String = "") -> float:
	return _base_tariff(port_id) * Crew.trade_cost_factor() * GameState.title_duty_factor()


## 市舶抽解的实际税率（战况 × 站蒲家 × 杂事 × 职衔），给 GameState.customs_duty 办引用。
## 买价里的抽解与验引抽解是同一个市舶司的税，吃同一套倍率；两处只在计税基数上分工：
## 买价按本港成交价（产地/消费地 × 行情 × 修埠）随单付，验引按 base_value 定额报舱货。
## 牙人佣金是 broker_fee，只在卖价里扣，不是抽解。见 docs/市舶验引与牙行抽解.md。
func duty_rate(port_id: String = "") -> float:
	return _effective_tariff(port_id)


func _effective_broker() -> float:
	return broker_fee * Crew.trade_cost_factor() * GameState.title_duty_factor()


func _invest_cfg() -> Dictionary:
	var cfg = GameManager.titles_data.get("invest", {})
	return cfg if typeof(cfg) == TYPE_DICTIONARY else {}


func investment_level(port_id: String) -> int:
	return int(investments.get(port_id, 0))


func invest_max_level() -> int:
	return int(_invest_cfg().get("max_level", 5))


func invest_cost(port_id: String) -> int:
	var lv := investment_level(port_id)
	var costs = _invest_cfg().get("costs", [])
	if typeof(costs) != TYPE_ARRAY or lv >= costs.size() or lv >= invest_max_level():
		return 0
	return int(costs[lv])


func invest_edge(port_id: String) -> float:
	return float(_invest_cfg().get("edge_per_level", 0.025)) * float(investment_level(port_id))


func invest_fame_gain(new_level: int) -> int:
	return int(_invest_cfg().get("fame_base", 3)) + new_level


## 向本港投钱修埠。返回 {ok, msg, level, cost, fame, promoted, title}
func invest(port_id: String) -> Dictionary:
	if port_id == "" or _port_def(port_id).is_empty():
		return {"ok": false, "msg": "【修埠】查无此港。"}
	var cost := invest_cost(port_id)
	if cost <= 0:
		return {"ok": false, "msg": "【修埠】本港埠头已修至顶等。"}
	if not GameState.spend_money(cost):
		return {"ok": false, "msg": "【修埠】动工须 %d 钱，囊中不足。" % cost}
	var lv := investment_level(port_id) + 1
	investments[port_id] = lv
	var fame_res: Dictionary = GameState.add_fame(invest_fame_gain(lv))
	var title_name := str(fame_res.get("title", {}).get("name", GameState.title_name()))
	var msg := "【修埠】为%s修埠，用钱 %d，埠头升为 %d 等。名声加 %d。" % [
		GameManager.get_port_name(port_id), cost, lv, fame_res.get("gained", 0),
	]
	if fame_res.get("promoted", false):
		msg += "市舶司案册改题「%s」。" % title_name
	return {
		"ok": true, "msg": msg, "level": lv, "cost": cost,
		"fame": fame_res.get("gained", 0),
		"promoted": fame_res.get("promoted", false),
		"title": fame_res.get("title", {}),
	}


## 定价的唯一出处。estimate_* 逐单位推演时也走这里，避免公式分叉。战况倍数（_war_price_mul）乘在共有因子 v 上，买卖同乘。
##
## 价差地板的裁法（改公式时 tools/verify_economy.py 的 price_with_crew 必须同步）：
## 卖价先封顶在「光杆买价 ÷ 地板」，超出的部分改从买价折扣里扣回来；且买、卖两侧
## 都不得劣于光杆——只压卖价的话，雇齐 400 钱/月的杂事通事反而比光杆赚得少。
func price_at_rate(port_id: String, good_id: String, rate: float, is_buy: bool) -> int:
	var base: float = float(_good_def(good_id).get("base_value", 0))
	var role := get_role(port_id, good_id)
	var mod: float = ROLE_MOD.get(role, 1.0)
	var edge := Crew.interpreter_edge(port_id)
	var v := base * mod * _shock_effective_rate(port_id, good_id, rate) * _war_price_mul(port_id, good_id) * seasonal_mul(good_id, Calendar.month)
	var ie := invest_edge(port_id)
	if role == "origin":
		v *= (1.0 - ie)
	elif role == "consumer":
		v *= (1.0 + ie)
	var bare_buy := v * (1.0 + _base_tariff(port_id))
	var bare_sell := v * (1.0 - broker_fee)
	var cap := bare_buy / PRICE_SPREAD_MIN
	var sell_v := minf(v * (1.0 - _effective_broker()) * (1.0 + edge), cap)
	sell_v = maxf(sell_v, minf(bare_sell, cap))
	if not is_buy:
		return int(round(sell_v))
	var buy_v := maxf(v * (1.0 + _effective_tariff(port_id)) * (1.0 - edge), sell_v * PRICE_SPREAD_MIN)
	return int(round(minf(buy_v, maxf(bare_buy, sell_v * PRICE_SPREAD_MIN))))


## 玩家买入单价（含抽解）
func buy_price(port_id: String, good_id: String) -> int:
	return price_at_rate(port_id, good_id, get_rate(port_id, good_id), true)


## 玩家卖出单价（扣牙人佣金）
func sell_price(port_id: String, good_id: String) -> int:
	return price_at_rate(port_id, good_id, get_rate(port_id, good_id), false)


## 给玩家看的行情标签
func price_hint(port_id: String, good_id: String) -> String:
	var role: String = get_role(port_id, good_id)
	var rate: float = get_rate(port_id, good_id)
	var base_hint := ""
	match role:
		"origin":
			base_hint = "本地所产"
		"consumer":
			base_hint = "此地紧缺"
		_:
			base_hint = ""
	var rate_hint := ""
	if rate >= 1.35:
		rate_hint = "价腾"
	elif rate >= 1.12:
		rate_hint = "价昂"
	elif rate <= 0.65:
		rate_hint = "价贱"
	elif rate <= 0.88:
		rate_hint = "价略平"
	if base_hint != "" and rate_hint != "":
		return base_hint + "・" + rate_hint
	return base_hint + rate_hint


# ── 战况 ──────────────────────────────────────────────

func _ym_now() -> String:
	return "%04d-%02d" % [Calendar.year, Calendar.month]


## 当前战况。无 war 表或尚未到任何节点则 loyal。
func war_status(port_id: String) -> String:
	var war: Dictionary = _port_def(port_id).get("war", {})
	if war.is_empty():
		return "loyal"
	var now := _ym_now()
	var best_date := ""
	var best := "loyal"
	for ym in war.keys():
		var k := str(ym)
		if k <= now and k > best_date:
			best_date = k
			best = str(war[ym])
	return best


func war_label(port_id: String) -> String:
	return WAR_LABEL.get(war_status(port_id), "")


## 围城 / 封港时牙行闭门
func is_market_open(port_id: String) -> bool:
	return not (war_status(port_id) in ["besieged", "closed"])


## 封港不可抵达（文永之役后的博多等）
func is_port_reachable(port_id: String) -> bool:
	return war_status(port_id) != "closed" and not GameState.is_port_banned(port_id)


func inspection_factor(port_id: String) -> float:
	return WAR_INSPECTION.get(war_status(port_id), 1.0)


## 海上时玩家「所在位置」那一港（SeaChart._refresh_status 随船况写：按船标当前坐标取最近的港；海图退场清空）。
## on_month_changed 在海上按它挑本批最后发的那条战况，与港页按 last_port 挑同一条规矩（lane w19-g9）；空串即不挑
var sea_here := ""


## 「所在位置」取港入口：按船标当前经纬度取离得最近的港（lane w20-a5，修 w19-g9 遗留的里程过半判法），
## 沿途中间港（航线折线傍过的他港）也在候选里。实现放 Voyage（港位真坐标 ports.json lat/lon、大圆距离那一套在那边）。
## 等远先报到的那港——GDScript Dictionary 循序即 ports.json 数据序，「约定熟路排在先」。
func nearest_sea_port(origin_id: String, dest_id: String, traveled_li: float) -> String:
	return Voyage.nearest_sea_port(origin_id, dest_id, traveled_li)


## 月初由 GameManager 调用：本月进入新战况的港口，给一次行情冲击，并返回通告文本。
## 冲击是一次性的，之后仍按 RECOVERY 回归——战争抬高的米价会慢慢落，但税不会。
## 通告按节点覆写：ports.json 每港可选 war_notice {"YYYY-MM": 文案}（不带【战况】头），当月有就用它，
## 没有才用下面按战况写的通用句（通用「已降元」对开城降的港口是对的，破城巷战的节点另写）。冲击照战况值给，与文案无关。
func on_month_changed() -> Array:
	var notices := []
	# 玩家当前所在港页的那条排到本批最后发：记事栏新的在上、状态条取最上一条，站兴化城页时
	# 冬月初一最上是「兴化城破」，不是 ports 次序排在后面的海口那条（lane fx7）；其余照 ports 原序。
	# 海上挑 sea_here（海图札记最上是近处那港的战况，lane w19-g9）；海图没起（涵江七日航程）时为空、不挑
	var here: String = sea_here if Fleet.at_sea else str(GameState.last_port)
	var here_lines := []
	var now := _ym_now()
	for p in GameManager.ports_data.get("ports", []):
		var war: Dictionary = p.get("war", {})
		if not war.has(now):
			continue
		var pid: String = p.get("id", "")
		var status := str(war[now])
		var line := ""
		match status:
			"besieged":
				_shift_rate(pid, "grain", 0.8)
				line = "【战况】%s被围。城中米价腾贵，牙行闭门。" % p.get("name", pid)
			"fallen":
				_shift_rate(pid, "grain", 0.5)
				for gid in goods_at(pid):
					if gid != "grain":
						_shift_rate(pid, gid, -0.15)
				line = "【战况】%s已降元。市舶司换了旗，抽解加倍，缉私加严。" % p.get("name", pid)
			"contested":
				line = "【战况】%s两军对峙，港内船只都在名册上。" % p.get("name", pid)
			"closed":
				line = "【战况】%s封港，海路不通。" % p.get("name", pid)
			"loyal":
				line = "【战况】%s复归宋土。" % p.get("name", pid)
		var custom := str((p.get("war_notice", {}) as Dictionary).get(now, ""))
		if custom != "":
			line = "【战况】" + custom
		if line != "":
			(here_lines if pid == here else notices).append(line)
	notices.append_array(here_lines)
	return _district_month(notices)


## 新闻市场副作用（data/news.json 可选 `market: {good_id, mul, ports?}`）。
## 投放当月把该货行情乘以 mul 一次，之后仍按 RECOVERY 回归 1.0——恐慌是一阵风，不是价带。
## ports 省略则凡交易此货的港口皆受波及。返回实际受冲击的港口 id。
func apply_news_market(m: Dictionary) -> Array:
	var hit := []
	var gid := str(m.get("good_id", ""))
	var mul := float(m.get("mul", 1.0))
	if gid == "" or mul <= 0.0 or is_equal_approx(mul, 1.0):
		return hit
	var pids: Array = m.get("ports", rates.keys())
	for pid in pids:
		if not rates.has(pid) or not rates[pid].has(gid):
			continue
		rates[pid][gid] = clampf(float(rates[pid][gid]) * mul, RATE_MIN, RATE_MAX)
		hit.append(pid)
	return hit


# ── 交易冲击 ──────────────────────────────────────────

func _depth(port_id: String, good_id: String = "") -> float:
	var base := float(_port_def(port_id).get("depth", 100))
	var mul := 1.0
	if good_id != "":
		mul = float(_good_def(good_id).get("depth_mul", 1.0))
	return base * (1.0 + float(_invest_cfg().get("depth_per_level", 0.12)) * float(investment_level(port_id))) * mul


func _shift_rate(port_id: String, good_id: String, delta: float) -> void:
	if not rates.has(port_id):
		return
	var r: float = rates[port_id].get(good_id, 1.0)
	rates[port_id][good_id] = clampf(r + delta, RATE_MIN, RATE_MAX)


## 玩家买入 amount 单位后推高价格
func apply_buy_impact(port_id: String, good_id: String, amount: int) -> void:
	_shift_rate(port_id, good_id, float(amount) / _depth(port_id, good_id))


## 玩家卖出 amount 单位后压低价格——一次性倾销会砸盘
func apply_sell_impact(port_id: String, good_id: String, amount: int) -> void:
	_shift_rate(port_id, good_id, -float(amount) / _depth(port_id, good_id))


## 预估卖出总收入，逐单位结算以体现砸盘效应。行情砸到 RATE_MIN 之后单价不再变，余下件数一次乘完
## （与逐件累加同数；大舱轻货一次卖上千件也不逐件推）。
func estimate_sell_revenue(port_id: String, good_id: String, amount: int) -> int:
	var total := 0
	var depth := _depth(port_id, good_id)
	var r := get_rate(port_id, good_id)
	for i in range(amount):
		if r == RATE_MIN:
			return total + price_at_rate(port_id, good_id, r, false) * (amount - i)
		total += price_at_rate(port_id, good_id, r, false)
		r = clampf(r - 1.0 / depth, RATE_MIN, RATE_MAX)
	return total


## 预估买入总支出（逐件加价；与 affordable_qty 走同一条序列 _walk_buy）
func estimate_buy_cost(port_id: String, good_id: String, amount: int) -> int:
	return int(_walk_buy(port_id, good_id, amount, -1)[1])


## 现银 money 按逐件加价最多买得起几件（不超过 cap），与 estimate_buy_cost 同一条序列，一趟走完。
## 牙行「买满」原先从舱位件数起逐件往下减、每减一件把总价从头推一遍，件数平方级：开局小艍买经卷
## 卡 2 秒，客舟、大船买轻货卡几十秒到几分钟（lane w53-3）。
func affordable_qty(port_id: String, good_id: String, money: int, cap: int) -> int:
	return int(_walk_buy(port_id, good_id, cap, maxi(0, money))[0])


## 逐件买入推演：从现行情起每件报价，报完行情加 1/depth（封顶 RATE_MAX）。买满 cap 件即停；budget ≥ 0 时
## 付不起下一件也停。行情顶到 RATE_MAX 之后单价不再变，余下件数一次算完。返回 [件数, 总价]。
func _walk_buy(port_id: String, good_id: String, cap: int, budget: int) -> Array:
	var qty := 0
	var total := 0
	var depth := _depth(port_id, good_id)
	var r := get_rate(port_id, good_id)
	while qty < cap:
		var p := price_at_rate(port_id, good_id, r, true)
		if r == RATE_MAX:
			var n := cap - qty
			if budget >= 0 and p > 0:
				n = mini(n, (budget - total) / p)
			return [qty + n, total + p * n]
		if budget >= 0 and total + p > budget:
			break
		total += p
		qty += 1
		r = clampf(r + 1.0 / depth, RATE_MIN, RATE_MAX)
	return [qty, total]


# ── 日推进 ────────────────────────────────────────────

func on_day_passed() -> void:
	for pid in rates.keys():
		var port_rates: Dictionary = rates[pid]
		# 围城期间米价回归的目标抬到 SIEGE_GRAIN_TARGET：月初那一冲之后不再逐日落回平年价（验收 09-28：围得越久粮越便宜）
		var besieged := war_status(str(pid)) == "besieged"
		for gid in port_rates.keys():
			var r: float = port_rates[gid]
			if besieged and gid == "grain":
				port_rates[gid] = r + (SIEGE_GRAIN_TARGET - r) * RECOVERY
			else:
				port_rates[gid] = r + (1.0 - r) * RECOVERY


# ── 存档 ──────────────────────────────────────────────

func to_dict() -> Dictionary:
	return {
		"rates": rates, "tariff": tariff_rate, "broker": broker_fee,
		"investments": investments,
	}


func from_dict(d: Dictionary) -> void:
	rates = d.get("rates", {})
	tariff_rate = d.get("tariff", 0.10)
	broker_fee = d.get("broker", 0.05)
	investments = d.get("investments", {})
	_initialized = true


# ══ 以下为本地 main 的新增函数，合并时因所在区块让位云端而被丢，按「本地纯新增保留」原样补回（2026-09-25） ══

func _base_tariff(port_id: String = "") -> float:
	var war_mul: float = WAR_TARIFF.get(war_status(port_id), 1.0) if port_id != "" else 1.0
	# 对峙期站了蒲家：泉州抽解永久八折——「都是一家人」；泉州被围、封港时折扣暂停（pu_discount_paused）
	if port_id == "quanzhou" and GameState.has_flag("sided_pu") and not pu_discount_paused(port_id):
		war_mul *= 0.8
	return tariff_rate * war_mul


## 杂事压低抽解与佣金；通事在异国港口另有议价之利；降元港口抽解加倍


# ── 战时物价（lane w53-p5-econ，战斗系统方案 §八「军需涨价」）──────────
## 每样货在 goods.json 标一个战时货类 war_class，港口战况 × 货类的倍数在 goods.json 的 war_price
## （表里不列的战况、货类都是 1）：被围的港米约 1.8 倍、军械 1.5 倍；降元的港奢侈货贵、米粮贱；对峙的港小涨。
## 围城、封港的牙行本就闭门（is_market_open），倍数在开门的对峙 / 降元港上屏，闯封锁卖粮也按它算。
## 整段放在文件末尾：docs/待策划拍板清单 按行号引着本文件前面几处（check_decision_refs 对账），往前插行就漂。

const WAR_CLASSES := ["grain", "arms", "supply", "luxury", "common"]
const WAR_CLASS_LABEL := {"grain": "米粮", "arms": "军械", "supply": "军需", "luxury": "奢侈货", "common": "寻常货"}
## 牙行战时短注悬停里说战况的字样（短注本身用 WAR_LABEL：对峙 / 已降元）
const WAR_TIP_STATUS := {"contested": "两军对峙", "besieged": "被围", "fallen": "已降元", "closed": "封港"}
const _CN_DIGITS := ["", "一", "二", "三", "四", "五", "六", "七", "八", "九"]
## 降元港的米：城破头两个月只有月初那一冲（on_month_changed 米行情 +0.5），翻牌后第三个月起元军粮道接上，米才按倍数表贱下来，
## 这两个月 war_price_factor 报 1.0。godot_story_check 在泉州降元当月、次月拿光杆米价验抽解加倍与站蒲家八折，正落在这两个月里。
const FALLEN_GRAIN_LAG_MONTHS := 2


## 货的战时货类；没标或标错的当 common（verify_economy 一节校验每样货都标对）
func war_class(good_id: String) -> String:
	var c := str(_good_def(good_id).get("war_class", "common"))
	return c if c in WAR_CLASSES else "common"


## 战况对平年价的倍数：港口当前战况 × 货的战时货类，查 goods.json war_price；开关 war_prices 关时恒 1.0。
## 闯封锁算卖粮价：平年米价 price_at_rate(pid, "grain", 1.0, false) × 本倍数。buy_price / sell_price 已按战况算过
## （围城港的米见 _war_price_mul），别在它们上面再乘一遍。
func war_price_factor(port_id: String, good_id: String) -> float:
	if not CombatSwitches.on("war_prices"):
		return 1.0
	return _war_factor_now(port_id, war_status(port_id), good_id)


## price_at_rate 实乘的那份。围城港的米：月初冲击加回归目标 SIEGE_GRAIN_TARGET 早把米行情撑在约 1.8
## （godot_story_check 钉着），这里只乘倍数超出这一截的部分——表上 1.8 即乘 1.0，不叠成 3.24 倍。其余格照倍数原样乘。
func _war_price_mul(port_id: String, good_id: String) -> float:
	if not CombatSwitches.on("war_prices"):
		return 1.0
	var status := war_status(port_id)
	var f := _war_factor_now(port_id, status, good_id)
	if status == "besieged" and good_id == "grain":
		f /= SIEGE_GRAIN_TARGET
	return f


## 此刻作数的倍数：查表，降元港的米翻牌头 FALLEN_GRAIN_LAG_MONTHS 个月不算
func _war_factor_now(port_id: String, status: String, good_id: String) -> float:
	if status == "fallen" and war_class(good_id) == "grain" and _war_months_in(port_id) < FALLEN_GRAIN_LAG_MONTHS:
		return 1.0
	return _war_table(status, good_id)


## 本港现战况翻牌后过了几个月（翻牌当月为 0；与 war_status 取同一条，ports.json war 表里不晚于本月的最新一条）
func _war_months_in(port_id: String) -> int:
	var war: Dictionary = _port_def(port_id).get("war", {})
	var now := _ym_now()
	var since := ""
	for ym in war.keys():
		var k := str(ym)
		if k <= now and k > since:
			since = k
	if since == "":
		return 0
	var parts := since.split("-")
	return (Calendar.year * 12 + Calendar.month) - (int(parts[0]) * 12 + int(parts[1]))


func _war_table(status: String, good_id: String) -> float:
	var table = GameManager.goods_data.get("war_price", {})
	var row = table.get(status, {}) if typeof(table) == TYPE_DICTIONARY else {}
	if typeof(row) != TYPE_DICTIONARY:
		return 1.0
	return float(row.get(war_class(good_id), 1.0))


## 牙行卡上价格旁的短注：「已降元・贵二成」「对峙・贱半成」。倍数为 1（平时、表里不列、开关关）给 ""。
func war_price_note(port_id: String, good_id: String) -> String:
	var f := war_price_factor(port_id, good_id)
	var words := _war_pct_words(f)
	if words == "":
		return ""
	return "%s・%s%s" % [war_label(port_id), "贵" if f > 1.0 else "贱", words]


## 短注的悬停：「明州已降元，奢侈货比平年贵二成（行情涨落另算）。」短注为空时也给 ""。
func war_price_tip(port_id: String, good_id: String) -> String:
	var f := war_price_factor(port_id, good_id)
	var words := _war_pct_words(f)
	if words == "":
		return ""
	return "%s%s，%s比平年%s%s（行情涨落另算）。" % [
		GameManager.get_port_name(port_id), WAR_TIP_STATUS.get(war_status(port_id), war_label(port_id)),
		WAR_CLASS_LABEL.get(war_class(good_id), "货"), "贵" if f > 1.0 else "贱", words,
	]


## 倍数离 1 多远说成几成：按 0.05 一档说「三成」「一成半」「半成」，满一倍说「一倍」；不到半成给 ""
func _war_pct_words(f: float) -> String:
	var halves := int(round(absf(f - 1.0) * 20.0))
	if halves <= 0:
		return ""
	if halves >= 20:
		return "一倍" if halves == 20 else "一倍有余"
	var tenths := halves / 2
	if tenths == 0:
		return "半成"
	return "%s成%s" % [_CN_DIGITS[tenths], "半" if halves % 2 == 1 else ""]


## 城中铺面与雇人的月初入账。没人入股、也没雇人时是空串，战况通告原样返回。
func _district_month(notices: Array) -> Array:
	var book = load(_district_script_path())
	if book == null or not _script_has(book, "month_tick"):
		return notices
	var line := str(book.call("month_tick"))
	if line != "":
		notices.append(line)
	return notices


## 运行时才拼出路径。字面量 load 会被收成编译依赖，而本 autoload 排在 GameState 之前，
## Districts 在那一轮编译里看不见 GameState。
func _district_script_path() -> String:
	var path := "res://"
	path += "scripts/"
	path += "core/"
	path += "Districts.gd"
	return path


func _script_has(book, method: String) -> bool:
	if not (book is Script):
		return false
	for m in (book as Script).get_script_method_list():
		if str(m.get("name", "")) == method:
			return true
	return false


# ── 闯封锁（lane w53-p5-blockade）─────────────────────────
# 放在文件尾：上面各行的行号是 docs/待策划拍板清单 的引用锚（check_decision_refs 判漂），插在中间会把它们顶走

## 闯封锁进城卖粮：城里按「平年米价 × 围城倍数」直收，牙行闭门，不扣佣金、不压行情。
## 平年米价 = 米粮基准价 × 本港产地 / 消费地系数（行情按平年 1.0）。不走 price_at_rate：军需涨价要把战况倍数
## 乘进那条公式，再乘一遍就重了；价格公式本身一字不动。
const BLOCKADE_GRAIN_MUL := 1.8


func blockade_grain_base(port_id: String) -> float:
	return float(_good_def("grain").get("base_value", 0)) * float(ROLE_MOD.get(get_role(port_id, "grain"), 1.0))


## 每件收粮价：倍数有 war_price_factor（w53-p5-econ 军需涨价，开关关时恒 1.0）就用它，没有退回 BLOCKADE_GRAIN_MUL
func blockade_grain_unit(port_id: String) -> float:
	var mul := BLOCKADE_GRAIN_MUL
	if has_method("war_price_factor"):
		mul = float(call("war_price_factor", port_id, "grain"))
	return blockade_grain_base(port_id) * mul


## 一趟城里收得下几件：本港行情深浅（_depth，含修埠加深）。城里缺粮也只吃得下这么多——不封顶，收粮钱随舱位线性涨，
## 大舱一趟就成了摇钱树
func blockade_grain_cap(port_id: String) -> int:
	return int(_depth(port_id))

# ── 季节需求（节令）：与 tools/verify_economy.py SEASONAL_MUL 同表 ──
# 月 → 货 → 倍数；未列的货/月一律 1.0。宋人口气：春茶新、夏扇、冬裘、秋收米贱等。
const SEASONAL_MUL := {
	"grain": {1: 1.0, 2: 1.05, 3: 1.1, 4: 1.15, 5: 1.1, 6: 1.05, 7: 1.0, 8: 0.95, 9: 0.85, 10: 0.85, 11: 0.9, 12: 0.95},
	"tea": {1: 0.9, 2: 0.9, 3: 1.0, 4: 1.2, 5: 1.15, 6: 1.0, 7: 0.95, 8: 0.9, 9: 0.85, 10: 0.85, 11: 0.9, 12: 0.9},
	"raw_silk": {1: 1.0, 2: 1.05, 3: 1.1, 4: 1.1, 5: 1.05, 6: 1.0, 7: 0.95, 8: 0.9, 9: 0.85, 10: 0.85, 11: 0.9, 12: 0.95},
	"silk_fabric": {1: 1.0, 2: 1.05, 3: 1.05, 4: 1.1, 5: 1.05, 6: 1.0, 7: 0.95, 8: 0.9, 9: 0.85, 10: 0.85, 11: 0.9, 12: 0.95},
	"sea_salt": {1: 1.1, 2: 1.05, 3: 1.0, 4: 0.95, 5: 0.9, 6: 0.85, 7: 0.85, 8: 0.9, 9: 0.95, 10: 1.0, 11: 1.05, 12: 1.1},
	"sable_fur": {1: 1.2, 2: 1.15, 3: 1.0, 4: 0.9, 5: 0.85, 6: 0.8, 7: 0.8, 8: 0.85, 9: 0.9, 10: 1.0, 11: 1.15, 12: 1.2},
	"deer_hide": {1: 1.1, 2: 1.05, 3: 1.0, 4: 0.95, 5: 0.9, 6: 0.9, 7: 0.9, 8: 0.95, 9: 0.85, 10: 0.85, 11: 0.95, 12: 1.05},
	"japanese_fan": {1: 0.8, 2: 0.85, 3: 0.9, 4: 1.0, 5: 1.1, 6: 1.2, 7: 1.25, 8: 1.2, 9: 1.0, 10: 0.9, 11: 0.85, 12: 0.8},
	"sutra_scrolls": {1: 0.95, 2: 0.95, 3: 0.95, 4: 1.0, 5: 1.0, 6: 1.0, 7: 1.05, 8: 1.15, 9: 1.2, 10: 1.15, 11: 1.0, 12: 0.95},
}

## 节令需求倍数：货 × 月。month 未给或 <1 时取 Calendar.month。
func seasonal_mul(good_id: String, month: int = -1) -> float:
	if month < 1:
		month = Calendar.month
	var row = SEASONAL_MUL.get(good_id, {})
	return float(row.get(month, 1.0))

# ── 牙人赊销（lane sim4）─────────────────────────────
## 赊销价 = 眼下卖价锁死，另加延后结账的贴水；不改 price_at_rate / 抽解 / 牙人佣金。
## 两月后到期；倒账概率随海商信用降低、随战况升高。概率在 GameState.broker_credit_default_chance 里按笔定骰。
const CREDIT_PREMIUM := 0.08
const CREDIT_TERM_MONTHS := 2
const CREDIT_BASE_DEFAULT := 0.08
const CREDIT_DEFAULT_RELIEF := 0.003
const CREDIT_DEFAULT_FLOOR := 0.02
const CREDIT_WAR_DEFAULT := {"loyal": 1.0, "contested": 1.5, "besieged": 2.5, "fallen": 4.0, "closed": 4.0}


## 赊 qty 件的每件锁价：按现卖逐件压价的均价（estimate_sell_revenue）加贴水，赊多了也照样压价，不成套利。
func credit_sale_price(port_id: String, good_id: String, qty: int = 1) -> int:
	var n := maxi(1, qty)
	var avg := float(estimate_sell_revenue(port_id, good_id, n)) / float(n)
	return maxi(1, int(round(avg * (1.0 + CREDIT_PREMIUM))))


# ── 蒲家八折遇围城 / 封港暂停（lane oc-pusiege，审计 S6 拍板）──────────
## 站了蒲家的泉州抽解八折，城被围（besieged）或港被封（closed）时不作数：蒲寿庚降元后，1277 年张世杰回师围泉州，
## 蒲家自顾不暇，市舶司的人情也就断了。战况一解，折扣照旧。
const PU_PAUSE_STATUS := ["besieged", "closed"]
const PU_PAUSE_NOTE := {"besieged": "城中被围，蒲家八折暂不作数。", "closed": "港门封闭，蒲家八折暂不作数。"}


func pu_discount_paused(port_id: String) -> bool:
	return port_id == "quanzhou" and GameState.has_flag("sided_pu") and war_status(port_id) in PU_PAUSE_STATUS


## 市舶司页给玩家看的那一句；不暂停返回 ""
func pu_discount_note(port_id: String) -> String:
	if not pu_discount_paused(port_id):
		return ""
	return str(PU_PAUSE_NOTE.get(war_status(port_id), ""))


const SHOCK_PRODUCT_MIN := 0.55
const SHOCK_PRODUCT_MAX := 1.85
const MARKET_SHOCKS_PATH := "res://data/market_shocks.json"

var _shocks_loaded: bool = false
var _shock_rows: Array = []


func _load_market_shocks() -> Array:
	if _shocks_loaded:
		return _shock_rows
	_shocks_loaded = true
	_shock_rows = []
	if not FileAccess.file_exists(MARKET_SHOCKS_PATH):
		return _shock_rows
	var f := FileAccess.open(MARKET_SHOCKS_PATH, FileAccess.READ)
	if f == null:
		return _shock_rows
	var parsed = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		return _shock_rows
	var raw = (parsed as Dictionary).get("shocks", [])
	if typeof(raw) != TYPE_ARRAY:
		return _shock_rows
	var rows: Array = []
	for item in raw:
		if typeof(item) == TYPE_DICTIONARY:
			rows.append(item)
	_shock_rows = rows
	return _shock_rows


func _ym_total(year: int, month: int) -> int:
	return year * 12 + (month - 1)


func _from_ym_total(total: int) -> Vector2i:
	return Vector2i(floori(float(total) / 12.0), posmod(total, 12) + 1)


func _war_status_at(port_id: String, year: int, month: int) -> String:
	var war: Dictionary = _port_def(port_id).get("war", {})
	if war.is_empty():
		return "loyal"
	var now := "%04d-%02d" % [year, month]
	var best_date := ""
	var best := "loyal"
	for ym in war.keys():
		var k := str(ym)
		if k <= now and k > best_date:
			best_date = k
			best = str(war.get(ym, "loyal"))
	return best


func _shock_span_months(shock: Dictionary) -> int:
	var days := maxi(1, int(shock.get("duration_days", 30)))
	return maxi(1, int(ceil(float(days) / 30.0)))


func _shock_trigger(shock: Dictionary) -> Dictionary:
	var raw = shock.get("trigger", {})
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	return raw as Dictionary


func _shock_active_window(shock: Dictionary, year: int, month: int) -> bool:
	var tr := _shock_trigger(shock)
	if tr.is_empty():
		return false
	if year < int(tr.get("year_min", 0)) or year > int(tr.get("year_max", 9999)):
		return false
	var months = tr.get("months", [])
	if typeof(months) != TYPE_ARRAY:
		return false
	var cur := _ym_total(year, month)
	var span := _shock_span_months(shock)
	for raw_m in months:
		var sm := int(raw_m)
		if sm < 1 or sm > 12:
			continue
		var sy := year
		if sm > month:
			sy -= 1
		var diff := cur - _ym_total(sy, sm)
		if diff >= 0 and diff < span:
			return true
	return false


func _shock_matches_war(shock: Dictionary, war_state: String) -> bool:
	var tr := _shock_trigger(shock)
	if tr.is_empty():
		return true
	var raw = tr.get("war_any", [])
	if typeof(raw) != TYPE_ARRAY or (raw as Array).is_empty():
		return true
	for item in raw:
		if str(item) == war_state:
			return true
	return false


func _shock_targets_for_port(shock: Dictionary, port_id: String) -> Array:
	var out: Array = []
	var raw_targets = shock.get("targets", [])
	if typeof(raw_targets) != TYPE_ARRAY:
		return out
	for raw_t in raw_targets:
		if typeof(raw_t) != TYPE_DICTIONARY:
			continue
		var t: Dictionary = raw_t
		var ports = t.get("ports", [])
		if typeof(ports) == TYPE_ARRAY and not (ports as Array).is_empty():
			var has_port := false
			for raw_p in ports:
				if str(raw_p) == port_id:
					has_port = true
					break
			if not has_port:
				continue
		var goods = t.get("goods", [])
		if typeof(goods) != TYPE_ARRAY:
			continue
		var mul := float(t.get("mul", 1.0))
		for raw_g in goods:
			var gid := str(raw_g)
			if gid != "":
				out.append({"good_id": gid, "mul": mul})
	return out


func _shock_ports_ready(shock: Dictionary, year: int, month: int) -> Array:
	var out: Array = []
	var raw_targets = shock.get("targets", [])
	if typeof(raw_targets) != TYPE_ARRAY:
		return out
	var tr := _shock_trigger(shock)
	var war_raw = tr.get("war_any", [])
	var war_any: Array = war_raw if typeof(war_raw) == TYPE_ARRAY else []
	for raw_t in raw_targets:
		if typeof(raw_t) != TYPE_DICTIONARY:
			continue
		var t: Dictionary = raw_t
		var ports = t.get("ports", [])
		if typeof(ports) != TYPE_ARRAY:
			continue
		for raw_p in ports:
			var pid := str(raw_p)
			if pid == "" or pid in out:
				continue
			if not war_any.is_empty():
				var ws := _war_status_at(pid, year, month)
				if not (ws in war_any):
					continue
			out.append(pid)
	return out


func _shock_category(shock: Dictionary) -> String:
	var sid := str(shock.get("id", ""))
	if sid.find("sea_ban") >= 0:
		return "sea_ban"
	if sid.find("siege") >= 0:
		return "siege"
	if sid.find("war") >= 0 or sid.find("fallen") >= 0:
		return "war"
	if sid.find("monsoon") >= 0 or sid.find("winter_wind") >= 0 or sid.find("champa") >= 0:
		return "monsoon"
	return "harvest"


func _shock_base_entry(shock: Dictionary) -> Dictionary:
	var tr := _shock_trigger(shock)
	var targets = shock.get("targets", [])
	return {
		"id": str(shock.get("id", "")),
		"title": str(shock.get("title", "")),
		"category": _shock_category(shock),
		"preview_days": int(shock.get("preview_days", 30)),
		"preview_line": str(shock.get("preview_line", "")),
		"duration_days": int(shock.get("duration_days", 30)),
		"cooldown_days": int(shock.get("cooldown_days", 0)),
		"trigger": tr.duplicate(true),
		"all_targets": (targets as Array).duplicate(true) if typeof(targets) == TYPE_ARRAY else [],
	}


func _shock_entry_for_port(shock: Dictionary, port_id: String, hits: Array) -> Dictionary:
	var multipliers := {}
	var good_ids: Array = []
	for raw_h in hits:
		if typeof(raw_h) != TYPE_DICTIONARY:
			continue
		var h: Dictionary = raw_h
		var gid := str(h.get("good_id", ""))
		if gid == "":
			continue
		var mul := float(h.get("mul", 1.0))
		if not multipliers.has(gid):
			good_ids.append(gid)
			multipliers[gid] = mul
		else:
			multipliers[gid] = float(multipliers[gid]) * mul
	var raw_targets = shock.get("targets", [])
	var pub_targets: Array = []
	if typeof(raw_targets) == TYPE_ARRAY:
		for raw_t in raw_targets:
			if typeof(raw_t) != TYPE_DICTIONARY:
				continue
			var t: Dictionary = raw_t
			var ports = t.get("ports", [])
			if typeof(ports) == TYPE_ARRAY and not (ports as Array).is_empty():
				var has_port := false
				for raw_p in ports:
					if str(raw_p) == port_id:
						has_port = true
						break
				if not has_port:
					continue
			var matched_goods: Array = []
			var goods = t.get("goods", [])
			if typeof(goods) == TYPE_ARRAY:
				for raw_g in goods:
					var gid := str(raw_g)
					if multipliers.has(gid):
						matched_goods.append(gid)
			if not matched_goods.is_empty():
				pub_targets.append({"ports": [port_id], "goods": matched_goods, "mul": float(t.get("mul", 1.0))})
	var entry := _shock_base_entry(shock)
	entry["port_id"] = port_id
	entry["targets"] = pub_targets
	entry["goods"] = multipliers
	entry["multipliers"] = multipliers.duplicate()
	entry["good_ids"] = good_ids
	return entry


func get_active_shocks(port_id: String, year: int = -1, month: int = -1, war_state: String = "") -> Array:
	if year < 1:
		year = Calendar.year
	if month < 1:
		month = Calendar.month
	var ws := war_state
	if ws == "":
		ws = _war_status_at(port_id, year, month)
	var out: Array = []
	for raw in _load_market_shocks():
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var shock: Dictionary = raw
		if not _shock_active_window(shock, year, month):
			continue
		if not _shock_matches_war(shock, ws):
			continue
		var hits := _shock_targets_for_port(shock, port_id)
		if hits.is_empty():
			continue
		out.append(_shock_entry_for_port(shock, port_id, hits))
	return out


func shock_price_mul(port_id: String, good_id: String, year: int = -1, month: int = -1, war_state: String = "") -> float:
	if year < 1:
		year = Calendar.year
	if month < 1:
		month = Calendar.month
	var ws := war_state
	if ws == "":
		ws = _war_status_at(port_id, year, month)
	var product := 1.0
	for raw in _load_market_shocks():
		if typeof(raw) != TYPE_DICTIONARY:
			continue
		var shock: Dictionary = raw
		if not _shock_active_window(shock, year, month):
			continue
		if not _shock_matches_war(shock, ws):
			continue
		for raw_h in _shock_targets_for_port(shock, port_id):
			if typeof(raw_h) != TYPE_DICTIONARY:
				continue
			var h: Dictionary = raw_h
			if str(h.get("good_id", "")) == good_id:
				product *= float(h.get("mul", 1.0))
	return clampf(product, SHOCK_PRODUCT_MIN, SHOCK_PRODUCT_MAX)


func _shock_effective_rate(port_id: String, good_id: String, rate: float) -> float:
	if not CombatSwitches.on("war_prices"):
		return rate
	if not is_market_open(port_id):
		return rate
	var mul := shock_price_mul(port_id, good_id, Calendar.year, Calendar.month, war_status(port_id))
	return clampf(rate * mul, RATE_MIN, RATE_MAX)


func _shock_active_for_any_port(shock: Dictionary, year: int, month: int) -> bool:
	if not _shock_active_window(shock, year, month):
		return false
	return not _shock_ports_ready(shock, year, month).is_empty()


func _shock_entry_upcoming(shock: Dictionary, ready_ports: Array) -> Dictionary:
	var raw_targets = shock.get("targets", [])
	var pub_targets: Array = []
	var goods_map := {}
	var good_ids: Array = []
	if typeof(raw_targets) == TYPE_ARRAY:
		for raw_t in raw_targets:
			if typeof(raw_t) != TYPE_DICTIONARY:
				continue
			var t: Dictionary = raw_t
			var matched_ports: Array = []
			var ports = t.get("ports", [])
			if typeof(ports) == TYPE_ARRAY:
				for raw_p in ports:
					var pid := str(raw_p)
					if pid in ready_ports and not (pid in matched_ports):
						matched_ports.append(pid)
			if matched_ports.is_empty():
				continue
			var matched_goods: Array = []
			var goods = t.get("goods", [])
			if typeof(goods) == TYPE_ARRAY:
				for raw_g in goods:
					var gid := str(raw_g)
					if gid == "":
						continue
					matched_goods.append(gid)
					if not goods_map.has(gid):
						goods_map[gid] = float(t.get("mul", 1.0))
						good_ids.append(gid)
			pub_targets.append({"ports": matched_ports, "goods": matched_goods, "mul": float(t.get("mul", 1.0))})
	var entry := _shock_base_entry(shock)
	entry["ports"] = ready_ports.duplicate()
	entry["targets"] = pub_targets
	entry["goods"] = goods_map
	entry["multipliers"] = goods_map.duplicate()
	entry["good_ids"] = good_ids
	return entry


func get_upcoming_shocks(year: int = -1, month: int = -1, days_ahead: int = 30) -> Array:
	if year < 1:
		year = Calendar.year
	if month < 1:
		month = Calendar.month
	if days_ahead <= 0:
		return []
	var out: Array = []
	var lookahead := maxi(1, int(ceil(float(days_ahead) / 30.0)))
	var cur_total := _ym_total(year, month)
	var seen := {}
	for off in range(1, lookahead + 1):
		var ym := _from_ym_total(cur_total + off)
		var ty := ym.x
		var tm := ym.y
		for raw in _load_market_shocks():
			if typeof(raw) != TYPE_DICTIONARY:
				continue
			var shock: Dictionary = raw
			var sid := str(shock.get("id", ""))
			if sid == "" or seen.has(sid):
				continue
			if _shock_active_for_any_port(shock, year, month):
				continue
			var tr := _shock_trigger(shock)
			if tr.is_empty():
				continue
			if ty < int(tr.get("year_min", 0)) or ty > int(tr.get("year_max", 9999)):
				continue
			var months = tr.get("months", [])
			if typeof(months) != TYPE_ARRAY:
				continue
			var has_month := false
			for raw_m in months:
				if int(raw_m) == tm:
					has_month = true
					break
			if not has_month:
				continue
			var ready_ports := _shock_ports_ready(shock, ty, tm)
			if ready_ports.is_empty():
				continue
			seen[sid] = true
			var entry := _shock_entry_upcoming(shock, ready_ports)
			entry["start_year"] = ty
			entry["start_month"] = tm
			entry["year"] = ty
			entry["month"] = tm
			entry["months_ahead"] = off
			entry["days_ahead"] = off * 30
			entry["starts_in_days"] = off * 30
			out.append(entry)
	return out


func route_profit_estimate(from_port: String = "", to_port: String = "", good_id: String = "", qty: int = 1) -> Dictionary:
	var n := maxi(1, qty)
	var empty := {
		"ok": false, "valid": false, "from_port": from_port, "to_port": to_port,
		"good_id": good_id, "qty": n, "amount": n,
		"buy_price": 0, "sell_price": 0, "buy_cost": 0, "cost": 0,
		"sell_revenue": 0, "revenue": 0, "profit": 0, "net_profit": 0,
		"estimated_profit": 0, "profit_per_unit": 0,
		"margin": 0.0, "profit_margin": 0.0,
	}
	if from_port == "" or to_port == "" or good_id == "":
		return empty
	if from_port == to_port or _port_def(from_port).is_empty() or _port_def(to_port).is_empty():
		return empty
	if not is_traded(from_port, good_id) or not is_traded(to_port, good_id):
		return empty
	var unit_buy := buy_price(from_port, good_id)
	var unit_sell := sell_price(to_port, good_id)
	var cost := estimate_buy_cost(from_port, good_id, n)
	var revenue := estimate_sell_revenue(to_port, good_id, n)
	var profit := revenue - cost
	var margin := float(profit) / float(cost) if cost > 0 else 0.0
	var unit_profit := int(round(float(profit) / float(n)))
	var from_mul := shock_price_mul(from_port, good_id, Calendar.year, Calendar.month, war_status(from_port))
	var to_mul := shock_price_mul(to_port, good_id, Calendar.year, Calendar.month, war_status(to_port))
	var slack := maxi(1, int(round(float(maxi(1, abs(profit))) * 0.15)))
	var low := profit - slack
	var high := profit + slack
	return {
		"ok": true, "valid": true,
		"from_port": from_port, "to_port": to_port, "from": from_port, "to": to_port,
		"origin": from_port, "destination": to_port,
		"good_id": good_id, "good": good_id, "qty": n, "amount": n,
		"from_name": str(_port_def(from_port).get("name", from_port)),
		"to_name": str(_port_def(to_port).get("name", to_port)),
		"good_name": str(_good_def(good_id).get("name", good_id)),
		"buy_price": unit_buy, "sell_price": unit_sell,
		"buy_cost": cost, "cost": cost,
		"sell_revenue": revenue, "revenue": revenue,
		"profit": profit, "net_profit": profit, "estimated_profit": profit,
		"profit_per_unit": unit_profit,
		"margin": margin, "profit_margin": margin,
		"profit_min": low, "profit_max": high, "profit_low": low, "profit_high": high,
		"profit_range": [low, high],
		"from_shock_mul": from_mul, "to_shock_mul": to_mul,
	}
