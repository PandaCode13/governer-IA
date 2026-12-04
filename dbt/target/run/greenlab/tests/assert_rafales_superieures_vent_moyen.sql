select
      count(*) as failures,
      count(*) != 0 as should_warn,
      count(*) != 0 as should_error
    from (
      -- Test métier : les rafales ne devraient normalement pas être inférieures au vent moyen.
-- Les lignes retournées sont des anomalies et le niveau warn évite de masquer les observations.


-- Ignore les comparaisons incomplètes lorsque l'une des deux mesures est absente.
select id_station, dh_utc, vent_moyen, vent_rafales
from "greenlab"."marts"."fct_weather_measurements"
where vent_rafales is not null
  and vent_moyen is not null
  and vent_rafales < vent_moyen
      
    ) dbt_internal_test