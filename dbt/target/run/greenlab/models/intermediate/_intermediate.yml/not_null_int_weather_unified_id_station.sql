select
      count(*) as failures,
      count(*) != 0 as should_warn,
      count(*) != 0 as should_error
    from (
      
    
    



select id_station
from "greenlab"."intermediate"."int_weather_unified"
where id_station is null



      
    ) dbt_internal_test