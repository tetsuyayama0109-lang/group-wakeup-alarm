"""Web版に入れる日本語フォントを、よく使う字だけにして軽くする。

Web版は、フォントを読み終えるまで画面を出せない（出すと文字が□になる）。全部の字だと圧縮しても約4.7MBあり、
電波の弱い所では開くまで何分もかかる。そこで、GitHub Actions が Web版を作る直前に、このスクリプトで小さくする。
リポジトリの元のフォントは変えない（Android・iPhone のアプリは、全部の字が入ったものをそのまま使う）。

ここに無い字は、Flutter が必要になったときに Google のフォントから自動で読む。

使い方: python scripts/subset-web-font.py assets/fonts/NotoSansJP.ttf
（その場で上書きする。手元で試したあとは、コミットせずに git checkout で戻す）
"""
import pathlib
import sys

from fontTools.subset import Options, Subsetter
from fontTools.ttLib import TTFont

ROOT = pathlib.Path(__file__).resolve().parent.parent

# JIS第1水準に入っていないが、名前や文章でよく見る漢字
NAMES = (
    '翔凜凛珈澪颯絆莉苺惺晟曖昊髙﨑濵德邊邉齋齊嵜櫻澤濱廣國眞條琥珀瑚琳瑛瑶瑤璃璋瓊玲珠琢皓晄晏晞晰暉暄曄朋杞杏枇杷柚栞梛梓椰椋楓榎槙槇樺橙檀毬洸洵浬淳湊'
    '渚湘滉漱澄瀧灯煌燿爽猪獅皐眸睦瞭瞳碩磋祷禎禰禮穣穹竣笙箏篤簾籾粟絃綸綺緋縁羚翠耀聡聰胤脩舜芙芹茉茜茅莞菖萌萠葵蒔蒼蓉蓮蓬蔣蕉蕗藍蘭虹蛍衿裟袈袖詢誼諄諒謙讃豹貰赳跨'
    '輔轟辰迦逞逢遙遥遼邑郁鄭醇采錆鎧鎮鏡閃閏隼雛雫霞靖鞠頌頗颪馨馴駕駿驍魁鮎鯉鯛鳳鴻鵬鷗鷲鷹鸞麒麟麿黎黛鼎龍龜亀堯尭峯峰峻崚嵐嶺嶋嶌巌巖已巳巴巽彗彬徠忽怜恢恕悉悌惟惣慧憐'
    '戊或戟托按拳捷捺挽掬揃撒撰撞擢播斐斡斧斯於旭昂昌昴晃晋晒晦智暢曙曝曳曽檜濤實將專尙彌彥惠應懷戰戲拔搖收敍晚曉榮樂樣檢櫂殘每氣淚淨渴溫滯瀨燈燒爭爲狀獎獨瑞瓜甥甫'
    '畠畢疋疏盃硯祇祿福禱稀稔稟稜穗穰窪竪笈笹篇粥糊紗紘紬絢綜綴綾緖緣縣縱繡纂纏肇肋肴腔膏與苑茄莫菅菱菫萊董葡葺蔦蔭蕎蕨薰藏藝藥虛螺蟬蟹蠟裡裳襖覽謂謠讓賣賴轉迄迪這'
    '郞鄕醉醐醍醬釀釉釘釧銑鋒鋸錘錐錫鍬鎭陷險雁雜雙靜靱響飮饗驗騷體髮鷄鹽麥麵黃黑默齡'
    '傲刹哺喩嗅嘲毀彙恣惧慄憬拉摯楷鬱璧瘍箋籠緻羞訃諧貪踪辣錮塡剝頰𠮟仇儚凌劉勁匁卍喋嘘噂噓嚙囁囃堵塚壬妖姐娃姥姪娼婉媛嫉嬉孕宥寓屑屓屛巫幌廻弛弥悶惚愕慟戌扱拗拶挨捗捻掟揉揶揄'
    '晩朧杖枕柑桶梱棘椀楊楕楠榴槌歪殆殲沫沌渾溢溜漣漕澹灼炒炙炬焚煎煤燻爛狐狗狛狼猾玩珊瑕瓢甦疼痒痺癌皺盂眩睨矜砦祓禿竈笥筍箸篝糞紐絨絡綻罠罵翡耽聘肘膝膵臀臆舐舵苔茸荊莱菩葛葱'
    '蔑蕾薔薇藁虎虻蚊蛇蛙蛛蜂蜘蜜蜻蝉蝋蝎蝦蝶蟻蠅衒袴裾襟覗訊詣誰諦謎貌賑贅赫踵蹴躇躊躾軋輻轍辻辿迂迸逡巡遁遡鄙醒鉈錨鍋鍵鍾鎚鑿閂闇阿陀隙霹靂靄鞄鞍韓韮頁頬頷餅餌饅驕髭鬘鬚魅魔鮪鮭鯨鰻鱈鱗鳩鳶鴨鶯鷺鼠齧'
    '侃侑俠俐俣倖倦倭偲傭僅僧儂兎其冴冶凋函剛劫勿匡卿厨厩叉叡叢吾吞吻哉哨哩啄啞喧喬喰嗣嘉噌噺圃圓圭坐坦埴堺塙壕壘壯壽夷奄奎套妬姦姫娩嬌嬢孟宋宏宍宕宛寅寵屍岡岨岱嵯嵩'
    # 食べ物・生き物・からだ・気持ちなど、ふだんの話に出る字
    '餃餡鮨鰤鱚鯵鰯饂飩焙琲檸檬蠣蛤燵箪毯燭瞼睫痙攣鼾涎臍靭膀胱癇嗽駱駝驢獺蝙蝠蜥蜴蝸蟋蟀饒欒躁憔悴哭咆哮彷徨徘徊朦餉嗚咽辟囮拌鰺鮑鯱鱧鰆鰹鯖鱒鮃鰈蟷螂蜻蛉蛯'
)


def level1():
    """JIS第1水準の漢字（2965字）。"""
    chars = set()
    for row in range(16, 48):
        for col in range(1, 95):
            try:
                chars.add(bytes([0xA0 + row, 0xA0 + col]).decode('euc_jp'))
            except UnicodeDecodeError:
                pass
    return chars


def app_text():
    """アプリの画面や通知に出てくる字。"""
    files = [*ROOT.glob('lib/**/*.dart'), ROOT / 'web/index.html', ROOT / 'functions/index.js']
    return set(''.join(f.read_text(encoding='utf-8') for f in files))


def is_kanji(cp):
    return 0x3400 <= cp <= 0x9FFF or 0xF900 <= cp <= 0xFAFF or cp >= 0x20000


def in_cp932(cp):
    try:
        chr(cp).encode('cp932')
        return True
    except UnicodeEncodeError:
        return False


def main(path):
    font = TTFont(path)
    before = pathlib.Path(path).stat().st_size
    have = set(font.getBestCmap())
    wanted = {ord(c) for c in level1() | set(NAMES) | app_text()}
    # 漢字はしぼる。かな・英数字・記号は残す（㈱や㍻のような囲み文字は、ふつうに打てるものだけ）
    keep = {
        cp for cp in have
        if cp in wanted or (not is_kanji(cp) and (not 0x3200 <= cp <= 0x33FF or in_cp932(cp)))
    }

    options = Options()
    options.notdef_outline = True
    options.name_IDs = ['*']  # 著作権とライセンスの表示を残す
    subsetter = Subsetter(options)
    subsetter.populate(unicodes=keep)
    subsetter.subset(font)
    font.save(path)

    # 壊れたものを公開しないための確認
    result = TTFont(path)
    after = pathlib.Path(path).stat().st_size
    missing = keep - set(result.getBestCmap())
    if missing:
        sys.exit(f'消えてはいけない字が {len(missing)} 個消えました')
    axes = [a.axisTag for a in result['fvar'].axes] if 'fvar' in result else []
    if 'wght' not in axes:
        sys.exit('文字の太さを変えるしくみが消えました')
    if after > before / 2:
        sys.exit(f'小さくなっていません（{before} → {after} バイト）')
    print(f'{len(have)} 字 → {len(keep)} 字、{before / 1e6:.1f}MB → {after / 1e6:.1f}MB（圧縮前）')


if __name__ == '__main__':
    main(sys.argv[1])
