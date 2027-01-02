"""
Weekly update of Twin Twin (D46): downloads the season in progress again, computes the twins
and builds the app. The finished seasons are not downloaded.
Usage, from the project folder, with the conda environment `twintwin` and without any
connection to the database open in RStudio:
    python update.py                 download (about 60 requests, 3 to 4 minutes) and build
    python update.py --no-download   only compute and build, with the data already on disk
    python update.py --accept        go on even if a check of the download fails
If anything fails, everything goes back to how it was: data, database and app.
The complete output of every step is in data/processed/update_log.txt.
"""
import json
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

import duckdb
import pandas as pd

YEAR = 2026
SEASON = f"{YEAR}-{str(YEAR + 1)[-2:]}"
TEAMS = {"ACB": 18, "EuroLeague": 20}
RAW, DB, LOG = Path("data/raw"), Path("data/twintwin.duckdb"), Path("data/processed/update_log.txt")
HTML = Path("app/html/twin-twin.html")
TOUCHED = [   # everything that the update writes: saved before, and put back if something fails
    DB, HTML, Path("app/twintwin/app_data.rds"), RAW / f"plantilles_{SEASON}.csv",
    RAW / f"acb/acb_jugadors_{SEASON}.csv", RAW / f"acb/acb_equips_{SEASON}.csv",
    RAW / f"acb/equips_{SEASON}", RAW / f"acb/plantilles_{SEASON}",
    RAW / f"euroleague/plantilles_{SEASON}", RAW / f"euroleague/euroleague_jugadors_{SEASON}.csv",
    *(RAW / f"euroleague/euroleague_{x}_{SEASON}.json" for x in ("jugadors", "equips", "rivals"))]
DOWNLOAD = [("ACB stats", ["extract/acb_temporada.py", str(YEAR)]),
            ("ACB team totals", ["extract/acb_totals_equip.py", str(YEAR)]),
            ("EuroLeague stats", ["extract/euroleague_temporada.py", str(YEAR)])]
ROSTERS = ("Rosters of both leagues", ["extract/plantilles_temporada.py", str(YEAR)])
BUILD = [("Database", ["extract/carregar_duckdb.py"]),
         ("Same player in both leagues", ["extract/emparellar_jugadors.py"]),
         ("Shirt numbers", ["extract/shirt_numbers.py"]),
         ("Possessions", ["analysis/03_possessions.R"]), ("Dimensions", ["analysis/04_dimensions.R"]),
         ("Twins", ["analysis/06_twins.R"]), ("App data", ["analysis/12_app_data.R"]),
         ("App in one file", ["analysis/13_app_html.R"]), ("Lock of the cards", ["analysis/14_lock_card.py"])]


class Stop(Exception):
    pass


def run(name, script):
    print(f"  {name}...", flush=True)
    r = subprocess.run([sys.executable if script[0].endswith(".py") else "Rscript", *script],
                       stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding="utf-8",
                       errors="replace")
    with LOG.open("a", encoding="utf-8") as f:
        f.write(f"\n\n##### {' '.join(script)}\n{r.stdout}")
    if r.returncode != 0:
        raise Stop(f"{script[0]} failed. Its last lines:\n\n" + "\n".join(r.stdout.splitlines()[-15:]))


def copy(a, b):
    if a.is_dir():
        shutil.copytree(a, b)
    elif a.exists():
        b.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(a, b)


def put_back(saved):
    for p in TOUCHED:
        if p.is_dir():
            shutil.rmtree(p)
        elif p.exists():
            p.unlink()
        copy(saved / p, p)


def games():
    """Games of every player with every team, and of every team."""
    acb = pd.read_csv(RAW / f"acb/acb_jugadors_{SEASON}.csv")
    eur = pd.json_normalize(json.loads(
        (RAW / f"euroleague/euroleague_jugadors_{SEASON}.json").read_text(encoding="utf-8"))["players"])
    acb_t = pd.read_csv(RAW / f"acb/acb_equips_{SEASON}.csv")
    eur_t = pd.json_normalize(json.loads(
        (RAW / f"euroleague/euroleague_equips_{SEASON}.json").read_text(encoding="utf-8"))["teams"])
    players = pd.concat([
        pd.DataFrame({"league": "ACB", "id": acb["JUGADOR_ID"].astype(str) + "|" + acb["EQUIP"],
                      "name": acb["JUGADOR"] + ", " + acb["EQUIP"], "games": acb["numGames"],
                      "ok": acb["points"] == 2 * acb["twoPointersMade"] + 3 * acb["threePointersMade"]
                      + acb["freeThrowsMade"]}),
        pd.DataFrame({"league": "EuroLeague", "id": eur["player.code"].astype(str), "name": eur["player.name"],
                      "games": eur["gamesPlayed"],
                      "ok": eur["pointsScored"] == 2 * eur["twoPointersMade"] + 3 * eur["threePointersMade"]
                      + eur["freeThrowsMade"]})]).set_index(["league", "id"])
    teams = pd.concat([
        pd.DataFrame({"league": "ACB", "id": acb_t["EQUIP"], "games": acb_t["numGames"]}),
        pd.DataFrame({"league": "EuroLeague", "id": eur_t["team.code"], "games": eur_t["gamesPlayed"]})
    ]).set_index(["league", "id"])
    return players, teams


def check(before, after):
    problems = []
    (old_p, old_t), (new_p, new_t) = before, after
    for league, n in TEAMS.items():
        found = (new_t.index.get_level_values("league") == league).sum()
        if found != n:
            problems.append(f"{league}: {found} teams instead of {n}")
    for what, old, new in (("team", old_t, new_t), ("player", old_p, new_p)):
        now = new["games"].reindex(old.index).fillna(0)
        for i in old.index[now < old["games"]]:
            label = old.loc[i, "name"] if what == "player" else i[1]
            problems.append(f"{what} with fewer games than before: {label} ({i[0]}), "
                            f"{int(old.loc[i, 'games'])} -> {int(now[i])}")
    for i in new_p.index[~new_p["ok"]]:
        problems.append(f"points that do not add up: {new_p.loc[i, 'name']}")
    return problems


def closest():
    """Closest twin of every player of the season in progress, read from the app."""
    if not HTML.exists():
        return {}
    d = json.loads(re.search(r"const DATA = (.*?);\n", HTML.read_text(encoding="utf-8"), re.S).group(1))
    name = lambda u: d["people"][u[1]][0]
    return {u[0]: (name(u), ("EuroLeague", "ACB")[u[4]], name(d["units"][t[0][0]]), d["units"][t[0][0]][5], t[0][1])
            for u, t in zip(d["units"], d["twins"]) if u[5] == SEASON and t}


def main():
    unknown = set(sys.argv[1:]) - {"--no-download", "--accept"}
    if unknown:
        sys.exit(f"Unknown option: {' '.join(unknown)}")
    if not DB.exists():
        sys.exit("Run it from the project folder: cd ~/cief/twin-twin")
    try:
        duckdb.connect(str(DB)).close()
    except duckdb.Error:
        sys.exit("The database is open in another program. Close the connection in RStudio and try again.")
    LOG.write_text("", encoding="utf-8")
    old_twins = closest()
    with tempfile.TemporaryDirectory() as tmp:
        saved = Path(tmp)
        for p in TOUCHED:
            copy(p, saved / p)
        try:
            if "--no-download" not in sys.argv:
                before = games()
                print(f"Downloading {SEASON}")
                for step in DOWNLOAD:
                    run(*step)
                after = games()
                problems = check(before, after)
                if problems:
                    print("\nThe download looks wrong:\n  - " + "\n  - ".join(problems[:20]))
                    if "--accept" not in sys.argv:
                        raise Stop("If it is really right, run it again with --accept")
                new = int(after[1]["games"].sum() - before[1]["games"].sum()) // 2
                run(*ROSTERS)
                print(f"  Download checked: {new} new games")
            print("Building")
            for step in BUILD:
                run(*step)
            twins = closest()
            if not twins:
                raise Stop(f"The app has no players of {SEASON}")
        except BaseException as e:   # also Ctrl+C
            put_back(saved)
            print(f"\nSTOPPED. Nothing has changed: data, database and app are as before.\n"
                  f"{'Interrupted' if isinstance(e, KeyboardInterrupt) else e}")
            sys.exit(1)
    changed = {k: v for k, v in twins.items() if k in old_twins and v[2] != old_twins[k][2]}
    print(f"\nDONE. {len(twins)} player-seasons of {SEASON} in the app ({len(twins.keys() - old_twins.keys())} "
          f"new, {len(old_twins.keys() - twins.keys())} out). {len(changed)} have a new closest twin.")
    for v in sorted(changed.values(), key=lambda v: -v[4])[:5]:
        print(f"  {v[0]} ({v[1]}): {v[2]} {v[3]}, {v[4]}%")
    print(f"App: {HTML}")


if __name__ == "__main__":
    main()
