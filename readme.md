# TP1 – Projet GreenLab (Forecast 2.0)

Pipeline ELT du projet :

```text
Sources météo → Airbyte (ingestion) → PostgreSQL (stockage) → dbt (transformations, tests et documentation)
```

> **Airbyte est facultatif pour travailler sur dbt et reste reporté sur ce PC** :
> l'installation locale peut être lourde avec 8 Go de RAM. Le CLI `abctl` est
> distinct du service Airbyte et peut être installé sans déployer Airbyte.
> PostgreSQL et dbt peuvent être utilisés séparément, notamment avec le dump
> RAW fourni dans `Base des données/mds-extract-data/raw_extract.sql`.

Les commandes ci-dessous sont destinées à **PowerShell**. Ouvrez PowerShell
dans le dossier du projet ou exécutez :

```powershell
Set-Location "C:\Users\hp\Desktop\MASTER 2\Governer IA\Version 1"
```

## 1. Architecture du projet

```text
Version 1/
├── docker-compose.yml
├── readme.md
├── convertir_excel_en_json.py
├── Data_Source1_011024-071024.json
├── Weather+Underground+-+Ichtegem,+BE.json
├── Weather+Underground+-+La+Madeleine,+FR (2).json
├── Base des données/
│   └── mds-extract-data/
│       └── raw_extract.sql
└── dbt/
    ├── dbt_project.yml
    ├── profiles.yml
    ├── packages.yml
    ├── macros/
    │   ├── generate_schema_name.sql
    │   └── helpers.sql
    ├── seeds/
    │   └── stations_metadata.csv
    ├── tests/
    │   ├── assert_rafales_superieures_vent_moyen.sql
    │   └── assert_rosee_inferieure_temperature.sql
    └── models/
        ├── staging/
        │   ├── _sources.yml
        │   ├── _staging.yml
        │   ├── stg_infoclimat.sql
        │   ├── stg_infoclimat_stations.sql
        │   ├── stg_wu_ichtegem.sql
        │   └── stg_wu_la_madeleine.sql
        ├── intermediate/
        │   ├── _intermediate.yml
        │   └── int_weather_unified.sql
        └── marts/
            ├── _marts.yml
            ├── dim_date.sql
            ├── dim_weather_stations.sql
            └── fct_weather_measurements.sql
```

Les données traversent les couches suivantes :

```text
raw → staging → intermediate → marts
```

- `raw` conserve les données brutes chargées par Airbyte ou fournies dans le dump SQL.
- `staging` déplie les JSON, convertit les types et harmonise les unités.
- `intermediate` réunit les observations dans un format commun.
- `marts` contient les dimensions et la table de faits du schéma en étoile.

## 2. Informations de connexion

| Depuis | Hôte | Port | Base | Utilisateur | Mot de passe |
|---|---|---:|---|---|---|
| PC (DBeaver ou `psql` installé localement) | `localhost` | `5435` | `greenlab` | `greenlab` | `greenlab_pwd` |
| dbt (conteneur Docker) | `postgres` | `5432` | `greenlab` | `greenlab` | `greenlab_pwd` |
| Airbyte local (destination PostgreSQL) | `host.docker.internal` | `5435` | `greenlab` | `greenlab` | `greenlab_pwd` |

Ports publiés par le projet :

- PostgreSQL : `5435` sur le PC → `5432` dans le conteneur.
- Documentation dbt : `8081` sur le PC → `8080` dans le conteneur.
- Interface Airbyte local : généralement `8000`.

Les identifiants PostgreSQL du compose sont réservés au développement local.
Ne les réutilisez pas dans un environnement partagé ou de production.

## 3. Démarrer et arrêter PostgreSQL/dbt

```powershell
# Démarre PostgreSQL et le conteneur dbt.
docker compose up -d

# Vérifie que greenlab_pg et greenlab_dbt sont actifs.
docker compose ps

# Suit les journaux PostgreSQL ; Ctrl+C arrête seulement le suivi.
docker compose logs -f postgres
```

Attendez que `greenlab_pg` soit `healthy`. Le compose attend également que
PostgreSQL soit prêt avant de démarrer le conteneur dbt.

```powershell
# Arrête les conteneurs en conservant le volume de données pgdata.
docker compose down
```

> **Attention :** la commande suivante supprime également le volume PostgreSQL
> et toutes les données qu'il contient.

```powershell
docker compose down -v
```

## 4. PostgreSQL

### Ouvrir une session `psql`

```powershell
docker exec -it greenlab_pg psql -U greenlab -d greenlab
```

Dans `psql`, quittez avec `\q`. Si l'invite devient `greenlab-#`, une commande
SQL n'est pas terminée ; saisissez `\r` pour l'annuler.

### Créer les schémas si nécessaire

À exécuter **dans la session `psql`** :

```sql
CREATE SCHEMA IF NOT EXISTS raw;
CREATE SCHEMA IF NOT EXISTS staging;
CREATE SCHEMA IF NOT EXISTS intermediate;
CREATE SCHEMA IF NOT EXISTS marts;
```

### Lister les schémas et tables

À saisir dans `psql`, une commande à la fois :

```text
\dn
\dt raw.*
\dt staging.*
\dt intermediate.*
\dt marts.*
```

Les modèles dbt déclarent les tables brutes physiques suivantes :

```text
raw._airbyte_raw_infoclimat
raw._airbyte_raw_weather_underground_be
raw._airbyte_raw_weather_underground_fr
```

Les noms logiques déclarés dans dbt sont `raw_infoclimat`,
`raw_wu_ichtegem` et `raw_wu_la_madeleine`. Ils sont associés aux noms physiques
ci-dessus dans `dbt/models/staging/_sources.yml`.

### Vérifier les données après ingestion

À exécuter dans `psql`. Les tables doivent exister après une synchronisation
Airbyte ou le chargement du dump RAW :

```sql
SELECT COUNT(*) FROM raw._airbyte_raw_weather_underground_be;
SELECT _airbyte_data FROM raw._airbyte_raw_weather_underground_be LIMIT 5;

SELECT column_name, data_type
FROM information_schema.columns
WHERE table_schema = 'raw'
  AND table_name = '_airbyte_raw_weather_underground_be'
ORDER BY ordinal_position;
```

Les tables RAW du dump sont au format Airbyte : chaque ligne contient notamment
`_airbyte_ab_id`, `_airbyte_data` (JSON) et `_airbyte_emitted_at`.

Le fichier `raw_extract.sql` provient d'une ancienne base : il mentionne le rôle
`greenandcoop` et crée le schéma `raw`. Sur une installation neuve, ne le chargez
pas tel quel : adaptez/supprimez les clauses `ALTER ... OWNER TO greenandcoop`
et évitez de recréer un schéma déjà existant. Les tables RAW doivent être
absentes avant l'import.

### Contrôles de qualité après `dbt build`

```sql
-- Repère les doublons au grain station et horodatage UTC.
SELECT id_station, dh_utc, COUNT(*)
FROM marts.fct_weather_measurements
GROUP BY id_station, dh_utc
HAVING COUNT(*) > 1;

-- Repère les valeurs d'humidité ou de température hors des plages attendues.
SELECT *
FROM marts.fct_weather_measurements
WHERE humidite NOT BETWEEN 0 AND 100
   OR temperature NOT BETWEEN -40 AND 50;

-- Donne la période couverte et le nombre de mesures de chaque station.
SELECT id_station, MIN(dh_utc), MAX(dh_utc), COUNT(*)
FROM marts.fct_weather_measurements
GROUP BY id_station;

-- Examine le plan d'exécution de la recherche par station et période.
EXPLAIN ANALYZE
SELECT *
FROM marts.fct_weather_measurements
WHERE id_station = 'ILAMAD25'
  AND dh_utc >= '2024-10-01';
```

### Sauvegarder la base

Depuis PowerShell, cette commande utilise `cmd.exe` pour écrire la sortie
`pg_dump` dans un fichier SQL sans conversion de l'encodage par PowerShell :

```powershell
& $env:ComSpec /c 'docker exec greenlab_pg pg_dump -U greenlab greenlab > sauvegarde_greenlab.sql'
```

## 5. Airbyte local (facultatif, avec `abctl`)

Airbyte Cloud ne peut pas se connecter directement au PostgreSQL local du PC :
`localhost` n'est pas accessible depuis le cloud, et Airbyte Cloud exige une
connexion chiffrée. L'option locale évite cette contrainte réseau, mais son
installation peut consommer beaucoup de mémoire.

> **Sur ce PC de 8 Go de RAM, l'installation Airbyte local est reportée.**
> Ne lancez pas `abctl local install` sans avoir décidé de tenter le déploiement
> et fermé les applications/conteneurs non nécessaires. `--low-resource-mode`
> peut réduire la consommation, sans garantir que le PC restera fluide.

### Installer ou vérifier `abctl`

Le CLI `abctl` est séparé du service Airbyte. Pour le télécharger sous Windows :

1. Téléchargez l'archive `windows-amd64` depuis les
   [versions officielles d'abctl](https://github.com/airbytehq/abctl/releases/latest).
2. Extrayez `abctl.exe` dans `C:\abctl`.
3. Ajoutez `C:\abctl` au `PATH`, puis ouvrez une nouvelle fenêtre PowerShell.
4. Vérifiez le CLI :

```powershell
abctl version
```

Si Go est déjà installé, une autre possibilité est :

```powershell
go install github.com/airbytehq/abctl@latest
```

### Installer et vérifier Airbyte

Ces commandes déploient le service localement et ne sont **pas** nécessaires
pour lancer PostgreSQL ou dbt :

```powershell
# Déploie Airbyte localement ; le premier démarrage peut être long.
abctl local install

# Variante à faible consommation, si elle est nécessaire.
abctl local install --low-resource-mode

# Affiche les identifiants générés après l'installation.
abctl local credentials

# Vérifie l'état du déploiement.
abctl local status
```

L'interface est généralement accessible sur
[http://localhost:8000](http://localhost:8000). Vérifiez la sortie d'installation
si le port ou l'adresse affichés diffèrent.

> `abctl local uninstall` désinstalle le déploiement local ; ne l'utilisez pas
> comme une simple commande d'arrêt si vous devez conserver l'état d'Airbyte.

### Configurer PostgreSQL comme destination

Dans Airbyte local, créez une destination PostgreSQL avec les valeurs suivantes :

| Champ | Valeur |
|---|---|
| Host | `host.docker.internal` |
| Port | `5435` |
| DB Name | `greenlab` |
| Default Schema | `raw` |
| User | `greenlab` |
| Password | `greenlab_pwd` |
| SSL mode | `disable` pour ce réseau local de développement uniquement |

Vérifiez que le conteneur PostgreSQL est démarré et que le port `5435` est publié
avant de tester la destination.

### Configurer les sources et les connexions

Les sources du projet sont InfoClimat, Weather Underground Ichtegem et Weather
Underground La Madeleine. Ajoutez une source par fichier/flux et vérifiez le
format reconnu par le connecteur File. Si les fichiers sont lus par URL, la
source doit être accessible par Airbyte (par exemple une URL HTTPS publique).

Les modèles dbt actuels attendent des tables Airbyte physiques nommées :

| Source de données | Table RAW attendue |
|---|---|
| InfoClimat | `_airbyte_raw_infoclimat` |
| Weather Underground Ichtegem | `_airbyte_raw_weather_underground_be` |
| Weather Underground La Madeleine | `_airbyte_raw_weather_underground_fr` |

Pour faire correspondre les noms physiques attendus, configurez des noms de flux
`infoclimat`, `weather_underground_be` et `weather_underground_fr`
(sans préfixer le nom du flux par `raw_`). Dans le connecteur File, sélectionnez
le format JSON, un stockage `HTTPS: Public Web` si les fichiers sont servis
depuis des URLs HTTPS publiques, puis indiquez l'URL brute de chaque fichier :

| Fichier source | Nom de flux recommandé | Table RAW attendue |
|---|---|---|
| `Data_Source1_011024-071024.json` | `infoclimat` | `_airbyte_raw_infoclimat` |
| `Weather+Underground+-+Ichtegem,+BE.json` | `weather_underground_be` | `_airbyte_raw_weather_underground_be` |
| `Weather+Underground+-+La+Madeleine,+FR (2).json` | `weather_underground_fr` | `_airbyte_raw_weather_underground_fr` |

Les noms réellement créés dépendent de la configuration du connecteur et du
destination Airbyte.
Après la première synchronisation, contrôlez-les avec `\dt raw.*`. Si un nom ou
la structure de `_airbyte_data` diffère, alignez les `identifier` de
`dbt/models/staging/_sources.yml` et, si nécessaire, les modèles
`stg_*.sql` avant d'exécuter dbt.

Pour le premier essai, lancez une synchronisation manuelle en mode
`Full refresh | Overwrite`. Vérifiez les lignes RAW dans PostgreSQL avant
d'activer une fréquence régulière. Choisissez une fréquence cohérente avec la
fréquence réelle de collecte ; les fichiers historiques ne nécessitent pas
forcément une synchronisation toutes les 10 à 30 minutes.

## 6. dbt

Le conteneur `greenlab_dbt` utilise le profil `dbt/profiles.yml` et le projet
`dbt/dbt_project.yml`. Le profil pointe vers l'hôte Docker `postgres` et le
port interne `5432`.

### Vérifier dbt et les dépendances

```powershell
# Vérifie le projet, le profil et l'accès à PostgreSQL.
docker exec -it greenlab_dbt dbt debug

# Installe la dépendance dbt_utils déclarée dans packages.yml.
docker exec -it greenlab_dbt dbt deps

# Valide les fichiers YAML et découvre les modèles et les tests.
docker exec -it greenlab_dbt dbt parse
```

`dbt debug` doit se terminer par `All checks passed!`.

### Construire le pipeline

Avant `dbt run` ou `dbt build`, les trois tables RAW attendues doivent exister
dans `raw`. Pour charger les métadonnées fixes des stations, lancer seulement la
seed :

```powershell
docker exec -it greenlab_dbt dbt seed
```

Commandes séparées :

```powershell
# Crée les vues staging/intermediate et les tables marts.
docker exec -it greenlab_dbt dbt run

# Exécute les tests de schéma et les tests métier.
docker exec -it greenlab_dbt dbt test
```

Commande recommandée pour exécuter seeds, modèles et tests selon leurs dépendances :

```powershell
docker exec -it greenlab_dbt dbt build
```

Dans le jeu RAW de démonstration fourni, `dbt build` a été validé avec
**41 opérations réussies, 0 avertissement et 0 erreur**, et a produit
4 950 mesures dans `marts.fct_weather_measurements`. Sur une base neuve,
l'ingestion RAW doit d'abord être réalisée.

### Cibler une partie du projet

```powershell
# Construit les modèles situés dans le dossier staging.
docker exec -it greenlab_dbt dbt run --select path:models/staging

# Construit les modèles situés dans le dossier marts et leurs sélections explicites.
docker exec -it greenlab_dbt dbt run --select path:models/marts

# Construit le modèle Ichtegem.
docker exec -it greenlab_dbt dbt run --select stg_wu_ichtegem

# Construit la table de faits et toutes ses dépendances amont.
docker exec -it greenlab_dbt dbt run --select +fct_weather_measurements

# Exécute les tests associés à la table de faits.
docker exec -it greenlab_dbt dbt test --select fct_weather_measurements
```

### Générer et consulter la documentation/lineage

```powershell
# Génère le catalogue du projet et le graphe de dépendances.
docker exec -it greenlab_dbt dbt docs generate

# Démarre le serveur dans le conteneur sur son interface réseau.
docker exec -it greenlab_dbt dbt docs serve --host 0.0.0.0 --port 8080
```

Laissez cette dernière commande tourner et ouvrez
[http://localhost:8081](http://localhost:8081) dans le navigateur. Dans
l'interface dbt, ouvrez le graphe pour afficher le **lineage** et en faire une
capture pour la présentation.

### Fichiers dbt importants

- `dbt/profiles.yml` : paramètres de connexion à PostgreSQL.
- `dbt/dbt_project.yml` : chemins, schémas, matérialisations et index des marts.
- `dbt/models/staging/_sources.yml` : noms logiques et tables RAW physiques.
- `dbt/macros/generate_schema_name.sql` : utilise directement le schéma dbt
  demandé, sans créer de noms comme `staging_staging`.
- `dbt/seeds/stations_metadata.csv` : métadonnées des stations amateurs
  `ILAMAD25` et `IICHTE19`.

## 7. Conversion Excel en JSON

Le script `convertir_excel_en_json.py` convertit un classeur Weather Underground
en un JSON basé sur `Data_Source1_011024-071024.json`.

Prérequis :

```powershell
python -m pip install openpyxl
```

Sous Windows, installez aussi la base des fuseaux horaires si elle manque :

```powershell
python -m pip install tzdata
```

Lancer la conversion depuis le dossier du projet :

```powershell
python .\convertir_excel_en_json.py
```

Les feuilles Excel doivent être nommées au format `JJMMAA` et contenir une
colonne `Time`. Le script convertit les horodatages en UTC, les températures
de °F en °C, les vitesses de mph en km/h et les pressions de inHg en hPa.
Les champs absents du classeur, comme la visibilité ou la hauteur de neige,
restent à `null`.

## 8. Ordre de travail recommandé

1. Démarrer Docker puis PostgreSQL/dbt avec `docker compose up -d`.
2. Vérifier l'état avec `docker compose ps` et tester la connexion avec
   `docker exec -it greenlab_dbt dbt debug`.
3. Charger les sources RAW : importer les données de démonstration ou utiliser
   Airbyte local si les ressources du PC le permettent.
4. Vérifier les tables RAW et leur structure dans PostgreSQL.
5. Exécuter `docker exec -it greenlab_dbt dbt deps`, puis `dbt build`.
6. Générer la documentation avec `dbt docs generate` et consulter le lineage.
7. Documenter les recherches AWS (RDS, ECS, CloudWatch), sans déploiement.
8. Préparer la présentation et répéter la démonstration de trois minutes.

## 9. Dépannage

| Problème | Cause probable | Vérification ou solution |
|---|---|---|
| `greenlab_pg` n'est pas `healthy` | PostgreSQL démarre encore ou Docker manque de ressources | Vérifier `docker compose logs postgres`, puis `docker compose ps`. |
| `dbt debug` échoue sur l'hôte | Mauvais nom/port depuis le conteneur | Dans `profiles.yml`, utiliser `host: postgres` et `port: 5432`. |
| Connexion refusée depuis DBeaver | Mauvais port côté PC | Utiliser `localhost:5435`, base `greenlab`. |
| `relation ... does not exist` dans dbt | Table RAW absente ou identifiant physique différent | Vérifier `\dt raw.*`, puis aligner `identifier` dans `_sources.yml`. |
| Valeurs dbt impossibles à extraire | Le JSON RAW a une structure différente de celle des modèles | Examiner `_airbyte_data` et adapter le modèle `stg_*.sql` concerné. |
| Airbyte ne joint pas PostgreSQL | Hôte inaccessible depuis le conteneur Airbyte | Pour Airbyte local, essayer `host.docker.internal:5435` et vérifier que PostgreSQL publie ce port. |
| Airbyte refuse la connexion à la base locale | Utilisation d'Airbyte Cloud ou connexion sans TLS | Utiliser Airbyte local pour cette base, ou une base hébergée avec TLS. |
| `abctl` n'est pas reconnu | CLI absent du `PATH` ou terminal non rouvert | Vérifier `C:\abctl` dans le `PATH`, rouvrir PowerShell et lancer `abctl version`. |
| Schémas avec préfixes inattendus | Macro de nommage absente ou modifiée | Vérifier `dbt/macros/generate_schema_name.sql`, puis relancer `dbt parse`. |
| Documentation dbt inaccessible | Serveur non démarré ou lié à l'interface locale du conteneur | Lancer `dbt docs serve --host 0.0.0.0 --port 8080`, ouvrir `localhost:8081`. |
| `Did not find matching node` | Sélecteur dbt incorrect ou nom de modèle différent | Vérifier le nom du fichier `.sql` et utiliser `dbt ls` pour afficher les ressources. |

## 10. Journal de bord

Mettre cette section à jour au fil du projet. Les opérations Airbyte ci-dessous
restent à faire ou reportées ; ne pas les considérer comme terminées.

| Date | Étape | Problème ou résultat | Suite donnée |
|---|---|---|---|
| 2026-12-04 | Environnement | Docker Compose, PostgreSQL et dbt disponibles ; `dbt debug` réussi. | Connexion PostgreSQL vérifiée sur le port hôte `5435`. |
| 2026-12-04 | dbt | Modèles staging, intermediate et marts exécutés sur le dump RAW de démonstration ; 41 opérations réussies. | 4 950 mesures dans la table de faits ; tests sans échec. |
| 2026-12-04 | Airbyte | Airbyte Cloud ne peut pas joindre directement la base locale ; l'interface Cloud a aussi affiché une erreur. | Installation locale reportée en raison des 8 Go de RAM ; réévaluer avant de lancer `abctl local install`. |
|  | Présentation/AWS | À préparer. | Rechercher RDS, ECS et CloudWatch, puis capturer le lineage dbt. |
