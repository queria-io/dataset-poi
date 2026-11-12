"""台帳と Overture・AllThePlaces を突き合わせるための、名称・住所・電話番号の正規化。

ここで作った列を dbt のモデルが比べる。比べ方（含むか、距離はどこまでか）は dbt の側にあり、
ここは 1 つの値を比べやすい形にするだけ。

- 名称: 全角英数字を半角にして小文字にし、法人格・施設名・駅名・記号・空白を外す（name_norm）。
  さらに「店」「本店」などの語尾を外した屋号の部分（name_core）と、2 文字ずつの組（name_bigrams）
- ローマ字: 名称をヘボン式のローマ字にする（name_romaji）。「銀座ひらやま」と「Ginza Hirayama」を
  同じ形にするため。長音の書き分け（ou / oo / uu）は 1 文字に潰す
- 住所: 町名と、町名の直後に続く番地の数字（丁目・番地・号）。建物名と階の数字は読まない
- 電話番号: 数字だけにして国番号を 0 に戻した 10〜11 桁。チェーンの代表番号（0120 など）は外す
"""

import re
import unicodedata
from functools import cache

import pykakasi

# 範囲の都道府県の区市町村名（lg_code から読む）。政令指定都市の区は「大阪市北区」と「北区」の両方。
# 住所の頭から外し、店名の語尾の地名として外す
_city_names: list[str] = []
# 範囲の都道府県名。住所の頭から外す
_prefecture_names: list[str] = []
# 駅名（国土数値情報の駅）。店名の「〇〇駅」と、語尾の「〇〇店」の地名として外す
_station_names: list[str] = []
_place_re: re.Pattern | None = None
_city_prefix_re: re.Pattern | None = None


def configure(city_names: list[str], station_names: list[str], prefecture_names: list[str]) -> None:
    global _place_re, _city_prefix_re
    _city_names[:] = sorted(set(city_names), key=len, reverse=True)
    _prefecture_names[:] = sorted(set(prefecture_names), key=len, reverse=True)
    # 設定を変えたら、前の設定で計算した値を捨てる
    name_norm.cache_clear()
    _address_key.cache_clear()
    _station_names[:] = sorted(
        {unicodedata.normalize("NFKC", s).lower() for s in station_names if len(s) >= 2},
        key=len,
        reverse=True,
    )
    city_short = sorted(
        {re.sub(r"[区市町村]$", "", n) for n in _city_names if len(n) >= 3},
        key=len,
        reverse=True,
    )
    stations = "|".join(re.escape(s) for s in _station_names)
    branch_places = "|".join([re.escape(s) for s in _station_names] + [re.escape(c) for c in city_short])
    _place_re = re.compile(
        "("
        # 店名に入る「〇〇駅」は、どこにあっても外す
        + f"(?:{stations})駅"
        # 「多摩センター店」「国分寺北口店」「渋谷店」のように地名と「店」だけの語尾は、地名を外して
        # 「店」を残す。「店」は name_core で外れる
        + f"|(?:{branch_places})(?=(?:駅前|南口|北口|東口|西口|中央口)?(?:店|支店|本店)$)"
        + ")"
    )
    prefix = "|".join([*(re.escape(n) for n in [*_prefecture_names, *_city_names]), COUNTY])
    _city_prefix_re = re.compile(rf"^(?:[\s,]*(?:{prefix}))+[\s,]*")


# 郡名（「西多摩郡」「泉南郡」）。lg_code に郡の行は無いので、町村名の前に付く形で外す
COUNTY = r"[^\s\d0-9,]{1,4}郡(?=[^\s\d0-9,]{1,5}[町村])"


CORP = re.compile(
    r"(株式会社|有限会社|合同会社|合資会社|合名会社|一般社団法人|一般財団法人|公益社団法人|公益財団法人"
    r"|社会福祉法人|医療法人|学校法人|生活協同組合|\(株\)|\(有\)|\(同\)|㈱|㈲)"
)
GENERIC = re.compile(r"(駅前店|駅店|前店|号店|支店|本店|店)$")
# 「立川駅南口店」は駅名を外すと「南口店」が残る。改札口の名前も語尾として外し、屋号の無い名前として扱う
GENERIC_GATE = re.compile(r"((?:南|北|東|西|中央)口)?(駅前店|駅店|前店|号店|支店|本店|店)$")
_DASH = re.compile(r"[ー－‐−\-]")
_PUNCT = re.compile(r"[\s\W_]")


def _require_configured() -> None:
    if _place_re is None:
        raise RuntimeError("normalize.configure() has not been called")


@cache
def name_norm(name: str | None) -> str | None:
    """名称を比べる形にする。比べる中身が残らなければ NULL"""
    _require_configured()
    if not name:
        return None
    s = unicodedata.normalize("NFKC", name).lower()
    s = CORP.sub("", s)
    s = _place_re.sub("", s)
    s = _DASH.sub("", s)
    s = _PUNCT.sub("", s)
    return s or None


def name_core(norm: str | None) -> str | None:
    """「店」などの語尾を外した、屋号の部分"""
    if not norm:
        return None
    return GENERIC.sub("", norm) or None


def has_brand(norm: str | None) -> bool:
    """語尾と改札口の名前を外しても 2 文字以上残る。残らない名前（「南口店」）は完全一致でしか比べない"""
    if not norm:
        return False
    # GENERIC_GATE は GENERIC の当たる語尾を必ず含めて外すので、こちらだけ見れば足りる
    return len(GENERIC_GATE.sub("", norm)) >= 2


def bigrams(s: str | None) -> list[str] | None:
    if not s or len(s) < 2:
        return None
    return sorted({s[i : i + 2] for i in range(len(s) - 1)})


_kakasi = pykakasi.kakasi()


@cache
def romaji(norm: str | None) -> str | None:
    """名称（name_norm か name_core）をヘボン式のローマ字にする。英字の名前はそのまま残る"""
    if not norm:
        return None
    s = "".join(part["hepburn"] for part in _kakasi.convert(norm)).lower()
    s = re.sub(r"[^a-z0-9]", "", s)
    # 長音の書き分けを潰す: 「とうきょう」tokyo / 「おお」o / 「ラーメン」ramen
    s = re.sub(r"ou", "o", s)
    s = re.sub(r"([a-z])\1+", r"\1", s)
    return s or None


KANJI_NUM = str.maketrans("一二三四五六七八九", "123456789")
_ADDR_NUMS = re.compile(
    r"\d+(?:(?:丁目\s?|番地の|番地|番|号|の|\s?chome[-‐−－]?|[-‐−－])\d+)*",
    re.IGNORECASE,
)


@cache
def _address_key(address: str | None) -> tuple[str | None, tuple[str, ...]] | None:
    """住所を (町名, 番地の数字) にする。丁目・番地・号・の・ハイフンの書き分けを潰す。
    数字は町名の直後に続く番地の部分だけを読み、建物名や階（「1F」「2階」「8-10-2階」の 2 は 3 つ目より後）は
    読まない。ローマ字の住所（「Tamadaira, 6 Chome-40-4」「243-3 Miya」）は町名を読まず「?」にする"""
    _require_configured()
    if not address:
        return None
    a = unicodedata.normalize("NFKC", address)
    a = _city_prefix_re.sub("", a.replace("　", " ").strip())
    a = a.replace("ヶ", "が").replace("ケ", "が").replace("大字", "").replace("ッ", "ツ")
    a = re.sub(r"^字", "", a)
    a = re.sub(
        r"([一二三四五六七八九])丁目",
        lambda m: m.group(1).translate(KANJI_NUM) + "丁目",
        a,
    )
    m = _ADDR_NUMS.search(a)
    if not m:
        return None
    town = a[: m.start()]
    town = re.sub(r"[\s,、]+$", "", town)
    town = re.sub(r"(丁目|番地|番|号|の|-|‐|−)+$", "", town)
    # 建物名の英字（「Basement」）では町名を捨てない。町名の側に英字があるときだけ読めないとする
    if re.search(r"[A-Za-z]", town):
        town = "?"
    nums = tuple(re.findall(r"\d+", m.group(0))[:3])
    return (town or None, nums)


def address_town(address: str | None) -> str | None:
    key = _address_key(address)
    return key[0] if key else None


def address_numbers(address: str | None) -> list[str] | None:
    key = _address_key(address)
    return list(key[1]) if key and key[1] else None


# チェーンの代表番号（0120・0800 と、事業者の着信課金の 0066・0077・0088 など 00 で始まる番号）・
# ナビダイヤル・IP 電話の番号の頭。店の固定電話ではないので突き合わせに使わない
_SHARED_PHONE = re.compile(r"^(00|0120|0570|0800|0180|050)")


def phone_key(phone: str | None, default_area_code: str | None = None) -> str | None:
    """電話番号を数字だけの 10〜11 桁にする。+81 は 0 に戻す。市外局番の無い 8 桁の番号
    （23 区の台帳の「5738-0590」）は default_area_code を足す"""
    if not phone:
        return None
    s = unicodedata.normalize("NFKC", phone).strip()
    international = s.startswith("+")
    digits = re.sub(r"\D", "", s)
    if international and digits.startswith("81"):
        # 「+81 (0)3-…」「+810077…」のように国番号の後に 0 を残した番号もある
        digits = digits[2:] if digits[2:].startswith("0") else "0" + digits[2:]
    elif len(digits) == 8 and default_area_code:
        digits = default_area_code + digits
    if not (10 <= len(digits) <= 11) or not digits.startswith("0") or _SHARED_PHONE.match(digits):
        return None
    return digits


def phone_keys(phones: str | None) -> list[str] | None:
    """Overture の phones（半角スペース区切り）を phone_key の並びにする"""
    if not phones:
        return None
    keys = sorted({k for p in phones.split(" ") if (k := phone_key(p))})
    return keys or None


def name_features(name: str) -> dict:
    """名称 1 つから、突き合わせに使う列をまとめて作る"""
    norm = name_norm(name)
    core = name_core(norm)
    return {
        "name_norm": norm,
        "name_core": core,
        "has_brand": has_brand(norm),
        "name_bigrams": bigrams(core),
        "romaji_core": romaji(core),
        "name_romaji": romaji(norm),
    }


def address_features(address: str) -> dict:
    return {
        "address_town": address_town(address),
        "address_numbers": address_numbers(address),
        # 建物名を探すための、記号と空白を外しただけの住所
        "address_text": _PUNCT.sub("", unicodedata.normalize("NFKC", address).lower()),
    }
