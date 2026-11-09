{# 公開しない行。同じ区画に後から別の店の許可が出た台帳の店（registry_replaced）で、ほかの根拠の無いもの。
   列は place と同じ。確かめた行は、根拠を足して place に上げる。 #}

select * from {{ ref('int_place_all') }}
where publish_basis is null
