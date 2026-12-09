





with validation_errors as (

    select
        id_station, dh_utc
    from "greenlab"."marts"."fct_weather_measurements"
    group by id_station, dh_utc
    having count(*) > 1

)

select *
from validation_errors


