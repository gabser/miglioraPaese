"""Manual POSAS import. Run from repo root. No network on the client."""
import argparse
import csv
from datetime import datetime, timezone
import hashlib
import io
import json
import os
from pathlib import Path
import tempfile
import urllib.request
import zipfile

TARGET = Path("assets/context/posas.json")
LICENCE = "https://creativecommons.org/licenses/by/4.0/"
BASE = "https://demo.istat.it/data/posas/"


def stem(year):
    return f"POSAS_{year}_it_075_Lecce"


def extract(blob, year, now):
    if not 2026 <= year <= now.year:
        raise ValueError("Unexpected year")
    with zipfile.ZipFile(io.BytesIO(blob)) as archive:
        info, = archive.infolist()
        if info.filename != stem(year) + ".csv" or info.file_size > 5_000_000:
            raise ValueError("Unexpected archive")
        raw = archive.read(info)
    rows = csv.reader(io.StringIO(raw.decode("utf-8-sig")), delimiter=";", strict=True)
    if next(rows) != [f"Popolazione residente per età, sesso e stato civile al 1° gennaio {year}"]:
        raise ValueError("Unexpected reference period")
    header = next(rows)
    keys = ["Codice comune", "Comune", "Età", "Totale maschi", "Totale femmine", "Totale"]
    if any(header.count(k) != 1 for k in keys):
        raise ValueError("Unexpected schema")
    indices = [header.index(k) for k in keys]
    totals = []
    for row in rows:
        if not row:
            continue
        if len(row) != len(header):
            raise ValueError("Column count")
        code, name, age, men, women, total = [row[i] for i in indices]
        if code != "075089" and name != "Tuglie":
            continue
        if (code, name) != ("075089", "Tuglie"):
            raise ValueError("Municipality mismatch")
        if age == "999":
            if not all(v.isascii() and v.isdecimal() for v in (men, women, total)):
                raise ValueError("Missing or invalid count")
            if int(men) + int(women) != int(total) or not 0 < int(total) < 100000:
                raise ValueError("Review counts")
            totals.append(int(total))
    value, = totals
    return {"schema": 1, "075089": {
        "source": "ISTAT POSAS", "period": f"{year}-01-01",
        "indicator": "residents", "unit": "persons", "value": value,
        "numerator": None, "denominator": None, "missing": False,
        "quality": "total_checked", "stale_from": f"{year+1}-04-01",
        "stale": now.date().isoformat() >= f"{year+1}-04-01",
        "url": BASE + stem(year) + ".zip", "license": LICENCE,
        "csv_sha256": hashlib.sha256(raw).hexdigest(),
        "extracted_at": now.isoformat(timespec="seconds")
    }}


def publish(data, target=TARGET, revision=False):
    item = data["075089"]
    if target.exists():
        old = json.loads(target.read_text())["075089"]
        if item["period"] < old["period"]:
            raise ValueError("Year regression")
        if item["period"] == old["period"]:
            if dict(item, extracted_at=old["extracted_at"]) == old:
                return
            if not revision:
                raise ValueError("Review revised data before --revision")
    target.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.NamedTemporaryFile(dir=target.parent, delete=False, mode="w") as f:
        json.dump(data, f, sort_keys=True, indent=2)
        f.write("\n")
    try:
        os.chmod(f.name, 0o644)
        os.replace(f.name, target)
    finally:
        Path(f.name).unlink(missing_ok=True)


def refresh(year, revision=False, target=TARGET):
    url = BASE + stem(year) + ".zip"
    with urllib.request.urlopen(url, timeout=30) as response:
        if response.geturl() != url:
            raise ValueError("Check redirected source")
        blob = response.read(2_000_001)
    if len(blob) > 2_000_000:
        raise ValueError("Review download size")
    publish(extract(blob, year, datetime.now(timezone.utc)), target, revision=revision)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("year", type=int)
    parser.add_argument("--revision", action="store_true")
    args = parser.parse_args()
    refresh(args.year, args.revision)
