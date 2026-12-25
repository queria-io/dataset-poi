# 店・施設の履歴

1 行が、1 つの店・施設をある期間 `places.places` に載せていたときの状態です。`valid_from` から `valid_to` の前まで、この状態で載っていました。`valid_to` が NULL の行が今の状態です。

- 名称・住所・区市町村・位置・業種・細分類・状態（`status`）のどれかが変わると、前の行を閉じて新しい行を足します
- `places.places` から無くなった店は、最後の行の `valid_to` が無くなったビルドの時刻になります
- ある時刻に載っていた店の一覧は、`valid_from <= 時刻 and (valid_to is null or valid_to > 時刻)` で絞れます
- 記録はこのデータセットのビルドごとで、店の実際の開業・閉店の日ではありません。突き合わせの規則を直したビルドでも、状態が変わることがあります
- `poi_id` は、出典が ID を付け直したときや、別の出典の店と同じだと分かったときに変わります。同じ店でも前の ID が終わって新しい ID が始まるので、終わった ID の数を閉店の数、新しい ID の数を開業の数として数えないでください。出典の地図の更新を取り込んだビルドでは、多くの店が一度に入れ替わります
- 2026-12-21 より前の行は、それまでに公開したこのデータセットのバージョンの `places` から作りました。最初の行は 2026-12-02 です

## English

Each row is the state of one shop or facility while it was in `places.places` for a period. It was listed in this state from `valid_from` until just before `valid_to`. Rows where `valid_to` is NULL are the current state.

- When the name, address, municipality, location, industry, detailed industry, or status (`status`) changes, the previous row is closed and a new row is added.
- For a shop that is no longer in `places.places`, `valid_to` of its last row is the time of the build in which it disappeared.
- To list the shops that were listed at a given time, filter with `valid_from <= time and (valid_to is null or valid_to > time)`.
- Rows are recorded per build of this dataset, not on the actual dates a shop opened or closed. A build that changes the matching rules can also change states.
- `poi_id` changes when a source reissues its ids, or when the shop is matched to one from another source. The old id then ends and a new one starts for the same shop, so do not count ended ids as closings or new ids as openings. Many shops are replaced at once in a build that takes in an update of a source map.
- Rows before 2026-12-21 were made from `places` in the versions of this dataset published until then. The first rows are from 2026-12-02.
