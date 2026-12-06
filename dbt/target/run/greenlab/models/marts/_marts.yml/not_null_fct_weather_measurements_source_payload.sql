select
      count(*) as failures,
      count(*) != 0 as should_warn,
      count(*) != 0 as should_error
    from (
      
    
    



select source_payload
from "greenlab"."marts"."fct_weather_measurements"
where source_payload is null



      
    ) dbt_internal_test