{# 住所と名前の書き方が違っても、照合のキーがそろう。住所は官公庁と駅 #}
with cases(address, postal_code, expected) as (
    values
        ('120-55 QUEENS BOULEVARD', '11424', '12055 queens 11424'),
        ('12055 Queens Blvd', '11424-1015', '12055 queens 11424'),
        ('89 EAST 42 STREET', '10017', '89 42 10017'),
        ('89 E 42nd St', '10017', '89 42 10017')
),
names(name, expected) as (
    values ('Joe''s Pizza, Inc.', 'joespizza'), ('THE A&B DELI', 'aandbdeli')
)
select address as input, {{ address_key('address', 'postal_code') }} as actual, expected from cases where actual is distinct from expected
union all
select name, {{ name_key('name') }}, expected from names where {{ name_key('name') }} is distinct from expected
