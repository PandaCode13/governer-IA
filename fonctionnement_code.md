# Fonctionnement du code du projet GreenLab

Ce document explique le rôle des fichiers du projet et la place de chacun dans
le traitement des données météo. Les chemins indiqués sont relatifs au dossier
racine du projet.

## Vue d'ensemble

Le projet organise les données en quatre étapes. Les fichiers sources sont
préparés puis déposés dans PostgreSQL, dans le schéma `raw`. Les modèles dbt
nettoient les données dans `staging`, réunissent les observations dans
`intermediate`, puis construisent les dimensions et la table de faits dans
`marts`. Les tests dbt vérifient ensuite la cohérence du résultat.

Airbyte est prévu pour automatiser l'ingestion, mais son installation locale
est reportée en raison des ressources mémoire de l'ordinateur. Le reste du
pipeline, notamment PostgreSQL et dbt, peut être utilisé indépendamment.

## Environnement et connexion à la base

Le fichier `docker-compose.yml` décrit les conteneurs Docker du projet. Il
démarre PostgreSQL, publie le port 5435 du PC vers le port 5432 du conteneur,
et démarre un conteneur dbt après que PostgreSQL est déclaré prêt. Il publie
aussi le port 8081 du PC vers le port 8080 du conteneur dbt afin de pouvoir
consulter la documentation dbt.

Le fichier `dbt/profiles.yml` fournit à dbt les paramètres de connexion à
PostgreSQL. Depuis le conteneur dbt, la base est atteinte par le nom de service
Docker `postgres` et le port interne 5432. Les identifiants qui s'y trouvent
sont destinés au développement local.

Le fichier `dbt/dbt_project.yml` déclare le projet dbt et les dossiers de
modèles, de tests, de macros et de seeds. Il définit les matérialisations :
les modèles `staging` et `intermediate` sont des vues, tandis que les modèles
`marts` sont des tables. Il configure également les index des tables de
dimensions et de faits.

Le fichier `dbt/packages.yml` indique les dépendances externes du projet.
`dbt_utils` apporte notamment des tests réutilisables pour vérifier les plages
de valeurs et l'unicité de plusieurs colonnes.

Le fichier `dbt/package-lock.yml` consigne la version effectivement résolue de
chaque dépendance dbt. C'est un fichier généré par dbt plutôt qu'un modèle de
transformation.

## Initialisation et données brutes

Le fichier `init_db/init.py` ne réalise actuellement aucune initialisation :
il ne contient qu'un commentaire. Il ne crée ni schémas ni tables PostgreSQL.

Le fichier `Base des données/mds-extract-data/raw_extract.sql` est un dump SQL
contenant des tables et des données brutes au format Airbyte. Il fournit un jeu
de données de démonstration pour tester dbt sans effectuer de synchronisation
Airbyte. Ce dump provient d'une ancienne base et fait référence à un ancien
rôle PostgreSQL ; son import dans une nouvelle base nécessite donc d'adapter
les clauses de propriétaire.

Le fichier `Base des données/__MACOSX/mds-extract-data/._raw_extract.sql` est
un fichier annexe créé par macOS. Il ne contient pas le dump SQL à utiliser
pour charger les données.

Le fichier `dbt/models/staging/_sources.yml` déclare les sources dbt du schéma
`raw`. Il relie les noms logiques utilisés dans les modèles aux tables
physiques `_airbyte_raw_infoclimat`,
`_airbyte_raw_weather_underground_be` et
`_airbyte_raw_weather_underground_fr`. dbt utilise ces déclarations pour
construire la dépendance entre les tables brutes et les modèles staging.

## Conversion des classeurs météo

Le fichier `convertir_excel_en_json.py` lit un classeur Weather Underground et
produit un fichier JSON basé sur un fichier modèle. Il parcourt les feuilles
datées, lit les observations, convertit les heures locales en UTC et harmonise
plusieurs unités météo, notamment les températures Fahrenheit en Celsius et
les vitesses en miles par heure en kilomètres par heure. Les données qui ne
sont pas présentes dans le classeur restent vides dans le résultat.

Le fichier `Data_Source1_011024-071024.json` sert de modèle JSON au script de
conversion et contient également les observations InfoClimat utilisées par le
projet.

Le fichier `Weather+Underground+-+Ichtegem,+BE.xlsx` est le classeur Excel
d'origine pour la station d'Ichtegem. Le fichier
`Weather+Underground+-+Ichtegem,+BE.json` est le JSON associé à cette station.

Le fichier `Weather+Underground+-+La+Madeleine,+FR (2).xlsx` est le classeur
Excel d'origine pour La Madeleine. Le fichier
`Weather+Underground+-+La+Madeleine,+FR (2).json` est le JSON associé à cette
station.

## Macros dbt

Le fichier `dbt/macros/generate_schema_name.sql` remplace la génération de nom
de schéma par défaut de dbt. Lorsqu'un modèle précise un schéma personnalisé,
la macro utilise directement ce nom. Cela évite, par exemple, de produire un
schéma doublé comme `staging_staging`.

Le fichier `dbt/macros/helpers.sql` définit la macro `to_num`. Elle convertit
une valeur en nombre et transforme une chaîne vide en valeur nulle. Cette
fonction est disponible pour les transformations qui doivent convertir des
colonnes sources textuelles en nombres.

## Couche staging

Le fichier `dbt/models/staging/stg_infoclimat.sql` lit les documents JSON de la
source InfoClimat dans la table RAW déclarée par dbt. Il déplie l'objet des
observations horaires par station, convertit les valeurs en types numériques
et temporels, écarte la clé de paramètres et ne conserve qu'une observation
par station et horodatage. Il conserve aussi le document source et les
informations d'ingestion pour faciliter la traçabilité.

Le fichier `dbt/models/staging/stg_infoclimat_stations.sql` extrait du document
InfoClimat les métadonnées des stations, telles que leur identifiant, leur
nom, leurs coordonnées et leur altitude. Il convertit les coordonnées en
nombres, conserve l'objet source et élimine les répétitions d'une même station.

Le fichier `dbt/models/staging/stg_wu_ichtegem.sql` déplie les observations
Weather Underground de la station d'Ichtegem. Il convertit les valeurs avec
unités intégrées en nombres, transforme les températures, pressions,
vitesses du vent et précipitations en unités métriques, traduit les directions
cardinales en degrés et convertit l'heure locale belge en UTC. Les mesures
absentes restent nulles.

Le fichier `dbt/models/staging/stg_wu_la_madeleine.sql` effectue les mêmes
préparations pour la station de La Madeleine. Il applique le fuseau
`Europe/Paris` pour convertir les heures locales en UTC.

Le fichier `dbt/models/staging/_staging.yml` documente les modèles staging,
décrit leurs principales colonnes et déclare les tests de présence, de plage
d'humidité et d'unicité d'une observation par station et horodatage. Il
documente aussi les données supplémentaires de Weather Underground et les
métadonnées des stations.

## Couche intermediate

Le fichier `dbt/models/intermediate/int_weather_unified.sql` réunit avec une
union les modèles InfoClimat, Ichtegem et La Madeleine. Les observations
gardent un schéma commun et reçoivent une indication du réseau source. Cette
couche fournit une entrée uniforme aux modèles de la couche `marts`.

Le fichier `dbt/models/intermediate/_intermediate.yml` décrit le modèle unifié
et définit des tests pour vérifier la présence de l'identifiant de station et
de l'horodatage, la validité du réseau d'origine et l'unicité du couple
station-horodatage.

## Couche marts et schéma en étoile

Le fichier `dbt/seeds/stations_metadata.csv` contient les métadonnées connues
des deux stations amateurs : leurs identifiants, noms, coordonnées, altitudes,
matériels, logiciels et réseau. dbt charge ce fichier comme une relation
PostgreSQL lors de l'exécution de la seed.

Le fichier `dbt/models/marts/dim_weather_stations.sql` construit la dimension
des stations. Il combine les métadonnées de la seed avec les stations
InfoClimat extraites de leur source, sans remplacer les informations déjà
connues pour les stations amateurs.

Le fichier `dbt/models/marts/dim_date.sql` construit une dimension calendrier
à partir des jours réellement présents dans les observations. Il crée une
clé de date au format année-mois-jour et expose aussi le jour, le mois et
l'année.

Le fichier `dbt/models/marts/fct_weather_measurements.sql` construit la table
de faits des mesures météo. Chaque ligne représente une mesure pour une
station et un horodatage UTC. La table contient les mesures harmonisées,
l'identifiant de station, la clé de date et le réseau d'origine.

Le fichier `dbt/models/marts/_marts.yml` documente les dimensions et la table
de faits. Il définit les tests de présence et d'unicité des clés, les relations
entre les clés étrangères de la table de faits et leurs dimensions, ainsi que
des contrôles de plages pour les mesures.

## Tests métier

Le fichier `dbt/tests/assert_rafales_superieures_vent_moyen.sql` repère les
observations où la vitesse des rafales est inférieure à la vitesse moyenne du
vent. Ces cas sont signalés comme avertissements, car ils peuvent provenir
d'une anomalie ou d'une différence entre les mesures sources.

Le fichier `dbt/tests/assert_rosee_inferieure_temperature.sql` repère les
observations où le point de rosée dépasse la température de plus de
0,5 degré. Les valeurs nulles ne sont pas comparées. Ces résultats sont
également signalés comme avertissements à examiner.

## Fichiers de documentation et d'état

Le fichier `readme.md` explique comment démarrer l'environnement, se connecter
à PostgreSQL, exécuter dbt et, si les ressources le permettent, installer
Airbyte localement.

Le fichier `fonctionnement_code.md` décrit le rôle des fichiers du projet et
leurs relations dans le pipeline de données.

Le fichier `dbt/.user.yml` contient un identifiant d'état utilisateur généré
par dbt. Il ne contient pas de logique de transformation.
