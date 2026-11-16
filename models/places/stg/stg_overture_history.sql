{# raw_overture_history を、突き合わせ（mart）が読む形で渡すビュー。名称・住所・電話番号の正規化は pipelines/normalize.py が取得のときに済ませている。 #}

select * from {{ ref('raw_overture_history') }}
