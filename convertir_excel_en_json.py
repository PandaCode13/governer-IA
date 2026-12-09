#!/usr/bin/env python3
"""Convertit un export Weather Underground Excel au format JSON existant."""

from __future__ import annotations

import argparse
import json
import re
from datetime import date, datetime, time, timezone
from decimal import Decimal, InvalidOperation, ROUND_HALF_UP
from pathlib import Path
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

from openpyxl import load_workbook

BASE_DIR = Path(__file__).resolve().parent
DEFAULT_EXCEL = BASE_DIR / "Weather+Underground+-+La+Madeleine,+FR (2).xlsx"
DEFAULT_TEMPLATE = BASE_DIR / "Data_Source1_011024-071024.json"
DEFAULT_OUTPUT = BASE_DIR / "Weather+Underground+-+La+Madeleine,+FR (2).json"
NUMBER_PATTERN = re.compile(r"[-+]?\d+(?:[.,]\d+)?")

COMPASS_DIRECTIONS = {
    "N": 0,
    "NNE": 22.5,
    "NE": 45,
    "ENE": 67.5,
    "E": 90,
    "ESE": 112.5,
    "SE": 135,
    "SSE": 157.5,
    "S": 180,
    "SSW": 202.5,
    "SW": 225,
    "WSW": 247.5,
    "W": 270,
    "WNW": 292.5,
    "NW": 315,
    "NNW": 337.5,
    "NORTH": 0,
    "NORTHEAST": 45,
    "EAST": 90,
    "SOUTHEAST": 135,
    "SOUTH": 180,
    "SOUTHWEST": 225,
    "WEST": 270,
    "NORTHWEST": 315,
}


def parse_number(value: object) -> Decimal | None:
    if value is None or isinstance(value, bool):
        return None
    match = NUMBER_PATTERN.search(str(value).replace(",", "."))
    if match is None:
        return None
    try:
        return Decimal(match.group())
    except InvalidOperation:
        return None


def format_decimal(value: Decimal | None, places: int = 1) -> str | None:
    if value is None:
        return None
    quantum = Decimal(1).scaleb(-places)
    rounded = value.quantize(quantum, rounding=ROUND_HALF_UP)
    return format(rounded, f".{places}f")


def convert_value(value: object, multiplier: str, offset: str = "0") -> str | None:
    number = parse_number(value)
    if number is None:
        return None
    return format_decimal(number * Decimal(multiplier) + Decimal(offset))


def parse_direction(value: object) -> str | None:
    if value is None:
        return None
    text = str(value).strip().upper()
    if not text or text in {"CALM", "VRB", "VARIABLE"}:
        return None
    if text in COMPASS_DIRECTIONS:
        return format_decimal(Decimal(str(COMPASS_DIRECTIONS[text])), places=0)
    return None


def parse_sheet_date(sheet_name: str) -> date:
    try:
        return datetime.strptime(sheet_name, "%d%m%y").date()
    except ValueError as exc:
        raise ValueError(
            f"Le nom de la feuille « {sheet_name} » doit suivre le format JJMMAA."
        ) from exc


def utc_timestamp(sheet_date: date, cell_time: object, local_zone: ZoneInfo) -> str:
    if isinstance(cell_time, datetime):
        local_datetime = datetime.combine(sheet_date, cell_time.time())
    elif isinstance(cell_time, time):
        local_datetime = datetime.combine(sheet_date, cell_time)
    else:
        raise ValueError(f"Heure Excel non reconnue : {cell_time!r}")

    return (
        local_datetime.replace(tzinfo=local_zone)
        .astimezone(timezone.utc)
        .strftime("%Y-%m-%d %H:%M:%S")
    )


def records_from_workbook(excel_path: Path, timezone_name: str, station_id: str) -> list[dict]:
    try:
        local_zone = ZoneInfo(timezone_name)
    except ZoneInfoNotFoundError as exc:
        raise ValueError(
            f"Fuseau horaire « {timezone_name} » introuvable. "
            "Installez la base de fuseaux horaires avec « python -m pip install tzdata »."
        ) from exc

    workbook = load_workbook(excel_path, read_only=True, data_only=True)
    records = []
    try:
        for sheet in workbook.worksheets:
            sheet_date = parse_sheet_date(sheet.title)
            rows = sheet.iter_rows(values_only=True)
            headers = next(rows, None)
            if not headers:
                continue
            column_indices = {
                str(header).strip(): index
                for index, header in enumerate(headers)
                if header is not None
            }
            if "Time" not in column_indices:
                raise ValueError(f"La colonne « Time » est absente de « {sheet.title} ».")

            def cell(row: tuple, name: str) -> object:
                index = column_indices.get(name)
                return row[index] if index is not None and index < len(row) else None

            for row in rows:
                if not row or cell(row, "Time") is None:
                    continue
                timestamp = utc_timestamp(sheet_date, cell(row, "Time"), local_zone)
                temperature = parse_number(cell(row, "Temperature"))
                dew_point = parse_number(cell(row, "Dew Point"))
                humidity = parse_number(cell(row, "Humidity"))

                records.append(
                    {
                        "id_station": station_id,
                        "dh_utc": timestamp,
                        "temperature": format_decimal(
                            (temperature - Decimal(32)) * Decimal(5) / Decimal(9)
                            if temperature is not None
                            else None
                        ),
                        "pression": convert_value(
                            cell(row, "Pressure"), "33.8638866667"
                        ),
                        "humidite": format_decimal(humidity, places=0),
                        "point_de_rosee": format_decimal(
                            (dew_point - Decimal(32)) * Decimal(5) / Decimal(9)
                            if dew_point is not None
                            else None
                        ),
                        "visibilite": None,
                        "vent_moyen": convert_value(cell(row, "Speed"), "1.609344"),
                        "vent_rafales": convert_value(cell(row, "Gust"), "1.609344"),
                        "vent_direction": parse_direction(cell(row, "Wind")),
                        "pluie_3h": None,
                        "pluie_1h": convert_value(
                            cell(row, "Precip. Rate."), "25.4"
                        ),
                        "uv_index": format_decimal(parse_number(cell(row, "UV"))),
                        "solar_radiation_w_m2": format_decimal(
                            parse_number(cell(row, "Solar"))
                        ),
                        "precipitation_accumulation_mm": convert_value(
                            cell(row, "Precip. Accum."), "25.4"
                        ),
                        "neige_au_sol": None,
                        "nebulosite": "",
                        "temps_omm": None,
                    }
                )
    finally:
        workbook.close()

    records.sort(key=lambda item: item["dh_utc"])
    return records


def convert_excel(
    excel_path: Path,
    template_path: Path,
    output_path: Path,
    station_id: str,
    station_name: str,
    timezone_name: str,
) -> None:
    with template_path.open(encoding="utf-8") as file:
        result = json.load(file)

    records = records_from_workbook(excel_path, timezone_name, station_id)
    result.setdefault("stations", [])
    result.setdefault("hourly", {})

    if not any(station.get("id") == station_id for station in result["stations"]):
        result["stations"].append(
            {
                "id": station_id,
                "name": station_name,
                "latitude": None,
                "longitude": None,
                "elevation": None,
                "type": "weather_underground",
                "license": None,
            }
        )

    result["hourly"][station_id] = records
    output_path.write_text(
        json.dumps(result, ensure_ascii=False, indent=4) + "\n",
        encoding="utf-8",
    )
    print(f"JSON créé : {output_path} ({len(records)} mesures)")


def main() -> None:
    parser = argparse.ArgumentParser(
        description="Convertit un fichier Excel météo au format du JSON modèle."
    )
    parser.add_argument("--excel", type=Path, default=DEFAULT_EXCEL, help="Fichier Excel source")
    parser.add_argument(
        "--template", type=Path, default=DEFAULT_TEMPLATE, help="JSON servant de modèle"
    )
    parser.add_argument("--output", type=Path, default=DEFAULT_OUTPUT, help="JSON de sortie")
    parser.add_argument("--station-id", default="ILAMAD25", help="Identifiant de la station")
    parser.add_argument("--station-name", default="La Madeleine", help="Nom de la station")
    parser.add_argument(
        "--timezone",
        default="Europe/Paris",
        help="Fuseau horaire des heures Excel (défaut : Europe/Paris)",
    )
    args = parser.parse_args()

    convert_excel(
        args.excel,
        args.template,
        args.output,
        args.station_id,
        args.station_name,
        args.timezone,
    )


if __name__ == "__main__":
    main()
