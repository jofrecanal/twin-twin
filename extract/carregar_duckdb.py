"""
Càrrega de NBA, ACB i Euroliga a DuckDB amb l'esquema comú (D13).
Taules:
  - jugadors, equips, estadistiques (totals de jugador, temporada regular)
  - totals_equip (totals de l'equip i dels seus rivals, per al PT2). Euroliga amb rivals;
    ACB sense rivals, perquè la web no els publica (columnes rival_* buides, D18)
L'NBA es manté a la base de dades però queda fora de la v1 (D16); només n'hi ha la 2025-26.
PIR / valoració oficial de cada lliga a la columna `valoracio` (total de temporada, D41).
PT4 (D35): carrega totes les temporades que tinguin fitxers a data/raw (2016-17 a 2026-27,
que és la temporada en curs: els seus totals són fins al dia de la descàrrega).
Ús: python extract/carregar_duckdb.py
"""
import json
from pathlib import Path

import duckdb
import pandas as pd

TEMPORADES = [f"{a}-{str(a + 1)[-2:]}" for a in range(2016, 2027)]
BD = Path("data/twintwin.duckdb")
RAW = Path("data/raw")

COMPTADORS = ["partits", "punts", "t2_anot", "t2_int", "t3_anot", "t3_int",
              "tl_anot", "tl_int", "reb_of", "reb_def", "assist", "robatoris",
              "perdues", "taps", "faltes"]

def stats_euroliga(df):
    """Columnes comunes a partir del format de l'API de l'Euroliga."""
    return pd.DataFrame({
        "partits": df["gamesPlayed"], "minuts": df["minutesPlayed"].round(1),
        "punts": df["pointsScored"],
        "t2_anot": df["twoPointersMade"], "t2_int": df["twoPointersAttempted"],
        "t3_anot": df["threePointersMade"], "t3_int": df["threePointersAttempted"],
        "tl_anot": df["freeThrowsMade"], "tl_int": df["freeThrowsAttempted"],
        "reb_of": df["offensiveRebounds"], "reb_def": df["defensiveRebounds"],
        "assist": df["assists"], "robatoris": df["steals"], "perdues": df["turnovers"],
        "taps": df["blocks"], "faltes": df["foulsCommited"],
        "faltes_reb": df.get("foulsDrawn"),  # D26
    })


def construeix(TEMPORADA):
    """Taules d'una temporada amb l'esquema comú."""
    f_nba = RAW / f"nba/nba_jugadors_{TEMPORADA}.csv"
    nba = pd.read_csv(f_nba) if f_nba.exists() else None
    acb = pd.read_csv(RAW / f"acb/acb_jugadors_{TEMPORADA}.csv")
    acb_eq = pd.read_csv(RAW / f"acb/acb_equips_{TEMPORADA}.csv")  # extract/acb_totals_equip.py


    def llegeix_json(nom, clau):
        dades = json.loads((RAW / f"euroleague/euroleague_{nom}_{TEMPORADA}.json").read_text(encoding="utf-8"))
        return pd.json_normalize(dades[clau])


    eur = llegeix_json("jugadors", "players")
    eur_eq = llegeix_json("equips", "teams")
    eur_riv = llegeix_json("rivals", "teams")


    # --- Estadístiques de jugador amb noms comuns ---
    est_nba = None if nba is None else pd.DataFrame({
        "jugador_id": "NBA_" + nba["PLAYER_ID"].astype(str),
        "equip_id": "NBA_" + nba["TEAM_ID"].astype(str),
        "lliga": "NBA", "temporada": TEMPORADA, "fase": "regular",
        "partits": nba["GP"], "minuts": nba["MIN"].round(1), "punts": nba["PTS"],
        "t2_anot": nba["FGM"] - nba["FG3M"], "t2_int": nba["FGA"] - nba["FG3A"],
        "t3_anot": nba["FG3M"], "t3_int": nba["FG3A"],
        "tl_anot": nba["FTM"], "tl_int": nba["FTA"],
        "reb_of": nba["OREB"], "reb_def": nba["DREB"], "assist": nba["AST"],
        "robatoris": nba["STL"], "perdues": nba["TOV"], "taps": nba["BLK"],
        "faltes": nba["PF"], "faltes_reb": nba.get("PFD"),
    })
    est_acb = pd.DataFrame({
        "jugador_id": "ACB_" + acb["JUGADOR_ID"].astype(str),
        "equip_id": "ACB_" + acb["EQUIP"],
        "lliga": "ACB", "temporada": TEMPORADA, "fase": "regular",
        "partits": acb["numGames"], "minuts": (acb["timePlayed"] / 60).round(1),
        "punts": acb["points"],
        "t2_anot": acb["twoPointersMade"], "t2_int": acb["twoPointersAttempted"],
        "t3_anot": acb["threePointersMade"], "t3_int": acb["threePointersAttempted"],
        "tl_anot": acb["freeThrowsMade"], "tl_int": acb["freeThrowsAttempted"],
        "reb_of": acb["offensiveRebounds"], "reb_def": acb["defensiveRebounds"],
        "assist": acb["assists"], "robatoris": acb["steals"], "perdues": acb["turnovers"],
        "taps": acb["blocks"], "faltes": acb["personalFouls"],
        "faltes_reb": acb["foulsReceived"],  # D26
        "valoracio": acb["rating"],  # D41
    })
    # Euroliga: els jugadors traspassats surten en una sola fila amb els equips units ("MUN;PAR")
    est_eur = pd.concat([
        pd.DataFrame({
            "jugador_id": "EUR_" + eur["player.code"].astype(str),
            "equip_id": "EUR_" + eur["player.team.code"],
            "lliga": "EUROLIGA", "temporada": TEMPORADA, "fase": "regular",
        }),
        stats_euroliga(eur),
        pd.DataFrame({"valoracio": eur["pir"]}),  # D41
    ], axis=1)

    est = pd.concat([x for x in (est_nba, est_acb, est_eur) if x is not None], ignore_index=True)
    est[COMPTADORS] = est[COMPTADORS].astype(int)
    est["faltes_reb"] = est["faltes_reb"].astype("Int64")  # D26
    est["valoracio"] = est["valoracio"].astype("Int64")  # D41 (buida a l'NBA)
    est["diversos_equips"] = est["equip_id"].str.contains(";")
    sense_partits = (est["partits"] == 0).sum()
    est = est[est["partits"] > 0]

    # --- Jugadors i equips ---
    jugadors = pd.concat([
        None if nba is None else
        pd.DataFrame({"jugador_id": "NBA_" + nba["PLAYER_ID"].astype(str), "lliga": "NBA",
                      "id_font": nba["PLAYER_ID"].astype(str), "nom": nba["PLAYER_NAME"]}),
        pd.DataFrame({"jugador_id": "ACB_" + acb["JUGADOR_ID"].astype(str), "lliga": "ACB",
                      "id_font": acb["JUGADOR_ID"].astype(str), "nom": acb["JUGADOR"]}),
        pd.DataFrame({"jugador_id": "EUR_" + eur["player.code"].astype(str), "lliga": "EUROLIGA",
                      "id_font": eur["player.code"].astype(str), "nom": eur["player.name"]}),
    ]).drop_duplicates("jugador_id")
    equips = pd.concat([
        None if nba is None else
        pd.DataFrame({"equip_id": "NBA_" + nba["TEAM_ID"].astype(str), "lliga": "NBA",
                      "nom": nba["TEAM_ABBREVIATION"]}),
        pd.DataFrame({"equip_id": "ACB_" + acb["EQUIP"], "lliga": "ACB", "nom": acb["EQUIP"]}),
        pd.DataFrame({"equip_id": "EUR_" + eur_eq["team.code"], "lliga": "EUROLIGA",
                      "nom": eur_eq["team.name"]}),
    ]).drop_duplicates("equip_id")

    # --- Totals d'equip i dels rivals (Euroliga) ---
    # Atenció: "minuts" aquí són minuts de partit de l'equip (~40 per partit), no minuts de jugador.
    propis = pd.concat([pd.DataFrame({"equip_id": "EUR_" + eur_eq["team.code"]}),
                        stats_euroliga(eur_eq)], axis=1)
    rivals = stats_euroliga(eur_riv).add_prefix("rival_")
    rivals.insert(0, "equip_id", "EUR_" + eur_riv["team.code"])
    totals_equip = propis.merge(rivals.drop(columns=["rival_partits", "rival_minuts"]), on="equip_id")
    totals_equip.insert(1, "lliga", "EUROLIGA")
    totals_equip.insert(2, "temporada", TEMPORADA)
    totals_equip.insert(3, "fase", "regular")

    # --- Totals d'equip de l'ACB (sense rivals) ---
    # timePlayed de l'equip = segons sumats dels 5 jugadors -> minuts de partit = segons / 60 / 5
    totals_acb = pd.DataFrame({
        "equip_id": "ACB_" + acb_eq["EQUIP"], "lliga": "ACB", "temporada": TEMPORADA, "fase": "regular",
        "partits": acb_eq["numGames"], "minuts": (acb_eq["timePlayed"] / 60 / 5).round(1),
        "punts": acb_eq["points"],
        "t2_anot": acb_eq["twoPointersMade"], "t2_int": acb_eq["twoPointersAttempted"],
        "t3_anot": acb_eq["threePointersMade"], "t3_int": acb_eq["threePointersAttempted"],
        "tl_anot": acb_eq["freeThrowsMade"], "tl_int": acb_eq["freeThrowsAttempted"],
        "reb_of": acb_eq["offensiveRebounds"], "reb_def": acb_eq["defensiveRebounds"],
        "assist": acb_eq["assists"], "robatoris": acb_eq["steals"], "perdues": acb_eq["turnovers"],
        "taps": acb_eq["blocks"], "faltes": acb_eq["personalFouls"],
    })
    totals_equip = pd.concat([totals_equip, totals_acb], ignore_index=True)
    num = totals_equip.columns[totals_equip.columns.get_loc("partits"):]
    totals_equip[[c for c in num if c != "minuts"]] = totals_equip[[c for c in num if c != "minuts"]].astype("Int64")

    return est, jugadors, equips, totals_equip, totals_acb, sense_partits


parts = [construeix(tp) for tp in TEMPORADES
         if (RAW / f"acb/acb_jugadors_{tp}.csv").exists()]
est = pd.concat([p[0] for p in parts], ignore_index=True)
jugadors = pd.concat([p[1] for p in parts]).drop_duplicates("jugador_id", keep="last")
equips = pd.concat([p[2] for p in parts]).drop_duplicates("equip_id", keep="last")
totals_equip = pd.concat([p[3] for p in parts], ignore_index=True)
totals_acb = pd.concat([p[4] for p in parts], ignore_index=True)
sense_partits = sum(p[5] for p in parts)
print(f"Temporades carregades: {est['temporada'].nunique()} ({est['temporada'].min()} a {est['temporada'].max()})")

# --- Controls de qualitat ---
print("=== Controls de qualitat ===")
print(f"Files amb 0 partits descartades: {sense_partits}")
calc = 2 * est["t2_anot"] + 3 * est["t3_anot"] + est["tl_anot"]
for lliga in ["NBA", "ACB", "EUROLIGA"]:
    mal = ((calc != est["punts"]) & (est["lliga"] == lliga)).sum()
    print(f"{lliga}: files on punts != 2*T2 + 3*T3 + TL -> {mal}")
dup = est.duplicated(["jugador_id", "equip_id", "temporada"]).sum()
print(f"Files duplicades (jugador, equip, temporada): {dup}")
print(f"Euroliga: jugadors amb diversos equips en una sola fila -> {est['diversos_equips'].sum()}")

print(f"ACB i Euroliga: files sense valoració -> {est.loc[est['lliga'] != 'NBA', 'valoracio'].isna().sum()}")

# Minuts dels jugadors = 5 x minuts de l'equip (només equips sense traspassos)
for tp in sorted(est["temporada"].unique()):
    e = est[est["temporada"] == tp]
    eur_ok = e[(e["lliga"] == "EUROLIGA") & ~e["diversos_equips"]]
    equips_traspas = set(";".join(e.loc[e["diversos_equips"], "equip_id"].str[4:]).split(";"))
    suma = eur_ok.groupby("equip_id")["minuts"].sum()
    te_eur = totals_equip[(totals_equip["lliga"] == "EUROLIGA") & (totals_equip["temporada"] == tp)]
    comp = te_eur.set_index("equip_id")["minuts"] * 5
    nets = [x for x in comp.index if x[4:] not in equips_traspas]
    desviacio = (suma[nets] - comp[nets]).abs().max()
    punts_rivals = te_eur["rival_punts"].sum() == te_eur["punts"].sum()
    acb_j = e[e["lliga"] == "ACB"].groupby("equip_id")[["punts", "minuts"]].sum()
    acb_t = totals_acb[totals_acb["temporada"] == tp].set_index("equip_id")
    dif_punts = (acb_j["punts"] - acb_t["punts"]).abs().max()
    dif_min = (acb_j["minuts"] - 5 * acb_t["minuts"]).abs().max()
    print(f"{tp} · Euroliga: desv. minuts {desviacio:.1f}, punts = rivals {punts_rivals} · "
          f"ACB: {len(acb_t)} equips, dif. màx. punts {dif_punts}, desv. minuts {dif_min:.1f}")


# --- Escriure a DuckDB ---
con = duckdb.connect(str(BD))
taules = {"jugadors": jugadors, "equips": equips, "estadistiques": est, "totals_equip": totals_equip}
for nom, df in taules.items():
    con.register("tmp", df)
    con.execute(f"CREATE OR REPLACE TABLE {nom} AS SELECT * FROM tmp")
    con.unregister("tmp")

print(f"\n=== Base de dades: {BD} ===")
con.sql("""
    SELECT lliga, COUNT(DISTINCT temporada) AS temporades, COUNT(*) AS files,
           COUNT(DISTINCT jugador_id) AS jugadors, SUM(punts) AS punts_totals
    FROM estadistiques GROUP BY lliga ORDER BY lliga
""").show()
con.sql("""
    SELECT temporada, lliga, COUNT(*) AS files, SUM(punts) AS punts
    FROM estadistiques WHERE lliga <> 'NBA' GROUP BY 1, 2 ORDER BY 1, 2
""").show()
con.close()
