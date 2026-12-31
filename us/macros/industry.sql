{# 業種の語から産業分類（NAICS 2022）の 4 桁を決める。決まらなければ NULL #}

{% macro overture_industry_code(basic_category, taxonomy) -%}
    case
        when {{ taxonomy }} = 'bakery' then '3118'
        when {{ basic_category }} in ('restaurant', 'fast_food_restaurant', 'coffee_shop', 'cafe', 'casual_eatery', 'smoothie_juice_bar', 'food_court') and {{ taxonomy }} <> 'internet_cafe' then '7225'
        when {{ basic_category }} = 'bar' then '7224'
        when {{ basic_category }} = 'food_truck_stand' then '7223'
        when {{ basic_category }} = 'convenience_store' or {{ taxonomy }} = 'grocery_store' or {{ taxonomy }} like '%\_grocery\_store' escape '\' then '4451'
        when {{ taxonomy }} in ('butcher_shop', 'specialty_foods_store', 'cheese_shop', 'seafood_market', 'fruit_and_vegetable_store', 'candy_store', 'chocolatier', 'fishmonger', 'health_food_store', 'coffee_and_tea_supplies') then '4452'
        when {{ taxonomy }} in ('liquor_store', 'beer_wine_spirits_store') then '4453'
        when {{ basic_category }} = 'pharmacy_and_drug_store' then '4561'
        when {{ basic_category }} = 'gas_station' then '4571'
        when {{ basic_category }} in ('warehouse_club_store', 'superstore', 'discount_store') then '4552'
        when {{ basic_category }} = 'department_store' then '4551'
    end
{%- endmacro %}

{% macro alltheplaces_industry_code(category) -%}
    case
        when {{ category }} in ('restaurant', 'fast_food', 'cafe', 'ice_cream', 'juice_bar', 'coffee', 'tea') then '7225'
        when {{ category }} in ('bar', 'pub') then '7224'
        when {{ category }} in ('supermarket', 'convenience', 'grocery') then '4451'
        when {{ category }} in ('butcher', 'seafood', 'greengrocer', 'confectionery', 'chocolate', 'deli', 'health_food', 'cheese') then '4452'
        when {{ category }} in ('bakery', 'pastry') then '3118'
    end
{%- endmacro %}

{% macro snap_industry_code(category) -%}
    case
        when {{ category }} in ('Convenience Store', 'Small Grocery Store', 'Medium Grocery Store', 'Large Grocery Store', 'Grocery Store', 'Supermarket') then '4451'
        when {{ category }} in ('Seafood Specialty', 'Meat/Poultry Specialty', 'Fruits/Veg Specialty', 'Specialty Store') then '4452'
        when {{ category }} = 'Bakery Specialty' then '3118'
        when {{ category }} = 'Restaurant Meals Program' then '7225'
    end
{%- endmacro %}

{# 飲食店・食料品店のほかの業種。美容（8121）・クリーニング（8123）・自動車修理（8111）・歯科（6212）。
   今はサンフランシスコ市だけで使う #}
{% macro overture_service_code(basic_category, taxonomy) -%}
    case
        when {{ basic_category }} = 'dental_clinic' then '6212'
        when {{ basic_category }} = 'laundry_service' then '8123'
        when {{ basic_category }} = 'automotive_service'
            and {{ taxonomy }} not in ('automobile_registration_service', 'car_buyer', 'towing_service', 'emergency_roadside_service') then '8111'
        when {{ basic_category }} = 'personal_or_beauty_service'
            and {{ taxonomy }} not in ('life_coach', 'matchmaker', 'image_consultant', 'shoe_repair', 'shoe_shining_service') then '8121'
        when {{ taxonomy }} in ('spa', 'day_spa', 'health_spa', 'massage_therapy') then '8121'
    end
{%- endmacro %}

{% macro alltheplaces_service_code(category) -%}
    case
        when {{ category }} = 'dentist' then '6212'
        when {{ category }} in ('laundry', 'dry_cleaning') then '8123'
        when {{ category }} in ('car_repair', 'car_wash') then '8111'
        when {{ category }} in ('hairdresser', 'beauty', 'massage', 'tattoo') then '8121'
    end
{%- endmacro %}
