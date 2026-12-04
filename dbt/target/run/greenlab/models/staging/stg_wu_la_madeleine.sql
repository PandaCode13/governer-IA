
  create view "greenlab"."staging"."stg_wu_la_madeleine__dbt_tmp"
    
    
  as (
    -- Déplie les jours et relevés du JSON exporté pour la station de La Madeleine.
with source as (
    select
        _airbyte_ab_id as source_record_id,
        _airbyte_emitted_at as source_emitted_at,
        _airbyte_data
    from "greenlab"."raw"."_airbyte_raw_weather_underground_fr"
),
-- Les clés YYYYMMDD sont les seules entrées journalières ; les autres clés sont ignorées.
observations as (
    select
        source.source_record_id,
        source.source_emitted_at,
        day_entry.key as source_date,
        observation.value as source_payload
    from source
    cross join lateral jsonb_each(
        coalesce(source._airbyte_data, '{}'::jsonb)
    ) as day_entry(key, value)
    cross join lateral jsonb_array_elements(
        case
            when jsonb_typeof(day_entry.value) = 'array' then day_entry.value
            else '[]'::jsonb
        end
    ) as observation(value)
    where day_entry.key ~ '^[0-9]{6}$'
),
-- Convertit les valeurs Weather Underground en unités communes avec InfoClimat.
typed_observations as (
    select
        'ILAMAD25' as id_station,
        -- L'heure du fichier est locale ; AT TIME ZONE applique l'heure d'été/hiver puis produit UTC.
        (
            to_date(source_date, 'DDMMYY') + (source_payload ->> 'Time')::time
        ) at time zone 'Europe/Paris' as dh_utc,
        -- Les expressions régulières enlèvent les unités textuelles avant le cast numérique.
        -- Température et point de rosée passent de Fahrenheit à Celsius.
        (nullif(regexp_replace(source_payload ->> 'Temperature', '[^0-9.+-]', '', 'g'), '')::numeric - 32) * 5 / 9 as temperature,
        -- La pression passe de pouces de mercure à hPa.
        nullif(regexp_replace(source_payload ->> 'Pressure', '[^0-9.+-]', '', 'g'), '')::numeric * 33.8638866667 as pression,
        nullif(regexp_replace(source_payload ->> 'Humidity', '[^0-9.+-]', '', 'g'), '')::numeric as humidite,
        (nullif(regexp_replace(source_payload ->> 'Dew Point', '[^0-9.+-]', '', 'g'), '')::numeric - 32) * 5 / 9 as point_de_rosee,
        null::numeric as visibilite,
        -- Les vitesses passent de mph à km/h ; les champs absents restent NULL.
        nullif(regexp_replace(source_payload ->> 'Speed', '[^0-9.+-]', '', 'g'), '')::numeric * 1.609344 as vent_moyen,
        nullif(regexp_replace(source_payload ->> 'Gust', '[^0-9.+-]', '', 'g'), '')::numeric * 1.609344 as vent_rafales,
        -- Traduit les directions cardinales en degrés ; une direction inconnue devient NULL.
        case upper(btrim(source_payload ->> 'Wind'))
            when 'N' then 0
            when 'NNE' then 22.5
            when 'NE' then 45
            when 'ENE' then 67.5
            when 'E' then 90
            when 'ESE' then 112.5
            when 'SE' then 135
            when 'SSE' then 157.5
            when 'S' then 180
            when 'SSW' then 202.5
            when 'SW' then 225
            when 'WSW' then 247.5
            when 'W' then 270
            when 'WNW' then 292.5
            when 'NW' then 315
            when 'NNW' then 337.5
            when 'NORTH' then 0
            when 'NORTHEAST' then 45
            when 'EAST' then 90
            when 'SOUTHEAST' then 135
            when 'SOUTH' then 180
            when 'SOUTHWEST' then 225
            when 'WEST' then 270
            when 'NORTHWEST' then 315
        end::numeric as vent_direction,
        null::numeric as pluie_3h,
        -- Les précipitations et accumulations en pouces sont converties en millimètres.
        nullif(regexp_replace(source_payload ->> 'Precip. Rate.', '[^0-9.+-]', '', 'g'), '')::numeric * 25.4 as pluie_1h,
        null::numeric as neige_au_sol,
        null::text as nebulosite,
        null::text as temps_omm,
        nullif(regexp_replace(source_payload ->> 'UV', '[^0-9.+-]', '', 'g'), '')::numeric as uv_index,
        nullif(regexp_replace(source_payload ->> 'Solar', '[^0-9.+-]', '', 'g'), '')::numeric as solar_radiation_w_m2,
        nullif(regexp_replace(source_payload ->> 'Precip. Accum.', '[^0-9.+-]', '', 'g'), '')::numeric * 25.4 as precipitation_accumulation_mm,
        source_record_id,
        source_emitted_at,
        source_payload
    from observations
),
-- En cas de chevauchement de jours ou de réingestion, retenir une mesure par instant.
dedoublonne as (
    select distinct on (id_station, dh_utc) *
    from typed_observations
    where dh_utc is not null
    order by id_station, dh_utc, source_emitted_at desc, source_record_id desc
)
select *
from dedoublonne
  );