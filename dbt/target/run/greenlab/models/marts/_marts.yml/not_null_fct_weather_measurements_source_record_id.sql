select
      count(*) as failures,
      count(*) != 0 as should_warn,
      count(*) != 0 as should_error
    from (
      
    
    



select source_record_id
from "greenlab"."marts"."fct_weather_measurements"
where source_record_id is null



      
    ) dbt_internal_test