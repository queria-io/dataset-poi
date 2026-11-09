{# 公開しない行。台帳・公的な施設一覧・AllThePlaces のどの根拠も無い Overture の行（status = unverified）と、
   同じ区画に後から別の店の許可が出た台帳の店（registry_replaced）。
   列は place と同じで、Web サイトの生死（website_status）・Overture の確からしさ（overture_confidence）を持つ。
   確かめた行は、根拠を足して place に上げる。 #}

select * from {{ ref('int_place_all') }}
where publish_basis is null
