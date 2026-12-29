"""
PT4 (D35) · Clubs de l'ACB i temporades que han jugat (2016-17 a 2025-26).
La pàgina de cada club porta la llista de temporades que ha jugat a la Liga Endesa i el seu
nom bo a l'adreça (p. ex. movistar-estudiantes-6). Es comença pels clubs coneguts i s'hi
afegeixen els que surten a cada pàgina, fins que cada temporada té tots els seus equips
(18; 17 la 2016-17 i 19 la 2020-21). Pausa de 3 s entre peticions i com a màxim 80 peticions (FONTS.md).
Brut: data/raw/acb/clubs/club_{id}.html · Resultat: data/raw/acb/clubs_acb.csv
Ús: python extract/acb_clubs.py             (descarrega el que falti)
    python extract/acb_clubs.py --del-disc  (només rellegeix el brut)
"""
import json
import re
import sys
import time
from pathlib import Path

import pandas as pd
import requests

CAP = {"User-Agent": "TwinTwin/0.1 (projecte personal no comercial)"}
PAUSA, MAX_PETICIONS = 3, 80
DIR = Path("data/raw/acb/clubs")
EDICIONS = {81 + i: f"{2016 + i}-{str(2017 + i)[-2:]}" for i in range(10)}   # 81 -> 2016-17 ... 90 -> 2025-26
EQUIPS_ESPERATS = {e: {"2016-17": 17, "2020-21": 19}.get(t, 18) for e, t in EDICIONS.items()}
INICI = [2, 3, 4, 5, 6, 7, 8, 9, 10, 12, 13, 14, 15, 16, 17, 22, 25, 26, 28, 40, 46, 56, 57,
         71, 72, 115, 549, 591, 592, 657, 658]
TROSSOS = re.compile(r'self\.__next_f\.push\(\[1,"((?:[^"\\]|\\.)*)"\]\)')


def text_dades(html):
    return "".join(json.loads(f'"{t}"') for t in TROSSOS.findall(html))


def llegeix(club_id, txt):
    slugs = re.findall(rf'/es/liga/equipos/([a-z0-9-]+-{club_id})\b', txt)
    i = txt.find('"availableFilters":')
    edicions = []
    if i >= 0:
        af, _ = json.JSONDecoder().raw_decode(txt, i + len('"availableFilters":'))
        for c in af.get("competitions", []):
            if c.get("name") == "Liga Endesa":
                edicions = [e["id"] for e in c["editions"]]
    nom = re.search(rf'"clubData":\{{"club":\{{"team":\{{[^{{}}]*?"clubId":{club_id},"fullName":"([^"]+)"', txt)
    altres = {int(x) for x in re.findall(r'"clubId":(\d+)', txt)}
    return {"club_id": club_id, "slug": slugs[0] if slugs else None,
            "nom": nom.group(1) if nom else None, "edicions": edicions}, altres


def main():
    del_disc = "--del-disc" in sys.argv
    DIR.mkdir(parents=True, exist_ok=True)
    cua, vistos, files, peticions = list(INICI), set(), [], 0
    while cua:
        cid = cua.pop(0)
        if cid in vistos:
            continue
        vistos.add(cid)
        fitxer = DIR / f"club_{cid}.html"
        if fitxer.exists():
            html = fitxer.read_text(encoding="utf-8")
        elif del_disc or peticions >= MAX_PETICIONS:
            continue
        else:
            if peticions > 0:
                time.sleep(PAUSA)
            r = requests.get(f"https://acb.com/es/liga/equipos/equip-{cid}/estadisticas",
                             headers=CAP, timeout=30)
            peticions += 1
            if not r.ok:
                print(f"  club {cid}: codi {r.status_code}")
                continue
            html = r.text
            fitxer.write_text(html, encoding="utf-8")
        fila, altres = llegeix(cid, text_dades(html))
        files.append(fila)
        dins = [e for e in fila["edicions"] if e in EDICIONS]
        print(f"club {cid:>4} {str(fila['nom']):<34} {str(fila['slug']):<38} temporades 2016-26: {len(dins)}")
        cua.extend(sorted(altres - vistos))
        recompte = {e: sum(e in f["edicions"] for f in files) for e in EDICIONS}
        if all(recompte[e] >= EQUIPS_ESPERATS[e] for e in EDICIONS):
            print("\nTotes les temporades tenen tots els equips: m'aturo.")
            break

    print(f"\nPeticions noves: {peticions}")
    df = pd.DataFrame(files)
    llarg = df.explode("edicions").dropna(subset=["edicions"])
    llarg = llarg[llarg["edicions"].isin(EDICIONS.keys())].rename(columns={"edicions": "edition_id"})
    llarg["temporada"] = llarg["edition_id"].map(EDICIONS)
    llarg = llarg.sort_values(["edition_id", "club_id"])
    llarg.to_csv(Path("data/raw/acb") / "clubs_acb.csv", index=False)
    print("\nEquips per temporada (esperats: 18; 17 la 2016-17 i 19 la 2020-21):")
    print(llarg.groupby("temporada").size().to_string())


if __name__ == "__main__":
    main()
