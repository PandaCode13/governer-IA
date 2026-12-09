select
      count(*) as failures,
      count(*) != 0 as should_warn,
      count(*) != 0 as should_error
    from (
      -- Une mesure de précipitation négative indique une donnée incohérente.
select
    id_station,
    dh_utc,
    pluie_1h,
    pluie_3h,
    precipitation_accumulation_mm
from "greenlab"."marts"."fct_weather_measurements"
where pluie_1h < 0
   or pluie_3h < 0
   or precipitation_accumulation_mm < 0
      
    ) dbt_internal_test