"""
PT2 · Totals de cada equip de l'ACB (temporada regular), llegits dels HTML ja descarregats.
No fa cap petició nova: reaprofita data/raw/acb/equips_<temporada>/*.html (D18).
Els totals d'equip inclouen els rebots i les pèrdues d'equip (no atribuïts a cap jugador).
La web no publica els totals dels rivals.
Ús: python extract/acb_totals_equip.py 2016   (2016 = temporada 2016-17; per defecte 2025)
"""
import json
import re
import sys
from pathlib import Path

import pandas as pd

ANY_INICI = int(sys.argv[1]) if len(sys.argv) > 1 else 2025
TEMPORADA = f"{ANY_INICI}-{str(ANY_INICI + 1)[-2:]}"
CARPETA = Path(f"data/raw/acb/equips_{TEMPORADA}")
TROSSOS = re.compile(r'self\.__next_f\.push\(\[1,"((?:[^"\\]|\\.)*)"\]\)')


def text_dades(html):
    """Ajunta els trossos de dades que la web envia dins l'HTML."""
    return "".join(json.loads(f'"{t}"') for t in TROSSOS.findall(html))


# Jugadors de la mateixa temporada (extract/acb_temporada.py), per comprovar els totals
jug = pd.read_csv(Path(f"data/raw/acb/acb_jugadors_{TEMPORADA}.csv"))

files = []
for html in sorted(CARPETA.glob("*.html")):
    txt = text_dades(html.read_text(encoding="utf-8"))
    pos = txt.find('"teamTotals":')
    obj, _ = json.JSONDecoder().raw_decode(txt, pos + len('"teamTotals":'))
    fila = {"EQUIP": html.stem}
    fila.update(obj["totals"])
    # La web a vegades publica uns totals d'equip erronis (p. ex. Real Madrid 2019-20: 1 partit,
    # 0 punts). Si l'equip té menys partits que algun jugador, es fa servir la suma dels
    # jugadors (sense rebots ni pèrdues d'equip) i es marca la fila (PT4).
    j = jug[jug["EQUIP"] == html.stem]
    fila["TOTALS_DE_JUGADORS"] = False
    if len(j) and fila["numGames"] < j["numGames"].max():
        for k, v in list(fila.items()):
            if k in j.columns and isinstance(v, (int, float)) and k != "numGames" and not k.endswith("Percentage"):
                fila[k] = j[k].sum()
        fila["numGames"] = int(j["numGames"].max())
        fila["TOTALS_DE_JUGADORS"] = True
        print(f"   {html.stem}: totals d'equip erronis a la web; es fa servir la suma dels jugadors")
    files.append(fila)

df = pd.DataFrame(files)
df["SEASON"], df["LEAGUE"], df["PHASE"] = TEMPORADA, "ACB", "regular"
sortida = Path(f"data/raw/acb/acb_equips_{TEMPORADA}.csv")
df.to_csv(sortida, index=False)
print(f"Fet! {len(df)} equips -> {sortida}")
print(df[["EQUIP", "numGames", "points", "offensiveRebounds", "turnovers"]].to_string(index=False))
