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

{# どの地域でも載せる、飲食店と食料品店の業種 #}
{% macro food_codes() -%}
    ('7223', '7224', '7225', '4451', '4452', '3118')
{%- endmacro %}

{# 飲食店と食料品店のほかの業種。小売（44-45）・自動車修理（8111）・美容（8121）・クリーニング（8123）・歯科（6212）。
   has_other_trades の地域だけで使う。画廊・卸・市場・ショッピングモールは店と決められないので含めない #}
{% macro overture_other_code(basic_category, taxonomy) -%}
    case
        when {{ basic_category }} = 'dental_clinic' then '6212'
        when {{ basic_category }} = 'laundry_service' then '8123'
        when {{ basic_category }} = 'automotive_service'
            and {{ taxonomy }} not in ('automobile_registration_service', 'car_buyer', 'towing_service', 'emergency_roadside_service') then '8111'
        when {{ basic_category }} = 'personal_or_beauty_service'
            and {{ taxonomy }} not in ('life_coach', 'matchmaker', 'image_consultant', 'shoe_repair', 'shoe_shining_service') then '8121'
        when {{ taxonomy }} in ('spa', 'day_spa', 'health_spa', 'massage_therapy') then '8121'
        when {{ taxonomy }} in ('auto_dealer', 'used_auto_dealer') then '4411'
        when {{ taxonomy }} in ('motorcycle_dealer', 'scooter_dealer', 'boat_dealer', 'recreational_vehicle_dealer') then '4412'
        when {{ basic_category }} = 'vehicle_parts_store' then '4413'
        when {{ taxonomy }} in ('nursery_and_gardening_store', 'hydroponic_gardening_store') then '4442'
        when {{ taxonomy }} in ('furniture_store', 'home_goods_store', 'home_decor_store', 'carpet_store', 'mattress_store', 'kitchen_supply_store', 'lighting_store',
            'window_treatment_store', 'rug_store', 'linen_store', 'bedding_and_bath_store', 'outdoor_furniture_store', 'framing_store') then '4491'
        when {{ basic_category }} = 'electronics_store'
            or {{ taxonomy }} in ('appliance_store', 'music_and_dvd_store', 'vinyl_record_store', 'video_game_store') then '4492'
        when {{ taxonomy }} in ('candle_store', 'cards_and_stationery_store', 'souvenir_store', 'party_supply_store') or {{ basic_category }} = 'office_supply_store' then '4594'
        when {{ basic_category }} = 'hardware_home_and_garden_store' and {{ taxonomy }} <> 'christmas_tree_store' then '4441'
        when {{ basic_category }} = 'personal_care_and_beauty_store'
            or {{ taxonomy }} in ('eyewear_store', 'sunglasses_store', 'vitamin_and_supplement_store', 'medical_supply_store', 'hearing_aid_store') then '4561'
        when {{ basic_category }} = 'fueling_station' then '4571'
        when {{ taxonomy }} in ('shoe_store', 'orthopedic_shoe_store') then '4582'
        when {{ taxonomy }} in ('jewelry_store', 'watch_store', 'diamond_dealer', 'leather_goods_store', 'luggage_store') then '4583'
        when {{ basic_category }} = 'fashion_and_apparel_store' or {{ taxonomy }} in ('sportswear_store', 'dancewear_store', 'swimwear_store', 'costume_store') then '4581'
        when {{ basic_category }} in ('sporting_goods_store', 'arts_crafts_and_hobby_store', 'toys_and_games_store', 'musical_instrument_and_pro_audio_store')
            and {{ taxonomy }} <> 'cooking_classes' then '4591'
        when {{ basic_category }} = 'second_hand_store' and {{ taxonomy }} not in ('pawn_shop', 'junkyard') or {{ taxonomy }} = 'used_bookstore' then '4595'
        when {{ basic_category }} = 'books_music_and_video_store' and {{ taxonomy }} <> 'video_and_video_game_rental' then '4592'
        when {{ taxonomy }} = 'florist' then '4593'
        when {{ basic_category }} = 'flowers_and_gifts_store' then '4594'
        when {{ basic_category }} = 'animal_and_pet_store'
            or {{ taxonomy }} in ('cannabis_dispensary', 'tobacco_shop', 'smoke_and_vape_store', 'trophy_store', 'adult_store', 'religious_and_spiritual_goods_store') then '4599'
    end
{%- endmacro %}

{% macro alltheplaces_other_code(category) -%}
    case
        when {{ category }} = 'dentist' then '6212'
        when {{ category }} in ('laundry', 'dry_cleaning') then '8123'
        when {{ category }} in ('car_repair', 'car_wash') then '8111'
        when {{ category }} in ('hairdresser', 'beauty', 'massage', 'tattoo') then '8121'
        when {{ category }} = 'car' then '4411'
        when {{ category }} = 'motorcycle' then '4412'
        when {{ category }} = 'car_parts' then '4413'
        when {{ category }} in ('doityourself', 'hardware', 'paint') then '4441'
        when {{ category }} = 'garden_centre' then '4442'
        when {{ category }} in ('furniture', 'bed', 'houseware', 'interior_decoration') then '4491'
        when {{ category }} in ('mobile_phone', 'electronics', 'video_games', 'computer') then '4492'
        when {{ category }} = 'department_store' then '4551'
        when {{ category }} = 'variety_store' then '4552'
        when {{ category }} in ('pharmacy', 'cosmetics', 'optician', 'hairdresser_supply', 'nutrition_supplements') then '4561'
        when {{ category }} = 'fuel' then '4571'
        when {{ category }} in ('clothes', 'fashion_accessories') then '4581'
        when {{ category }} = 'shoes' then '4582'
        when {{ category }} in ('jewelry', 'watches', 'bag') then '4583'
        when {{ category }} in ('toys', 'craft', 'bicycle', 'outdoor', 'sports', 'musical_instrument') then '4591'
        when {{ category }} = 'books' then '4592'
        when {{ category }} = 'florist' then '4593'
        when {{ category }} in ('stationery', 'gift') then '4594'
        when {{ category }} = 'second_hand' then '4595'
        when {{ category }} in ('pet', 'tobacco', 'e-cigarette', 'cannabis') then '4599'
        when {{ category }} = 'alcohol' then '4453'
    end
{%- endmacro %}
