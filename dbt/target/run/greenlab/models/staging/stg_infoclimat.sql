
  create view "greenlab"."staging"."stg_infoclimat__dbt_tmp"
    
    
  as (
    -- Transforme chaque document Airbyte InfoClimat en lignes d'observations.
with source as (
    select
        _airbyte_ab_id as source_record_id,
        _airbyte_emitted_at as source_emitted_at,
        _airbyte_data
    from "greenlab"."raw"."_airbyte_raw_infoclimat"
),
-- hourly est un objet JSON dont chaque clé est un identifiant de station.
observations as (
    select
        source.source_record_id,
        source.source_emitted_at,
        station.key as station_key,
        observation.value as source_payload
    from source
    cross join lateral jsonb_each(
        coalesce(source._airbyte_data -> 'hourly', '{}'::jsonb)
    ) as station(key, value)
    cross join lateral jsonb_array_elements(
        case
            when jsonb_typeof(station.value) = 'array' then station.value
            else '[]'::jsonb
        end
    ) as observation(value)
    where station.key <> '_params'
),
-- Les valeurs du JSON sont du texte : les convertir ici donne un contrat typé au staging.
typed_observations as (
    select
        coalesce(source_payload ->> 'id_station', station_key) as id_station,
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
        null::numeric as uv_index,
        null::numeric as solar_radiation_w_m2,
        null::numeric as precipitation_accumulation_mm,
        -- Conserver l'identifiant et le document brut permet de retracer la mesure.
        source_record_id,
        source_emitted_at,
        source_payload
    from observations
),
-- Certains documents peuvent se chevaucher lors de réingestions ; garder la version la plus récente.
dedoublonne as (
    select distinct on (id_station, dh_utc) *
    from typed_observations
    where id_station is not null and dh_utc is not null
    order by id_station, dh_utc, source_emitted_at desc, source_record_id desc
)
select *
from dedoublonne
  );