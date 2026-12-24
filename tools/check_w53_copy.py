#!/usr/bin/env python3
"""lane w53-10 文案钉：玩家可见串的禁写样（错字 / 排版 / 占位符 / 半角标点 / 配对）。

实锤（wave53-10 一二轮撒网+实跑 dump 探针 35 页 3063 条零红结论上钉）：
  一、玩家面「帐」当「账」——Main.gd:2319「先结了前帐罢」是唯一账务义「帐」误写样
      （其余 11 处「帐」全是军帐/营帐正当用法，见 check_symbols / qa_letterbox_copy）。
  二、状态增减半角连字符——GameState.gd:1093/1094「名声 -1」与 SeaChart:1701/1767
      「名声 −4 / 士气 −3」全宽形不统一。
  三、漏填 %s/%d/%f 占位符——玩家面 CJK 字符串字面量剩 %s/%d/%f 形时必为漏填
     （w53-10 二轮 35 页 3063 条实跑 dump 与静态撒网都零有此形）。

扩钉（不落纸易回潮的五类）：
  A. 漏填「{name}」占位符（{主角} 是 CharacterArt.gd fill_names 合法占位，放白名单；
     其它 {name} 玩家面串里出现即回潮）。news.json 的 {target_name}/{player_name}
     由 GameState.gd:447 运行时替换，也是合法占位，白名单。
  B. 「」《》（）『』四种配对不齐（按每行字符串逐行判；跨行字符串多行 CJK 用段聚合）。
  C. CJK 字符串里夹半角逗号/句号/问号/叹号（,,..?!），以及串尾半角标点。
  D. 中文 context 里的半角括号 (…)——gd 玩家面全用全角（…），此处只判两 CJK 间半角。
  E. 玩家面 UI 串里的纯 ASCII 调试字样（TODO / FIXME / XXX / DEBUG / placeholder）。
  F. 同一事物一个叫法（三轮）：玩家面串里出现 TERM_VARIANTS 左列即回潮，右列是全作通行的叫法。
     名声——船籍簿「名声　%d」、贡院 / 行会 / 委办毁约同；市舶司页与委办细则曾写「声名」。
     海商信用——船籍簿「海商信用　%d」、行会正文同；同页入行工席曾写「商誉」。
     硫黄——新闻「硫黄禁出海」、崖山「把粮与硫黄交上去」、萨摩横幅「硫黄所出」；牙行货名曾写「硫磺」。
     签——「籖」是「籤」的异体，简体正文只写「签」（新闻「太学签榜」曾夹此字）。
     蒲家留意（五轮）——船籍簿「蒲家留意　%d」、市舶司页「蒲家留意 %d　尚无人留意」；市舶司小吏的疏通笺
     曾写「关注　减 15」（「关注」是开发文档里的叫法，玩家面没有这个数）。
  G. 增减号后面要有数（三轮）：「名声 +」「士气 −」这类只有正负号没有数目的串即红；
     海图事件钮文写「（名声 +N）」的，按下去的处理函数须真是 GameState.add_fame(N)（旧写法 GameState.fame += N 也认）。
     （征船「交出一条船（名声 +）」曾缺数，实加 6。）
  H. 一个人不说「有的…有的…」（三轮）：跳年摘要「没有再上船」须经 GameManager.crew_left_line
     （单人「不知是回了乡，还是上了别家的船」/ 多人「有的回了乡，有的上了别家的船」），
     skip_years 里不得再内联多人句；两种说法的字面由 godot_story_check 判。
  I. 上屏的每个字都要在正文字库里（四轮）：标题字（马善政）、海图名（朱雀仿宋）缺字都回落到文楷子集
     assets/fonts/LXGWWenKai-Medium.ttf，文楷子集再缺就由引擎落到系统字体——同一句里单单一个字换了
     字形（没有 CJK 字体的机器上是豆腐块）。子集由 tools/art/subset_fonts.py 按仓库全文生成，此后新添的字
     不重跑就缺：海图「不明船影」的「瞭望手」（cdbdb66 依通用规范汉字表改「瞭」）与弹道表的「砲」「毬」曾如此。
     纯标准库读字库 cmap，逐字核上屏串：gd 字符串字面量、data/*.json 文本值（跳过 /meta 与出处 / 引文 / 注记类键；
     人物原稿不读，人物志文本层 characters_codex.json 整份核）、场景 text 属性。缺字就重跑
     subset_fonts.py（--download 取上游原版）。
  J. 海战上屏文案不用叹号（四轮）：data/combat_phases.json 的 meta.copy_style 立的规矩「纪实短句，不用叹号」，
     管海战场景与船（WorldMap / Ship / PirateShip / Cannonball）、scripts/combat/、scripts/ui/Combat* 的 CJK 串
     与 data/combat_*.json 的文本值。「敌船抛钩咬舷！」曾是全仓 gd 玩家串里唯一的叹号（同处「敌船抛钩落空」
     就没有）。copy_style 不再写「不用叹号」时本钉先红——规矩撤了就改本钉，不守一条已撤的规矩。
  K. 札记写明的货损成数 = 实扣（六轮）：海图「献上买路财」拿不出钱时札记写「他们自己动手搬空了半个货舱」，
     同一函数实扣 Fleet.lose_cargo_ratio(0.3)——每样货三成（向上取整），札记后面列的件数就是三成，与「半个」对不上。
     函数里调了 lose_cargo_ratio(字面数) 的，玩家串写「半个货舱 / 半舱 / 一半的货」（0.5）或「N成货」（N/10）就须等于
     实参；不调的不比（剧情里「一小份货」这类不写数的也不比）。
  L. 数量词前的「二」写「两」（七轮）：海战读数「帆　二成」「浸水二成」「可喊　约二成」、损伤札记「帆损二成」、
     船屋「此帆比光船快二成四」——成数照《现代汉语词典》「增产两成」与全作手写文案写「两成」（五轮守城「已守二阵」同类）。
     cn_num 系帮手（GameManager.cn_num / Main._cn_num / CombatStatusHud.cn_num / FloodFire.cn_num）都认 liang；
     格式串里「%s」紧跟量词（成、阵、年、条、趟、石……）、不是「第%s」序数的，对应实参若是 cn_num(…) 就须带 true；
     手拼的 digits[…] + "成" 所在函数里须有「两」。序数（第二阵、二等、二舱）与记账体「海鹘二艘」（_cn_count）不在此列。
  M. 职事效力提示每一句都要有代码接着（七轮）：酒馆募人卡品级下那行 effect_hint（雇入钮悬停也印）是玩家掂量雇谁的
     依据。火长曾写「日行更远，不易失道」——迷航几率只看生路与航法（Voyage.LOST_*），不看火长，「不易失道」无此效力；
     杂事曾写「买卖价差改善」——实是抽解与佣金打折（trade_cost_factor），价差是通事的效力（interpreter_edge）。
     设计表（复刻设计 §职事）：火长日速 +6%/级、杂事抽解与佣金 −12%/级。提示按「，、；」切句，每句须在 ROLE_HINT_FN
     登记接着它的 Crew 加成函数，该函数须读本职事的品级（level_of("<职事 id>")）、且在 Crew.gd 以外有调用。
  N. 记事句里的增减写汉字（七轮）：同一记事栏里曾三样并存——「委办交清…名声 +1。」「…修埠…名声加 5。」「…入案。
     赏钱 70，名声添 7。」。全作文案口径是纪实短句（修埠一句早有 smoke 钉「名声加 %d」、禁「名声 +%d」）：记事、
     札记、悬停说明里写「名声加 N / 名声减 N」（士气、海商信用、乡土……同）；只有钮文括注里的预告（「交出一条船
     （名声 +6）」「（费 6 日・30 钱，乡土 +3）」）照写 +N / −N（钉 G 核它们 = 实扣）。「名声添」统一作「名声加」。
  O. 间隔号写全角「・」（七轮）：全作间隔号 gd 玩家串里 83 处是全角「・」（「第%s章・%s」「粮 120・够打三阵」），
     另有 8 处半角「·」（U+00B7）——旅店钮「歇 10 日　150·误期」、海图去处牌「斜逆风·换风」、科举通告题「咸淳四年 ·
     唱第」等，半角点在全角空格与汉字之间挤成一粒。gd 玩家串里不许再写「·」。拼接用的分隔符（"·".join(…)，不带汉字）
     另扫一遍，把半角点归一成全角的 .replace("·", "・") 写法放过。
     扩到数据（w54-copy）：游戏读的数据档（scripts 里以 res://data/<名>.json 引到的）上屏文本值同样不写「·」，跳过 /meta
     与出处 / 引文 / 注记类键（同钉 I），人物原稿不读（称谓上屏时 CharacterArt.codex_title 已归一成「・」）。原先放过的
     海图港签副题「興化軍·莆田」等六格、第一章题辞出处「《论语·公冶长》」一并改全角：文楷里「·」只有 0.35 字宽，
     同一张海图的险地「千里長沙・萬里石床」、同一张章节卡的年款「宝祐三年・一二五五」用的都是整字宽的「・」。
  P. 海图事件钮写出水粮代价（八轮）：难民船一面三颗钮，「载人同行（水粮 −2 成）」写了代价，「分些水粮，不载人」实扣
     水、粮各一成（向上取整）却一字不提，同一面板上看着像白给。回调按成数扣水粮（Fleet.water - int(ceil(Fleet.water * 0.N))）
     的海图事件钮，钮文括注须写「水粮 −N 成」，N = 实扣成数、水粮同数；钮文写了的，回调须真按这个成数扣。
    Q. 海图里改了名声，札记照实写出来（八轮）：同是难民船一面三颗钮，「载人同行」札记照写「名声加 4」，「分些水粮」
     实加 1 却不写这一句；海战得胜 add_fame(3) 的注记只写获财货与船体受损，名声只在改题那回才露一句。
     w53-13 定例 60：札记与记事成句一律写汉字「名声加 N / 名声减 N」（钮文括注的「（名声 +6）」不在此例）——
     修埠、赴试、呈报、委办都照此一写，海图不再例外。SeaChart.gd 里改名声（GameState.fame += / -= N、add_fame(N)）的
     函数须在同一函数的玩家串里写「名声加 N / 名声减 N」= 实数；add_fame 按回执写的「名声加 %d」（或「减」）也算。
  R. 门牌悬停提示里的专名与门牌同字（w54-copy）：守城那天兴化岸带上的「囊山」门，悬停提示曾写「南山下设伏。」——
     音近误字，门牌、战报题「囊山・第N阵」、元军行事「前锋到囊山」都写囊山。Main.gd 的 DOOR_TIP 里 siege_ / special_
     打头的门，门牌是专名的（囊山、福州尼寺、涵江海口、崖山……），提示须原字写出门牌（「・」不计）；门牌是城中通名的
     （九门与守城借用的衙门 / 市场）不比——「市集屯粮」说的就是市场门。
  S. 九门门牌与进门页题同名（w54-copy）：住处门的门牌曾写「住宅」（Main.GENERIC_FACILITIES 与 scenes.json 四个港景），
     点进去页题是「泉州・住处」，悬停「下处歇息」、寺观「拓纸带回住处」也都叫住处——同一处地方门上一个叫法、页上一个叫法。
     九门每扇的门牌须有同名的进门页题（scripts 里 scene_title.text = "%s・<门牌>"）；scenes.json 港景 facilities 里同 id 的
     门牌与 GENERIC_FACILITIES 同字。兴化那扇住处门进的是玉湖陈宅（自家祖宅，页题照实写），门牌仍叫住处。
  T. 地名一处一个写法（w54-copy）：港名、港景、勘见「屿寨石垣」都写澎湖，勘见「落漈」的地点与史钩却写宋人的「彭湖」
     ——澎湖港寺观页两条并排，市舶司呈报钮的悬停提示上屏的就是这两句。PLACE_VARIANTS 左列在 gd 玩家串与游戏读的数据档
     上屏文本值里出现即红；海图是宋式旧题签（繁体旧字形、按宋人叫法：图上「彭湖」「慶元」，见 docs/海图重制设计），
     chart_labels.json 与 ports.json 各港的 chart.* 照宋人写，不比。
  V. 简体上屏串不夹繁体字（w54-copy）：海图之外的上屏文字是简体，GB2312（简体字集）外的字逐个登记在 OUTSIDE_GB_OK
     （年号「宝祐」的祐、陈璥 / 赵昺 / 赵㬎 等史名、落漈 / 碙洲等地名、瞭 / 纻 / 襕等规范字），写明缘由；没登记的
     即疑繁体（「東」「為」「時」）、日本新字体（「対」）或异体，判红。扫 gd 玩家串与游戏读的数据档上屏文本值；海图宋式旧题签
     （chart_labels.json、ports.json 各港 chart.*、SeaChart 题记框「東南海道圖」）照宋刻写，不比。
  W. 斜线写半角「 / 」（w54-copy）：全作斜线都是半角带空格——委办细则「针路 %d 日 / 外洋 %d 日 / 傍岸 %d 日」、船籍簿
     「舱位 %d / %d 料」、战后「收编 / 卖掉 / 放走」、海图「海图 / 舆图（地形）切换」；只有海图航段「舱中%s　%d／委办 %d」
     与过场跳过提示「Esc ／ 右键」写成全角「／」。gd 玩家串与游戏读的数据档上屏文本值里不许再写「／」。
     名目里并列的两样写「・」、不写斜线（同门牌副题「修舱・上水・雇手」「过秤・买卖」）：货名曾写「货单/押字」，船籍簿
     船舱一栏露成「货单/押字 ×1」——游戏读的数据档里键为 name 的值不许带「/」「／」。

查法：纯静态扫 scripts/*.gd 字符串字面量与 data/*.json 文本值（不上引擎），快且可重复。
与 wave53-10 二轮 scratch 探针（`qa_w53_10_page_dump.gd`，运行期挂 Main.tscn 走 35 页）：
二者层不同——本脚本钉源码层禁写样，dump 探针验证 UI 渲染零错样；本脚本进 gates-locked
一键，dump 探针跑完后已撤（_probe.gd 命名不入 commit）。
"""
import json, os, re, struct, sys, unicodedata

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
import main_stitch as _main_stitch
_MAIN_STITCHED = []
def _read_main_family():
    if not _MAIN_STITCHED:
        _MAIN_STITCHED.append(_main_stitch.read_main_src())
    return _MAIN_STITCHED[0]

# ═══ 玩家可见游戏统计名（"名声 X"兔子增减 RAM 尾）。其余「蒲家留意 -2」之类先不钉，
#     以免错抓阈值注释；后续若有新错样再扩。同一减号 U+2212（−）非半角 -。
STAT_WORDS = ("名声", "士气", "金钱", "水粮", "耐性", "悦")

# ═══ 钉 1：账务义「帐」错形（全仓 CJK 玩家串里仅此一处曾出错）。
FORBID_SUBSTRINGS = ("前帐",)

# ═══ 钉 2：状态名 + 空格 + 半角连字符 + 数字「名声 -1」。
HALF_MINUS_RE = re.compile(r"(%s)\s+-\d" % "|".join(STAT_WORDS))

# ═══ 钉 3：gd CJK 字符串字面量剩余 %s / %d / %f = 漏填。JSON 文本值同理钉——
#    data/*.json 串里出现也意味着上游 code 没做 replacement。
FMT_LEFTOVER_RE = re.compile(r"%[sdf]")

# ═══ 钉 A：{name} 占位符白名单外一律禁。news.json 的 {target_name}/{player_name}
#    与 characters_codex.json 的 {主角} 由运行时正确替换，合法。
PLACEHOLDER_OK = {"{主角}", "{target_name}", "{player_name}"}
PLACEHOLDER_RE = re.compile(r"\{[A-Za-z_一-鿿][A-Za-z_0-9-一-鿿]*\}")

# ═══ 钉 B：四种配对。跨行 gd 字符串允许各自局部配对（局部多行段先合再判）。
QUOTE_PAIRS = (("「", "」"), ("《", "》"), ("（", "）"), ("『", "』"))
# gd 字符串字面量抓 [^"\\]|\\. 一段，含跨行。
GD_STR_RE = re.compile(r'"((?:[^"\\]|\\.)*)"', re.S)


def _gd_strings_only(src):
    """同 check_symbols.code_only 但保字符串、剥注释与代码。yield (字面量, 起始偏移)。
    与 code_only 一致：剥 ""..."、'...'、\"\"\"...\"\"\"，遇 \\ 跳一字符；注释一律跳过。"""
    i = 0
    n = len(src)
    while i < n:
        c = src[i]
        if c == "#":
            while i < n and src[i] != "\n":
                i += 1
            continue
        if c in ('"', "'"):
            q = c * 3 if src.startswith(c * 3, i) else c
            start_inner = i + len(q)
            i = start_inner
            buf = []
            while i < n:
                if src[i] == "\\":
                    buf.append(src[i:i + 2])
                    i += 2
                    continue
                if src.startswith(q, i):
                    i += len(q)
                    break
                buf.append(src[i])
                i += 1
            yield "".join(buf), start_inner
            continue
        i += 1

# ═══ 钉 C：CJK 串中/串尾半角标点。逗号/句号/问号/叹号都禁；冒号/分号都禁（中文句用全角）。
HALF_PUNCT_RE = re.compile(r"[一-鿿][,;:?!][一-鿿]|[一-鿿][,.;:?!]\\n|[一-鿿][,.;:?!]$")

# ═══ 钉 D：半角括号紧贴 CJK（中文只用全角括号）。
HALF_PAREN_RE = re.compile(r"[一-鿿]\(|\)[一-鿿]")

# ═══ 钉 E：玩家面禁写调试字样。gd 里 print / push_error 的 CJK message 不属于玩家面，
#     但 data/*.json 文本值出这些词必为漏调试。
DEBUG_WORDS_RE = re.compile(r"\b(TODO|FIXME|XXX|DEBUG|placeholder)\b")

# ═══ 钉 F：(异称, 通行叫法)。成语里的「声名」不是属性名，放白名单。
TERM_VARIANTS = (
    ("声名", "名声"),
    ("商誉", "海商信用"),
    ("硫磺", "硫黄"),
    ("籖", "签"),
    ("关注", "蒲家留意"),
)
TERM_IDIOM_OK = ("声名鹊起", "声名狼藉", "声名远播", "声名大噪")

# ═══ 钉 G：属性名 + 正负号 + 不是数目（也不是 %d 占位）= 漏了数。
DELTA_WORDS = ("名声", "士气", "海商信用", "人脉", "乡土", "学者", "海路", "水粮")
DANGLING_SIGN_RE = re.compile(r"(%s)\s*[+−](?!\s*[0-9%%])" % "|".join(DELTA_WORDS))
# 海图事件钮：_add_event_action("…（…名声 +N…）", 回调)；回调体里须有 GameState.add_fame(N)（或旧写法 fame += N）。
EVENT_FAME_RE = re.compile(r'_add_event_action\("([^"]*（[^"]*名声 \+(\d+)[^"]*）)",\s*(_\w+)\)')
# 防沉默绿：这几颗钮文必须被上面的正则抓到（钮文改了格式、正则抓空时判红，不当绿）。
EVENT_FAME_MUST = ("交出一条船",)

# ═══ 钉 P：海图事件钮括注的「水粮 −N 成」= 回调按成数实扣的水粮（八轮）。
EVENT_ACTION_RE = re.compile(r'_add_event_action\("((?:[^"\\]|\\.)*)",\s*(_\w+)\)')
SUPPLY_CUT_RE = re.compile(r"Fleet\.(water|food) - int\(ceil\(Fleet\.\1 \* ([0-9.]+)\)\)")
SUPPLY_LABEL_RE = re.compile(r"（[^（）]*水粮 −(\d+) 成[^（）]*）")
# 防沉默绿：这两颗钮的水粮成数必须被比到（回调改了扣法、正则抓空时判红，不当绿）。
SUPPLY_CUT_MUST = ("载人同行", "分些水粮")

# ═══ 钉 Q：海图里改了名声的函数，同一函数的札记写「名声加 N / 名声减 N」= 实数（八轮）。
SEA_FAME_RE = re.compile(r"GameState\.(?:fame ([+-])= (\d+)|add_fame\((-?\d+)\))")
# 防沉默绿：这几处改名声的函数必须被比到（写法改了、正则抓空时判红，不当绿）。
SEA_FAME_MUST = ("_on_refugee_share", "_on_battle_result", "_on_requisition_flee")

# ═══ 钉 R：门牌是专名的守城 / 剧情门，悬停提示（Main.DOOR_TIP）须原字写出门牌（w54-copy）。
DOOR_GD = "scripts/Main.gd"
DOOR_TIP_RE = re.compile(r"^const DOOR_TIP := \{\n(.*?)^\}", re.M | re.S)
DOOR_TIP_ROW_RE = re.compile(r'^\t"(\w+)": "((?:[^"\\]|\\.)*)",', re.M)
CARD_CONST_RE = re.compile(r'^const (CARD_\w+) := "(\w+)"', re.M)
# 九门（GENERIC_FACILITIES 的 "city_…"）与守城 / 剧情门（_siege_cards / _special_cards 的 CARD_…）的门牌
CARD_TITLE_RE = re.compile(r'"id":\s*(CARD_\w+|"\w+"),\s*"title":\s*"((?:[^"\\]|\\.)*)"')
# 守城借用的城中通名门：与九门一样是通名，提示不必复述门牌
TIP_COMMON_TITLES = ("衙门", "市场")
# 防沉默绿：这两扇门的提示必须被比到（DOOR_TIP 或门牌写法改了、正则抓空时判红，不当绿）。
DOOR_TIP_MUST = ("siege_nangshan", "special_yashan")

# ═══ 钉 S：九门门牌 = 进门页题；scenes.json 港景的门牌与九门同 id 同字（w54-copy）。
GENERIC_FAC_RE = re.compile(r"^const GENERIC_FACILITIES := \[\n(.*?)^\]", re.M | re.S)
GENERIC_ROW_RE = re.compile(r'\{"id": "(city_\w+)", "title": "([^"]+)"')
PAGE_TITLE_RE = re.compile(r'scene_title\.text = "%s・([^"%]+)"')
SCENES_JSON = "data/scenes.json"
# 防沉默绿：这两扇门必须被比到（GENERIC_FACILITIES 写法改了、正则抓空时判红，不当绿）。
DOOR_PAGE_MUST = ("city_residence", "city_market")

# ═══ 钉 T：地名一处一个写法（w54-copy）。(异写, 港名与别处上屏文字的写法)；海图宋式旧题签照宋人写，不比。
PLACE_VARIANTS = (("彭湖", "澎湖"),)
CHART_LABEL_JSON = "chart_labels.json"
CHART_PORT_KEY = "/chart/"

# ═══ 钉 V：简体上屏串里 GB2312 外的字 → 为什么是正字（w54-copy）。没登记的即疑繁体 / 日本新字体 / 异体。
OUTSIDE_GB_OK = {
    "祐": "年号宝祐、德祐（规范字）",
    "璥": "陈璥（陈文龙幼子）",
    "艍": "小艍船（福建小船船型）",
    "漈": "落漈（宋元海道险地）",
    "碙": "碙洲（端宗驻跸处）",
    "溍": "赵溍",
    "恮": "黄恮",
    "昺": "赵昺（宋末帝）",
    "禥": "赵禥（宋度宗）",
    "㬎": "赵㬎（宋恭帝）",
    "昰": "赵昰（宋端宗）",
    "爚": "王爚",
    "瞭": "瞭望（通用规范汉字表复用的规范字）",
    "纻": "纻衫（紵的规范简化字）",
    "宬": "蒲寿宬",
    "襕": "襕衫（襴的规范简化字）",
    "絙": "结絙为阵（缆索；类推简化形不在常用字库）",
}
# SeaChart 题记框的宋刻图名（海图层，同 chart_labels 照宋刻写）
CHART_GD_TITLES = ("東南海道圖",)

# ═══ 钉 W：斜线写半角「 / 」，不写全角「／」（U+FF0F）（w54-copy）。
FULLWIDTH_SLASH = "\uff0f"

# ═══ 钉 K：札记写的货损成数 = 同一函数里 Fleet.lose_cargo_ratio 的字面实参。
CARGO_FRAC_RE = re.compile(r"半个?货舱|半舱|一半的?货|([一二两三四五六七八九十])成的?货")
CARGO_RATIO_RE = re.compile(r"lose_cargo_ratio\(\s*([0-9.]+)\s*\)")
CN_DIGIT = {"一": 1, "二": 2, "两": 2, "三": 3, "四": 4, "五": 5, "六": 6, "七": 7, "八": 8, "九": 9, "十": 10}
# 防沉默绿：这几处札记的成数必须被抓到（札记改了写法、正则抓空时判红，不当绿）。
CARGO_FRAC_MUST = (("scripts/SeaChart.gd", "_on_pay_pirates"),)

# ═══ 钉 L：量词前的 cn_num 须带 liang；手拼「成」须会写「两」；cn_num 系帮手须认 liang。
CN_CLASSIFIERS = "成阵年条趟石人艘日次件个位名家处座门匹担斤"
CN_CALL_RE = re.compile(r"(?<![\w])(?:\w+\.)*_?cn_num\(")
FMT_PH_RE = re.compile(r"%(?:%|[-+ 0#]*\d*(?:\.\d+)?[sdifxXoceEgGv])")
CHENG_CONCAT_RE = re.compile(r"\]\s*\)?\s*\+\s*\"成")
CN_HELPERS = (("scripts/GameManager.gd", "cn_num"), ("scripts/Main.gd", "_cn_num"),
              ("scripts/ui/CombatStatusHud.gd", "cn_num"), ("scripts/combat/FloodFire.gd", "cn_num"))
# 防沉默绿：这几处「量词前带 liang 的 cn_num」必须被认出来（格式串 / 实参解析坏了时判红，不当绿）。
CN_LIANG_MUST = (("scripts/ui/ChapterSheet.gd", "趟"), ("scripts/Main.gd", "阵"), ("scripts/ui/CombatStatusHud.gd", "成"))

# ═══ 钉 M：职事效力提示的每一句 → 接着它的 Crew 加成函数（读本职事品级、Crew.gd 以外有调用）。
ROLE_HINT_FN = {
    "日行更远": "speed_factor",
    "顶头逆风的折损减轻": "wind_floor",
    "货物腐损与风涛货损减少": "cargo_loss_factor",
    "抽解与佣金减少": "trade_cost_factor",
    "在异国港口买卖更划算": "interpreter_edge",
    "断粮时减员更少": "crew_loss_factor",
    "士气回复更快": "morale_bonus",
}
# ═══ 钉 O：gd 玩家串的间隔号只用全角「・」（U+30FB），不用半角「·」（U+00B7）。
HALF_INTERPUNCT = "\u00b7"
# 钉 O 扩到数据（w54-copy）：游戏读的数据档 = scripts 里以 res://data/<名>.json 引到的
GAME_DATA_RE = re.compile(r"res://data/([A-Za-z0-9_]+\.json)")
# 防沉默绿：这几份必须认得出是游戏读的（引用写法改了、正则抓空时判红，不当绿）。
GAME_DATA_MUST = ("ports.json", "cutscenes.json", "scenes.json")

# ═══ 钉 N：括注外的「名声 +N / 士气 −N」= 记事句写了钮文记号；「名声添」= 动词没统一。
DELTA_NOTE_RE = re.compile(r"(%s)\s*[+−]\s*(?:\d|%%d)" % "|".join(DELTA_WORDS))
DELTA_TIAN_RE = re.compile(r"(%s)添" % "|".join(DELTA_WORDS))
# 防沉默绿：这颗钮文括注里的增减必须被认出来（正则抓空时判红，不当绿）。
DELTA_PAREN_MUST = (("scripts/SeaChart.gd", "交出一条船"),)
CREW_JSON = "data/crew.json"
CREW_GD = "scripts/core/Crew.gd"

# ═══ 钉 I：上屏串逐字对正文字库的 cmap。字库是 subset_fonts.py 出的文楷子集，标题字 / 海图字缺字都回落到它。
BODY_FONT = "assets/fonts/LXGWWenKai-Medium.ttf"
# 人物志文本层整份上屏（verify_story_data 的 CODEX_ONSCREEN 管着每个键），只取来核字形；人物原稿不读
CODEX_JSON = "data/characters_codex.json"
# data/*.json 里不上屏的键：出处、引文、今名对照、可信度、旧值、设计说明（/meta 整段也跳过）
GLYPH_SKIP_KEYS = {"note", "notes", "source", "sources", "quote", "today", "confidence", "legacy", "why", "copy_style"}
# 场景里写死的上屏属性（Label / Button 的 text、提示、窗口题）
TSCN_TEXT_RE = re.compile(r'^(?:text|tooltip_text|placeholder_text|title) = "((?:[^"\\]|\\.)*)"', re.M)
GLYPH_MISS = {}  # 缺的字 → [(出处, 原串)]

# ═══ 钉 J：海战上屏文案（copy_style 所管）不用叹号。gd 按路径前缀认，data 按文件认。
COMBAT_STYLE_JSON = "data/combat_phases.json"
COMBAT_GD_PREFIXES = ("scripts/WorldMap.gd", "scripts/Ship.gd", "scripts/PirateShip.gd", "scripts/Cannonball.gd",
                      "scripts/combat/", "scripts/ui/Combat")
COMBAT_DATA = ("combat_phases.json", "combat_morale.json", "combat_sea_state.json")

FAILS = []

# ─── 数据集玩家可见字段（lane w53-10 brief 钦定 data 域条款：chapters/endings/scenes/news
#     剧情正文归 lane 4，这里只修/禁错字与占位符，不动逻辑）
DATA_TEXT_KEYS = {
    "scenes.json": {"body", "objective", "title", "label", "postlude", "result"},
    # summary 章目 / hint 晋升条件 / story_hooks 的 label 与 text（酒馆旧事）
    "chapters.json": {"advance_text", "title", "name", "sub", "summary", "hint", "label", "text"},
    "endings.json": {"text", "title"},
    # name 港口横幅港名 / epigraph 章节卡题辞与出处 / year_text 章节卡年款
    "cutscenes.json": {"text", "title", "sub", "name", "epigraph", "epigraph_src", "year_text"},
    "news.json": {"text", "text_S", "text_M", "speaker"},
    # historical_hook：市舶司呈报钮与寺观细看钮的 tooltip
    "discoveries.json": {"name", "location", "historical_hook"},
    "titles.json": {"name"},
    "npcs.json": {"name", "title"},
    # bio / desc / effect_hint：酒馆募人卡
    "crew.json": {"name", "role", "leave_note", "bio", "desc", "effect_hint"},
    "goods.json": {"name", "category"},
    # label / sub：海图港签（海图用繁体是有意的，不查繁简，只查配对 / 标点 / 异称）
    "ports.json": {"name", "region", "label", "sub"},
    "weapons.json": {"name"},
    # historical_note：船屋坞外待售船的旁注
    "ships.json": {"name", "historical_note"},
}
# characters.json 不入扫：L1B 读取入口锁（verify_story_data.py 的 L1B_READERS）管着谁能读人物原稿，
# 原稿 bio 不上屏。人物志文本层 characters_codex.json 只给钉 I 核字形（已登记 codex 类读取），其余钉不扫它——
# 人物志上屏的 {主角} 由 scripts/ui/CharacterArt.gd fill_names 换名，业经 verify_story_data
# 全链钉住，无需重复查。

# pending 城区：data/districts_pending/*.json，字段同 districts.json，玩家可见文本键如下。
PENDING_TEXT_KEYS = {"name", "description", "label", "text", "lock_reason"}


def _has_cjk(s):
    return bool(re.search(r"[一-鿿]", s))


def _line_of(src, pos):
    return src.count("\n", 0, pos) + 1


def _check_pairs(text, tag):
    for a, b in QUOTE_PAIRS:
        if text.count(a) != text.count(b):
            FAILS.append(f"{tag}: {a}{b} 不齐（左 {text.count(a)} 右 {text.count(b)}）：{text[:120]}")
            return  # 一条串一处即报，防一行多红


def _check_placeholder(text, tag, file_hint):
    for m in PLACEHOLDER_RE.finditer(text):
        tok = m.group(0)
        if tok in PLACEHOLDER_OK:
            continue
        FAILS.append(f"{tag}: {file_hint} 占位符未换 {tok}：{text[:120]}")


def _check_half(text, tag):
    m = HALF_PUNCT_RE.search(text)
    if m:
        FAILS.append(f"{tag}: 半角标点进出中文：{text[:120]}")
    m = HALF_PAREN_RE.search(text)
    if m:
        FAILS.append(f"{tag}: 半角括号贴中文：{text[:120]}")


def _check_minus_and_ledger(text, tag):
    for bad in FORBID_SUBSTRINGS:
        if bad in text:
            FAILS.append(f"{tag}: 账务「账」误作「帐」——含「{bad}」字样：{text[:120]}")
    for m in HALF_MINUS_RE.finditer(text):
        FAILS.append(f"{tag}: 状态增减半角连字符（应为全宽 −）：{text[:120]}")


def _check_fmt(text, tag, file_hint):
    # data json 文本值里出现 %s 漏填（gd 里可能合法——「%s/%d/%f」是 print 格式化模板）
    if FMT_LEFTOVER_RE.search(text):
        FAILS.append(f"{tag}: {file_hint} 占位符漏填（剩 %[sdf]）：{text[:120]}")


def _check_debug(text, tag, file_hint):
    for m in DEBUG_WORDS_RE.finditer(text):
        FAILS.append(f"{tag}: {file_hint} 调试字样 {m.group(0)}：{text[:120]}")


def _check_terms(text, tag):
    bare = text
    for idiom in TERM_IDIOM_OK:
        bare = bare.replace(idiom, "")
    for bad, good in TERM_VARIANTS:
        if bad in bare:
            FAILS.append(f"{tag}: 异称「{bad}」，全作通行叫法是「{good}」：{text[:120]}")


def _check_dangling_sign(text, tag):
    m = DANGLING_SIGN_RE.search(text)
    if m:
        FAILS.append(f"{tag}: 「{m.group(0).strip()}」后面缺数目：{text[:120]}")


def _check_exclaim(text, tag):
    if "！" in text or "!" in text:
        FAILS.append(f"{tag}: 海战上屏文案用了叹号（combat_phases.json copy_style：纪实短句，不用叹号）：{text[:120]}")


def _ttf_cmap(path):
    """读 TrueType 的 cmap（format 4 / 12 子表取并集），返回有字形的码位集；读不出返回空集。只用标准库。"""
    try:
        data = open(path, "rb").read()
        tables = {}
        for i in range(struct.unpack_from(">H", data, 4)[0]):
            tag, _sum, off, _len = struct.unpack_from(">4sIII", data, 12 + 16 * i)
            tables[tag] = off
        base = tables[b"cmap"]
        out, seen = set(), set()
        for i in range(struct.unpack_from(">H", data, base + 2)[0]):
            sub = base + struct.unpack_from(">I", data, base + 8 + 8 * i)[0]
            if sub in seen:
                continue
            seen.add(sub)
            fmt = struct.unpack_from(">H", data, sub)[0]
            if fmt == 4:
                seg = struct.unpack_from(">H", data, sub + 6)[0] // 2
                ends = struct.unpack_from(">%dH" % seg, data, sub + 14)
                starts = struct.unpack_from(">%dH" % seg, data, sub + 16 + 2 * seg)
                deltas = struct.unpack_from(">%dh" % seg, data, sub + 16 + 4 * seg)
                ro_at = sub + 16 + 6 * seg
                ros = struct.unpack_from(">%dH" % seg, data, ro_at)
                for k in range(seg):
                    for c in range(starts[k], ends[k] + 1):
                        if c == 0xFFFF:
                            continue
                        if ros[k] == 0:
                            g = (c + deltas[k]) & 0xFFFF
                        else:
                            g = struct.unpack_from(">H", data, ro_at + 2 * k + ros[k] + 2 * (c - starts[k]))[0]
                            g = (g + deltas[k]) & 0xFFFF if g else 0
                        if g:
                            out.add(c)
            elif fmt == 12:
                for j in range(struct.unpack_from(">I", data, sub + 12)[0]):
                    s, e, g0 = struct.unpack_from(">III", data, sub + 16 + 12 * j)
                    out.update(c for c in range(s, e + 1) if g0 + c - s)
        return out
    except (OSError, KeyError, struct.error):
        return set()


def _check_glyphs(text, tag, cmap):
    """串里每个字（ASCII、空白、控制 / 格式符、异体选择符除外）都须在 cmap 里；缺的记进 GLYPH_MISS 按字汇总。
    cmap 为 None（自检已判字库读不出）时不核，免得满屏缺字。"""
    if cmap is None:
        return
    for ch in dict.fromkeys(text):
        o = ord(ch)
        if o < 0x80 or o in cmap or 0xFE00 <= o <= 0xFE0F or unicodedata.category(ch) in ("Cc", "Cf", "Zs", "Zl", "Zp"):
            continue
        GLYPH_MISS.setdefault(ch, []).append((tag, text))


def _report_glyphs():
    for ch, hits in sorted(GLYPH_MISS.items()):
        tag, text = hits[0]
        more = f"（共 {len(hits)} 处）" if len(hits) > 1 else ""
        FAILS.append(f"{tag}: 正文字库缺「{ch}」U+{ord(ch):04X}{more}——屏上这个字会落到系统字体；"
                     f"重跑 python3 tools/art/subset_fonts.py 补字：{text[:80]}")


def _func_body_gd(src, name):
    i = src.find("\nfunc %s(" % name)
    if i < 0:
        return ""
    j = src.find("\nfunc ", i + 1)
    return src[i:] if j < 0 else src[i:j]


def _check_event_fame(src, rel):
    """钮文的「名声 +N」与回调实加数对齐；返回抓到的钮文列表（供防沉默绿）。"""
    seen = []
    for m in EVENT_FAME_RE.finditer(src):
        label, n, cb = m.group(1), int(m.group(2)), m.group(3)
        seen.append(label)
        body = _func_body_gd(src, cb)
        got = [int(a or b) for a, b in re.findall(r"GameState\.(?:fame \+= (\d+)|add_fame\((\d+)\))", body)]
        if got != [n]:
            FAILS.append(f"{rel}: 钮文「{label}」写名声 +{n}，回调 {cb} 实加 {got or '无'}")
    return seen


def _check_event_supply(src, rel):
    """钉 P：回调按成数扣水粮的海图事件钮，钮文括注须写「水粮 −N 成」且 N = 实扣成数（水、粮同数）；
    钮文写了的，回调须真按这个成数扣。返回比过的钮文（供防沉默绿）。"""
    seen = []
    for m in EVENT_ACTION_RE.finditer(src):
        label, cb = m.group(1), m.group(2)
        cuts = {}
        for k, v in SUPPLY_CUT_RE.findall(_func_body_gd(src, cb)):
            cuts.setdefault(k, set()).add(round(float(v) * 10, 6))
        said = SUPPLY_LABEL_RE.search(label)
        if not cuts and not said:
            continue
        seen.append(label)
        if not cuts:
            FAILS.append(f"{rel}: 钮「{label}」写水粮 −{said.group(1)} 成，回调 {cb} 没按成数扣水粮")
            continue
        tenths = cuts.get("water", set()) | cuts.get("food", set())
        if set(cuts) != {"water", "food"} or cuts["water"] != cuts["food"] or len(tenths) != 1:
            got = {k: sorted(v) for k, v in cuts.items()}
            FAILS.append(f"{rel}: 钮「{label}」回调 {cb} 水、粮按成数扣得不一（{got}）——钮文只写得出一个「水粮 −N 成」")
            continue
        n = next(iter(tenths))
        if not said:
            FAILS.append(f"{rel}: 钮「{label}」回调 {cb} 实扣水粮各 {n:g} 成，钮文没写「（水粮 −{n:g} 成）」——同面板别的钮写了代价，这颗看着像白给")
        elif float(said.group(1)) != n:
            FAILS.append(f"{rel}: 钮「{label}」写水粮 −{said.group(1)} 成，回调 {cb} 实扣 {n:g} 成")
    return seen


def _check_sea_fame_log(src, rel):
    """钉 Q：改名声（fame += / -= N、add_fame(N)）的函数，同一函数的玩家串须写「名声加 N / 名声减 N」；
    add_fame 按回执写数的「名声加 %d」（加）/「名声减 %d」（减）也算。返回比过的函数名（供防沉默绿）。"""
    seen = []
    for name, body in _gd_funcs(src):
        for sign, n, n_add in SEA_FAME_RE.findall(body):
            is_add = n_add != ""
            if is_add:
                plus = not n_add.startswith("-")
                n = n_add.lstrip("-")
                want = [f"名声{'加' if plus else '减'} {n}", f"名声{'加' if plus else '减'} %d"]
                seen.append(name)
            else:
                plus = sign == "+"
                want = [f"名声{'加' if plus else '减'} {n}"]
                seen.append(name)
            lits = [lit for lit, _ in _gd_strings_only(body)]
            if not any(w in lit for w in want for lit in lits):
                FAILS.append(f"{rel}: {name} 改了名声（{'+' if plus else '−'}{n}），札记没写「{want[0]}」——名声变了，记事里看不出为何")
    return seen


def _check_door_tips(src, rel):
    """钉 R：DOOR_TIP 里 siege_ / special_ 打头的门，门牌是专名的，提示须原字写出门牌（「・」不计）；
    门牌是通名的（九门的门牌、TIP_COMMON_TITLES）不比。返回比过的门 key（供防沉默绿）。"""
    m = DOOR_TIP_RE.search(src)
    tips = dict(DOOR_TIP_ROW_RE.findall(m.group(1))) if m else {}
    consts = dict(CARD_CONST_RE.findall(src))
    titles = {}
    for ref, title in CARD_TITLE_RE.findall(src):
        titles.setdefault(consts.get(ref, ref.strip('"')).replace("city_", "", 1), title)
    common = {t for k, t in titles.items() if not k.startswith(("siege_", "special_"))} | set(TIP_COMMON_TITLES)
    seen = []
    for key, tip in tips.items():
        title = titles.get(key)
        if not key.startswith(("siege_", "special_")) or title is None or title in common:
            continue
        seen.append(key)
        if title.replace("・", "") not in tip.replace("・", ""):
            FAILS.append(f"{rel}: DOOR_TIP「{key}」的悬停提示「{tip}」没写门牌「{title}」——提示里的地名要与门牌同字")
    return seen


def _check_door_pages(main_src, page_titles, scenes, rel):
    """钉 S：九门门牌（GENERIC_FACILITIES）各有同名的进门页题（page_titles 是 scripts 里 "%s・<题>" 的题集）；
    scenes 里港景 facilities 同 id 的门牌与它同字。返回比过的门 id（供防沉默绿）。"""
    m = GENERIC_FAC_RE.search(main_src)
    doors = dict(GENERIC_ROW_RE.findall(m.group(1))) if m else {}
    for fid, title in doors.items():
        if title not in page_titles:
            FAILS.append(f"{rel}: 门牌「{title}」（{fid}）进门后没有一页叫「…・{title}」——同一处地方门上一个叫法、页上一个叫法")
    for i, sc in enumerate(scenes):
        for fac in sc.get("facilities", []) if isinstance(sc, dict) else []:
            fid, title = str(fac.get("id", "")), str(fac.get("title", ""))
            if fid in doors and title != doors[fid]:
                FAILS.append(f"{SCENES_JSON}:/scenes[{i}]（{sc.get('id', '')}）: 门牌「{title}」与九门同 id（{fid}）的「{doors[fid]}」不同字")
    return list(doors)


def _scan_gd_strings(cmap):
    for dirpath, _dirs, files in os.walk(os.path.join(ROOT, "scripts")):
        for f in sorted(files):
            if not f.endswith(".gd"):
                continue
            p = os.path.join(dirpath, f)
            rel = p[len(ROOT) + 1:]
            src = open(p, encoding="utf-8").read()
            for lit, pos in _gd_strings_only(src):
                if not _has_cjk(lit):
                    continue
                ln = _line_of(src, pos)
                tag = f"{rel}:{ln}"
                _check_minus_and_ledger(lit, tag)
                _check_pairs(lit, tag)
                _check_placeholder(lit, tag, "gd")
                _check_half(lit, tag)
                _check_debug(lit, tag, "gd")
                _check_terms(lit, tag)
                _check_dangling_sign(lit, tag)
                _check_delta_note(lit, tag, DELTA_PAREN_SEEN)
                _check_interpunct(lit, tag)
                _check_place_variants(lit, tag)
                _check_slash(lit, tag)
                if lit not in CHART_GD_TITLES:
                    _check_trad(lit, tag)
                _check_glyphs(lit, tag, cmap)
                if rel.replace(os.sep, "/").startswith(COMBAT_GD_PREFIXES):
                    _check_exclaim(lit, tag)
                # gd 里 %[sdf] 是合法格式化模板（"%s の %d" % [...]），不钉 3/E。


def _walk_json_strings(obj, path="", key=""):
    if isinstance(obj, dict):
        for k, v in obj.items():
            yield from _walk_json_strings(v, f"{path}/{k}", k)
    elif isinstance(obj, list):
        for i, v in enumerate(obj):
            yield from _walk_json_strings(v, f"{path}[{i}]", key)
    elif isinstance(obj, str):
        yield path, key, obj


def _scan_json_text():
    data_dir = os.path.join(ROOT, "data")
    for f in sorted(os.listdir(data_dir)):
        if not f.endswith(".json") or f not in DATA_TEXT_KEYS:
            continue
        p = os.path.join(data_dir, f)
        try:
            d = json.load(open(p, encoding="utf-8"))
        except Exception:
            continue
        keys = DATA_TEXT_KEYS[f]
        for path, key, text in _walk_json_strings(d):
            if not _has_cjk(text):
                continue
            if key not in keys:
                continue
            tag = f"data/{f}:{path}"
            _check_minus_and_ledger(text, tag)
            _check_pairs(text, tag)
            _check_placeholder(text, tag, "data")
            _check_half(text, tag)
            _check_fmt(text, tag, "data")
            _check_debug(text, tag, "data")
            _check_terms(text, tag)
            _check_dangling_sign(text, tag)
            _check_delta_note(text, tag)


def _scan_pending_districts():
    pdir = os.path.join(ROOT, "data", "districts_pending")
    if not os.path.isdir(pdir):
        return
    for f in sorted(os.listdir(pdir)):
        if not f.endswith(".json"):
            continue
        path = os.path.join(pdir, f)
        try:
            d = json.load(open(path, encoding="utf-8"))
        except (OSError, ValueError):
            continue
        for jpath, key, text in _walk_json_strings(d):
            if not _has_cjk(text):
                continue
            if key not in PENDING_TEXT_KEYS:
                continue
            tag = "data/districts_pending/%s:%s" % (f, jpath)
            _check_minus_and_ledger(text, tag)
            _check_pairs(text, tag)
            _check_placeholder(text, tag, "data")
            _check_half(text, tag)
            _check_fmt(text, tag, "data")
            _check_debug(text, tag, "data")
            _check_terms(text, tag)
            _check_dangling_sign(text, tag)
            _check_delta_note(text, tag)
            _check_interpunct(text, tag)
            _check_place_variants(text, tag)
            _check_slash(text, tag)
            _check_trad(text, tag)


def _scan_pending_glyphs(cmap):
    pdir = os.path.join(ROOT, "data", "districts_pending")
    if not os.path.isdir(pdir):
        return
    for f in sorted(os.listdir(pdir)):
        if not f.endswith(".json"):
            continue
        path = os.path.join(pdir, f)
        try:
            d = json.load(open(path, encoding="utf-8"))
        except (OSError, ValueError):
            continue
        for jpath, key, text in _walk_json_strings(d):
            if _has_cjk(text):
                _check_glyphs(text, "data/districts_pending/%s:%s" % (f, jpath), cmap)


def _scan_data_glyphs(cmap):
    """钉 I：data/*.json 的文本值逐字核字形——上表之外的上屏键（场景副题 / 说话人、海图地名、海战提示、
    海况名……）也核。人物原稿不读（L1B 锁），人物志文本层整份核；/meta 与 GLYPH_SKIP_KEYS 不上屏，跳过。"""
    data_dir = os.path.join(ROOT, "data")
    codex = os.path.basename(CODEX_JSON)
    seen_codex = False
    for f in sorted(os.listdir(data_dir)):
        if not f.endswith(".json") or (f.startswith("characters") and f != codex):
            continue
        try:
            d = json.load(open(os.path.join(data_dir, f), encoding="utf-8"))
        except (OSError, ValueError):
            continue
        seen_codex = seen_codex or f == codex
        for path, key, text in _walk_json_strings(d):
            if _has_cjk(text) and key not in GLYPH_SKIP_KEYS and not path.startswith("/meta"):
                _check_glyphs(text, f"data/{f}:{path}", cmap)
    if not seen_codex:
        FAILS.append(f"{CODEX_JSON}: 钉 I 读不到人物志文本层")


def _scan_combat_data():
    """钉 J：data/combat_*.json 的上屏文本值（/meta 与注记键除外）不用叹号；copy_style 须仍写着这条规矩。"""
    try:
        style = str(json.load(open(os.path.join(ROOT, COMBAT_STYLE_JSON), encoding="utf-8"))["meta"]["copy_style"])
    except (OSError, ValueError, KeyError, TypeError):
        style = ""
    if "不用叹号" not in style:
        FAILS.append(f"{COMBAT_STYLE_JSON}: meta.copy_style 不再写「不用叹号」——钉 J 的依据变了，先改钉 J")
    for f in COMBAT_DATA:
        try:
            d = json.load(open(os.path.join(ROOT, "data", f), encoding="utf-8"))
        except (OSError, ValueError):
            continue
        for path, key, text in _walk_json_strings(d):
            if _has_cjk(text) and key not in GLYPH_SKIP_KEYS and not path.startswith("/meta"):
                _check_exclaim(text, f"data/{f}:{path}")


def _scan_tscn_glyphs(cmap):
    """钉 I：场景里写死的 text / tooltip_text / placeholder_text / title。"""
    for dirpath, _dirs, files in os.walk(os.path.join(ROOT, "scenes")):
        for f in sorted(files):
            if not f.endswith(".tscn"):
                continue
            p = os.path.join(dirpath, f)
            rel = p[len(ROOT) + 1:]
            src = open(p, encoding="utf-8").read()
            for m in TSCN_TEXT_RE.finditer(src):
                if _has_cjk(m.group(1)):
                    _check_glyphs(m.group(1), f"{rel}:{_line_of(src, m.start(1))}", cmap)


_NEG_CASES = [
    # (打点函数, 样例字符串, 期望抓到的判定关键词)
    ("ledger", "客官，先结了前帐罢。", "帐当账"),
    ("ledger", "牙行扣 30 钱，名声 -1。", "半角连字符"),
    ("fmt", "代价酬 %s。", "漏填"),
    ("ph", "酬赏 {bonus_money} 钱。", "bonus_money"),
    ("pair", "「完结一卦。", "不齐"),
    ("pair", "（小声。", "不齐"),
    ("half", "客官,先结。", "半角"),
    ("half", "他（小声)说。", "半角括号"),
    ("debug", "TODO 占位文案。", "调试字样"),
    ("term", "赏钱 70　声名 7", "名声"),
    ("term", "会费 2000　商誉须 8。", "海商信用"),
    ("term", "过秤买入 硫磺 ×3", "硫黄"),
    ("term", "临安发了太学籖榜。", "签"),
    ("term", "疏通　关注　减 15", "蒲家留意"),
    ("sign", "交出一条船（名声 +）", "缺数目"),
    ("sign", "士气 −。", "缺数目"),
    ("exclaim", "敌船抛钩咬舷！", "叹号"),
]


def _neg_probe(kind, text):
    """对单一负样走同一判路，抓回来临时 FAILS。返回抓到的消息列表。"""
    saved = FAILS[:]
    FAILS.clear()
    try:
        if kind == "ledger":
            _check_minus_and_ledger(text, "self")
        elif kind == "fmt":
            _check_fmt(text, "self", "data")
        elif kind == "ph":
            _check_placeholder(text, "self", "data")
        elif kind == "pair":
            _check_pairs(text, "self")
        elif kind == "half":
            _check_half(text, "self")
        elif kind == "debug":
            _check_debug(text, "self", "data")
        elif kind == "term":
            _check_terms(text, "self")
        elif kind == "sign":
            _check_dangling_sign(text, "self")
        elif kind == "exclaim":
            _check_exclaim(text, "self")
        return FAILS[:]
    finally:
        FAILS.clear()
        FAILS.extend(saved)


def _gd_funcs(src):
    """按行首 func 切函数：yield (函数名, 函数体)。"""
    heads = list(re.finditer(r"^(?:static )?func (\w+)\(", src, re.M))
    for k, m in enumerate(heads):
        end = heads[k + 1].start() if k + 1 < len(heads) else len(src)
        yield m.group(1), src[m.start():end]


def _check_cargo_frac(src, rel):
    """札记写的货损成数与同函数 lose_cargo_ratio 实参对齐；返回 [(函数名, 成数)]（供防沉默绿）。"""
    seen = []
    for name, body in _gd_funcs(src):
        ratios = [float(x) for x in CARGO_RATIO_RE.findall(body)]
        if not ratios:
            continue
        for lit, _pos in _gd_strings_only(body):
            for m in CARGO_FRAC_RE.finditer(lit):
                said = 0.5 if m.group(1) is None else CN_DIGIT[m.group(1)] / 10.0
                seen.append((name, said))
                if not any(abs(said - r) < 1e-6 for r in ratios):
                    FAILS.append(f"{rel}: {name} 札记写「{m.group(0)}」（{said:g}），实扣 lose_cargo_ratio "
                                 f"{' / '.join(f'{r:g}' for r in ratios)}：{lit[:40]}")
    return seen


def _skip_str(src, i):
    """src[i] 是引号：返回字符串字面量之后的位置。"""
    q = src[i] * 3 if src.startswith(src[i] * 3, i) else src[i]
    i += len(q)
    while i < len(src):
        if src[i] == "\\":
            i += 2
            continue
        if src.startswith(q, i):
            return i + len(q)
        i += 1
    return i


def _split_top(text):
    """按顶层逗号切实参（括号、方括号、花括号与字符串里的逗号不切）。"""
    parts, depth, cur, i = [], 0, 0, 0
    while i < len(text):
        c = text[i]
        if c in "\"'":
            i = _skip_str(text, i)
            continue
        if c in "([{":
            depth += 1
        elif c in ")]}":
            depth -= 1
        elif c == "," and depth == 0:
            parts.append(text[cur:i])
            cur = i + 1
        i += 1
    parts.append(text[cur:])
    return [x for x in parts if x.strip()]


def _balanced(src, i):
    """src[i] 是开括号：返回 (括号里的内容, 闭括号之后的位置)。"""
    pairs = {"(": ")", "[": "]", "{": "}"}
    stack, j = [pairs[src[i]]], i + 1
    while j < len(src) and stack:
        c = src[j]
        if c in "\"'":
            j = _skip_str(src, j)
            continue
        if c in pairs:
            stack.append(pairs[c])
        elif c == stack[-1]:
            stack.pop()
        j += 1
    return src[i + 1:j - 1], j


def _fmt_args(src, end):
    """字面量结尾之后若是「% 实参」：返回实参表（单个实参也装成表）；不是格式化就返回 None。"""
    i = end
    while i < len(src) and src[i] in " \t":
        i += 1
    if i >= len(src) or src[i] != "%" or src.startswith("%=", i):
        return None
    i += 1
    while i < len(src) and src[i] in " \t":
        i += 1
    if i < len(src) and src[i] == "[":
        return _split_top(_balanced(src, i)[0])
    j, depth = i, 0
    while j < len(src):
        c = src[j]
        if c in "\"'":
            j = _skip_str(src, j)
            continue
        if c in "([{":
            depth += 1
        elif c in ")]}":
            if depth == 0:
                break
            depth -= 1
        elif depth == 0 and (c in ",\n#" ):
            break
        j += 1
    return [src[i:j]]


def _cn_call_liang(arg):
    """实参里的 cn_num(…) 调用带不带 liang（末个实参是 true）；没有 cn_num 调用返回 None。"""
    m = CN_CALL_RE.search(arg)
    if m is None:
        return None
    inner = _balanced(arg, m.end() - 1)[0]
    parts = _split_top(inner)
    return len(parts) >= 2 and parts[-1].strip() == "true"


def _check_liang(src, rel):
    """量词前的 cn_num 带 liang、手拼「成」会写「两」；返回认出的 [(rel, 量词)]（供防沉默绿）。"""
    seen = []
    for lit, pos in _gd_strings_only(src):
        if "%s" not in lit:
            continue
        q = 3 if src[pos - 3:pos] in ('"""', "'''") else 1
        args = _fmt_args(src, pos + len(lit) + q)
        if not args:
            continue
        idx = 0
        for m in FMT_PH_RE.finditer(lit):
            if m.group(0) == "%%":
                continue
            k, idx = idx, idx + 1
            nxt, prev = lit[m.end():m.end() + 1], lit[max(0, m.start() - 1):m.start()]
            if m.group(0) != "%s" or not nxt or nxt not in CN_CLASSIFIERS or (prev and prev in "第初"):
                continue
            ok = _cn_call_liang(args[k]) if k < len(args) else None
            if ok is None:
                continue
            seen.append((rel, nxt))
            if not ok:
                FAILS.append(f"{rel}:{_line_of(src, pos)}: 量词「{nxt}」前的 {args[k].strip()[:40]} 没带 liang，"
                             f"数到 2 上屏写「二{nxt}」：{lit[:40]}")
    for name, body in _gd_funcs(src):
        if CHENG_CONCAT_RE.search(body) and '"两"' not in body:
            FAILS.append(f"{rel}: {name} 手拼「…成」，数到 2 写不出「两成」")
    return seen


def _check_cn_helpers():
    for rel, name in CN_HELPERS:
        src = _read_main_family() if rel == "scripts/Main.gd" else open(os.path.join(ROOT, rel), encoding="utf-8").read()
        body = dict(_gd_funcs(src)).get(name, "")
        head = body.split("\n", 1)[0]
        if "liang" not in head or not ('"两"' in body or re.search(r"cn_num\(\s*\w+\s*,\s*liang\s*\)", body)):
            FAILS.append(f"{rel}: {name} 不认 liang（带 true 也写不出「两」）")


def _check_delta_note(text, tag, seen=None):
    """括注（全角圆括号）外的带符号增减判红、「X添」判红；括注里的记作已认（供防沉默绿）。"""
    for m in DELTA_NOTE_RE.finditer(text):
        depth = text.count("（", 0, m.start()) - text.count("）", 0, m.start())
        if depth > 0:
            if seen is not None:
                seen.append(text)
            continue
        FAILS.append(f"{tag}: 记事句里写成钮文记号「{m.group(0)}」——写「{m.group(1)}加 N / {m.group(1)}减 N」：{text[:48]}")
    for m in DELTA_TIAN_RE.finditer(text):
        FAILS.append(f"{tag}: 「{m.group(0)}」——增减统一写「{m.group(1)}加」：{text[:48]}")


def _check_interpunct(text, tag):
    if HALF_INTERPUNCT in text:
        FAILS.append(f"{tag}: 间隔号写成半角「·」——全作写全角「・」：{text[:48]}")


INTERPUNCT_NORMALIZE_RE = re.compile(r"\.(?:replace|trim_suffix|trim_prefix)\(\s*$")


def _check_interpunct_bare(src, rel):
    """不带汉字的串（拼接用的分隔符，如 "·".join(bits)）另扫一遍；把半角点改成全角的归一化写法（.replace("·", …)）放过。"""
    for lit, pos in _gd_strings_only(src):
        if HALF_INTERPUNCT not in lit or _has_cjk(lit):
            continue
        if INTERPUNCT_NORMALIZE_RE.search(src[max(0, pos - 40):pos - 1]):
            continue
        FAILS.append(f"{rel}:{_line_of(src, pos)}: 拼接用的间隔号写成半角「·」——写全角「・」：{src[pos - 1:pos + 12].strip()}")


def _scan_interpunct_bare():
    for dirpath, _dirs, files in os.walk(os.path.join(ROOT, "scripts")):
        for f in sorted(files):
            if f.endswith(".gd"):
                p = os.path.join(dirpath, f)
                _check_interpunct_bare(open(p, encoding="utf-8").read(), p[len(ROOT) + 1:])


def _game_data_files():
    """scripts 下 .gd 里以 res://data/<名>.json 引到的数据档名——游戏真读的那几份。"""
    out = set()
    for dirpath, _dirs, files in os.walk(os.path.join(ROOT, "scripts")):
        for f in files:
            if f.endswith(".gd"):
                out.update(GAME_DATA_RE.findall(open(os.path.join(dirpath, f), encoding="utf-8").read()))
    return out


def _game_data_texts(files):
    """files 里各档上屏的文本值：yield (档名, 路径, 键, 文本)。/meta 与 GLYPH_SKIP_KEYS 跳过；人物原稿不读。"""
    codex = os.path.basename(CODEX_JSON)
    for f in sorted(files):
        if (f.startswith("characters") and f != codex) or f == "companions.json":
            continue
        try:
            d = json.load(open(os.path.join(ROOT, "data", f), encoding="utf-8"))
        except (OSError, ValueError):
            continue
        for path, key, text in _walk_json_strings(d):
            if key not in GLYPH_SKIP_KEYS and not path.startswith("/meta"):
                yield f, path, key, text


def _chart_layer(f, path):
    """海图宋式旧题签：chart_labels.json 整份与 ports.json 各港的 chart.*（图上主名 / 小字）。"""
    return f == CHART_LABEL_JSON or (f == "ports.json" and CHART_PORT_KEY in path)


def _scan_game_data():
    """钉 O 扩到数据、钉 T：游戏读的数据档上屏文本值不写半角「·」；地名不写异写（海图宋式题签除外）。"""
    files = _game_data_files()
    for must in GAME_DATA_MUST:
        if must not in files:
            FAILS.append(f"data/{must}: 钉 O / T 认不出它是游戏读的数据档——scripts 里 res://data/ 的引用写法改了")
    for f, path, key, text in _game_data_texts(files):
        tag = f"data/{f}:{path}"
        _check_interpunct(text, tag)
        _check_slash(text, tag)
        if key == "name":
            _check_name_slash(text, tag)
        if not _chart_layer(f, path):
            _check_place_variants(text, tag)
            _check_trad(text, tag)


def _check_place_variants(text, tag):
    for bad, good in PLACE_VARIANTS:
        if bad in text:
            FAILS.append(f"{tag}: 地名写成「{bad}」——港名与别处上屏文字都写「{good}」（只有海图宋式题签照宋人写）：{text[:48]}")


def _check_trad(text, tag):
    """钉 V：汉字不在 GB2312、也没登记进 OUTSIDE_GB_OK 的，一串报第一个。"""
    for ch in dict.fromkeys(text):
        o = ord(ch)
        if ch in OUTSIDE_GB_OK or not (0x3400 <= o <= 0x9FFF or 0xF900 <= o <= 0xFAFF or o >= 0x20000):
            continue
        try:
            ch.encode("gb2312")
        except UnicodeEncodeError:
            FAILS.append(f"{tag}: 「{ch}」U+{o:04X} 不在 GB2312——简体正文疑夹了繁体 / 日本新字体 / 异体；"
                         f"若是史名、地名一类正字，登记进 OUTSIDE_GB_OK 写明缘由：{text[:48]}")
            return


def _check_slash(text, tag):
    if FULLWIDTH_SLASH in text:
        FAILS.append(f"{tag}: 斜线写成全角「／」——全作写半角「 / 」（两边空格）：{text[:48]}")


def _check_name_slash(text, tag):
    if "/" in text or FULLWIDTH_SLASH in text:
        FAILS.append(f"{tag}: 名目「{text}」里用斜线并列——名目里并列的两样写「・」（同门牌副题「过秤・买卖」）")


def _check_role_hints(roles, crew_src, game_src, tag):
    """每个职事 effect_hint 的每一句：登记过、登记的函数读本职事品级、Crew.gd 以外有调用。返回核过的句数。"""
    funcs = dict(_gd_funcs(crew_src))
    n = 0
    for r in roles:
        rid, rname = str(r.get("id", "")), str(r.get("name", ""))
        for clause in re.split(r"[，、；]", str(r.get("effect_hint", ""))):
            clause = clause.strip("。 ")
            if not clause:
                continue
            fn = ROLE_HINT_FN.get(clause)
            if fn is None:
                FAILS.append(f"{tag}: 职事「{rname}」提示「{clause}」没有登记接着它的 Crew 加成函数（ROLE_HINT_FN）"
                             "——代码里没有这条效力就别写")
                continue
            n += 1
            if f'level_of("{rid}")' not in funcs.get(fn, ""):
                FAILS.append(f"{tag}: 职事「{rname}」提示「{clause}」登记的 Crew.{fn} 不读「{rid}」的品级——效力不归这个职事")
            elif not re.search(r"(?<![\w.])Crew\.%s\(" % fn, game_src):
                FAILS.append(f"{tag}: 职事「{rname}」提示「{clause}」登记的 Crew.{fn} 在 {CREW_GD} 以外没有调用——效力没接进游戏")
    return n


def _self_test():
    """每条钉至少一负样须抓到；抓不到 = 钉路已瞎，自检红。"""
    bad = []
    for kind, txt, want_key in _NEG_CASES:
        got = _neg_probe(kind, txt)
        # want_key 须出现在某条抓到消息里
        ok = any(want_key.split(":")[0] in g or want_key in g for g in got)
        # 特例：「帐当账」文案里实际写的是「账务「账」误作「帐」——
        if want_key == "帐当账":
            ok = any("帐" in g and "账" in g for g in got)
        if not ok:
            bad.append(f"{kind} 负样「{txt}」未被抓到（want {want_key}, got {got[:60]}）")
    return bad


def _self_test_event_fame():
    """钉 G 自检：钮文 +6、回调 add_fame(4) 须判红；+6 / add_fame(6) 须判绿。"""
    bad = []
    tpl = '\t_add_event_action("交出一条船（名声 +6）", _on_x)\n\nfunc _on_x() -> void:\n\tGameState.add_fame(%d)\n'
    saved = FAILS[:]
    try:
        for n, want_red in ((4, True), (6, False)):
            FAILS.clear()
            seen = _check_event_fame(tpl % n, "self")
            if not seen or bool(FAILS) != want_red:
                bad.append(f"钉 G 自检：回调 add_fame({n}) 判{'红' if FAILS else '绿'}，应判{'红' if want_red else '绿'}")
    finally:
        FAILS.clear()
        FAILS.extend(saved)
    return bad


def _self_test_event_supply():
    """钉 P 自检：回调扣一成，钮文没写 / 写成两成须判红，写「（水粮 −1 成）」须判绿。"""
    bad = []
    tpl = ('\t_add_event_action("%s", _on_x)\n\nfunc _on_x() -> void:\n'
           '\tFleet.water = maxi(0, Fleet.water - int(ceil(Fleet.water * 0.1)))\n'
           '\tFleet.food = maxi(0, Fleet.food - int(ceil(Fleet.food * 0.1)))\n')
    saved = FAILS[:]
    try:
        for label, want_red in (("分些水粮，不载人", True), ("分些水粮，不载人（水粮 −2 成）", True),
                                ("分些水粮，不载人（水粮 −1 成）", False)):
            FAILS.clear()
            seen = _check_event_supply(tpl % label, "self")
            if not seen or bool(FAILS) != want_red:
                bad.append(f"钉 P 自检：钮文「{label}」判{'红' if FAILS else '绿'}，应判{'红' if want_red else '绿'}")
    finally:
        FAILS.clear()
        FAILS.extend(saved)
    return bad


def _self_test_sea_fame_log():
    """钉 Q 自检：+= 1 不写 / 写反「名声加」对 -= 4 须判红；照实写、add_fame 写「名声加 %d」须判绿。"""
    bad = []
    cases = (('\tGameState.fame += 1\n\t_log("船慢慢漂远了。")\n', True),
             ('\tGameState.fame -= 4\n\t_log("罚钱 80，名声加 4。")\n', True),
             ('\tGameState.fame += 1\n\t_log("船慢慢漂远了。名声加 1。")\n', False),
             ('\tGameState.add_fame(-4)\n\t_log("被哨船追上。罚钱 80。")\n', True),
             ('\tGameState.add_fame(6)\n\t_log("小官记了你的名字。名声加 6。")\n', False),
             ('\tvar r: Dictionary = GameState.add_fame(3)\n\tvar promo := "名声加 %d。" % int(r.get("gained", 0))\n', False))
    saved = FAILS[:]
    try:
        for body, want_red in cases:
            FAILS.clear()
            seen = _check_sea_fame_log("func _on_x() -> void:\n" + body, "self")
            if not seen or bool(FAILS) != want_red:
                bad.append(f"钉 Q 自检：「{body.strip()[:40]}」判{'红' if FAILS else '绿'}，应判{'红' if want_red else '绿'}")
    finally:
        FAILS.clear()
        FAILS.extend(saved)
    return bad


def _self_test_door_tips():
    """钉 R 自检：专名门牌的提示写了别的字须判红；原字写出（「・」不计）、通名门不复述门牌须判绿。"""
    tpl = ('const GENERIC_FACILITIES := [\n\t{"id": "city_market", "title": "牙行", "subtitle": "过秤・买卖"},\n]\n'
           'const DOOR_TIP := {\n\t"market": "牙人过秤开票。",\n\t"siege_grain": "市集屯粮。",\n\t"%s": "%s",\n}\n'
           'const CARD_SIEGE_GRAIN := "siege_grain"\nconst CARD_X := "%s"\n\n'
           'func _cards() -> Array:\n\treturn [{"id": CARD_SIEGE_GRAIN, "title": "市场"}, {"id": CARD_X, "title": "%s"}]\n')
    cases = ((("siege_nangshan", "南山下设伏。", "囊山"), True), (("siege_nangshan", "囊山下设伏。", "囊山"), False),
             (("special_resign_1275", "临安辞呈批语。", "临安・辞呈批语"), False))
    bad = []
    saved = FAILS[:]
    try:
        for (key, tip, title), want_red in cases:
            FAILS.clear()
            seen = _check_door_tips(tpl % (key, tip, key, title), "self")
            if seen != [key] or bool(FAILS) != want_red:
                bad.append(f"钉 R 自检：门牌「{title}」提示「{tip}」判{'红' if FAILS else '绿'}（比过 {seen}），应判{'红' if want_red else '绿'}、只比这一扇")
    finally:
        FAILS.clear()
        FAILS.extend(saved)
    return bad


def _self_test_door_pages():
    """钉 S 自检：门牌没有同名页题、港景门牌与九门不同字须判红；三处同字须判绿。"""
    src = 'const GENERIC_FACILITIES := [\n\t{"id": "city_residence", "title": "%s", "subtitle": "账本・歇息"},\n]\n'
    cases = (("住宅", "住宅", True), ("住处", "住宅", True), ("住处", "住处", False))
    bad = []
    saved = FAILS[:]
    try:
        for door, port_door, want_red in cases:
            FAILS.clear()
            seen = _check_door_pages(src % door, {"住处", "牙行"},
                                     [{"id": "quanzhou", "facilities": [{"id": "city_residence", "title": port_door}]}], "self")
            if seen != ["city_residence"] or bool(FAILS) != want_red:
                bad.append(f"钉 S 自检：门牌「{door}」/ 港景「{port_door}」/ 页题「住处」判{'红' if FAILS else '绿'}，应判{'红' if want_red else '绿'}")
    finally:
        FAILS.clear()
        FAILS.extend(saved)
    return bad


def _self_test_place_variants():
    """钉 T 自检：上屏文字写「彭湖」须判红、写「澎湖」须判绿；海图题签（chart_labels / ports 的 chart.*）认作宋式不比。"""
    bad = []
    saved = FAILS[:]
    try:
        for text, want_red in (("彭湖与流求之间的水道", True), ("澎湖与流求之间的水道", False)):
            FAILS.clear()
            _check_place_variants(text, "self")
            if bool(FAILS) != want_red:
                bad.append(f"钉 T 自检：「{text}」判{'红' if FAILS else '绿'}，应判{'红' if want_red else '绿'}")
    finally:
        FAILS.clear()
        FAILS.extend(saved)
    for f, path, want in (("ports.json", "/ports[6]/chart/label", True), (CHART_LABEL_JSON, "/labels[11]/text", True),
                          ("ports.json", "/ports[6]/name", False), ("discoveries.json", "/discoveries[2]/location", False)):
        if _chart_layer(f, path) != want:
            bad.append(f"钉 T 自检：{f}:{path} 认作海图题签 {not want}，应为 {want}")
    return bad


def _self_test_trad():
    """钉 V 自检：夹繁体（東 / 時）、日本新字体（対）须判红；登记过的史名（璥、赵㬎）与常用简体句须判绿；
    白名单里不许混进 GB2312 内的字（那是登记错了）。"""
    cases = (("海東来的船", True), ("回来時后面跟着人", True), ("船过対马", True),
             ("她与幼孙陈璥被扣在福州尼寺", False), ("赵㬎出降", False), ("桅斗上的人喊了一声。", False))
    bad = []
    saved = FAILS[:]
    try:
        for text, want_red in cases:
            FAILS.clear()
            _check_trad(text, "self")
            if bool(FAILS) != want_red:
                bad.append(f"钉 V 自检：「{text}」判{'红' if FAILS else '绿'}，应判{'红' if want_red else '绿'}")
    finally:
        FAILS.clear()
        FAILS.extend(saved)
    for ch in OUTSIDE_GB_OK:
        try:
            ch.encode("gb2312")
            bad.append(f"钉 V 自检：OUTSIDE_GB_OK 登记的「{ch}」本在 GB2312 内，不必登记")
        except UnicodeEncodeError:
            pass
    return bad


def _self_test_slash():
    """钉 W 自检：全角「／」判红，半角「 / 」判绿；名目里的斜线判红、「・」判绿。"""
    bad = []
    saved = FAILS[:]
    try:
        for text, want_red in (("舱中%s　%d／委办 %d", True), ("跳过 ›　Esc ／ 右键", True),
                               ("舱中%s　%d / 委办 %d", False), ("收编 / 卖掉 / 放走", False)):
            FAILS.clear()
            _check_slash(text, "self")
            if bool(FAILS) != want_red:
                bad.append(f"钉 W 自检：「{text}」判{'红' if FAILS else '绿'}，应判{'红' if want_red else '绿'}")
        for name, want_red in (("货单/押字", True), ("货单・押字", False)):
            FAILS.clear()
            _check_name_slash(name, "self")
            if bool(FAILS) != want_red:
                bad.append(f"钉 W 自检：名目「{name}」判{'红' if FAILS else '绿'}，应判{'红' if want_red else '绿'}")
    finally:
        FAILS.clear()
        FAILS.extend(saved)
    return bad


def _self_test_cargo_frac():
    """钉 K 自检：实扣 0.3、札记写「半个货舱」「两成货」须判红，写「三成货」须判绿；不调 lose_cargo_ratio 的函数不比。"""
    bad = []
    tpl = 'func _on_x() -> void:\n\tvar lost := Fleet.lose_cargo_ratio(0.3)\n\t_log("拿不出买路钱，他们自己动手%s。")\n'
    saved = FAILS[:]
    try:
        for said, want_red in (("搬空了半个货舱", True), ("搬走了两成货", True), ("搬走了三成货", False)):
            FAILS.clear()
            seen = _check_cargo_frac(tpl % said, "self")
            if not seen or bool(FAILS) != want_red:
                bad.append(f"钉 K 自检：札记「{said}」判{'红' if FAILS else '绿'}，应判{'红' if want_red else '绿'}")
        FAILS.clear()
        if _check_cargo_frac('func _on_y() -> void:\n\t_log("他们搬走了半个货舱。")\n', "self") or FAILS:
            bad.append("钉 K 自检：不调 lose_cargo_ratio 的函数也被比了")
    finally:
        FAILS.clear()
        FAILS.extend(saved)
    return bad


def _self_test_liang():
    """钉 L 自检：量词前 cn_num 不带 liang、手拼「成」不会写「两」须判红；带了 / 序数 / 会写「两」须判绿。"""
    bad = []
    cases = (
        ('func f() -> String:\n\treturn "%s成" % cn_num(2)\n', True),
        ('func f() -> String:\n\treturn "%s成" % cn_num(2, true)\n', False),
        ('func f() -> String:\n\treturn "第%s阵" % _cn_num(2)\n', False),
        ('func f() -> String:\n\treturn "%s%s成" % [NAMES[k], StatusHud.cn_num(x)]\n', True),
        ('func f() -> String:\n\treturn "%s%s成" % [\n\t\tNAMES[k], StatusHud.cn_num(x, true),\n\t]\n', False),
        ('func f() -> String:\n\tvar d := ["一", "二"]\n\treturn d[n] + "成"\n', True),
        ('func f() -> String:\n\tvar d := ["一", "二"]\n\treturn ("两" if n == 2 else d[n]) + "成"\n', False),
    )
    saved = FAILS[:]
    try:
        for src, want_red in cases:
            FAILS.clear()
            _check_liang(src, "self")
            if bool(FAILS) != want_red:
                bad.append(f"钉 L 自检：{src.splitlines()[1].strip()[:44]} 判{'红' if FAILS else '绿'}，应判{'红' if want_red else '绿'}")
    finally:
        FAILS.clear()
        FAILS.extend(saved)
    return bad


def _self_test_delta_note():
    """钉 N 自检：记事句的 +N / −N、「名声添」判红；括注预告与「名声加 / 减」判绿。"""
    cases = (
        ("委办交清，牙行付了 %d 钱。名声 +1。", True),
        ("[color=red]被哨船追上。罚钱 %d，名声 −4。[/color]", True),
        ("毁约即扣 %d 钱、名声 −1；误期作废同罚。", True),
        ("【呈报】「%s」入案。赏钱 %d，名声添 %d。", True),
        ("交出一条船（名声 +6）", False),
        ("替族里跑一趟事（费 6 日・30 钱，乡土 +3）", False),
        ("委办交清，牙行付了 %d 钱。名声加 1。", False),
        ("没有停。士气减 3。", False),
    )
    bad = []
    saved = FAILS[:]
    try:
        for text, want_red in cases:
            FAILS.clear()
            _check_delta_note(text, "self")
            if bool(FAILS) != want_red:
                bad.append(f"钉 N 自检：「{text[:24]}」判{'红' if FAILS else '绿'}，应判{'红' if want_red else '绿'}")
    finally:
        FAILS.clear()
        FAILS.extend(saved)
    return bad


def _self_test_interpunct():
    """钉 O 自检：半角「·」判红、全角「・」判绿。"""
    bad = []
    saved = FAILS[:]
    try:
        for text, want_red in (("歇 10 日　150\u00b7误期", True), ("歇 10 日　150・误期", False)):
            FAILS.clear()
            _check_interpunct(text, "self")
            if bool(FAILS) != want_red:
                bad.append(f"钉 O 自检：「{text}」判{'红' if FAILS else '绿'}，应判{'红' if want_red else '绿'}")
        for src, want_red in (('\treturn s + "\u00b7".join(bits)\n', True), ('\treturn t.replace("\u00b7", "・")\n', False)):
            FAILS.clear()
            _check_interpunct_bare(src, "self")
            if bool(FAILS) != want_red:
                bad.append(f"钉 O 自检：{src.strip()} 判{'红' if FAILS else '绿'}，应判{'红' if want_red else '绿'}")
    finally:
        FAILS.clear()
        FAILS.extend(saved)
    return bad


def _self_test_role_hints():
    """钉 M 自检：未登记的句、登记到别的职事的函数、没接进游戏的函数都须判红；照实的提示判绿。"""
    crew_src = ('func level_of(r):\n\treturn 0\n\nfunc speed_factor() -> float:\n\treturn 1.0 + 0.06 * level_of("huozhang")\n\n'
                'func interpreter_edge(p) -> float:\n\treturn 0.07 * level_of("tongshi")\n')
    game = "var v := Crew.speed_factor()\nvar e := Crew.interpreter_edge(pid)\n"
    cases = (
        ([{"id": "huozhang", "name": "火长", "effect_hint": "日行更远"}], game, False),
        ([{"id": "huozhang", "name": "火长", "effect_hint": "日行更远，不易失道"}], game, True),
        ([{"id": "zashi", "name": "杂事", "effect_hint": "在异国港口买卖更划算"}], game, True),
        ([{"id": "huozhang", "name": "火长", "effect_hint": "日行更远"}], "var e := Crew.interpreter_edge(pid)\n", True),
    )
    bad = []
    saved = FAILS[:]
    try:
        for roles, g, want_red in cases:
            FAILS.clear()
            _check_role_hints(roles, crew_src, g, "self")
            if bool(FAILS) != want_red:
                bad.append(f"钉 M 自检：{roles[0]['name']}「{roles[0]['effect_hint']}」判{'红' if FAILS else '绿'}，应判{'红' if want_red else '绿'}")
    finally:
        FAILS.clear()
        FAILS.extend(saved)
    return bad


def _self_test_glyphs(cmap):
    """钉 I 自检：字库读出来要像个文楷子集（常用字在、基本汉字区不全在）；常用字句判绿，
    字库外的字判红。cmap 读坏（空 / 全收）时这里先红，不让后面整扫沉默放行。"""
    if len(cmap) < 7000 or any(ord(c) not in cmap for c in "一桅斗上的人「」・，。"):
        return [f"钉 I 自检：{BODY_FONT} 读出 {len(cmap)} 个码位、常用字不全——字库不在或读法失真"]
    absent = next((chr(c) for c in range(0x4E00, 0x9FA6) if c not in cmap), "")
    if not absent:
        return [f"钉 I 自检：{BODY_FONT} 读出基本汉字区全收——子集不该如此，读法失真（真改发全量字库就改这条自检）"]
    bad = []
    saved = dict(GLYPH_MISS)
    try:
        GLYPH_MISS.clear()
        _check_glyphs("桅斗上的人喊了一声。", "self", cmap)
        if GLYPH_MISS:
            bad.append(f"钉 I 自检：常用字句被判缺字 {sorted(GLYPH_MISS)}")
        GLYPH_MISS.clear()
        _check_glyphs("桅斗上的%s望手。" % absent, "self", cmap)
        if list(GLYPH_MISS) != [absent]:
            bad.append(f"钉 I 自检：字库外的「{absent}」没被单独抓到（抓到 {sorted(GLYPH_MISS)}）")
    finally:
        GLYPH_MISS.clear()
        GLYPH_MISS.update(saved)
    return bad


def _scan_event_fame():
    rel = "scripts/SeaChart.gd"
    src = open(os.path.join(ROOT, rel), encoding="utf-8").read()
    seen = _check_event_fame(src, rel)
    for must in EVENT_FAME_MUST:
        if not any(must in lab for lab in seen):
            FAILS.append(f"{rel}: 钉 G 没抓到「{must}」钮文的「（名声 +N）」——钮文缺数或改了格式")


def _scan_event_supply():
    rel = "scripts/SeaChart.gd"
    src = open(os.path.join(ROOT, rel), encoding="utf-8").read()
    seen = _check_event_supply(src, rel)
    for must in SUPPLY_CUT_MUST:
        if not any(must in lab for lab in seen):
            FAILS.append(f"{rel}: 钉 P 没比到「{must}」钮的水粮成数——回调改了扣法或钮文改了写法")


def _scan_sea_fame_log():
    rel = "scripts/SeaChart.gd"
    src = open(os.path.join(ROOT, rel), encoding="utf-8").read()
    seen = _check_sea_fame_log(src, rel)
    for must in SEA_FAME_MUST:
        if must not in seen:
            FAILS.append(f"{rel}: 钉 Q 没比到 {must} 的名声增减——改名声的写法变了")


def _scan_door_tips():
    src = _read_main_family()
    seen = _check_door_tips(src, DOOR_GD)
    for must in DOOR_TIP_MUST:
        if must not in seen:
            FAILS.append(f"{DOOR_GD}: 钉 R 没比到「{must}」门的悬停提示——DOOR_TIP 或门牌的写法改了")


def _scan_door_pages():
    main_src = open(os.path.join(ROOT, DOOR_GD), encoding="utf-8").read()
    titles = set()
    for dirpath, _dirs, files in os.walk(os.path.join(ROOT, "scripts")):
        for f in sorted(files):
            if f.endswith(".gd"):
                titles.update(PAGE_TITLE_RE.findall(open(os.path.join(dirpath, f), encoding="utf-8").read()))
    try:
        scenes = json.load(open(os.path.join(ROOT, SCENES_JSON), encoding="utf-8")).get("scenes", [])
    except (OSError, ValueError):
        scenes = []
        FAILS.append(f"{SCENES_JSON}: 钉 S 读不到港景的门牌")
    seen = _check_door_pages(main_src, titles, scenes, DOOR_GD)
    for must in DOOR_PAGE_MUST:
        if must not in seen:
            FAILS.append(f"{DOOR_GD}: 钉 S 没比到「{must}」的门牌——GENERIC_FACILITIES 的写法改了")


def _scan_cargo_frac():
    seen = set()
    for dirpath, _dirs, files in os.walk(os.path.join(ROOT, "scripts")):
        for f in sorted(files):
            if not f.endswith(".gd"):
                continue
            p = os.path.join(dirpath, f)
            rel = p[len(ROOT) + 1:].replace(os.sep, "/")
            src = open(p, encoding="utf-8").read()
            if "lose_cargo_ratio(" in src:
                seen.update((rel, name) for name, _said in _check_cargo_frac(src, rel))
    for rel, name in CARGO_FRAC_MUST:
        if (rel, name) not in seen:
            FAILS.append(f"{rel}: 钉 K 没抓到 {name} 札记里的货损成数——札记改了写法或正则抓空")


def _scan_liang():
    seen = set()
    for dirpath, _dirs, files in os.walk(os.path.join(ROOT, "scripts")):
        for f in sorted(files):
            if not f.endswith(".gd"):
                continue
            p = os.path.join(dirpath, f)
            rel = p[len(ROOT) + 1:].replace(os.sep, "/")
            _src = _read_main_family() if rel == "scripts/Main.gd" else open(p, encoding="utf-8").read()
            seen.update(_check_liang(_src, rel))
    for rel, cls in CN_LIANG_MUST:
        if (rel, cls) not in seen:
            FAILS.append(f"{rel}: 钉 L 没认出「%s{cls}」前带 liang 的 cn_num——格式串或实参解析坏了")
    _check_cn_helpers()


DELTA_PAREN_SEEN = []


def _scan_delta_paren_must():
    for rel, label in DELTA_PAREN_MUST:
        src = open(os.path.join(ROOT, rel), encoding="utf-8").read()
        if not any(label in t and t in src for t in DELTA_PAREN_SEEN):
            FAILS.append(f"{rel}: 钉 N 没认出「{label}」钮文括注里的增减——正则抓空或钮文改了格式")


def _scan_role_hints():
    roles = json.load(open(os.path.join(ROOT, CREW_JSON), encoding="utf-8")).get("roles", [])
    crew_src = open(os.path.join(ROOT, CREW_GD), encoding="utf-8").read()
    game = []
    for dirpath, _dirs, files in os.walk(os.path.join(ROOT, "scripts")):
        for f in sorted(files):
            p = os.path.join(dirpath, f)
            if f.endswith(".gd") and p[len(ROOT) + 1:].replace(os.sep, "/") != CREW_GD:
                game.append(_code_only_gd(open(p, encoding="utf-8").read()))
    n = _check_role_hints(roles, crew_src, "\n".join(game), CREW_JSON)
    if n < len(ROLE_HINT_FN):
        FAILS.append(f"{CREW_JSON}: 钉 M 只核到 {n} 句职事提示，ROLE_HINT_FN 登记了 {len(ROLE_HINT_FN)} 句"
                     "——提示读不到，或改了提示没同步登记表")


def _code_only_gd(src):
    """去掉 # 注释（字符串里的 # 不算），只留代码供「有没有调用」判断。"""
    out, i, n = [], 0, len(src)
    while i < n:
        c = src[i]
        if c in "\"'":
            j = _skip_str(src, i)
            out.append(src[i:j])
            i = j
            continue
        if c == "#":
            while i < n and src[i] != "\n":
                i += 1
            continue
        out.append(c)
        i += 1
    return "".join(out)


def _scan_crew_left_wiring():
    rel = "scripts/GameManager.gd"
    src = open(os.path.join(ROOT, rel), encoding="utf-8").read()
    body = _func_body_gd(src, "skip_years")
    if not body:
        FAILS.append(f"{rel}: 钉 H 找不到 func skip_years")
        return
    if "crew_left_line(" not in body:
        FAILS.append(f"{rel}: skip_years 的「没有再上船」一句没走 crew_left_line（单人会写成「有的…有的…」）")
    for lit, _pos in _gd_strings_only(body):
        if "有的回了乡" in lit:
            FAILS.append(f"{rel}: skip_years 内联了多人句「{lit[:40]}」，只走一人时说不通")


def main():
    cmap = _ttf_cmap(os.path.join(ROOT, BODY_FONT))
    glyph_fails = _self_test_glyphs(cmap)
    if glyph_fails:
        cmap = None
    self_fails = _self_test() + _self_test_event_fame() + _self_test_cargo_frac() + _self_test_liang() + _self_test_role_hints() + _self_test_delta_note() + _self_test_interpunct() + _self_test_event_supply() + _self_test_sea_fame_log() + glyph_fails
    self_fails += _self_test_door_tips() + _self_test_door_pages() + _self_test_place_variants() + _self_test_trad()
    self_fails += _self_test_slash()
    _scan_gd_strings(cmap)
    _scan_json_text()
    _scan_pending_districts()
    _scan_data_glyphs(cmap)
    _scan_pending_glyphs(cmap)
    _scan_tscn_glyphs(cmap)
    _report_glyphs()
    _scan_combat_data()
    _scan_event_fame()
    _scan_event_supply()
    _scan_sea_fame_log()
    _scan_crew_left_wiring()
    _scan_cargo_frac()
    _scan_liang()
    _scan_role_hints()
    _scan_delta_paren_must()
    _scan_interpunct_bare()
    _scan_game_data()
    _scan_door_tips()
    _scan_door_pages()
    all_fails = self_fails + FAILS
    if all_fails:
        print("结果：%d 项问题" % len(all_fails))
        for m in all_fails:
            print("   ✗ " + m)
        return 1
    print("结果：全部通过")
    return 0


if __name__ == "__main__":
    sys.exit(main())
