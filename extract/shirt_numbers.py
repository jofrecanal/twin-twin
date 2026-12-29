"""
PT6 (D42) · Shirt number of every player, by season and team, for the jerseys of the app.
It only reads the rosters already on disk (extract/plantilles_temporada.py): no requests.
  data/raw/acb/plantilles_<season>/<slug>.html
  data/raw/euroleague/plantilles_<season>/<code>.json
It also keeps the split name (first name, surname) and, in the EuroLeague, the days that
each player was registered with each club. The EuroLeague statistics join both teams of a
transferred player in one row, so those days decide which jersey he wears in the app.
Output: `shirt_numbers` table in DuckDB (one row per player, season and team).
Usage: python extract/shirt_numbers.py
"""
import json
import re
from pathlib import Path

import pandas as pd

RAW = Path("data/raw")
CHUNKS = re.compile(r'self\.__next_f\.push\(\[1,"((?:[^"\\]|\\.)*)"\]\)')


def clean(x):
    """Numbers are kept as text: 0 and 00 are different jerseys."""
    x = str(x or "").strip()
    return x if x.isdigit() else None


def read_acb(path, season):
    text = "".join(json.loads(f'"{t}"') for t in CHUNKS.findall(path.read_text(encoding="utf-8")))
    key = '"currentRoster":'
    i = text.find(key)
    if i < 0:
        print(f"   ! no roster in {path}")
        return []
    roster, _ = json.JSONDecoder().raw_decode(text, i + len(key))
    rows = []
    for group in ("players", "playerAbsences"):
        for e in roster.get(group) or []:
            p = e.get("player", e)
            if p.get("id"):
                rows.append({"jugador_id": f"ACB_{p['id']}", "temporada": season,
                             "equip_id": f"ACB_{path.stem}", "shirt_number": clean(p.get("shirtNumber")),
                             "first_name": (p.get("nicknameFirstName") or "").strip(),
                             "surname": (p.get("nicknameLastName") or "").strip(), "days": None})
    return rows


def read_euroleague(path, season):
    data = json.loads(path.read_text(encoding="utf-8"))
    entries = data if isinstance(data, list) else next(v for v in data.values() if isinstance(v, list))
    rows = []
    for e in entries:
        if e.get("type") != "J":   # players only
            continue
        surname, _, first = e["person"]["name"].partition(",")
        start, end = (pd.to_datetime(e.get(k), errors="coerce") for k in ("startDate", "endDate"))
        rows.append({"jugador_id": f"EUR_{e['person']['code']}", "temporada": season,
                     "equip_id": f"EUR_{path.stem}", "shirt_number": clean(e.get("dorsal")),
                     "first_name": first.strip(), "surname": surname.strip(),
                     "days": None if pd.isna(start) or pd.isna(end) else (end - start).days})
    return rows


def read_all():
    rows = []
    for folder in sorted(RAW.glob("acb/plantilles_20*")):
        for f in sorted(folder.glob("*.html")):
            rows += read_acb(f, folder.name[-7:])
    for folder in sorted(RAW.glob("euroleague/plantilles_20*")):
        for f in sorted(folder.glob("*.json")):
            rows += read_euroleague(f, folder.name[-7:])
    df = pd.DataFrame(rows)
    df["days"] = df["days"].astype("Int64")
    # Same player twice on one roster: keep the row with a number and the longest spell
    return (df.assign(no_number=df["shirt_number"].isna())
              .sort_values(["no_number", "days"], ascending=[True, False], na_position="last")
              .drop_duplicates(["jugador_id", "temporada", "equip_id"])
              .drop(columns="no_number").sort_values(["temporada", "equip_id", "jugador_id"]))


def main():
    import duckdb
    df = read_all()
    con = duckdb.connect("data/twintwin.duckdb")
    con.execute("CREATE OR REPLACE TABLE shirt_numbers AS SELECT * FROM df")
    con.close()
    print(f"shirt_numbers: {len(df)} rows, {df['temporada'].nunique()} seasons, "
          f"{df['shirt_number'].isna().sum()} without a number")


if __name__ == "__main__":
    main()
