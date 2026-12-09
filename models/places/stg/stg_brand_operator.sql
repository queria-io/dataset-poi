{# AllThePlaces のブランド（brand:wikidata）から、運営会社の法人番号（P3225）を wikidata.items の文でたどったもの。
   段の順に探し、最初に法人番号の見つかった段で法人番号が 1 つに決まるブランドだけを残す（2 つ以上なら決めない）:
   0 ブランドの項目そのもの、1 運営者（P137）、2 所有者（P127）、3 親組織（P749）、
   4 そのブランドをブランド（P1716）に持つ項目、5 そのブランドを所有物（P1830）に持つ項目 #}

with brand as (
    select distinct brand_wikidata as brand from alltheplaces.places.place where brand_wikidata like 'Q%'
),
st as (
    select id, property, value, rank, ordinal
    from wikidata.items.statements
    where snak_type = 'value' and rank <> 'deprecated'
      and property in ('P3225', 'P137', 'P127', 'P749', 'P1716', 'P1830')
),
corp as (
    select id, value as corporate_number
    from st
    where property = 'P3225' and regexp_matches(value, '^\d{13}$')
    qualify row_number() over (partition by id order by rank = 'preferred' desc, ordinal) = 1
),
candidate as (
    select brand, brand as operator, 0 as step, 'self' as relation from brand
    union all
    select s.id, s.value, case s.property when 'P137' then 1 when 'P127' then 2 else 3 end, s.property
    from st as s join brand as b on s.id = b.brand
    where s.property in ('P137', 'P127', 'P749')
    union all
    select s.value, s.id, case s.property when 'P1716' then 4 else 5 end, s.property
    from st as s join brand as b on s.value = b.brand
    where s.property in ('P1716', 'P1830')
),
hit as (
    select c.*, corp.corporate_number
    from candidate as c join corp on corp.id = c.operator
    qualify step = min(step) over (partition by brand)
)
select
    brand as brand_wikidata,
    min(operator) as operator_wikidata,
    any_value(corporate_number) as corporate_number,
    min(relation) as relation
from hit
group by brand
having count(distinct corporate_number) = 1
