
  create view "greenlab"."staging"."stg_infoclimat_stations__dbt_tmp"
    
    
  as (
    -- Extrait le tableau de stations du document JSON InfoClimat RAW.
with source as (
    select
        source_file,
        loaded_at,
        payload
    from "greenlab"."raw"."infoclimat"
),
-- Transforme chaque objet JSON en ligne et garde le document complet, dont les licences.
stations as (
    select
        source.source_file,
        source.loaded_at,
        station.value as station_payload
    from source
    cross join lateral jsonb_array_elements(
        case
            when jsonb_typeof(source.payload -> 'stations') = 'array'
                then source.payload -> 'stations'
            else '[]'::jsonb
        end
    ) as station(value)
),
-- Convertit les coordonnées et altitudes en nombres pour la dimension des stations.
typed_stations as (
    select
        station_payload ->> 'id' as id_station,
        station_payload ->> 'name' as nom_station,
        nullif(btrim(station_payload ->> 'latitude'), '')::numeric as latitude,
        nullif(btrim(station_payload ->> 'longitude'), '')::numeric as longitude,
        nullif(btrim(station_payload ->> 'elevation'), '')::numeric as altitude,
        station_payload ->> 'name' as ville,
        null::text as materiel,
        null::text as logiciel,
        'infoclimat'::text as source_reseau,
        source_file,
        loaded_at as source_emitted_at,
        source_file || ':' || md5(station_payload::text) as source_record_id,
        station_payload
    from stations
),
-- Plusieurs documents peuvent répéter les mêmes stations ; choisir la version la plus récente.
dedoublonne as (
    select distinct on (id_station) *
    from typed_stations
    where id_station is not null
    order by id_station, source_emitted_at desc, source_record_id desc
)
select *
from dedoublonne
  );