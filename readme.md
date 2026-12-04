# Conversion des données météo Excel en JSON

Le script `convertir_excel_en_json.py` convertit le classeur Weather Underground
en un fichier JSON ayant la même structure que `Data_Source1_011024-071024.json`.
Le fichier JSON modèle est utilisé comme base et n'est pas modifié.

## Prérequis

- Python 3.9 ou plus récent
- La bibliothèque `openpyxl`

Installez la dépendance si nécessaire :

```powershell
python -m pip install openpyxl
```

Sous Windows, si Python ne trouve pas la base des fuseaux horaires, installez
également :

```powershell
python -m pip install tzdata
```

## Utilisation

Depuis le dossier du projet :

```powershell
python .\convertir_excel_en_json.py
```

Par défaut, le script lit `Weather+Underground+-+Ichtegem,+BE.xlsx` et
`Data_Source1_011024-071024.json`, puis crée
`Weather+Underground+-+Ichtegem,+BE.json`.

Les chemins et les informations de station peuvent être personnalisés :

```powershell
python .\convertir_excel_en_json.py `
  --excel "mon_fichier.xlsx" `
  --template "mon_modele.json" `
  --output "mes_donnees.json" `
  --station-id "ICHTEGEM" `
  --station-name "Ichtegem" `
  --timezone "Europe/Brussels"
```

Chaque feuille Excel doit être nommée au format `JJMMAA` et contenir une
colonne `Time`. Les observations sont converties en UTC et ajoutées sous
`hourly[station-id]`. Les températures Fahrenheit sont converties en degrés
Celsius, les vitesses en mph en km/h et la pression en inHg en hPa.

Les champs que le classeur ne fournit pas (par exemple visibilité et hauteur
de neige) restent à `null`. Les coordonnées de la station ne sont pas déduites
du classeur et restent également à `null`.

## Démarrer PostgreSQL et dbt

Le fichier `docker-compose.yml` démarre PostgreSQL et un conteneur dbt. Depuis
le dossier du projet, lancez les conteneurs :

```powershell
docker compose up -d
docker compose ps
```

Vérifiez que le service `greenlab_pg` est indiqué comme `healthy` avant de
continuer. PostgreSQL est accessible depuis l'hôte sur le port `5435`. Depuis
le conteneur dbt, la connexion utilise le nom de service `postgres` et le port
`5432`.

### Créer les schémas

Le compose ne monte pas de script d'initialisation SQL. Si les schémas
n'existent pas encore, créez-les une fois avec :

```powershell
docker exec -it greenlab_pg psql -U greenlab -d greenlab -c "CREATE SCHEMA IF NOT EXISTS raw; CREATE SCHEMA IF NOT EXISTS staging; CREATE SCHEMA IF NOT EXISTS intermediate; CREATE SCHEMA IF NOT EXISTS marts;"
```

### Vérifier la connexion dbt

Le profil est déjà défini dans `dbt/profiles.yml` avec l'hôte `postgres`, le
port `5432` et la base `greenlab`. Vérifiez la connexion depuis le conteneur dbt :

```powershell
docker exec -it greenlab_dbt dbt debug
```
