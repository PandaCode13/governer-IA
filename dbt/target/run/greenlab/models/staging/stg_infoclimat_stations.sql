
  create view "greenlab"."staging"."stg_infoclimat_stations__dbt_tmp"
    
    
  as (
    -- Extrait le tableau de stations du document JSON InfoClimat.
with source as (
    select
        _airbyte_ab_id as source_record_id,
        _airbyte_emitted_at as source_emitted_at,
        _airbyte_data
    from "greenlab"."raw"."_airbyte_raw_infoclimat"
),
-- Transforme chaque objet JSON en ligne et garde le document complet, dont les licences.
stations as (
    select
        source.source_record_id,
        source.source_emitted_at,
        station.value as station_payload
    from source
    cross join lateral jsonb_array_elements(
        case
            when jsonb_typeof(source._airbyte_data -> 'stations') = 'array'
                then source._airbyte_data -> 'stations'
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
        source_record_id,
        source_emitted_at,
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