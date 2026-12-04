select
      count(*) as failures,
      count(*) != 0 as should_warn,
      count(*) != 0 as should_error
    from (
      -- Test métier : un point de rosée supérieur à la température signale une incohérence probable.
-- Une marge de 0,5 °C tolère les petits écarts d'arrondi entre les sources.


-- Les valeurs nulles ne permettent pas cette comparaison et sont donc exclues.
select id_station, dh_utc, temperature, point_de_rosee
from "greenlab"."marts"."fct_weather_measurements"
where temperature is not null
  and point_de_rosee is not null
  and point_de_rosee > temperature + 0.5
      
    ) dbt_internal_test