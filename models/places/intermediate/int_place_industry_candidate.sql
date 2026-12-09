{# 店ごとの日本標準産業分類の細分類（4 桁、平成 25 年改定）の候補。1 行が店と出典の段の組 1 つ。
   int_place_industry_detail が段（rank）の小さい候補を採り、industry_detail_benchmarks が段どうしを突き合わせる。
   経済センサス‐活動調査（令和 3 年）と同じ改定で、
   中分類（industry_code）の内訳になる。細分類は industry_code の頭 2 桁と同じものだけを採り、決まらなければ行を作らない。
   採る順は次のとおりで、同じ段で複数の規則に当たれば priority の小さい規則を採る。規則は
   reference/places/industry_detail_rule.csv にある。
   1. registry: 台帳・一覧の業種（business_types）。環境衛生の台帳の種別、医療機関・学校・介護サービス・保育の一覧の種類、
      食品の台帳で飲食店営業の括弧に書かれた業態（「飲食店営業(すし屋)」）
   2. name: 名称・Overture の名称（日本語と既定）・AllThePlaces のブランドに当たる語（「そば」「鮨」「焼鳥」）とチェーンの名前
   3. alltheplaces: 対応の付いた AllThePlaces の店の分類（reference/places/alltheplaces_category_industry.csv）
   4. overture: Overture の分類（taxonomy_primary、reference/places/overture_industry_detail.csv）
   5. foursquare: 対応の付いた Foursquare の行の分類（一番目の分類、reference/places/foursquare_industry_detail.csv）。
      Overture の分類が「日本料理店」「レストラン」のように粗い店を埋める
   6. registry: 台帳の業種のうち、それだけでは決めきれないもの（喫茶店営業、食肉・魚介類などの販売業）。スーパーも
      食肉・魚介類の販売業の届出を出すので、名称と分類で決まらないときだけ使う
   病院・診療所（有床か無床か）、障害福祉の事業所、公共施設は一覧から細分類が決まらないので、名称の規則に当たらなければ NULL。 #}

with place as (
    select
        p.poi_id,
        p.industry_code,
        p.name,
        p.overture_name,
        p.alltheplaces_brand,
        p.alltheplaces_category,
        p.business_types,
        o.name_ja as overture_name_ja,
        o.taxonomy_primary
    from {{ ref('int_place_all') }} as p
    left join {{ ref('int_overture') }} as o on o.id = p.overture_id
    where p.industry_code is not null
),

rule as (
    select cast(priority as integer) as priority, target, pattern, industry_detail_code
    from read_csv('reference/places/industry_detail_rule.csv', header = true, all_varchar = true)
),

-- 名称の規則を当てる文字列。^ と $ を使う規則があるので、つながずに 1 つずつ当てる
name_text as (
    select distinct poi_id, industry_code, text
    from (
        -- 台帳の名称は英数字が全角のことが多い（「ＢＡＲ」「Ｃａｆｅ」）。規則は半角で書くので、全角の英数字・記号を半角にする
        select poi_id, industry_code, translate(text, '！＂＃＄％＆＇（）＊＋，－．／０１２３４５６７８９：；＜＝＞？＠ＡＢＣＤＥＦＧＨＩＪＫＬＭＮＯＰＱＲＳＴＵＶＷＸＹＺ［＼］＾＿｀ａｂｃｄｅｆｇｈｉｊｋｌｍｎｏｐｑｒｓｔｕｖｗｘｙｚ｛｜｝～', '!"#$%&''()*+,-./0123456789:;<=>?@ABCDEFGHIJKLMNOPQRSTUVWXYZ[\]^_`abcdefghijklmnopqrstuvwxyz{|}~') as text
        from (
            select poi_id, industry_code, unnest([name, overture_name, overture_name_ja, alltheplaces_brand]) as text
            from place
        )
    )
    where text is not null
),

rule_hit as (
    select p.poi_id, r.target, r.priority, r.industry_detail_code
    from place as p
    join rule as r
        on r.target in ('registry', 'registry_fallback')
        and left(r.industry_detail_code, 2) = p.industry_code
        and regexp_matches(coalesce(p.business_types, ''), r.pattern)
    union all
    select t.poi_id, r.target, r.priority, r.industry_detail_code
    from name_text as t
    join rule as r
        on r.target = 'name'
        and left(r.industry_detail_code, 2) = t.industry_code
        and regexp_matches(t.text, r.pattern)
),

first_hit as (
    select poi_id, target, arg_min(industry_detail_code, priority) as industry_detail_code
    from rule_hit
    group by all
),

alltheplaces_detail as (
    select category, industry_detail_code
    from read_csv('reference/places/alltheplaces_category_industry.csv', header = true, all_varchar = true)
    where industry_detail_code is not null
),

overture_detail as (
    select taxonomy_primary, industry_detail_code
    from read_csv('reference/places/overture_industry_detail.csv', header = true, all_varchar = true)
),

candidate as (
    select poi_id, 1 as rank, 'registry' as source, industry_detail_code from first_hit where target = 'registry'
    union all
    select poi_id, 2, 'name', industry_detail_code from first_hit where target = 'name'
    union all
    select p.poi_id, 3, 'alltheplaces', a.industry_detail_code
    from place as p
    join alltheplaces_detail as a on a.category = p.alltheplaces_category and left(a.industry_detail_code, 2) = p.industry_code
    union all
    select p.poi_id, 4, 'overture', d.industry_detail_code
    from place as p
    join overture_detail as d on d.taxonomy_primary = p.taxonomy_primary and left(d.industry_detail_code, 2) = p.industry_code
    union all
    select p.poi_id, 5, 'foursquare', d.industry_detail_code
    from place as p
    join {{ ref('int_place_foursquare') }} as f using (poi_id)
    join read_csv('reference/places/foursquare_industry_detail.csv', header = true, all_varchar = true) as d
        on d.category_label = f.foursquare_category and left(d.industry_detail_code, 2) = p.industry_code
    union all
    select poi_id, 6, 'registry', industry_detail_code from first_hit where target = 'registry_fallback'
)

select poi_id, rank, source, industry_detail_code from candidate
