"""
PT3 (D26) / PT4 (D35) · Plantilles d'una temporada de l'ACB i l'Euroliga: posició i alçada.
  ACB:      una pàgina de plantilla per equip (acb.com/es/liga/equipos/{slug}/plantilla?editionId=...)
            amb els equips de data/raw/acb/clubs_acb.csv
  Euroliga: una plantilla per club de l'API pública (api-live.euroleague.net/v2/.../clubs/{codi}/people)
Pausa de 3 s entre peticions (FONTS.md). El brut es guarda a data/raw/ (fora de Git, D10).
Resultat: data/raw/plantilles_<temporada>.csv. La taula `plantilles` de DuckDB es fa amb totes
les temporades descarregades (una fila per jugador: la temporada més recent amb alçada).
The season in progress only adds players who were not in any finished season, so it never
changes the position or height, nor the twins, of the past (2 Jan 2027).
The ACB gives the age on the day of the download, so the CSV keeps that day (`descarregat`);
new downloads of the same season keep the first age and its day.
Grups (D26): Base/Escolta/Guard -> exterior · Alero/Ala-pívot/Forward -> aler · Pívot/Center -> interior
Ús: python extract/plantilles_temporada.py 2016             (2016 = 2016-17; descarrega)
    python extract/plantilles_temporada.py 2016 --del-disc  (rellegeix el brut, sense peticions)
"""
import json
import re
import sys
import time
from datetime import date
from pathlib import Path

import duckdb
import pandas as pd
import requests

CAP = {"User-Agent": "TwinTwin/0.1 (projecte personal no comercial)",
       "Accept": "text/html,application/json"}
PAUSA = 3
EN_CURS = "2026-27"   # season in progress
ANY_EUR = int(next((a for a in sys.argv[1:] if a.isdigit()), 2025))
TEMPORADA = f"{ANY_EUR}-{str(ANY_EUR + 1)[-2:]}"
EDICIO = ANY_EUR - 1935   # editionId de l'ACB (2016 -> 81 ... 2025 -> 90)
DIR_ACB = Path(f"data/raw/acb/plantilles_{TEMPORADA}")
DIR_EUR = Path(f"data/raw/euroleague/plantilles_{TEMPORADA}")

_clubs = pd.read_csv("data/raw/acb/clubs_acb.csv")
EQUIPS_ACB = sorted(_clubs.loc[_clubs["edition_id"] == EDICIO, "slug"])
GRUPS = {"Base": "exterior", "Escolta": "exterior", "Guard": "exterior",
         "Alero": "aler", "Ala-pívot": "aler", "Forward": "aler",
         "Pívot": "interior", "Center": "interior"}
TROSSOS = re.compile(r'self\.__next_f\.push\(\[1,"((?:[^"\\]|\\.)*)"\]\)')


def text_dades(html):
    return "".join(json.loads(f'"{t}"') for t in TROSSOS.findall(html))


def baixa(url, fitxer, del_disc):
    if del_disc:
        return fitxer.read_text(encoding="utf-8")
    time.sleep(PAUSA)  # norma del projecte: peticions lentes i respectuoses
    r = requests.get(url, headers=CAP, timeout=30)
    r.raise_for_status()
    fitxer.parent.mkdir(parents=True, exist_ok=True)
    fitxer.write_text(r.text, encoding="utf-8")
    return r.text


def llegir_acb(html, slug):
    txt = text_dades(html)
    i = txt.find('"currentRoster":')
    if i < 0:
        print(f"   ! {slug}: no s'ha trobat la plantilla")
        return []
    roster, _ = json.JSONDecoder().raw_decode(txt, i + len('"currentRoster":'))
    files = []
    for clau in ("players", "playerAbsences"):
        for e in roster.get(clau) or []:
            p = e.get("player", e)
            if not p.get("id"):
                continue
            files.append({"lliga": "ACB", "jugador_id": f"ACB_{p['id']}", "nom": p.get("nickname"),
                          "equip": slug, "posicio": p.get("gameRole"),
                          "alcada_cm": e.get("height") or p.get("height") or None,
                          "baixa": clau == "playerAbsences",
                          # PT4 (record linkage): l'edat és la del dia de la descàrrega
                          "nom_pila": p.get("firstName"), "cognom": p.get("lastName"),
                          "edat": e.get("age"), "nacionalitat": e.get("nationalityCountry")})
    return files


def codis_euroliga():
    df = pd.read_csv(f"data/raw/euroleague/euroleague_jugadors_{TEMPORADA}.csv", dtype=str)
    return sorted({c for v in df["player.team.code"].dropna() for c in v.split(";")})


def llegir_euroliga(text, codi):
    dades = json.loads(text)
    entrades = dades if isinstance(dades, list) else next(
        (v for v in dades.values() if isinstance(v, list)), [])
    files = []
    for e in entrades:
        if e.get("type") != "J":  # només jugadors (fora entrenadors, metges, etc.)
            continue
        p = e["person"]
        files.append({"lliga": "EUROLIGA", "jugador_id": f"EUR_{p['code']}", "nom": p.get("name"),
                      "equip": codi, "posicio": e.get("positionName"),
                      "alcada_cm": p.get("height") or None, "baixa": not e.get("active", True),
                      # PT4 (record linkage)
                      "nom_pila": p.get("passportName"), "cognom": p.get("passportSurname"),
                      "data_naixement": (p.get("birthDate") or "")[:10] or None,
                      "nacionalitat": (p.get("country") or {}).get("name")})
    return files


def main():
    del_disc = "--del-disc" in sys.argv
    files = []

    print("== ACB ==")
    for i, slug in enumerate(EQUIPS_ACB, 1):
        url = f"https://acb.com/es/liga/equipos/{slug}/plantilla?editionId={EDICIO}"
        fitxer = DIR_ACB / f"{slug}.html"
        f = llegir_acb(baixa(url, fitxer, del_disc), slug)
        dia = date.fromtimestamp(fitxer.stat().st_mtime).isoformat()
        f = [x | {"descarregat": dia} for x in f]
        print(f"[{i:>2}/{len(EQUIPS_ACB)}] {slug:<40} {len(f):>3} jugadors")
        files += f

    print("\n== Euroliga ==")
    codis = codis_euroliga()
    for i, codi in enumerate(codis, 1):
        url = (f"https://api-live.euroleague.net/v2/competitions/E/seasons/E{ANY_EUR}"
               f"/clubs/{codi}/people")
        f = llegir_euroliga(baixa(url, DIR_EUR / f"{codi}.json", del_disc), codi)
        print(f"[{i:>2}/{len(codis)}] {codi:<6} {len(f):>3} jugadors")
        files += f

    df = pd.DataFrame(files)
    df["grup"] = df["posicio"].map(GRUPS)
    df["temporada"] = TEMPORADA
    # un jugador traspassat surt a dues plantilles: ens en quedem una fila (l'alçada és la mateixa)
    df = (df.sort_values(["baixa", "alcada_cm"], na_position="last")
            .drop_duplicates("jugador_id").sort_values(["lliga", "equip", "nom"]))
    csv = Path(f"data/raw/plantilles_{TEMPORADA}.csv")
    if csv.exists() and "descarregat" in pd.read_csv(csv, nrows=0):   # the first age seen stays
        vell = pd.read_csv(csv).dropna(subset=["edat", "descarregat"]).set_index("jugador_id")
        ja = df["jugador_id"].isin(vell.index)
        for c in ("edat", "descarregat"):
            df.loc[ja, c] = df.loc[ja, "jugador_id"].map(vell[c])
    df.to_csv(csv, index=False)
    print(f"\n{len(df)} jugadors -> {csv}")

    print("\n== Controls ==")
    print(df.groupby(["lliga", "grup"], dropna=False).size().to_string())
    sense = df[df["grup"].isna()]["posicio"].value_counts(dropna=False)
    if len(sense):
        print("\nPosicions sense grup:\n" + sense.to_string())
    print(f"\nSense alçada: {df['alcada_cm'].isna().sum()}")
    print(df.groupby("lliga")["alcada_cm"].describe()[["min", "50%", "max"]].to_string())

    # Control: quants jugadors amb estadístiques d'aquesta temporada tenen plantilla?
    ids_acb = {f"ACB_{x}" for x in pd.read_csv(f"data/raw/acb/acb_jugadors_{TEMPORADA}.csv")["JUGADOR_ID"]}
    ids_eur = {f"EUR_{x}" for x in pd.read_csv(f"data/raw/euroleague/euroleague_jugadors_{TEMPORADA}.csv",
                                               dtype=str)["player.code"]}
    for lliga, ids in [("ACB", ids_acb), ("EUROLIGA", ids_eur)]:
        trobats = len(ids & set(df["jugador_id"]))
        print(f"{lliga}: {trobats} de {len(ids)} jugadors amb estadístiques tenen plantilla "
              f"({100 * trobats / len(ids):.0f}%)")

    # Taula plantilles amb totes les temporades: una fila per jugador
    tot = pd.concat([pd.read_csv(p) for p in sorted(Path("data/raw").glob("plantilles_20*.csv"))])
    tot["en_curs"] = tot["temporada"] == EN_CURS
    tot = (tot.sort_values(["en_curs", "temporada", "alcada_cm"], ascending=[True, False, True], na_position="last")
              .drop_duplicates("jugador_id").drop(columns=["en_curs", "descarregat"], errors="ignore"))
    con = duckdb.connect("data/twintwin.duckdb")
    con.execute("CREATE OR REPLACE TABLE plantilles AS SELECT * FROM tot")
    con.close()
    print(f"\nTaula plantilles: {len(tot)} jugadors de {tot['temporada'].nunique()} temporades")

if __name__ == "__main__":
    main()
