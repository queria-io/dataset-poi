{# 公開しない行。台帳・公的な施設一覧・AllThePlaces のどの根拠も無い Overture の行（status = unverified）と、
   Overture と対応が付かず、有効期限の無い台帳で許可日が 6 年より前の店（status = registry_only、registry_stale）。
   列は place と同じで、Web サイトの生死（website_status）・Overture の確からしさ（overture_confidence）を持つ。
   確かめた行は、根拠を足して place に上げる。 #}

select * from {{ ref('int_place_all') }}
where publish_basis is null
