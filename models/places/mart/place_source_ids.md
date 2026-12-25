# 店・施設の出典 ID

1 行が、`places.places` の 1 つの店・施設に対応する出典の ID 1 つです。1 つの店・施設は、出典ごとに複数の行を持てます。

- 出典の ID から店・施設を検索するときは、`source` と `source_id` で絞り、`poi_id` で `places.places` と結合します
- `places.places` の `overture_id`・`foursquare_place_id`・`alltheplaces_id`・`wikidata_id`・`list_code` と同じ対応です
- 重複として 1 つの店にまとめた Overture の行の ID も、まとめ先の店の行として収録します（`is_merged_duplicate` が true）
- 1 つの出典の ID が複数の店・施設に対応することがあります（Foursquare・Wikidata など）
- `poi_id` は、出典が ID を付け直したときや、別の出典の店と同じだと分かったときに変わります。前のバージョンの `poi_id` に対応する今の店は、前のバージョンのこの表と今の表を `source`・`source_id` で結合して検索できます

## English

Each row is one source id that corresponds to one shop or facility in `places.places`. A shop or facility can have several rows per source.

- To find a shop or facility by a source id, filter on `source` and `source_id`, then join `places.places` on `poi_id`.
- The rows hold the same matches as `overture_id`, `foursquare_place_id`, `alltheplaces_id`, `wikidata_id` and `list_code` in `places.places`.
- Ids of Overture rows that were merged into one shop as duplicates are also listed under the shop they were merged into (`is_merged_duplicate` is true).
- One source id can correspond to several shops or facilities (for example Foursquare and Wikidata ids).
- `poi_id` changes when a source reissues its ids, or when the shop is matched to one from another source. To find the current shop for a `poi_id` of an earlier version, join this table in that version with the current one on `source` and `source_id`.
