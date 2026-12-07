"""名称・住所・電話番号の正規化の対応表を、dbt の Python モデル（models/places/intermediate/int_*_lookup.py）が作るための関数。

正規化の中身は pipelines/normalize.py にある。名称と住所の正規化は都道府県ごとに区市町村名と駅名を設定し直して計算する。
ほかの都道府県の駅名（大阪の「本町」）を東京の店名から外さないため。対応表は行が数百万になるので、1 行ずつ作って
pyarrow の RecordBatchReader で DuckDB に渡し、Python のリストに溜めない。
"""

import itertools
import operator
import re
import unicodedata
from collections.abc import Callable, Iterable, Iterator

import pyarrow as pa

from pipelines import normalize

Municipality = tuple[str, str, str, str]  # (区市町村コード 5 桁, 名称, 都道府県コード, 都道府県名)
BATCH_ROWS = 50_000

NAME_SCHEMA = pa.schema(
    [
        ("pref_code", pa.string()),
        ("name", pa.string()),
        ("name_norm", pa.string()),
        ("name_core", pa.string()),
        ("has_brand", pa.bool_()),
        ("name_bigrams", pa.list_(pa.string())),
        ("romaji_core", pa.string()),
        ("name_romaji", pa.string()),
    ]
)
ADDRESS_SCHEMA = pa.schema(
    [
        ("pref_code", pa.string()),
        ("address", pa.string()),
        ("address_city_code", pa.string()),
        ("address_town", pa.string()),
        ("address_numbers", pa.list_(pa.string())),
        ("address_text", pa.string()),
    ]
)
PHONE_SCHEMA = pa.schema([("phone", pa.string()), ("phone_key", pa.string()), ("phone_key_ward", pa.string())])
PHONES_SCHEMA = pa.schema([("phones", pa.string()), ("phone_keys", pa.list_(pa.string()))])


def reader(schema: pa.Schema, rows: Iterable[dict]) -> pa.RecordBatchReader:
    def batches() -> Iterator[pa.RecordBatch]:
        it = iter(rows)
        while chunk := list(itertools.islice(it, BATCH_ROWS)):
            yield pa.RecordBatch.from_pylist(chunk, schema=schema)

    return pa.RecordBatchReader.from_batches(schema, batches())


def configure_prefecture(cities: list[Municipality], stations: list[str]) -> None:
    """名称・住所の正規化を 1 つの都道府県の区市町村名と駅名で設定する"""
    names = [name for _, name, _, _ in cities]
    wards = [m.group(1) for name in names if (m := re.match(r"^.+?市(.+区)$", name))]
    normalize.configure(names + wards, stations, [cities[0][3]])


def by_prefecture(
    rows: list[tuple[str, str]], cities: list[Municipality], stations: list[tuple[str, str]]
) -> Iterator[tuple[str, Iterator[str]]]:
    """都道府県コードの順に並んだ (都道府県コード, 値) を、都道府県ごとに正規化を設定してから渡す"""
    station_names = {pref: [s for _, s in group] for pref, group in itertools.groupby(sorted(stations), key=operator.itemgetter(0))}
    for pref, group in itertools.groupby(rows, key=operator.itemgetter(0)):
        in_pref = [c for c in cities if c[2] == pref]
        if not in_pref:
            continue
        configure_prefecture(in_pref, station_names.get(pref, []))
        yield pref, (v for _, v in group)


def name_rows(rows: list[tuple[str, str]], cities: list[Municipality], stations: list[tuple[str, str]]) -> Iterator[dict]:
    for pref, values in by_prefecture(rows, cities, stations):
        yield from ({"pref_code": pref, "name": n, **normalize.name_features(n)} for n in values if n)


def address_rows(
    rows: list[tuple[str, str]], cities: list[Municipality], stations: list[tuple[str, str]]
) -> Iterator[dict]:
    city_of_address = city_finder(cities)
    for pref, values in by_prefecture(rows, cities, stations):
        yield from (
            {"pref_code": pref, "address": a, "address_city_code": city_of_address(a, pref), **normalize.address_features(a)}
            for a in values
        )


def phone_rows(phones: Iterable[str]) -> Iterator[dict]:
    # 23 区の台帳には市外局番の無い 8 桁の番号がある
    return ({"phone": p, "phone_key": normalize.phone_key(p), "phone_key_ward": normalize.phone_key(p, "03")} for p in phones)


def phones_rows(phones: Iterable[str]) -> Iterator[dict]:
    return ({"phones": p, "phone_keys": normalize.phone_keys(p)} for p in phones)


def city_finder(municipalities: list[Municipality]) -> Callable[[str, str | None], str | None]:
    """住所の頭の区市町村名から区市町村コードを読む関数を作る。

    都道府県名が頭にあればその都道府県で、無ければ pref_code の都道府県で探す。区市町村名は長いものから比べ、
    政令指定都市の区は「大阪市北区」でも、市名を省いた「北区」でも読む。市名を省いた区名が同じ都道府県に 2 つ
    以上ある（大阪市北区と堺市北区）ときと、政令指定都市の名前の後に区名が読めないときは決めない（NULL）"""
    wards: dict[str, list[tuple[str, str]]] = {}
    for code, name, _, _ in municipalities:
        if (m := re.match(r"^(.+?市)(.+区)$", name)) is not None:
            wards.setdefault(m.group(1), []).append((code, m.group(2)))
    by_pref: dict[str, list[tuple[str, str]]] = {}
    for code, name, pref, _ in municipalities:
        by_pref.setdefault(pref, []).append((code, name))
        if (m := re.match(r"^.+?市(.+区)$", name)) is not None:
            by_pref.setdefault(pref, []).append((code, m.group(1)))
    unique = {
        pref: sorted(
            ((code, name) for code, name in rows if sum(1 for _, n in rows if n == name) == 1),
            key=lambda m: -len(m[1]),
        )
        for pref, rows in by_pref.items()
    }
    pref_by_name = {prefecture: pref for _, _, pref, prefecture in municipalities}
    # 「東京都東京都…」のように都道府県名が重なる台帳もある
    pref_pattern = re.compile("^(" + "|".join(re.escape(n) for n in pref_by_name) + ")+")
    county = re.compile(f"^(?:{normalize.COUNTY})")

    def city_of_address(address: str, pref_code: str | None) -> str | None:
        a = unicodedata.normalize("NFKC", address).replace("　", "").replace(" ", "").strip()
        if (m := pref_pattern.match(a)) is not None:
            pref_code = pref_by_name[m.group(1)]
            a = a[m.end() :]
        a = county.sub("", a, count=1)
        for code, name in unique.get(pref_code or "", []):
            if not a.startswith(name):
                continue
            if name not in wards:
                return code
            rest = a[len(name) :]
            return next((c for c, ward in wards[name] if rest.startswith(ward)), None)
        return None

    return city_of_address
