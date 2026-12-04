select
      count(*) as failures,
      count(*) != 0 as should_warn,
      count(*) != 0 as should_error
    from (
      
    
    



select dh_utc
from "greenlab"."marts"."fct_weather_measurements"
where dh_utc is null



      
    ) dbt_internal_test