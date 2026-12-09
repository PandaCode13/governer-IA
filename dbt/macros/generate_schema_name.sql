-- {# Cette surcharge permet aux modèles d'utiliser exactement le schéma indiqué dans dbt_project.yml. #}
{% macro generate_schema_name(custom_schema_name, node) -%}
    {%- if custom_schema_name is none -%}
        {# Sans schéma personnalisé, conserver le schéma défini par la cible du profil. #}
        {{ target.schema }}
    {%- else -%}
        {# Ne pas préfixer le schéma par celui de la cible (comportement dbt par défaut). #}
        {{ custom_schema_name | trim }}
    {%- endif -%}
{%- endmacro %}
