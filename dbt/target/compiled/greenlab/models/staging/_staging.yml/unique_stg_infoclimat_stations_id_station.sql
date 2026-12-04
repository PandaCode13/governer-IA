
    
    

select
    id_station as unique_field,
    count(*) as n_records

from "greenlab"."staging"."stg_infoclimat_stations"
where id_station is not null
group by id_station
having count(*) > 1


