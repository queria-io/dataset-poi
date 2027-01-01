---
$schema: https://fdl.queria.io/schemas/table/v1.json
table: places.place_source_ids
title:
  ja: 店・施設の出典 ID
  en: Source ids of shops and facilities
description:
  ja: |-
    1 行が、`places.places` の 1 つの店・施設に対応する出典の ID 1 つです。1 つの店・施設は、出典ごとに複数の行を持てます。

    - 出典の ID から店・施設を検索するときは、`source` と `source_id` で絞り、`poi_id` で `places.places` と結合します
    - 1 つの出典の ID が複数の店・施設に対応することがあります（Foursquare・Wikidata など）
    - `poi_id` は、出典が ID を付け直したときや、別の出典の店と同じだと分かったときに変わります。前の `poi_id` からは `places.place_id_successors` で今の店を引けます

    ほかの注意は、このテーブルのガイドにあります。
  en: |-
    Each row is one source id that corresponds to one shop or facility in `places.places`. A shop or facility can have several rows per source.

    - To find a shop or facility by a source id, filter on `source` and `source_id`, then join `places.places` on `poi_id`
    - One source id can correspond to several shops or facilities (for example Foursquare and Wikidata ids)
    - `poi_id` changes when a source reissues its ids, or when the shop is matched to one from another source. Use `places.place_id_successors` to find the current shop from a previous `poi_id`

    Other notes are in the guide for this table.
topics:
  - POI
  - 店舗
  - 名寄せ
columns:
  - name: poi_id
    title: ID
    description:
      ja: places.places の poi_id
      en: poi_id of places.places
  - name: source
    title:
      ja: 出典の種類
      en: Source type
    description:
      ja: overture（Overture Maps の GERS ID）/ foursquare（Foursquare OS Places の fsq_place_id）/ alltheplaces（AllThePlaces の place_id）/ wikidata（Wikidata の QID）/ 公的な施設一覧の種類（places.places の list_source と同じ値。care・disability・school・medical など）
      en: 'overture (Overture Maps GERS ID) / foursquare (fsq_place_id of Foursquare OS Places) / alltheplaces (place_id of AllThePlaces) / wikidata (Wikidata QID) / type of public facility list (same values as list_source of places.places: care, disability, school, medical, etc.)'
  - name: source_id
    title:
      ja: 出典の ID
      en: Source ID
    description:
      ja: 出典での ID。公的な施設一覧は一覧のコード（事業所番号・学校コードなど。places.places の list_code）
      en: ID in the source. For public facility lists, the list's code (establishment number, school code, etc.; list_code in places.places)
  - name: is_merged_duplicate
    title:
      ja: まとめた重複
      en: Merged duplicates
    description:
      ja: 重複として店にまとめた Overture の行の ID なら true。places.places の列に入っている ID は false
      en: true if it is the ID of an Overture row merged into a store as a duplicate. false for IDs in columns of places.places
---
# 店・施設の出典 ID

1 行が、`places.places` の 1 つの店・施設に対応する出典の ID 1 つです。1 つの店・施設は、出典ごとに複数の行を持てます。

- 出典の ID から店・施設を検索するときは、`source` と `source_id` で絞り、`poi_id` で `places.places` と結合します
- `places.places` の `overture_id`・`foursquare_place_id`・`alltheplaces_id`・`wikidata_id`・`list_code` と同じ対応です
- 重複として 1 つの店にまとめた Overture の行の ID も、まとめ先の店の行として収録します（`is_merged_duplicate` が true）
- 1 つの出典の ID が複数の店・施設に対応することがあります（Foursquare・Wikidata など）
- `poi_id` は、出典が ID を付け直したときや、別の出典の店と同じだと分かったときに変わります。前の `poi_id` に対応する今の店は `places.place_id_successors` にあります
