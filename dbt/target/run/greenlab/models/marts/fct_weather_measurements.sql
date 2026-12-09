
  
    

  create  table "greenlab"."marts"."fct_weather_measurements__dbt_tmp"
  
  
    as
  
  (
    -- Table de faits au grain station-horodatage UTC ; les mesures restent dans leurs unités harmonisées.
select
    id_station,
    cast(to_char(dh_utc, 'YYYYMMDD') as integer) as date_id,
    dh_utc,
    temperature,
    pression,
    humidite,
    point_de_rosee,
    visibilite,
    vent_moyen,
    vent_rafales,
    vent_direction,
    pluie_1h,
    pluie_3h,
    neige_au_sol,
    uv_index,
    solar_radiation_w_m2,
    precipitation_accumulation_mm,
    nebulosite,
    temps_omm,
    source_reseau,
    source_file,
    source_record_id,
    source_emitted_at,
    source_payload
-- La couche intermédiaire fournit les mesures unifiées sans joindre de dimensions descriptives.
from "greenlab"."intermediate"."int_weather_unified"
  );
  