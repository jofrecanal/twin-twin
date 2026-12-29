"""
PT1/PT4 · Extractor de l'ACB per a una temporada (totals exactes).
Cada pàgina d'equip porta dins un JSON amb 'totals', 'averages' i 'per40'
per jugador. Llegim els totals.
Els equips de cada temporada surten de data/raw/acb/clubs_acb.csv (extract/acb_clubs.py, D35).
Ús: python extract/acb_temporada.py 2016             (2016 = temporada 2016-17; descarrega)
    python extract/acb_temporada.py 2016 --del-disc  (rellegeix els HTML ja guardats, sense peticions)
editionId = any d'inici - 1935 (2016 -> 81 ... 2025 -> 90) · phaseId=107 -> Liga Regular

Si un jugador té dues etapes al mateix equip (dues llicències), la pàgina el mostra
dues vegades: se sumen els totals de les dues etapes (PT2, 13 nov 2026).
"""
import json
import re
import sys
import time
from datetime import date
from pathlib import Path

import pandas as pd
import requests

CAP = {"User-Agent": "TwinTwin/0.1 (projecte personal no comercial)"}
FASE = 107
CARPETA_RAW = Path("data/raw/acb")
ANY_INICI = int(next((a for a in sys.argv[1:] if a.isdigit()), 2025))
EDICIO = ANY_INICI - 1935
TEMPORADA = f"{ANY_INICI}-{str(ANY_INICI + 1)[-2:]}"
CARPETA_EQUIPS = CARPETA_RAW / f"equips_{TEMPORADA}"

_clubs = pd.read_csv(CARPETA_RAW / "clubs_acb.csv")
EQUIPS = sorted(_clubs.loc[_clubs["edition_id"] == EDICIO, "slug"])

TROSSOS = re.compile(r'self\.__next_f\.push\(\[1,"((?:[^"\\]|\\.)*)"\]\)')
PERCENTATGES = {"twoPointersPercentage": ("twoPointersMade", "twoPointersAttempted"),
                "threePointersPercentage": ("threePointersMade", "threePointersAttempted"),
                "freeThrowsPercentage": ("freeThrowsMade", "freeThrowsAttempted")}


def text_dades(html):
    """Ajunta els trossos de dades que la web envia dins l'HTML."""
    return "".join(json.loads(f'"{t}"') for t in TROSSOS.findall(html))


def descarrega_equip(slug):
    url = (f"https://acb.com/es/liga/equipos/{slug}/estadisticas"
           f"?editionId={EDICIO}&phaseId={FASE}")
    r = requests.get(url, headers=CAP, timeout=30)
    r.raise_for_status()
    CARPETA_EQUIPS.mkdir(parents=True, exist_ok=True)
    (CARPETA_EQUIPS / f"{slug}.html").write_text(r.text, encoding="utf-8")
    return r.text


def llegir_jugadors(html, slug):
    txt = text_dades(html)
    lector = json.JSONDecoder()
    jugadors = {}   # id -> fila
    vistos = set()  # (id, totals) per no comptar dues vegades el mateix bloc
    pos = txt.find('{"player":{"id":')
    while pos >= 0:
        try:
            obj, _ = lector.raw_decode(txt, pos)
            if "totals" in obj:
                p, tot = obj["player"], obj["totals"]
                # Mateixa etapa repetida a la pàgina = mateixos partits i punts; els minuts poden
                # variar una mica entre còpies (Toney Douglas, Estudiantes 2019-20) (PT4)
                clau = (p["id"], tot.get("numGames"), tot.get("points"))
                if clau not in vistos:
                    vistos.add(clau)
                    if p["id"] not in jugadors:
                        fila = {"JUGADOR_ID": p["id"], "JUGADOR": p.get("nickname"), "EQUIP": slug}
                        fila.update(tot)
                        jugadors[p["id"]] = fila
                    else:  # segona etapa del mateix jugador: sumem els totals
                        fila = jugadors[p["id"]]
                        for k, v in tot.items():
                            if isinstance(v, (int, float)) and k not in PERCENTATGES:
                                fila[k] = fila.get(k, 0) + v
                        for pct, (anot, intents) in PERCENTATGES.items():
                            fila[pct] = round(100 * fila[anot] / fila[intents], 1) if fila[intents] else 0.0
                        fila["timePlayedFormatted"] = None
                        print(f"   (etapes sumades: {fila['JUGADOR']})")
        except json.JSONDecodeError:
            pass
        pos = txt.find('{"player":{"id":', pos + 1)
    return list(jugadors.values())


def main():
    del_disc = "--del-disc" in sys.argv
    print(f"ACB {TEMPORADA} (editionId={EDICIO}): {len(EQUIPS)} equips")
    totes = []
    for i, slug in enumerate(EQUIPS, 1):
        if del_disc:
            html = (CARPETA_EQUIPS / f"{slug}.html").read_text(encoding="utf-8")
        else:
            html = descarrega_equip(slug)
            time.sleep(3)  # norma del projecte: peticions lentes i respectuoses
        files = llegir_jugadors(html, slug)
        avis = "   <- ATENCIÓ: cap jugador" if not files else ""
        print(f"[{i:>2}/{len(EQUIPS)}] {slug:<40} {len(files):>3} jugadors{avis}")
        totes.extend(files)

    df = pd.DataFrame(totes)
    df["minutes"] = (df["timePlayed"] / 60).round(1)
    df["SEASON"], df["LEAGUE"], df["PHASE"] = TEMPORADA, "ACB", "regular"
    df["EXTRACTED_AT"] = date.today().isoformat()
    fitxer = CARPETA_RAW / f"acb_jugadors_{TEMPORADA}.csv"
    df.to_csv(fitxer, index=False)

    print(f"\nFet! {len(df)} files ({df['JUGADOR_ID'].nunique()} jugadors), "
          f"{df.shape[1]} columnes -> {fitxer}")
    print("\nTop 5 anotadors (punts totals):")
    for _, f in df.sort_values("points", ascending=False).head(5).iterrows():
        print(f"  {f['JUGADOR']:<26} {f['EQUIP']:<28} {int(f['points']):>4} pts "
              f"en {int(f['numGames'])} partits")


if __name__ == "__main__":
    main()
