{# このビルドの時刻。places の first_seen_at と place_history の valid_from・valid_to に同じ値を使う #}

select timestamptz '{{ run_started_at.isoformat() }}' as built_at
