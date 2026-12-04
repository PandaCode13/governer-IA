select
      count(*) as failures,
      count(*) != 0 as should_warn,
      count(*) != 0 as should_error
    from (
      
    
    



select id_station
from "greenlab"."staging"."stg_wu_la_madeleine"
where id_station is null



      
    ) dbt_internal_test