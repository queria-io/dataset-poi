{# 同じ区画に、後から別の店の新規の許可・届出が出た台帳の店。1 行が台帳の店 1 つで、閉店の手がかりにする。
   区画は住所に建物名と号室か階まで書いてあるものだけを見る。
   - room: 号室まで同じ（「〇〇ビル 101」「201号室」）
   - floor: 号室が無く階まで同じ。モール・駅・病院・スーパーなど、1 つの階に多くの店が入る建物は除く
   番地までの住所（一戸建て）と、建物名だけの住所は、同じ建物の別の区画に別の店が入っていることがあるので見ない。
   別の店は、名称（name_norm）の違う台帳の店で、最初の許可日がこの店の最新の許可日より後のもの。 #}

with est as (
    select
        e.establishment_id,
        e.city_code,
        e.name_norm,
        e.permit_date_first,
        e.permit_date_latest,
        -- 全角の数字と英字をそろえ、空白を除く
        regexp_replace(
            lower(translate(
                coalesce(e.address, '') || coalesce(e.building, ''),
                '０１２３４５６７８９ＡＢＣＤＥＦＧＨＩＪＫＬＭＮＯＰＱＲＳＴＵＶＷＸＹＺａｂｃｄｅｆｇｈｉｊｋｌｍｎｏｐｑｒｓｔｕｖｗｘｙｚ－ー',
                '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz--'
            )),
            '[\s　]', '', 'g'
        ) as unit_key
    from {{ ref('int_registry_establishment') }} as e
    where e.registry_kinds not like '%facility_list%'
),

unit as (
    select
        *,
        case
            when regexp_matches(unit_key, '番地?(?:の?[0-9]+)*.*([0-9]{3,4}(号室|号)?$|号室)') then 'room'
            when regexp_matches(unit_key, '番地?(?:の?[0-9]+)*.+([0-9]+(階|f)|[0-9]+f$)')
                and not regexp_matches(unit_key, 'モール|駅|病院|センター|sc|ショッピング|百貨店|ストア|イオン|スーパー')
                then 'floor'
        end as unit_level
    from est
)

select
    a.establishment_id,
    any_value(a.unit_level) as unit_level,
    arg_min(b.establishment_id, struct_pack(d := b.permit_date_first, e := b.establishment_id)) as replaced_by,
    min(b.permit_date_first) as replaced_on
from unit as a
join unit as b
    on b.city_code = a.city_code
    and b.unit_key = a.unit_key
    and b.establishment_id <> a.establishment_id
    and b.name_norm <> a.name_norm
    and b.permit_date_first > a.permit_date_latest
where a.unit_level is not null
group by a.establishment_id
