select
      count(*) as failures,
      count(*) != 0 as should_warn,
      count(*) != 0 as should_error
    from (
      -- Les deux stations amateurs doivent être présentes avec leurs métadonnées requises.
with stations_attendues as (
    select *
    from (
        values ('ILAMAD25'), ('IICHTE19')
    ) as stations(id_station)
)
select attendue.id_station
from stations_attendues as attendue
left join "greenlab"."marts"."dim_weather_stations" as station
    on station.id_station = attendue.id_station
where station.id_station is null
   or station.nom_station is null
   or station.latitude is null
   or station.longitude is null
   or station.altitude is null
   or station.materiel is null
   or station.logiciel is null
      
    ) dbt_internal_test