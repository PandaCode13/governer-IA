select
      count(*) as failures,
      count(*) != 0 as should_warn,
      count(*) != 0 as should_error
    from (
      
    
    

with child as (
    select id_station as from_field
    from "greenlab"."marts"."fct_weather_measurements"
    where id_station is not null
),

parent as (
    select id_station as to_field
    from "greenlab"."marts"."dim_weather_stations"
)

select
    from_field

from child
left join parent
    on child.from_field = parent.to_field

where parent.to_field is null



      
    ) dbt_internal_test