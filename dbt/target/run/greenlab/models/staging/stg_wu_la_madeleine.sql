
  create view "greenlab"."staging"."stg_wu_la_madeleine__dbt_tmp"
    
    
  as (
    -- Déplie les observations JSON déjà converties en UTC et en unités métriques.
with source as (
    select
        source_file,
        loaded_at,
        payload
    from "greenlab"."raw"."weather_underground_fr"
),
observations as (
    select
        source.source_file,
        source.loaded_at,
        observation.value as source_payload
    from source
    cross join lateral jsonb_each(
        coalesce(source.payload -> 'hourly', '{}'::jsonb)
    ) as station(key, value)
    cross join lateral jsonb_array_elements(
        case
            when jsonb_typeof(station.value) = 'array' then station.value
            else '[]'::jsonb
        end
    ) as observation(value)
    -- Ne prend que la station amateur de ce fichier, pas les séries InfoClimat du modèle JSON.
    where station.key = 'ILAMAD25'
),
typed_observations as (
    select
        'ILAMAD25' as id_station,
        nullif(btrim(source_payload ->> 'dh_utc'), '')::timestamp as dh_utc,
        nullif(btrim(source_payload ->> 'temperature'), '')::numeric as temperature,
        nullif(btrim(source_payload ->> 'pression'), '')::numeric as pression,
        nullif(btrim(source_payload ->> 'humidite'), '')::numeric as humidite,
        nullif(btrim(source_payload ->> 'point_de_rosee'), '')::numeric as point_de_rosee,
        nullif(btrim(source_payload ->> 'visibilite'), '')::numeric as visibilite,
        nullif(btrim(source_payload ->> 'vent_moyen'), '')::numeric as vent_moyen,
        nullif(btrim(source_payload ->> 'vent_rafales'), '')::numeric as vent_rafales,
        nullif(btrim(source_payload ->> 'vent_direction'), '')::numeric as vent_direction,
        nullif(btrim(source_payload ->> 'pluie_1h'), '')::numeric as pluie_1h,
        nullif(btrim(source_payload ->> 'pluie_3h'), '')::numeric as pluie_3h,
        nullif(btrim(source_payload ->> 'neige_au_sol'), '')::numeric as neige_au_sol,
        nullif(btrim(source_payload ->> 'nebulosite'), '') as nebulosite,
        nullif(btrim(source_payload ->> 'temps_omm'), '') as temps_omm,
        nullif(btrim(source_payload ->> 'uv_index'), '')::numeric as uv_index,
        nullif(btrim(source_payload ->> 'solar_radiation_w_m2'), '')::numeric as solar_radiation_w_m2,
        nullif(btrim(source_payload ->> 'precipitation_accumulation_mm'), '')::numeric as precipitation_accumulation_mm,
        source_file,
        loaded_at as source_emitted_at,
        source_file || ':' || md5(source_payload::text) as source_record_id,
        source_payload
    from observations
),
dedoublonne as (
    -- Garde la dernière version de chaque mesure si un même fichier a été rechargé.
    select distinct on (id_station, dh_utc) *
    from typed_observations
    where dh_utc is not null
    order by id_station, dh_utc, source_emitted_at desc, source_record_id desc
)
select *
from dedoublonne
  );