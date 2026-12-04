select
      count(*) as failures,
      count(*) != 0 as should_warn,
      count(*) != 0 as should_error
    from (
      





with validation_errors as (

    select
        id_station, dh_utc
    from "greenlab"."staging"."stg_wu_la_madeleine"
    group by id_station, dh_utc
    having count(*) > 1

)

select *
from validation_errors



      
    ) dbt_internal_test