{# 公開しない行。同じ区画に後から別の店の許可が出た台帳の店（is_registry_replaced）で、ほかの根拠の無いもの。
   列は places と同じ。確かめた行は、根拠を足して places に上げる。 #}

{{ place_rows('a.publish_basis is null') }}
