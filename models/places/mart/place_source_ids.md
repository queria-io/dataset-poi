# 店・施設の出典 ID

1 行が、`places.places` の 1 つの店・施設に対応する出典の ID 1 つです。1 つの店・施設は、出典ごとに複数の行を持てます。

- 出典の ID から店・施設を検索するときは、`source` と `source_id` で絞り、`poi_id` で `places.places` と結合します
- `places.places` の `overture_id`・`foursquare_place_id`・`alltheplaces_id`・`wikidata_id`・`list_code` と同じ対応です
- 重複として 1 つの店にまとめた Overture の行の ID も、まとめ先の店の行として収録します（`is_merged_duplicate` が true）
- 1 つの出典の ID が複数の店・施設に対応することがあります（Foursquare・Wikidata など）
- `poi_id` は、出典が ID を付け直したときや、別の出典の店と同じだと分かったときに変わります。前のバージョンの `poi_id` に対応する今の店は、前のバージョンのこの表と今の表を `source`・`source_id` で結合して検索できます
