"""
PT4 (D36) · Record linkage: quins jugadors de l'ACB i de l'Euroliga són la mateixa persona.
Fa servir les plantilles de totes les temporades (extract/plantilles_temporada.py), sense peticions.
  1. Candidats: el cognom de l'ACB és dins dels cognoms de l'Euroliga (nom o passaport).
  2. Es comparen l'edat (ACB: edat el dia de la descàrrega; Euroliga: data de naixement),
     l'alçada i la inicial del nom.
     - segur: edat ±1 i nom de pila igual; o edat ±1, mateixa inicial i alçada ±4 cm
     - inicial diferent: no s'accepta; es llista per revisar (si és bo, va a ALIES)
  3. Àlies manuals (ALIES), per als casos que les regles no troben.
  4. Same club in both leagues in the same season, a word of the usual name in common, age ±1 and
     height ±4 cm, when neither of them has a pair yet: the ACB sometimes writes the passport name
     in another way (DJ Stewart = "Devvajne Stevvart Jr", 2 Jan 2027).
Resultat: taula `emparellament` a DuckDB (acb_id, eur_id, confianca...) i un llistat per revisar.
Ús: python extract/emparellar_jugadors.py
"""
import re
import unicodedata
from datetime import date
from pathlib import Path

import duckdb
import pandas as pd

DATA_DESCARREGA = date(2026, 12, 15)   # les edats de l'ACB són les d'aquests dies
# Rosters downloaded later have their own day in `descarregat` (2 Jan 2027). An age from the first
# download is always used before a later one, so the pairs of finished seasons do not change.
PARTICULES = {"de", "da", "del", "della", "di", "do", "dos", "la", "le", "van", "von", "der",
              "jr", "sr", "ii", "iii", "iv", "el"}
ALIES = [  # (acb_id, eur_id) que les regles no troben
    # Same usual name, age and height (29 Dec 2026). The rules miss them because the ACB
    # writes the passport surname in another way (Wiley = "Vajli", Thompkins = "Thompkins lll")
    ("ACB_20211615", "EUR_005836"),  # Trey Thompkins
    ("ACB_20212449", "EUR_007996"),  # Jordan McRae
    ("ACB_30000004", "EUR_009472"),  # Jacob Wiley
    ("ACB_30000269", "EUR_009600"),  # Makai Mason
    ("ACB_30000475", "EUR_009212"),  # Tristan Vukcevic
    ("ACB_30000996", "EUR_005014"),  # Charles Jenkins
    ("ACB_30002677", "EUR_011317"),  # Markel Starks
    ("ACB_30003249", "EUR_007946"),  # Jordan Theodore
    ("ACB_30003406", "EUR_009866"),  # Corey Walden
]


def tokens(text):
    if not isinstance(text, str):
        return []
    t = unicodedata.normalize("NFKD", text).encode("ascii", "ignore").decode().lower()
    return [x for x in re.split(r"[^a-z]+", t) if x and x not in PARTICULES]


def edat_el(dia, naixement):
    try:
        n = date.fromisoformat(naixement)
    except (TypeError, ValueError):
        return None
    return dia.year - n.year - ((dia.month, dia.day) < (n.month, n.day))


pl = pd.concat([pd.read_csv(p) for p in sorted(Path("data/raw").glob("plantilles_20*.csv"))])
if "descarregat" not in pl:
    pl["descarregat"] = None
primera = pl["descarregat"].isna() & pl["edat"].notna()
pl.loc[pl["descarregat"].notna() & pl["jugador_id"].isin(pl.loc[primera, "jugador_id"]),
       ["edat", "descarregat"]] = [None, None]


def resum(df):
    return df.groupby("jugador_id").agg(
        nom=("nom", "last"), nom_pila=("nom_pila", "last"), cognom=("cognom", "last"),
        edat=("edat", "median"), dia=("descarregat", "first"), data_naixement=("data_naixement", "last"),
        alcada=("alcada_cm", "median"), temporades=("temporada", lambda s: ",".join(sorted(set(s))))
    ).reset_index()


acb = resum(pl[pl["lliga"] == "ACB"])
eur = resum(pl[pl["lliga"] == "EUROLIGA"])

acb["cog"] = acb["cognom"].map(tokens)
acb["pila"] = acb.apply(lambda r: set(tokens(r["nom_pila"])) | set(tokens(str(r["nom"]).split(" ")[0])), axis=1)
eur["cog1"] = eur["nom"].map(lambda x: set(tokens(str(x).split(",")[0])))       # cognom del nom habitual
eur["cog2"] = eur["cognom"].map(lambda x: set(tokens(x)))                          # cognoms del passaport
eur["pila"] = eur.apply(lambda r: set(tokens(r["nom_pila"])) |
                        set(tokens(str(r["nom"]).split(",")[1] if "," in str(r["nom"]) else "")), axis=1)

# Índex de l'Euroliga per cognom, per no comparar tothom amb tothom
index = {}
for i, r in eur.iterrows():
    for tk in r["cog1"] | r["cog2"]:
        index.setdefault(tk, set()).add(i)

parells, possibles = [], []
for _, a in acb.iterrows():
    if not a["cog"]:
        continue
    for j in set.intersection(*(index.get(tk, set()) for tk in a["cog"])):
        e = eur.loc[j]
        dia = date.fromisoformat(a["dia"]) if isinstance(a["dia"], str) else DATA_DESCARREGA
        e_edat = edat_el(dia, e["data_naixement"])
        if pd.isna(a["edat"]) or e_edat is None or abs(a["edat"] - e_edat) > 1:
            continue
        d_edat = abs(a["edat"] - e_edat)
        d_alc = abs(a["alcada"] - e["alcada"]) if pd.notna(a["alcada"]) and pd.notna(e["alcada"]) else None
        nom_igual = bool(a["pila"] & e["pila"])
        inicial = bool({x[0] for x in a["pila"]} & {x[0] for x in e["pila"]})
        cognom_habitual = set(a["cog"]) <= e["cog1"]
        fila = {"acb_id": a["jugador_id"], "eur_id": e["jugador_id"], "nom_acb": a["nom"],
                "nom_eur": e["nom"], "dif_edat": d_edat, "dif_alcada": d_alc, "nom_igual": nom_igual,
                "temporades_acb": a["temporades"], "temporades_eur": e["temporades"]}
        # El segon cognom del passaport només compta si el nom de pila és el mateix
        if not (cognom_habitual or nom_igual):
            continue
        # Nom de pila igual: s'accepta encara que les alçades no coincideixin (cada lliga en
        # pot donar una de diferent: Khalifa Diop 215/208 cm, Stefan Joksimovic 201/194 cm)
        # (només amb el cognom habitual: amb el segon cognom del passaport cal l'alçada, perquè
        #  si no Alberto Díaz surt amb Alberto Abalde, "ABALDE DIAZ")
        if inicial and ((nom_igual and cognom_habitual) or d_alc is None or d_alc <= 4):
            parells.append(fila | {"confianca": "segur"})
        elif cognom_habitual and d_edat == 0 and d_alc is not None and d_alc <= 1:
            possibles.append(fila)      # inicial diferent: es llista per revisar, no s'accepta

emp = pd.DataFrame(parells)
for acb_id, eur_id in ALIES:
    a = acb.set_index("jugador_id").loc[acb_id]; e = eur.set_index("jugador_id").loc[eur_id]
    emp = pd.concat([emp, pd.DataFrame([{"acb_id": acb_id, "eur_id": eur_id, "nom_acb": a["nom"],
                                         "nom_eur": e["nom"], "confianca": "manual", "nom_igual": True,
                                         "temporades_acb": a["temporades"],
                                         "temporades_eur": e["temporades"],
                                         "dif_edat": 0, "dif_alcada": 0}])])

# Un a un: si un jugador té més d'un candidat, es queda el de nom igual i menys diferències
emp["ordre"] = (~emp["nom_igual"]).astype(int) * 100 + emp["dif_alcada"].fillna(9) + emp["dif_edat"].fillna(9)
emp = emp.sort_values(["confianca", "ordre"], key=lambda s: s.map({"manual": -1}).fillna(0) if s.name == "confianca" else s)
descartats = emp[emp.duplicated("acb_id") | emp.duplicated("eur_id")]
emp = emp[~(emp.duplicated("acb_id") | emp.duplicated("eur_id"))].drop(columns="ordre")

# Rule 4: unmatched players of the same club and season (EuroLeague code -> ACB club number)
CLUBS = {"BAR": 2, "BAS": 3, "CAN": 5, "MAD": 9, "PAM": 13, "MAL": 14}
def club(e):
    return CLUBS.get(e) if e in CLUBS else int(e.rsplit("-", 1)[-1]) if re.search(r"-\d+$", str(e)) else None
on = pl.assign(club=pl["equip"].map(club)).dropna(subset=["club"]).groupby("jugador_id")
on = {k: set(zip(g["club"], g["temporada"])) for k, g in on}
sol_a, sol_e = acb[~acb["jugador_id"].isin(emp["acb_id"])], eur[~eur["jugador_id"].isin(emp["eur_id"])]
for _, a in sol_a.iterrows():
    for _, e in sol_e.iterrows():
        if not on.get(a["jugador_id"], set()) & on.get(e["jugador_id"], set()):
            continue
        dia = date.fromisoformat(a["dia"]) if isinstance(a["dia"], str) else DATA_DESCARREGA
        e_edat = edat_el(dia, e["data_naixement"])
        if (set(tokens(a["nom"])) & set(tokens(e["nom"])) and e_edat is not None
                and abs(a["edat"] - e_edat) <= 1 and abs(a["alcada"] - e["alcada"]) <= 4):
            print(f"Mateix club i temporada: {a['nom']} = {e['nom']}")
            emp = pd.concat([emp, pd.DataFrame([{
                "acb_id": a["jugador_id"], "eur_id": e["jugador_id"], "nom_acb": a["nom"], "nom_eur": e["nom"],
                "dif_edat": abs(a["edat"] - e_edat), "dif_alcada": abs(a["alcada"] - e["alcada"]), "nom_igual": True,
                "temporades_acb": a["temporades"], "temporades_eur": e["temporades"], "confianca": "club"}])])
assert not emp.duplicated("acb_id").any() and not emp.duplicated("eur_id").any()

print(f"Jugadors únics: ACB {len(acb)}, Euroliga {len(eur)}")
print(f"Parells: {len(emp)}  ->", emp["confianca"].value_counts().to_dict())
comuna = emp.apply(lambda r: bool(set(str(r["temporades_acb"]).split(",")) &
                                  set(str(r["temporades_eur"]).split(","))), axis=1)
print(f"  ... han jugat totes dues competicions la mateixa temporada: {comuna.sum()}")
print(f"  ... han canviat de lliga entre temporades (sense coincidir): {(~comuna).sum()}")

print(f"\n== Candidats descartats perquè el jugador ja tenia una parella millor ({len(descartats)}) ==")
print(descartats[["nom_acb", "nom_eur", "dif_edat", "dif_alcada", "nom_igual"]].to_string(index=False))
print(f"\n== Possibles amb inicial diferent, NO acceptats (revisar; si són bons, van a ALIES) ({len(possibles)}) ==")
if possibles:
    print(pd.DataFrame(possibles)[["acb_id", "eur_id", "nom_acb", "nom_eur", "dif_edat", "dif_alcada"]].to_string(index=False))

con = duckdb.connect("data/twintwin.duckdb")
try:
    vell = con.execute("SELECT acb_id, eur_id, nom_acb, nom_eur FROM parells").df()
    nous = set(zip(emp["acb_id"], emp["eur_id"]))
    falten = vell[[(a, e) not in nous for a, e in zip(vell["acb_id"], vell["eur_id"])]]
    print(f"\n== Parells de la 2025-26 (taula parells, 06_twins.R): {len(vell)}; "
          f"recuperats: {len(vell) - len(falten)} ==")
    if len(falten):
        print(falten.to_string(index=False))
except Exception as ex:
    print("No s'ha pogut comparar amb la taula parells:", ex)
con.register("tmp", emp)
con.execute("CREATE OR REPLACE TABLE emparellament AS SELECT * FROM tmp")
con.close()
print("\nTaula emparellament guardada")
