select
      count(*) as failures,
      count(*) != 0 as should_warn,
      count(*) != 0 as should_error
    from (
      -- Les directions en degrés sont attendues dans l'intervalle [0, 360[.
select
    id_station,
    dh_utc,
    vent_direction
from "greenlab"."marts"."fct_weather_measurements"
where vent_direction < 0
   or vent_direction >= 360
      
    ) dbt_internal_test