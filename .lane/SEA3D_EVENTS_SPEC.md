# NK1 3D 亲航默认化、海上事件迁移、遭遇战后接线与序章连播设计稿

> 责任人：Hana（只读调研 + 施工设计稿，供 dsh 并发施工与后续通玩验收）
> 核验基线：`origin/main` = `e288b26a308df269fc3fbd4d1fcb3d9a35ae7bcc`（与 Hano 来信 `e288b26a` 完全一致）
> 背景参考：`/workspace/oc/major-upgrade-design/PLAYABILITY_AUDIT_e288b26a.md`
> 阶段红线：不改仓库、不推 main、不含生图 prompt、不跑付费接口或 GPU；文案按南宋 1270 年代海商实景口吻，零 AI 腔、零时代错置。

---

## 0. 默认出航改道与 3D 亲航既有操作盘点

### 0.1 默认出航改道（先接通主路）
- **现况**：`ShoreController.gd`（岸带「看风」）与 `Main.gd`（坊市「出城」`_on_town_leave_port`）默认进入旧海图 `SeaChart.tscn`；3D 亲航（`OpenSeaEntry.depart_to_open_sea()` → `OpenSea3D.tscn`）仅挂在旁侧「亲航」按钮。
- **改道口径**：
  1. 岸带主按钮与坊市底栏「出港 / 起锚」默认调用 `OpenSeaEntry.depart_to_open_sea(main)`，直入 `OpenSea3D.tscn`（沿用现有 `check_depart_gate` 与 `GameState.depart_inspection` 验引流程）。
  2. 旧海图 `SeaChart.tscn` 降级为「舆图快航」，仅在 3D 亲航按 `M` 打开舆图浮层时通过「切往旧海图快航」进入（供赶路与回归探针复用）。
  3. 同步收拢 `Main.gd` 第 2022 行以后的 420 行坊市/3D 接线到独立桥接控制器，使 `Main.gd`（现 2,405 行）回到 `≤ 2,000` 行上限。

### 0.2 3D 亲航现存可用输入（`scripts/sea3d/OpenSea3D.gd` 实测）
- `W / S`：升降帆三档（`sail_gear`: `0` 落帆停船 / `1` 半帆 / `2` 满帆）。
- `A / D`（或 `← / →`）：左右操舵（手动操舵自动取消定针巡航 `autopilot_enabled`）。
- `G`：定针自动巡航（会绕岸）；遇到可操作海上事件时强制提示手动接管或按 `A/D/W/S` 立即介入。
- `Tab`：切 `1× / 4× / 12×` 航行倍速（`DAY_SECONDS_AT_1X = 180s`；触发可操作事件时自动压回 `1×`，避免高速错过判定窗）。
- `E`：靠港 / 对近处 3D 事件实体（漂流物、岸影、难民船、宝物浮标）互动。
- `F`：向附近商船/官船/巡船喊话回应。
- `M`：舆图与快航切换；`T`：日夜切换。

---

## 1. 旧海图海上事件迁入 3D 亲航全量映射表

### 1.1 旧海图全量事件清单核对（`scripts/core/Voyage.gd:65`）
`Voyage.EventKind` 共定义 **14 类**有效海上事件（不含 `NONE`）：
- **常规逐日表（8 类，`Voyage.event_weights` L512–572，总权重封顶 `MAX_EVENT_MASS = 0.90`）**：`STORM`、`PIRATE`、`CALM`、`CURRENT`、`MERCHANT`、`DISCOVERY`（与 `TREASURE` 共用同档权重）、`SHOAL`（仅傍岸）、`LOST`（仅生路）。
- **战时遭遇表（3 类，`Voyage._war_event` L630–658，优先于常规表抽取）**：`YUAN_PATROL`（1276-01 起）、`REFUGEE`（1276-01 起）、`REQUISITION`（1275-04 起）。
- **特殊条件触发（3 类，不进常规逐日表）**：`MUTINY`（`Fleet.gd:719`，士气 `≤ 18` 且冷却 `≤ 0`）、`BLOCKADE`（`Voyage.gd:691`，带米粮闯被围港外 `0.40` 概率）、`TREASURE`（酒馆 `treasure_leads` 命中 `near_ports` 时替换 `DISCOVERY`）。

### 1.2 14 类事件 3D 化逐条施工规格

> 触发节奏总控：在 `OpenSea3D.step_day_advance` 跨日（每 24 游戏小时）或近岸/海域检定时由新模块 `scripts/sea3d/Sea3DEventDirector.gd` 驱动，调用 `Voyage` 既有条件与结算函数。**互斥规则**：同一时间海面只激活 `1` 个主动操作事件；距目标港 `< 350m` 进港泊位区不刷阻挡事件；`Tab` 倍速在事件激活期强制降为 `1×` 并在结束后恢复。

| # | 旧事件 ID 与源码位置 | 旧概率与旧数值 | 3D 海面可见表现 | 玩家 3D 操作与判定窗口 | 做对后果 / 做错后果（与旧数值对齐） | 3D 触发频率 / 冷却 / 互斥 | 中文提示文案（出现 / 做对 / 做错） |
|---|---|---|---|---|---|---|---|
| 1 | `STORM` 风涛<br>`Voyage.gd:19,725` | 针路 `0.06 + 0.06×风力`（外洋 `×1.55`、傍岸 `×0.65`）；每船伤 `12×sev×甲×缝`、易碎货损、士气 `-int(8×sev)` | `SeaSky3D` 天色转暗铅灰、雨幕粒子起、`SeaOcean3D` 浪高 ×2.2、船前出现白浪墙 | **12 秒判定窗**：`S` 降到 `sail_gear ≤ 1`（半帆或落帆），同时 `A/D` 将船首转向**迎风偏斜 ±35° 内**稳住吃水 | **做对**：船体伤减免 70%（每船仅受 `3.6×sev` 轻伤）、易碎货 0 损、士气 `-1`。<br>**做错**（满帆横浪）：全额走 `Voyage._storm_event()` 原损（每船 `12×sev×甲×缝`、易碎货折损、士气 `-int(8×sev)`） | 每日检定，沿用 `W_STORM`；冷却 **2 日**；与 `CALM`/`SHOAL` 互斥 | 出现：`前头云脚压黑，白浪立起来了！快降帆，抢船头迎浪。`<br>做对：`帆降得及时，船头劈开大浪，舱底货箱没松动。`<br>做错：`满帆吃了一记横浪，船身剧晃，货舱传出瓷器碎响。` |
| 2 | `SHOAL` 浅滩<br>`Voyage.gd:34,42,944` | 傍岸 `0.07`/日；每船伤 `SHOAL_HULL=5.0`、当日进度 `×0.35`、士气 `-3` | 仅在 `sea_sdf > -360m` 近岸出现：水面变浑黄泛白沫、露出暗礁沙脊与浪花折线（3D 贴水警示环） | **10 秒判定窗**：`A/D` 转向外海（`sea_sdf` 向负值深水方向拉离 `> 80m`）或 `S` 降为半帆慢绕 | **做对**：无船体损伤、不丢士气，仅绕行多耗 0.1 日水粮。<br>**做错**（直撞浅滩区）：走 `Voyage._shoal_event()` 原损——每船伤 `5.0×甲×缝`、航速压至 `0.35×` 持续 15 秒、士气 `-3` | 近岸每日 `0.07`；冷却 **1 日**；深海不刷 | 出现：`水色发黄，前头有沙脊暗礁！速转舵往深水绕开。`<br>做对：`舵扳得巧，船腹擦着深水边滑过浅滩。`<br>做错：`船底闷响一声蹭上沙脊，船体受损，一时走不快。` |
| 3 | `CALM` 无风带<br>`Voyage.gd:21,760` | 针路 `0.06`（外洋 `0.04`、傍岸 `0.07`）；滞留 `delay=1` 日 | 海面变镜面低浪、帆布垂落、周边升起淡雾；船周 350m 外可见一块「起皱风带」（深蓝波纹区） | **18 秒判定窗**：`A/D` 寻向并驶入深蓝风带（或按 `W` 保持 `gear=1` 借摇橹慢挪出镜面区） | **做对**：提前吃回风信，仅耗 `0.35` 日水粮、士气 `+1`。<br>**做错**（滞留镜面区）：走旧效果——白耗 `1` 日水粮、航速压 `0.35×` 持续 20 秒 | 每日沿用 `W_CALM`；冷却 **3 日**；与 `STORM` 互斥 | 出现：`风歇了，帆布贴着桅杆不动。前侧海面有起皱风带，摇橹靠过去。`<br>做对：`船首钻进风带，帆面鼓了起来，没白白耗掉一整日。`<br>做错：`海面静得像油，船停在雾里耗了一整日水粮。` |
| 4 | `CURRENT` 顺流<br>`Voyage.gd:22,768` | 针路 `0.05`（外洋 `0.07`、傍岸 `0.03`）；`bonus=1`（多走半日路） | 海面刷出一条宽 90m、长 500m 的顺向带状流纹与漂浮海藻，罗盘旁标流向八方字 | **14 秒判定窗**：`A/D` 对准流纹驶入并按 `W` 升满帆（`sail_gear=2`），在流带内保持 ≥ 6 秒 | **做对**：30 秒内获得 `1.45×` 顺流加速（折合旧版多走半日路）、士气 `+1`。<br>**做错**（错过流带）：无惩罚，照常航行 | 每日沿用 `W_CURRENT`；冷却 **2 日** | 出现：`左前方现出一道顺流带，海藻顺水走得快！切进去挂满帆。`<br>做对：`吃住顺流，船尾白浪拉长，这一程能省下半日工夫。`<br>做错：`船偏出流带，水势渐平，只能照旧赶路。` |
| 5 | `LOST` 迷航<br>`Voyage.gd:36,44,954` | 生路（`!is_known_route`）：针路 `0.08`、外洋 `0.12`、傍岸 `0.05`；倒退 `0.55` 日、士气 `-3` | 浓雾压低能见度、罗盘针短暂晃动、目标港标暂时隐去；罗盘盘面标出「正针方位」闪点 | **15 秒判定窗**：`S` 降到半帆稳船，`A/D` 把船头回正至罗盘闪点（误差 `≤ 18°`）并保持 4 秒校准针盘 | **做对**：雾散标回，保住航向、仅士气 `-1`。<br>**做错**（超时未校准）：船自动偏航倒退约半日距离、士气 `-3`（对齐 `Voyage._lost_event()`） | 仅生路每日检定；冷却 **2 日**；已知针路不刷 | 出现：`海雾压下来，岸影不见了！降半帆，照罗盘闪点把船头扳正。`<br>做对：`针盘稳住了，雾缝里重新认出前头水路。`<br>做错：`船在雾里兜了一大圈，傍晚才认出旧礁，白白退了一截。` |
| 6 | `PIRATE` 不明船影 / 海寇<br>`Voyage.gd:20,779` | 针路 `0.06`（外洋 `×1.65`、傍岸 `×0.40`）；旧战力 `180–520` | `OpenSeaTraffic3D` 红帆敌船朝玩家切近（`AGGRO_DIST=420m`），带尾浪与红标距 | **实操追逃窗**（`420m → 148m`）：可借风转舵甩出 `> 520m` 脱身；若被追进 `148m` 则弹「即刻接战 / 抢风硬脱」 | **甩开**：安全脱身，无损耗。<br>**接战**：走 §2 动态规模 + 正常海战与 `AfterAction`。<br>**顶风硬脱**：走现行 `evade_encounter()`（水粮各 `-15`、士气 `-3`） | 由 `OpenSeaTraffic3D` 结合每日海域风险刷新；脱战后同接触冷却 **30s** | 出现：`远海红帆贴着浪头切过来了，是海寇快船！趁风转向，或准备接战。`<br>做对：`借着侧风拉出船距，贼船追不上，渐渐落在了后头。`<br>做错：`没能甩开，贼船抢到近前，两舷已经看得见刀光。` |
| 7 | `MERCHANT` 海上相逢<br>`Voyage.gd:23,832` | 针路 `0.04`（外洋 `0.03`、傍岸 `0.05`）；50% 收货、32% 卖货、18% 行情传闻 | `OpenSeaTraffic3D` 白帆商船（`merchant_01/02`）鸣锣缓行，带绿标距 | 玩家自主靠近至 `< 175m` 并按 `F` 喊话（不靠近则擦肩而过，不强制弹窗） | **靠拢按 F**：复用 `Voyage._merchant_event(from_id)` 的收货/卖货/行情（含 `GameState.note_rumor`）及现有 120 钱补水粮选项。<br>**不理会**：无损继续航行 | 生态常驻 2 艘，每艘交互后冷却 **2 日** | 出现：`右舷有一条白帆商舶缓行，靠过去按 F 可问行情、换货或补水。`<br>做对：`隔舷谈妥了价钱与港上风声，各自吹螺收帆分开。`<br>做错：（无失败态，错过仅正常续航） |
| 8 | `DISCOVERY` 岸影发现<br>`Voyage.gd:24,999` | 针路 `0.03`（外洋 `0.008`、傍岸 `0.08`）；费 1 日勘见记入册子 | 近岸海面出现金色礁标/古塔/白鸥盘旋点（3D 地标柱 + 光圈），限 `_discovery_candidates` 非空时生成 | 玩家自主转舵靠近 `< 160m`、按 `S` 降到 `gear=0` 停船并按 `E` 放小艇勘察（过距 `> 900m` 自动消散） | **停船按 E**：推进 1 日水粮、`GameState.record_discovery(did)` 记入册子（回市舶司呈报领赏）。<br>**绕过**：无损耗 | 近岸每日检定，同程同一发现不重刷（沿用 `_shore_seen_this_voyage`） | 出现：`左舷岸边白鸥成群，像是图上未记的旧地！靠拢停船按 E 放艇勘察。`<br>做对：`小艇量清了水深地貌，已记入海册，回市舶司可请赏格。`<br>做错：（未靠拢则船过雾合，留待下回再寻） |
| 9 | `TREASURE` 酒馆线索寻访<br>`Voyage.gd:984` | 与 `DISCOVERY` 同档权重，仅当 `GameState.treasure_leads` 命中 `near_ports` | 近岸岩澳浮出带红布浮标/沉船残桅的 3D 标记点 | 同 `DISCOVERY`：靠近 `< 160m`、降速至 `gear=0` 按 `E` 放小艇打捞/寻访 | **停船按 E**：推进 1 日、走既有宝物获取结算（移出 `treasure_leads`、记入 `treasures_owned`）。<br>**绕过**：线索保留，不丢失 | 同程同一线索只刷 1 次 | 出现：`岸澳外露出一截旧浮标，正合酒馆听来的线索！靠拢停船按 E 寻访。`<br>做对：`水手从岩缝里起出旧匣，照线索得了这件器物。`<br>做错：（未停船则线索仍留在册，后程可再寻） |
| 10 | `MUTINY` 闹舱 / 哗变<br>`Voyage.gd:1027`、`Fleet.gd:58,719` | 不进随机表；`morale ≤ 18` 且 `mutiny_cooldown ≤ 0` 且 `_crew_can_leave()` | 船上响起喧哗、甲板火光闪红、船舵变沉（强制自动降帆至 `gear=0` 停船） | **即时停船处置**：弹出 3 选 1 决断条（复用 `Fleet.resolve_mutiny`：散钱 / 放人 / 压服），处理完毕方可再升帆 | 散钱：`max(80, crew×4)` 钱，士气 `+24`；放人：走 `10%` 水手与 `8%` 货，士气 `+20`；压服：需战力 `≥ 60` 得士气 `+10`，败则失 `15%` 水手与 `12%` 货（冷却 `5` 日） | 严格沿用 `Fleet.MUTINY_LINE=18`、`MUTINY_COOLDOWN_DAYS=5` | 出现：`舱里水手围到桅下，桨横在舷边不肯拉帆！船已停住，必须立刻决断。`<br>做对：`闹舱平息下来，水手回到各自位子，重新听令升帆。`<br>做错：`压服不住，几名水手抢了小艇与舱货散去，船上人心更冷。` |
| 11 | `YUAN_PATROL` 元军哨船<br>`Voyage.gd:650,683`、`SeaChart.gd:2713` | `now >= "1276-01"` 且 `fallen` 海域 `0.06`/日（同程受检一次后不再拦） | `OpenSeaTraffic3D` 刷元军黑旗三艘编队（`patrol_01` 视觉扩为 1 主 2 翼）贴航线拦截 | 追入 `180m` 时可按 `S` 落帆停船按 `F` 受检、按 `A/D+W` 抢风甩开，或直接接战 | **落帆受检**：走 `SeaChart._on_patrol_submit`（有违禁则全没收 + 罚 `60..400` 钱 + 士气 `-6`；无违禁士气 `-2` 放行，标 `war_event_settled`）。<br>**接战**：走 §2 动态规模 + `AfterAction` | 同程已受检则冷却至本程结束；1276 前不刷 | 出现：`三条元军哨船从雾里斜插过来，喊着大元巡海落帆受检！停船按 F 受检，或接战脱身。`<br>做对：`引目验过，对方盖了陌生印记挥手放行，保住了船货。`<br>做错：`舱底违禁被翻个底朝天，货遭起获，又罚了一笔银钱。` |
| 12 | `REFUGEE` 难民船<br>`Voyage.gd:653,716`、`SeaChart.gd:2747` | `now >= "1276-01"` 且 `besieged|fallen` 海域 `0.05`/日 | 海面漂来一条低舷超载渔船，船头有人挥白布/儒衫、冒微弱烟柱 | **玩家自主靠拢**（`< 160m` 按 `E` 弹出「接人上船 / 分给水米 / 不停」；若直接高速驶过 `> 450m` 未理会则按「不停」计） | **接人**：水粮各 `-20%`、名声 `+4`、士气 `+3`。<br>**分水米**：水粮各 `-10%`、名声 `+1`。<br>**驶过不停**：士气 `-3`（与 `SeaChart._on_refugee_*` 完全一致） | 战区海域每日 `0.05`；冷却 **3 日** | 出现：`前头一条超载渔船在浪里打横，甲板上有人挥着湿透的儒衫求水！靠拢按 E 处置。`<br>做对：`递过水米（或接人上船），老人握着船舷久久没松手，船上人心更齐。`<br>做错：`船头没停，甲板上水手都没说话，舵工朝海里啐了一口。` |
| 13 | `REQUISITION` 战时征船<br>`Voyage.gd:656,674`、`SeaChart.gd:2657` | `now >= "1275-04"` 且宋土战区港 `0.05`/日（同程记名后不再征） | 挂宋官旗的绿袍官船鸣鼓靠近，拉起拦航旗号 | 靠近 `< 180m` 按 `F` 回应（交最小船 / 塞钱记「已征」 / 趁夜熄灯逃）；或在 `420m→180m` 间凭操船甩出 `> 520m` | **甩开**：无罚脱身。<br>**交船**：失最小船、名声 `+6`、士气 `-4`。<br>**塞钱**：扣 `_requisition_bribe_cost()` 保船。<br>**逃跑失败**：罚 `80..25%` 钱、名声 `-4`、士气 `-5`（复用 `SeaChart._on_requisition_*`） | 同程已记名则不再刷；1275-04 前不刷 | 出现：`一条挂宋官旗的哨船横过航道，船头绿袍小官亮出征船文书！靠拢按 F 应对，或转舵避开。`<br>做对：`打点妥当（或借风甩脱），船队一条没少，照旧赶路。`<br>做错：`没能甩开官船，册上记了「抗征」二字，当场挨罚。` |
| 14 | `BLOCKADE` 闯封锁拦港<br>`Voyage.gd:691–713` | 带米粮进被围港外 `BLOCKADE_PATROL_CHANCE = 0.40`；`1` 海鹘 + `2` 快船 `yuan_patrol`，战力 `320–760` | 距被围港 `500m` 外港道口横列 3 艘元军拦港船（红旗封口，肉眼可见封锁线） | 玩家可选择**掉头回航**（驶离港外 `> 700m`）或**直接冲线接战**（穿入 `200m` 触发海战） | **冲线打赢**：记名声（每百件米 `+1`，封顶 `RUN_FAME_MAX`）并开放按 `E` 入港。<br>**掉头**：保留船货另寻他港。<br>**打输**：走 §2 战败结算 | 仅带米粮接近 `besieged` 港外触发，单程 1 次 | 出现：`港外横着三条元军拦港船，封死了进港水道！要么冲过去硬闯，要么趁早掉头。`<br>做对：`撕开封锁线冲进港外泊位，一船米粮稳稳送到城下。`<br>做错：`没冲破拦港阵线，船队受创被迫退离港外。` |

### 1.3 与 `data/event_net.json`（24 条事件网）的防冲突与去重口径
1. **阶段物理隔离**：`data/event_net.json` 24 条事件严格只在 `PortSessionController._on_enter_port()` **抵港时**评估（单次抵港 `≤ 1` 条）；本节 14 类 3D 海上事件严格只在 `Fleet.at_sea == true` **航行中**由 `Sea3DEventDirector.gd` 评估，**零触发重叠**。
2. **状态共享去重**：
   - `OpenSea3D.gd` 每日刷新 `Economy.sea_here`（按船当前经纬度取最近港 ID），使 `Voyage._war_event` 与 `event_net.json` 读取同一套战况与地域。
   - 3D 中已受检的 `YUAN_PATROL`、已记名的 `REQUISITION`、已勘见的 `DISCOVERY`/`TREASURE` 直接回写 `Voyage.settle_war_event()`、`GameState.record_discovery()` 与 `_shore_seen_this_voyage`，即使玩家中途切回旧海图快航也不会重复触发。
   - 商船传闻通过 `GameState.note_rumor()` 写入同一张 45 日传闻表，与 `event_net.json` 行情波动共用 `Economy.gd` 封顶钳制。

---

## 2. 3D 遭遇规模公式与战后处置回流

### 2.1 现行写死位置核查
- `scripts/sea3d/OpenSea3D.gd:1134–1137`：`engage_encounter()` 中写死 `"power": 280.0`、`"player_power": 400.0`。
- `scripts/sea3d/OpenSea3D.gd:1181–1189`：`_restore_after_battle()` 中打赢写死 `money + 180`、无战后处置；打输写死 `teleport_near_port("quanzhou", Vector2(80, 80))`。
- `scripts/sea3d/OpenSeaTraffic3D.gd:10–12`：`patrol_01` 写死 `count: 1`（旧海图 `PATROL_ENEMY` 为 `count: 3`）。

### 2.2 动态敌方规模公式与上下限（替换写死的 280 / 400）

1. **玩家战力 `player_power`**：严禁再写死 `400.0`，统一调用共享公式（同 `SeaChart.gd:2236` `_fleet_power()` 与 `ChapterFlowController.gd:418`）：
   `player_power = max(120.0, Σ_ship (durability * 0.5 + crew * 4.0 + cannons * 25.0 + armor_level * 30.0))`
2. **敌方战力 `enemy_power` 计算公式**（抽入新共享模块 `scripts/combat/SeaBattleBridge.gd`）：
   `base = 220.0`（海寇）或 `340.0`（元军哨船 / 闯封锁）
   `enemy_power = clampf((base * sea_risk * era_mul + fame_term) * fleet_adapt, P_MIN, P_MAX)`
   - **海域风险系数 `sea_risk`**（按 `Economy.sea_here` 所在海域取）：
     - 近海熟路（`xinghua` / `xinghua_harbor` / `quanzhou` / `fuzhou` / `zhangzhou` / `wenzhou`）：`0.90`
     - 中海商道（`mingzhou` / `penghu` / `guangzhou` / `ryukyu`）：`1.10`
     - 远洋高危（`jeju` / `hakata` / `kagoshima` / `champa`）：`1.28`
   - **年代时局系数 `era_mul`**（1274–1279 乱世递增）：
     - `year <= 1273`：`1.00`；`1274–1275`（文永之役 / 襄阳陷后）：`1.12`；`1276–1277`（临安陷 / 泉州降元）：`1.25`；`1278–1279`（崖山前夕）：`1.35`。
   - **名声项 `fame_term`**：`min(140.0, GameState.fame * 1.4)`（树大招风，但封顶防滚雪球）。
   - **船队自适应 `fleet_adapt`**（防开局小艍船被秒、也防后期大舰队割草）：`clampf(0.75 + player_power / 1200.0, 0.85, 1.35)`。
   - **硬上下限**：海寇 `[180.0, 560.0]`（对齐旧 `180–520` 上沿微扩至大后期）；元军哨船 / 闯封锁 `[320.0, 760.0]`（与 `Voyage.BLOCKADE_POWER_MIN/MAX` 及 `SeaChart._on_fight_patrol` 完全一致）。
3. **敌船编组艘数与红线守卫**：
   - 海寇：`enemy_power < 300` 刷 `2` 艘 `pirate_boat`；`≥ 300` 刷 `3` 艘 `pirate_boat`（`OpenSeaTraffic3D` 的 `pirate_01/02` 进战时由此动态定艘，不再固定 1 艘）。
   - 元军哨船：固定 `3` 艘（`PATROL_ENEMY`: 3× `sea_falcon` 挂 `sprite: yuan_patrol`）；闯封锁用 `Voyage.BLOCKADE_PATROL`（1 `sea_falcon` + 2 `pirate_boat` 挂 `yuan_patrol`）。
   - **三条已拍板约束零破坏**：
     - **V0928-8（首轮 0 沉）**：沿用 `WorldMap.gd` `COMBAT_FIRE_DELAY` 错峰开火与 `ENEMY_SCALE_MIN/MAX` 钳制，开局小艍船 60 局首轮沉船必为 `0`。
     - **`EscortWing.MAX_ON_FIELD = 8`**：同场 `1旗舰 + 护航(≤3) + 敌船(≤3) ≤ 7 ≤ 8`，绝不越线。
     - **V0928-10（夺船命名）**：沿用 `Fleet.add_ship` + `Fleet.settle_prize`（单艘不编号，同名两艘以上「・甲」「・乙」）。

#### 实算样例表

| 场景 | 敌类 | `sea_risk` | `era_mul` | 名声 | `player_power` | `fleet_adapt` | 实算 `enemy_power`（钳制后） | 编组 |
|---|---|---:|---:|---:|---:|---:|---:|---|
| 1258 开局小艍船・泉州近海 | 海寇 | 0.90 | 1.00 | 0 | 160 | 0.883 | **180**（触底 180） | 2× 快船 |
| 1265 中福船・澎湖商道 | 海寇 | 1.10 | 1.00 | 30 | 420 | 1.100 | **312** | 3× 快船 |
| 1274 远洋福船・博多外海 | 海寇 | 1.28 | 1.12 | 60 | 680 | 1.317 | **526** | 3× 快船 |
| 1276 降元泉州・中海 | 元军哨船 | 1.10 | 1.25 | 50 | 500 | 1.167 | **627** | 3× 元哨船 |
| 1279 满编大舰队・占城外海 | 元军哨船 | 1.28 | 1.35 | 100 | 960 | 1.350 | **760**（封顶 760） | 3× 元哨船 |

### 2.3 战后处置回流方案（3D 遇敌接回正常结算链）

- **旧海图实码结算链（已核实）**：
  1. `SeaChart.gd:2292` `_on_battle_result(outcome, data)`：按 `win` / `lose` / `flee` / `disengaged` 分别走 `_spoil_by_outcome(data, fled_only)`（读 `combat_phases.json` 分赃规则）、`GameState.add_fame(3)`、士气、护航折损 `_EscortWing.settle_note(data)`、旗舰移交 `_flagship_handoff()`。
  2. `SeaChart.gd:2471` `_after_action_offer(outcome, data)`：胜局时调 `AfterAction.choices_for(outcome, data)`（押船 / 救人 / 俘虏 / 索赎 / 追击）+ `LandingRaid.choices_for(outcome, src, port)`（宋土沿海海寇可登岸剿寨）→ 挂 `CombatLetterbox.attach_after_action(host, choices, callback)` → 玩家按「收拾停当」后走 `_on_after_action_done` 逐项落账。
- **3D 亲航接线方案（抽共享 `scripts/combat/SeaBattleBridge.gd`）**：
  - **入战（`OpenSea3D.engage_encounter`）**：调 `SeaBattleBridge.build_pending_battle(contact, sea_here, sea_name, wind_bearing, serial)` 写入 `GameManager.pending_battle`（带 `source: {scene: "open_sea_3d", event: "pirate"|"yuan_patrol"|"blockade", contact_id, port: sea_here}`）。
  - **出战结算（`OpenSea3D._on_encounter_battle_finished(outcome, data)`）**：
    1. 先移除 `SeamlessBattleWorldMap`、恢复 `_Switches.set_on("combat_3d_stage", _saved_3d_switch)`、清空 `pending_battle`。
    2. 调用 `SeaBattleBridge.settle_outcome(outcome, data, src, sea_here)` 执行完全等同旧海图的赏银/名声/货损/护航/旗舰移交账，返回摘要文案 `summary_lines`。
    3. 若 `outcome == "win"` 且 `AfterAction` + `LandingRaid` 返回非空 `choices`：在 `OpenSea3D` 顶层 `CanvasLayer` 上挂 `CombatLetterbox.attach_after_action(self, choices, _on_3d_after_action_done.bind(choices, data, cid))`；**卡片未确认前保持 `ship.manual_control = false`、暂停时间流逝**。
    4. 卡片确认（或无卡可挂）后：应用 `SeaBattleBridge.apply_after_action(chosen, choices, data)` → 移出该 `cid` 敌船 → 恢复 3D 世界可见、恢复 `rig_cam.make_current()`、把摘要写进 HUD 通知条与航海日志、恢复手动操船。
- **边界情况处理**：
  - **撤退（`flee` / `disengaged`）**：保留夺船记录（若有）、`set_contact_cooldown(cid, 45.0)` 并把该敌船推离玩家 `350m` 防出战立刻再撞；脱战失败按 `SeaChart` 扣 `30×甲` 船体与 `18%` 舱货，不瞬移回港。
  - **旗舰沉但护航犹存**：执行 `flagship_handoff()` 移交旗舰，更新 `SeaShip3D` 外观并原地继续（不再强制瞬移泉州）。
  - **全队耐久归零（全灭）**：按 `SeaChart` 清空货舱，**改送回最近可达友港外口**（若无则回退 `quanzhou`），恢复最低耐久 `25%` 以便玩家进港修船，不再写死一律送泉州。
  - **夺船满员 / 派不出押船人手**：走 `AfterAction` 既有「押船 / 放漂」逻辑（`boarded_drifted` 从名册尾摘除夺船），不会超员崩账。

---

## 3. 序章 31 幕连续播放设计（`data/scenes.json`）

### 3.1 数量核实
经读取 `e288b26a` `data/scenes.json` 序章前 31 幕（`cg_title` ～ `cg_choice_land`）：
- **单按钮幕：27 幕**（与 Hano 来信及审计报告 **完全一致**）。
- **双选项幕：4 幕**（`10. cg_narrate_table_5`、`14. cg_veteran_3a`、`26. cg_ana_speak_3`、`29. cg_decision`）。
- 配音核对：`vo/catalog.json` 当前尚未录入序章台词（全 31 幕 `vo=-`），但须在连播器里预留 `VoiceLines.is_playing()` 锁——待 P0 补录落地后自动等本句播完再加 `0.6s` 缓冲翻页，绝不抢音截断。

### 3.2 序章 31 幕逐幕连播处置清单

| # | 幕 ID | 现按钮数 | 字数 | 连播分类 | 停顿 / 衔接与例外说明 |
|---|---|---:|---:|---|---|
| 01 | `cg_title` | 1 | 30 | **不可连播（开卷门）** | 标题入场第一屏，保留「推开草帘，听外头潮声」点击启动仪式感，点下后开启自动连播。 |
| 02 | `cg_world_north` | 1 | 31 | 直接连播 | 黑底题卡；自动停顿 `3.2s`（点击/空格随时快进）。 |
| 03 | `cg_world_east` | 1 | 30 | 直接连播 | 黑底题卡；自动停顿 `3.2s`。 |
| 04 | `cg_world_south` | 1 | 29 | 直接连播 | 黑底题卡；自动停顿 `3.2s`。 |
| 05 | `cg_world_west` | 1 | 32 | 停顿衔接 | 四方题卡收束，淡入酒棚前停顿 `3.8s`（含 `0.6s` 暗场呼吸，落雨声起）。 |
| 06 | `cg_narrate_table` | 1 | 79 | **转场停顿** | `cg=fade` 切入酒棚内景大图，设 `0.8s` 淡入后再开始计时（共 `5.2s`）；取消底栏单按钮，改点击画布/空格翻页。 |
| 07 | `cg_narrate_table_2` | 1 | 78 | 直接连播 | `4.8s`；酒棚三物展开。 |
| 08 | `cg_narrate_table_3` | 1 | 103 | 直接连播 | `5.8s`；字数偏长，按字数公式足额给时。 |
| 09 | `cg_narrate_table_4` | 1 | 76 | 直接连播 | `4.8s`。 |
| 10 | `cg_narrate_table_5` | **2** | 104 | **不可连播（微抉择 A）** | 暂停连播，显示两选项（先收货引 / 先压稿纸）；选后自动恢复连播。 |
| 11 | `cg_veteran` | 1 | 33 | 停顿衔接 | 老兵开口切换说话人，前置 `0.5s` 气口 + `3.2s`。 |
| 12 | `cg_veteran_2` | 1 | 55 | 直接连播 | `4.0s`。 |
| 13 | `cg_veteran_3` | 1 | 65 | 直接连播 | `4.4s`（若播 P0 语音则以音长 + `0.6s` 为准）。 |
| 14 | `cg_veteran_3a` | **2** | 58 | **不可连播（微抉择 B）** | 暂停连播，显示两选项（问巡船 / 问淮西）；选后恢复连播。 |
| 15 | `cg_veteran_4` | 1 | 58 | 直接连播 | `4.2s`。 |
| 16 | `cg_veteran_5` | 1 | 53 | 直接连播 | `4.0s`。 |
| 17 | `cg_veteran_6` | 1 | 52 | 停顿衔接 | 老兵趴柜收场，补 `0.8s` 静音停顿转入退潮静场（共 `4.6s`）。 |
| 18 | `cg_wine_shed` | 1 | 37 | 直接连播 | `3.4s`；潮声垫底。 |
| 19 | `cg_wine_shed_2` | 1 | 44 | 直接连播 | `3.6s`。 |
| 20 | `cg_wine_shed_3` | 1 | 50 | 直接连播 | `3.8s`。 |
| 21 | `cg_wine_shed_4` | 1 | 45 | 直接连播 | `3.6s`。 |
| 22 | `cg_wine_shed_5` | 1 | 36 | 停顿衔接 | 更漏将近，留 `0.8s` 停顿接阿那掀帘脚步声（共 `4.2s`）。 |
| 23 | `cg_ana_enter` | 1 | 86 | 停顿衔接 | 阿那破门切入，播雨声/帘响，停顿 `5.2s`。 |
| 24 | `cg_ana_speak` | 1 | 81 | 直接连播 | `5.0s`（或等 VO 播完 + `0.6s`）。 |
| 25 | `cg_ana_speak_2` | 1 | 109 | 直接连播 | `6.0s`（或等 VO 播完 + `0.6s`）。 |
| 26 | `cg_ana_speak_3` | **2** | 93 | **不可连播（微抉择 C）** | 暂停连播，显示两选项（问箱底 / 问船股）；选后恢复连播。 |
| 27 | `cg_servant_enter` | 1 | 79 | 停顿衔接 | 家丁撞帘入棚，雷雨声起，停顿 `5.0s`。 |
| 28 | `cg_servant_speak` | 1 | 83 | 停顿衔接 | 家丁递策题后留 `0.8s` 压场（共 `5.6s`），自然落进最终抉择。 |
| 29 | `cg_decision` | **2** | 125 | **不可连播（主线分叉）** | 永久停在选项界面直至玩家抉择（货引出海 / 策题回祠堂）。 |
| 30 | `cg_choice_sea` | 1 | 86 | **不可自动跳过（收束口）** | 仅留点击/空格进入 `sea_path_start`（给 `5.2s` 后亮「踩进雨里 · 点击继续」淡字提示，不强制切走，避免玩家没看完就被拉进港页）。 |
| 31 | `cg_choice_land` | 1 | 124 | **不可自动跳过（收束口）** | 同 30，留点击/空格进入 `scholar_path_start`（「掀帘上马 · 点击继续」）。 |

> **汇总**：27 幕单按钮中，**24 幕接入连播**（16 幕直接连播 + 8 幕带短停顿/转场衔接），**3 幕单按钮保留手动点击确认**（`01. cg_title` 开卷门、`30. cg_choice_sea`、`31. cg_choice_land` 收束口），**4 幕双选项必停**。开局玩家点击次数由 31 次降至 **7 次**（1 开卷 + 3 微抉择 + 1 主分叉 + 1 收束 + 若干主动快进）。

### 3.3 连播交互规则（`SceneRunner.gd` 施工口径）
- **自动推进公式**：`hold_sec = clampf(1.8 + chars * 0.042, 3.0, 6.8) + transition_pad`；若本幕正在播 `VoiceLines`，必须满足 `elapsed >= vo_duration + 0.6` 才翻页。
- **画布直点 & 空格快进**：连播幕**隐藏原底部单选项按钮**，在右下角显示极淡一行提示「`自动播映中 · 点击/空格翻页 · H 回看 · Esc 跳过至抉择`」；点击画布任意处或按 `Space`/`Enter` 立刻翻下一幕（若在打字机阶段先一帧出全字，再点翻页）。
- **暂停 / 开关**：按 `P` 或点右上角「自动：开/关」可随时切为纯手动点击翻页（仍无巨型选项按钮，仅点画布翻页）。
- **回看（`H` / 滚轮上翻）**：在连播过程中维护本序章已播幕列表（只读历史弹层），随时可翻看前几句，不回退旗标。
- **跳过（长按 `Esc` 1 秒或点右上角「跳至抉择」）**：直接跳到下一处未完成的多选项幕（`10 → 14 → 26 → 29`），绝不跳过任何抉择，且默认不丢 `06` 的 `objective` 设定。
- **Headless / 自动化门禁兼容**：当 `DisplayServer.get_name() == "headless"` 时禁用自动计时推进，保持 `SceneRunner` 既定 `choices[0]` 同步可调，确保 `smoke` / `story` 等 36 条既有门禁 0 回归。

---

## 4. 给 dsh 的并发施工切分与通玩验收清单

### 4.1 并发工作包切分表（同一批次独占文件零交集）

| 工作包 | 施工内容 | 独占可改文件 | 只读依赖文件 | 禁止触碰（热点锁） | 批次与合入序 |
|---|---|---|---|---|---|
| **WP-S1** | 共享海战桥接器（动态规模公式 + `AfterAction`/`LandingRaid` 复用结算 + 边界处置） | `scripts/combat/SeaBattleBridge.gd`（新建）、`tools/qa_sea3d_battle_bridge_probe.gd`（新建） | `scripts/SeaChart.gd`、`scripts/combat/AfterAction.gd`、`scripts/combat/LandingRaid.gd`、`scripts/core/Fleet.gd`、`scripts/core/Voyage.gd` | `Main.gd`、`OpenSea3D.gd`、`SeaChart.gd` | **第 1 批（并发）** |
| **WP-S2** | 3D 海上事件导演器（14 类事件 3D 表现、判定窗、冷却互斥、与 `Voyage`/`event_net` 去重） | `scripts/sea3d/Sea3DEventDirector.gd`（新建）、`scripts/sea3d/Sea3DEventVisuals.gd`（新建）、`tools/qa_sea3d_events_probe.gd`（新建） | `scripts/core/Voyage.gd`、`scripts/core/Fleet.gd`、`scripts/core/Economy.gd`、`scripts/sea3d/SeaOcean3D.gd`、`scripts/sea3d/SeaSky3D.gd` | `Main.gd`、`OpenSea3D.gd` | **第 1 批（并发）** |
| **WP-S3** | 序章连播控制器与交互（24 幕自动推进、空格/点击、回看、跳过至抉择、VO 锁、headless 旁路） | `scripts/controllers/SceneRunner.gd`、`data/scenes.json`（仅序章可选补 `autoplay_pad` 元数据，不改文案）、`tools/qa_prologue_autoplay_probe.gd`（新建） | `scripts/audio/VoiceLines.gd`、`scripts/ui/UiTheme.gd` | `Main.gd`、`OpenSea3D.gd` | **第 1 批（并发）** |
| **WP-S4** | 3D 亲航主场景接线（挂 `Sea3DEventDirector` + 接 `SeaBattleBridge` 替换 `280/400` 与 `+180` + `OpenSeaTraffic3D` 敌编队同步） | `scripts/sea3d/OpenSea3D.gd`、`scripts/sea3d/OpenSeaTraffic3D.gd`、`scripts/sea3d/OpenSeaEntry.gd` | `SeaBattleBridge.gd`、`Sea3DEventDirector.gd` | `Main.gd`、`SeaChart.gd` | **第 2 批（依赖 S1/S2）** |
| **WP-S5** | 旧海图复用 `SeaBattleBridge` 去重（可选精简，保证两条航行路线账目 100% 同源） | `scripts/SeaChart.gd` | `SeaBattleBridge.gd` | `Main.gd`、`OpenSea3D.gd` | **第 2 批（可与 S4 并发）** |
| **WP-S6** | 热点单口收口（默认出航改道进 3D + 搬出 `Main.gd` L2022+ 坊市/3D 接线使其回到 `≤ 2,000` 行 + 编译/门禁登记） | `scripts/Main.gd`、`scripts/controllers/ShoreController.gd`、`scripts/controllers/TownSeaBridgeController.gd`（新建）、`tools/godot_compile_check.gd`、`docs/GATES.md` | 全部上游 WP 稳定接口 | 不与其他改代码 WP 并发 | **第 3 批（单口收尾）** |

### 4.2 通玩验收量化检查清单（施工后实测打勾）

| # | 验收项 | 量化通过标准 | 验证手段 |
|---|---|---|---|
| 1 | 默认出航入 3D | 泉州港岸带主按钮与坊市「出港」均直入 `OpenSea3D.tscn`；`M` 舆图内「切往旧海图快航」仍可用 | 有窗口实测 + `qa_port_doors_probe` |
| 2 | 14 类事件 3D 覆盖 | `Sea3DEventDirector` 单元测试覆盖全部 14 个 `Voyage.EventKind`；做对/做错数值 100% 符合 §1.2 表；`Tab` 倍速在事件期必压回 `1×` | `qa_sea3d_events_probe.gd` |
| 3 | 与 `event_net.json` 零冲突 | 3D 航行中不触发 `event_net.json`；已受检 `YUAN_PATROL`/已记名 `REQUISITION` 切回旧海图不再重复拦截 | `qa_sea3d_events_probe.gd` |
| 4 | 写死 280/400/180 清零 | `grep` `OpenSea3D.gd` 不再出现 `280.0`/`400.0` 写死战力与 `+ 180` 固定赏银；5 组样例表实算误差 `= 0` | `qa_sea3d_battle_bridge_probe.gd` |
| 5 | 三条海战红线守住 | V0928-8 三艘元军哨船首轮沉船 `= 0 / 60`；同场总船数 `≤ 8`；V0928-10 夺船单艘无编号、多艘「・甲/・乙」 | `godot_story_check.gd` + `qa_pirate_boat_probe` |
| 6 | 3D 战后处置闭环 | 3D 赢海战后正常弹出 `AfterAction` 卡（押船/救人/俘虏/索赎/追击/剿寨），确认后落账并返回 3D 原位续航；战败护航移交或退回最近可达友港 | 有窗口通玩 + `qa_sea3d_battle_bridge_probe.gd` |
| 7 | 序章连播体验 | 27 幕单按钮中 24 幕无底部按钮自动连播，4 幕双选项必停；空格快进、`H` 回看、跳至抉择均正常；开局至进港最少点击次数 `≤ 7` | 有窗口实测 + `qa_prologue_autoplay_probe.gd` |
| 8 | 架构与全量门禁 | `Main.gd` 行数 `≤ 2,000`；`check_copy_hygiene.py --strict` 退出 `0`；既有 36 条必跑门禁全绿 | 必跑门禁全集 + `wc -l scripts/Main.gd` |
