select
      count(*) as failures,
      count(*) != 0 as should_warn,
      count(*) != 0 as should_error
    from (
      -- Chaque source doit produire des observations après le chargement RAW.
select 'infoclimat' as source_name
where not exists (select 1 from "greenlab"."staging"."stg_infoclimat")

union all

select 'weather_underground_ichtegem' as source_name
where not exists (select 1 from "greenlab"."staging"."stg_wu_ichtegem")

union all

select 'weather_underground_la_madeleine' as source_name
where not exists (select 1 from "greenlab"."staging"."stg_wu_la_madeleine")
      
    ) dbt_internal_test