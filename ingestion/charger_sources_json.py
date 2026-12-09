#!/usr/bin/env python3
"""Charge les JSON météo dans des tables PostgreSQL RAW sans Airbyte."""

from __future__ import annotations

import argparse
import hashlib
import json
import subprocess
from pathlib import Path
from typing import Any

PROJECT_ROOT = Path(__file__).resolve().parents[1]

SOURCES = (
    ("infoclimat", "Data_Source1_011024-071024.json", "infoclimat"),
    (
        "weather_underground_be",
        "Weather+Underground+-+Ichtegem,+BE.json",
        "weather_underground_be",
    ),
    (
        "weather_underground_fr",
        "Weather+Underground+-+La+Madeleine,+FR (2).json",
        "weather_underground_fr",
    ),
)


def sql_literal(value: str) -> str:
    """Encode une valeur comme littéral SQL PostgreSQL."""
    return "'" + value.replace("'", "''") + "'"


def read_source(path: Path) -> tuple[dict[str, Any], str]:
    """Lit un document JSON et retourne son contenu ainsi que son empreinte."""
    if not path.is_file():
        raise FileNotFoundError(f"Fichier source introuvable : {path}")

    raw_bytes = path.read_bytes()
    try:
        payload = json.loads(raw_bytes.decode("utf-8-sig"))
    except (UnicodeDecodeError, json.JSONDecodeError) as error:
        raise ValueError(f"Le fichier n'est pas un JSON UTF-8 valide : {path}") from error

    if not isinstance(payload, dict) or not isinstance(payload.get("hourly"), dict):
        raise ValueError(
            f"Le JSON doit contenir un objet racine avec une clé 'hourly' : {path}"
        )

    return payload, hashlib.sha256(raw_bytes).hexdigest()


def build_sql(
    source_rows: list[tuple[str, str, str, dict[str, Any], str]],
) -> str:
    """Crée les tables RAW et charge chaque document de façon idempotente."""
    statements = [
        "BEGIN;",
        "CREATE SCHEMA IF NOT EXISTS raw;",
    ]

    for _, _, table_name, _, _ in source_rows:
        statements.append(
            f"""
            CREATE TABLE IF NOT EXISTS raw.{table_name} (
                source_file text NOT NULL,
                payload jsonb NOT NULL,
                loaded_at timestamptz NOT NULL DEFAULT current_timestamp,
                payload_sha256 text NOT NULL,
                PRIMARY KEY (source_file, payload_sha256)
            );
            """
        )

    for source_name, source_file, table_name, payload, payload_hash in source_rows:
        payload_json = json.dumps(payload, ensure_ascii=False, separators=(",", ":"))
        statements.append(
            f"""
            INSERT INTO raw.{table_name} (
                source_file,
                payload,
                payload_sha256
            )
            VALUES (
                {sql_literal(source_file)},
                {sql_literal(payload_json)}::jsonb,
                {sql_literal(payload_hash)}
            )
            ON CONFLICT (source_file, payload_sha256) DO NOTHING;
            """
        )
        print(f"Source prête : {source_name} ({source_file})")

    statements.append("COMMIT;")
    return "\n".join(statements)


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Charge les JSON du projet dans PostgreSQL, sans Airbyte."
    )
    parser.add_argument(
        "--container",
        default="greenlab_pg",
        help="Nom du conteneur PostgreSQL (défaut : greenlab_pg)",
    )
    for option_name, default_file, _ in SOURCES:
        parser.add_argument(
            f"--{option_name.replace('_', '-')}",
            type=Path,
            default=PROJECT_ROOT / default_file,
            help=f"Chemin JSON de la source {option_name}",
        )
    args = parser.parse_args()

    source_rows = []
    for option_name, _, table_name in SOURCES:
        path = getattr(args, option_name)
        try:
            payload, payload_hash = read_source(path)
        except (FileNotFoundError, ValueError) as error:
            parser.error(str(error))
        source_rows.append(
            (option_name, path.name, table_name, payload, payload_hash)
        )

    sql = build_sql(source_rows)
    command = [
        "docker",
        "exec",
        "-i",
        args.container,
        "psql",
        "-U",
        "greenlab",
        "-d",
        "greenlab",
        "-v",
        "ON_ERROR_STOP=1",
    ]

    try:
        result = subprocess.run(
            command,
            input=sql.encode("utf-8"),
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            check=False,
        )
    except FileNotFoundError as error:
        parser.error("Docker CLI est introuvable. Vérifie son installation et son PATH.")

    if result.returncode != 0:
        output = result.stdout.decode("utf-8", errors="replace")
        errors = result.stderr.decode("utf-8", errors="replace")
        parser.exit(
            result.returncode,
            f"Échec du chargement PostgreSQL.\n{output}{errors}",
        )

    print(result.stdout.decode("utf-8", errors="replace"))
    print("Chargement RAW terminé.")


if __name__ == "__main__":
    main()
