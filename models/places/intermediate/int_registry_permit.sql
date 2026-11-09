{# 台帳の許可・届出の 1 件ごとに、どの店にまとめるか（establishment_id）と、店の許可か・有効か・産業分類を付ける。
   is_store は店（客が来る場所）の許可・届出。次のものを残す。
   - 食品: 飲食店営業（旧法の喫茶店営業を含む）と、店で売る販売業（コンビニ・百貨店とスーパー・食肉・魚介類・
     乳類・野菜果物・弁当・米穀類・その他の食料・飲料販売業）と菓子製造業（パン屋・菓子屋の製造小売）。
     集団給食・自動車（キッチンカー）・自動販売機・行商・菓子以外の製造業は除く
   - 環境衛生: 理容所・美容所・クリーニング所・旅館。店を持たないクリーニングの無店舗取次店は除く
   渋谷区は業種が空なので、届出を除いた許可をすべて残す（菓子製造業などの許可が混ざる）。
   is_food_service は is_store のうち飲食店営業・喫茶店営業のもの。
   permit_industry_code は業種から決めた日本標準産業分類の中分類（2 桁）。業種から決められないもの
   （業種が空の渋谷区、包装した食品だけを売る販売業）は NULL。
   - 75 宿泊業: 旅館
   - 78 洗濯・理容・美容・浴場業: 理容所・美容所・クリーニング所
   - 77 持ち帰り・配達飲食サービス業: 飲食店営業の弁当屋・仕出し屋
   - 58 飲食料品小売業: 飲食店営業のそうざい店・コンビニエンスストア等、コンビニ、百貨店・総合スーパー、食料品の販売業、
     菓子製造業。百貨店・総合スーパーの届出は食品スーパーにも出ているので、各種商品小売業（56）ではなく 58 にする
   - 76 飲食店: それ以外の飲食店営業と喫茶店営業
   is_retail_chain はコンビニと百貨店・総合スーパーの届出。中で調理して飲食店営業の許可も持つ店を、飲食店ではなく
   食料品小売にするのに使う（int_registry_establishment）。
   有効期限の列が無い台帳（世田谷区・品川区・多摩・環境衛生）は、載っている許可を有効とみなす。
   同じ区市町村で、名称（name_norm）と住所（町名と番地）が同じ許可を 1 店とする。 #}

with permit as (
    select
        *,
        coalesce(business_type, '') as bt
    from {{ ref('raw_registry') }}
    where city_code is not null and name_norm is not null
),

typed as (
    select
        *,
        case
            when registry_kind = 'sanitation' then bt not like '%無店舗取次店%'
            when business_type is null then permit_type = '許可'
            when bt like '%自動車%' or bt like '%集団給食%' or bt like '%自動販売機%' then false
            else bt like '飲食店営業%' or bt like '喫茶店営業%'
                or bt like 'コンビニエンスストア%' or bt like '百貨店、総合スーパー%'
                or bt like '食肉販売業%' or bt like '魚介類販売業%' or bt like '乳類販売業%'
                or bt like '野菜果物販売業%' or bt like '弁当販売業%' or bt like '米穀類販売業%'
                or bt like 'その他の食料・飲料販売業%' or bt like '菓子製造業%'
        end as is_store,
        case
            when registry_kind = 'sanitation' and bt like '旅館%' then '75'
            when registry_kind = 'sanitation' then '78'
            when business_type is null then null
            when bt like '飲食店営業%' and (bt like '%弁当屋%' or bt like '%仕出し屋%') then '77'
            when bt like '飲食店営業%' and (bt like '%そうざい%' or bt like '%コンビニ%') then '58'
            when bt like '飲食店営業%' or bt like '喫茶店営業%' then '76'
            when bt like 'その他の食料・飲料販売業%' and bt not like '%(店舗)%' then null
            when bt like 'コンビニエンスストア%' or bt like '百貨店、総合スーパー%' or bt like '%販売業%'
                or bt like '菓子製造業%' then '58'
        end as permit_industry_code,
        registry_kind = 'food' and (bt like 'コンビニエンスストア%' or bt like '百貨店、総合スーパー%') as is_retail_chain
    from permit
)

select
    md5(concat_ws('|', city_code, name_norm, address_key)) as establishment_id,
    * exclude (bt)
from (
    select
        *,
        registry_kind = 'food' and (bt like '飲食店営業%' or bt like '喫茶店営業%' or business_type is null)
            and is_store as is_food_service,
        expire_date is null or expire_date >= current_date as is_valid,
        coalesce(address_town || ':' || array_to_string(address_numbers, '-'), address, '') as address_key
    from typed
)
