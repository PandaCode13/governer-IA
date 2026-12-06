
  
    

  create  table "greenlab"."marts"."dim_weather_stations__dbt_tmp"
  
  
    as
  
  (
    -- Charge d'abord les deux stations amateurs dont les métadonnées sont fournies par le projet.
with stations_connues as (
    select
        id_station::text        as id_station,
        nom_station::text       as nom_station,
        latitude::numeric       as latitude,
        longitude::numeric      as longitude,
        altitude::numeric       as altitude,
        ville::text             as ville,
        materiel::text          as materiel,
        logiciel::text          as logiciel,
        source_reseau::text     as source_reseau,
        null::text              as source_file,
        null::jsonb             as station_payload
    from "greenlab"."staging"."stations_metadata"
),
-- Ajoute les stations InfoClimat absentes du référentiel sans écraser les métadonnées connues.
stations_infoclimat as (
    select
        id_station,
        nom_station,
        latitude,
        longitude,
        altitude,
        ville,
        materiel,
        logiciel,
        source_reseau,
        source_file,
        station_payload
    from "greenlab"."staging"."stg_infoclimat_stations"
    where id_station not in (select id_station from stations_connues)
)
-- Les identifiants des stations amateurs sont prioritaires en cas de recouvrement.
select * from stations_connues
union all
select * from stations_infoclimat
  );
  