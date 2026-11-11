{# 1 行 1 店の公開の表。台帳・公的な施設一覧・AllThePlaces・地図データのどれかの根拠（publish_basis）がある行を載せる。
   組み立ては int_place_all にあり、根拠の無い行は place_unverified にある。 #}

select * from {{ ref('int_place_all') }}
where publish_basis is not null
