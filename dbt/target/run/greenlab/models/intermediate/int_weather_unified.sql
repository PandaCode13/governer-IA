
  create view "greenlab"."intermediate"."int_weather_unified__dbt_tmp"
    
    
  as (
    -- Unionne les sources déjà harmonisées et marque le réseau d'origine de chaque relevé.
-- UNION ALL conserve toutes les observations ; les modèles staging contrôlent les doublons par source.
select *, 'infoclimat' as source_reseau from "greenlab"."staging"."stg_infoclimat"
union all
select *, 'weather_underground' as source_reseau from "greenlab"."staging"."stg_wu_ichtegem"
union all
select *, 'weather_underground' as source_reseau from "greenlab"."staging"."stg_wu_la_madeleine"
  );