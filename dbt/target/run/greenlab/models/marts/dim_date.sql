
  
    

  create  table "greenlab"."marts"."dim_date__dbt_tmp"
  
  
    as
  
  (
    -- Construit le calendrier uniquement pour les jours réellement présents dans les mesures.
with jours as (
    select distinct cast(dh_utc as date) as date_jour
    from "greenlab"."intermediate"."int_weather_unified"
)
-- La clé entière AAAAMMJJ simplifie les jointures avec la table de faits.
select
    cast(to_char(date_jour, 'YYYYMMDD') as integer) as date_id,
    date_jour,
    cast(extract(month from date_jour) as integer)  as mois,
    cast(extract(year from date_jour) as integer)   as annee
from jours
  );
  