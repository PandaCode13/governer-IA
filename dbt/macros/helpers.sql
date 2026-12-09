-- {# Convertit une valeur éventuellement vide en numérique, sans échouer sur la chaîne vide. #}
{% macro to_num(col) -%}
    {# Le cast en texte accepte les colonnes sources numériques ou textuelles. #}
    nullif(trim({{ col }}::text), '')::numeric
{%- endmacro %}