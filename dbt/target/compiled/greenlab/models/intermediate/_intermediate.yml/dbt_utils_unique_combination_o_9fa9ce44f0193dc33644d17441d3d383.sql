





with validation_errors as (

    select
        id_station, dh_utc
    from "greenlab"."intermediate"."int_weather_unified"
    group by id_station, dh_utc
    having count(*) > 1

)

select *
from validation_errors


