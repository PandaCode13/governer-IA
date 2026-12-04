select
      count(*) as failures,
      count(*) != 0 as should_warn,
      count(*) != 0 as should_error
    from (
      
    
    

with all_values as (

    select
        source_reseau as value_field,
        count(*) as n_records

    from "greenlab"."intermediate"."int_weather_unified"
    group by source_reseau

)

select *
from all_values
where value_field not in (
    'infoclimat','weather_underground'
)



      
    ) dbt_internal_test