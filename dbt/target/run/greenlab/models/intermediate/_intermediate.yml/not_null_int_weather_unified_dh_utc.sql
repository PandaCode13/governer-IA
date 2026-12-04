select
      count(*) as failures,
      count(*) != 0 as should_warn,
      count(*) != 0 as should_error
    from (
      
    
    



select dh_utc
from "greenlab"."intermediate"."int_weather_unified"
where dh_utc is null



      
    ) dbt_internal_test