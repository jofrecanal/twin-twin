"""
PT4 (D35) · Exploració de les temporades antigues de l'ACB.
Busca on publica la web la llista d'equips d'una temporada antiga (2016-17, editionId=81)
i quin número té la fase "Liga Regular" en aquella temporada.
3-4 peticions, amb 3 s de pausa (FONTS.md). El brut es guarda a data/raw/acb/explorar/.
Ús: python extract/acb_explorar_edicions.py
"""
import json
import re
import time
from pathlib import Path

import requests

CAP = {"User-Agent": "TwinTwin/0.1 (projecte personal no comercial)"}
PAUSA = 3
EDICIO = 81  # 2016-17
DIR = Path("data/raw/acb/explorar")
TROSSOS = re.compile(r'self\.__next_f\.push\(\[1,"((?:[^"\\]|\\.)*)"\]\)')

URLS = {
    # Segona exploració (29 des 2026): la classificació amb seasonId i un equip amb un nom genèric
    "clasif_season": f"https://acb.com/es/liga/clasificacion?seasonId={EDICIO}",
    "equip6_generic": f"https://acb.com/es/liga/equipos/equip-6/estadisticas?editionId={EDICIO}&phaseId=107",
    "equip15_generic": f"https://acb.com/es/liga/equipos/equip-15/estadisticas?editionId={EDICIO}&phaseId=107",
}


def text_dades(html):
    return "".join(json.loads(f'"{t}"') for t in TROSSOS.findall(html))


def resum(nom, txt):
    clubs = sorted(set(re.findall(r'"clubId":(\d+)', txt)), key=int)
    slugs = sorted(set(re.findall(r'/es/liga/equipos/([a-z0-9-]+-\d+)', txt)))
    fases = re.findall(r'"phases":\[(\{"id":\d+[^\]]*)\]', txt)
    jug = len(re.findall(rf'"editionId":{EDICIO}\}},"totals"', txt))
    print(f"  clubId diferents: {len(clubs)} -> {clubs[:25]}")
    print(f"  enllaços d'equip: {len(slugs)} -> {slugs[:25]}")
    print(f"  fases: {fases[:3]}")
    print(f"  jugadors amb totals de l'edició {EDICIO}: {jug}")
    equips = sorted(set(re.findall(rf'"editionId":{EDICIO},"clubId":(\d+),"fullName":"([^"]+)"', txt)),
                    key=lambda x: int(x[0]))
    print(f"  equips de l'edició {EDICIO}: {len(equips)} -> {equips}")


def main():
    DIR.mkdir(parents=True, exist_ok=True)
    for i, (nom, url) in enumerate(URLS.items()):
        if i > 0:
            time.sleep(PAUSA)
        r = requests.get(url, headers=CAP, timeout=30)
        print(f"\n=== {nom}: {url} -> codi {r.status_code}, {len(r.text)} caràcters ===")
        (DIR / f"{nom}.html").write_text(r.text, encoding="utf-8")
        if r.ok:
            resum(nom, text_dades(r.text))


if __name__ == "__main__":
    main()
