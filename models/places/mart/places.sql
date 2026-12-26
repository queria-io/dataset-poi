{# 1 行 1 店の公開の表。台帳・公的な施設一覧・AllThePlaces・地図データのどれかの根拠（publish_basis）がある行を載せる。
   組み立ては int_place_all にあり、根拠の無い行は unverified_places にある。細分類は int_place_industry_detail が決める。 #}

-- places を書き直す前に、公開中の places と place_source_ids を stg_place_source_ids_previous が読む
-- depends_on: {{ ref('stg_place_source_ids_previous') }}

{{ place_rows('a.publish_basis is not null') }}
