# analysis/12_app_data.R
# PT6 · Data for the public app (D40, D42): only what the cards show.
# - Player-seasons above the threshold: name, season, team, jersey, PIR per game and the
#   other 17 variables as percentiles (0 = lowest and 100 = highest of his league and season).
# - Facts and stats per game of that season, for the jersey window (D45).
# - Players of the season in progress under the minimums (D46): they can be found, without twins.
# - Their 7 twins, with the similarity in total and by dimension (06_twins.R).
# Writes app/twintwin/app_data.rds (not in Git, like the validation app's file).
# Run it again whenever 06_twins.R or data/team_jerseys.csv changes.
library(DBI)
library(dplyr)
library(tidyr)
library(stringr)

con <- dbConnect(duckdb::duckdb(), "data/twintwin.duckdb", read_only = TRUE)
z     <- dbGetQuery(con, "SELECT * FROM variables_z WHERE supera_llindar")
twins <- dbGetQuery(con, "SELECT * FROM twins_temporades")
nums  <- dbGetQuery(con, "SELECT * FROM shirt_numbers")
emp   <- dbGetQuery(con, "SELECT acb_id, eur_id FROM emparellament")
games <- dbGetQuery(con, "SELECT * FROM estadistiques WHERE lliga <> 'NBA'")
scale <- dbGetQuery(con, "SELECT dimensio, mediana FROM twins_escala")
heights <- dbGetQuery(con, "SELECT jugador_id, grup, alcada_cm FROM plantilles")
people_names <- dbGetQuery(con, "SELECT jugador_id, nom FROM jugadors")
dbDisconnect(con, shutdown = TRUE)
jerseys <- readr::read_csv("data/team_jerseys.csv", show_col_types = FALSE)

SO_FAR <- "2026-27"   # season in progress (D46)
# Players of the season in progress who have not played enough yet
waiting <- games |>
  filter(temporada == SO_FAR, partits > 0) |>
  distinct(jugador_id, lliga, temporada) |>
  anti_join(z, by = c("jugador_id", "temporada")) |>
  mutate(nom = people_names$nom[match(jugador_id, people_names$jugador_id)])

# Order and English names of the 18 variables on the card (D40)
VARS <- tribble(
  ~variable,          ~dimension,       ~label,
  "t3_rati",          "Shot selection", "Shoots threes often",
  "t3_pct_eb",        "Shot selection", "Three-point accuracy",
  "tl_rati",          "Shot selection", "Gets to the free-throw line",
  "faltes_reb_100",   "Shot selection", "Fouls drawn",
  "ast_pct",          "Playmaking",     "Assists",
  "ast_perd",         "Playmaking",     "Assists per turnover",
  "tov_pct",          "Playmaking",     "Turnovers",
  "orb_pct",          "Rebounding",     "Offensive rebounds",
  "reb_def_100",      "Rebounding",     "Defensive rebounds",
  "robatoris_100",    "Defence",        "Steals",
  "taps_100",         "Defence",        "Blocks",
  "faltes_100",       "Defence",        "Fouls committed",
  "usg",              "Role in attack", "Team plays he finishes",
  "valoracio_partit", "Impact",         "PIR per game",
  "ts_eb",            "Impact",         "Scoring efficiency",
  "punts_100",        "Impact",         "Points",
  "tl_pct_eb",        "Impact",         "Free-throw accuracy",
  "pct_minuts",       "Impact",         "Minutes played")
SIMS <- c("Shot selection" = "sim_tir", "Playmaking" = "sim_creacio",
          "Rebounding" = "sim_rebot", "Defence" = "sim_defensa",
          "Role in attack" = "sim_pes_atac", "Impact" = "sim_nivell")

# 1. Team and shirt number of each player-season ---------------------------------
# Several teams in one season: the one with more games. The EuroLeague joins both teams in
# one row ("EUR_MIL;PAN"), so there it is the club where he was registered for longer.
team <- games |>
  mutate(joined = str_detect(equip_id, ";")) |>
  separate_longer_delim(equip_id, ";") |>
  mutate(equip_id = if_else(str_detect(equip_id, "^(ACB|EUR)_"), equip_id,
                            paste0("EUR_", equip_id))) |>
  left_join(nums |> select(jugador_id, temporada, equip_id, shirt_number, days),
            by = c("jugador_id", "temporada", "equip_id")) |>
  mutate(key1 = if_else(joined, as.numeric(coalesce(days, 0)), partits),
         key2 = if_else(joined, 0, minuts)) |>
  arrange(jugador_id, temporada, desc(key1), desc(key2)) |>
  distinct(jugador_id, temporada, .keep_all = TRUE) |>
  select(jugador_id, temporada, equip_id, shirt_number)

# 2. Names -----------------------------------------------------------------------
# The ACB writes names as people know them (with accents); the EuroLeague as "SURNAME, FIRST".
# A player seen in both leagues gets his ACB name everywhere.
fix_mc <- function(x) str_replace_all(x, "\\bMc([a-z])", \(m) paste0("Mc", toupper(str_sub(m, 3, 3))))
nice <- function(x) {
  x |> str_squish() |> str_to_title() |>
    str_replace_all("^[B-DF-HJ-NP-TV-XZ][b-df-hj-np-tv-xz]$", toupper) |>   # TJ, PJ, KC
    str_replace_all("\\b(Ii|Iii|Iv)\\b", toupper) |>
    str_replace_all("\\bJr\\b\\.?", "Jr") |>
    str_replace_all("\\b([A-Z])'([a-z])", \(m) toupper(m))
}
names_all <- nums |>
  arrange(desc(temporada)) |>
  distinct(jugador_id, .keep_all = TRUE) |>
  mutate(is_eur = str_starts(jugador_id, "EUR_"),
         first = fix_mc(if_else(is_eur, nice(first_name), first_name)),
         surname = fix_mc(if_else(is_eur, nice(surname), surname))) |>
  select(jugador_id, first, surname) |>
  # One kind of apostrophe, and "Jr" always without a full stop
  mutate(across(c(first, surname), \(x) str_replace_all(x, "[´`\u2019]", "'") |> str_remove("(?<=\\bJr)[.]"))) |>
  # Names as people know them, where the ACB writes an initial, a typo or the passport name
  rows_update(tribble(
    ~jugador_id,    ~first,       ~surname,
    "ACB_20211611", "Sasha",      "Vezenkov",
    "ACB_30000056", "Nemanja",    "Dangubic",
    "ACB_20212191", "Giannoulis", "Larentzakis",
    "ACB_20212218", "Michael",    "Eric",
    "ACB_20212403", "Marcos",     "Knight",
    "ACB_20212398", "DeAndre",    "Kane",
    "ACB_30001863", "Yanni",      "Wetzell",
    "ACB_30001234", "Nigel",      "Hayes-Davis",
    "ACB_30000047", "Egidijus",   "Mockevicius",
    "ACB_20213025", "Pierre-Antoine", "Gillet",
    "ACB_20211703", "OD",         "Anosike",
    "ACB_20209842", "EJ",         "Rowland",
    "EUR_011264",   "OJ",         "Mayo",
    "ACB_30000956", "JJ",         "Barea",
    "ACB_20200515", "Juan Carlos", "Navarro",
    "ACB_20201707", "José Ángel", "Antelo",
    "ACB_20212192", "Kyle",       "Fogg",
    "ACB_20212212", "Ali Badara", "Traore",
    "ACB_20212217", "Scott",      "Suggs",
    "ACB_20212219", "Joe",        "Trapani",
    "ACB_20212287", "Terry",      "Smith",
    "ACB_20211948", "Jordan",     "Swing",
    "ACB_20212440", "Jarvis",     "Varnado",
    "ACB_30003818", "Dae Dae",    "Grant",
    "ACB_30003978", "Jon Axel",   "Gudmundsson",
    "ACB_20210493", "Jacobo",     "Díaz",
    "ACB_30005324", "Adrià",      "Rodríguez",
    "ACB_30004007", "KeAndre",    "Cook",
    "ACB_20210122", "Felipe",     "dos Anjos",
    "ACB_30001950", "Oscar",      "da Silva",
    "ACB_30000132", "Rubén",      "López de la Torre",
    "ACB_30002687", "Thijs",      "De Ridder",
    "ACB_30002691", "Keye",       "van der Vuurst",
    "EUR_014127",   "Oshae",      "Brissett",
    "EUR_008987",   "Zach",       "LeDay",
    "EUR_014124",   "Talen",      "Horton-Tucker",
    "EUR_015181",   "Reggie",     "Perry",
    "EUR_014785",   "DaQuan",     "Jeffries",
    "EUR_002829",   "DeMarcus",   "Nelson",
    "EUR_015162",   "TyTy",       "Washington Jr",
    "EUR_007990",   "John",       "DiBartolomeo",
    "EUR_004941",   "Semyon",     "Antonov",
    "EUR_012712",   "Juancho",    "Hernangómez",
    "EUR_012044",   "Yago",       "dos Santos",
    "EUR_014738",   "Bobi",       "Klintman",
    "EUR_011965",   "Naz",        "Mitrou-Long"), by = "jugador_id")

# 2b. Facts and stats per game for the jersey window (D45) ------------------------
# Stats of the whole season; a player with two ACB teams has one row for each, so they are added
ratio <- function(a, b) round(if_else(b > 0, 100 * a / b, NA_real_), 1)
box <- games |>
  summarise(across(c(partits, minuts, punts, t2_anot, t2_int, t3_anot, t3_int, tl_anot, tl_int,
                     reb_of, reb_def, assist, robatoris, perdues, taps, faltes, faltes_reb,
                     valoracio), \(x) sum(as.numeric(x))), .by = c(jugador_id, temporada)) |>
  transmute(jugador_id, temporada, g = partits, min = minuts / g, pts = punts / g,
            reb = (reb_of + reb_def) / g, ast = assist / g, pir_g = valoracio / g,
            p2m = t2_anot / g, p2a = t2_int / g, p2p = ratio(t2_anot, t2_int),
            p3m = t3_anot / g, p3a = t3_int / g, p3p = ratio(t3_anot, t3_int),
            ftm = tl_anot / g, fta = tl_int / g, ftp = ratio(tl_anot, tl_int),
            orb = reb_of / g, drb = reb_def / g, tov = perdues / g, stl = robatoris / g,
            blk = taps / g, pf = faltes / g, fd = faltes_reb / g) |>
  mutate(across(-c(jugador_id, temporada, g), \(x) round(x, 1)))
BOX <- setdiff(names(box), c("jugador_id", "temporada"))   # same order as in www/jersey.js

# Position, age and height from the rosters: those of that season or, if missing, the latest ones.
# A player seen in both leagues takes the position from the ACB (5 positions instead of 3) and the
# date of birth from the EuroLeague.
rosters <- list.files("data/raw", "^plantilles_20.*[.]csv$", full.names = TRUE) |>
  lapply(readr::read_csv, col_types = readr::cols(.default = "c")) |> bind_rows()
# An age from the first download (December 2026) goes before one from a later download (D46)
rosters <- rosters |>
  mutate(edat = if_else(!is.na(descarregat) & any(is.na(descarregat) & !is.na(edat)), NA, edat),
         .by = jugador_id)
fact <- function(id, season, col) {
  r <- rosters |> select(id = jugador_id, r_season = temporada, value = all_of(col)) |>
    filter(!is.na(value))
  tibble(row = seq_along(id), id, season) |>
    left_join(r, by = "id", relationship = "many-to-many") |>
    arrange(row, desc(r_season == season), desc(r_season)) |>
    distinct(row, .keep_all = TRUE) |> arrange(row) |> pull(value)
}
POSITIONS <- c(Base = "Point guard", Escolta = "Shooting guard", Alero = "Small forward",
               `Ala-pívot` = "Power forward", `Pívot` = "Center")
facts <- bind_rows(z, waiting) |>
  transmute(jugador_id, temporada, acb = str_starts(jugador_id, "ACB_"),
            id_acb = if_else(acb, jugador_id, emp$acb_id[match(jugador_id, emp$eur_id)]),
            id_eur = if_else(acb, emp$eur_id[match(jugador_id, emp$acb_id)], jugador_id),
            year = as.integer(str_sub(temporada, 1, 4)),
            pos = coalesce(unname(POSITIONS[fact(id_acb, temporada, "posicio")]),
                           fact(id_eur, temporada, "posicio")),
            born = as.Date(fact(id_eur, temporada, "data_naixement")),
            # Age on 15 December of the season: the ACB only gives the age on the day of the
            # download (15 December 2026), so the latest roster is used for all his seasons
            age = coalesce(year - as.integer(format(born, "%Y")) - (format(born, "%m%d") > "1215"),
                           as.integer(as.numeric(fact(id_acb, "latest", "edat"))) - (2026L - year)),
            height = as.integer(as.numeric(coalesce(fact(jugador_id, temporada, "alcada_cm"),
                                                    fact(id_acb, temporada, "alcada_cm"),
                                                    fact(id_eur, temporada, "alcada_cm"))))) |>
  select(jugador_id, temporada, pos, age, height)

# 3. Player-seasons --------------------------------------------------------------
pct <- function(x) round(100 * rank(x) / length(x))
units <- z |>
  mutate(pir = round(valoracio_partit, 1), ready = TRUE) |>
  group_by(lliga, temporada) |>
  mutate(across(all_of(VARS$variable), pct)) |>
  ungroup() |>
  # After the percentiles, so that they do not count in them
  bind_rows(waiting |> mutate(ready = FALSE)) |>
  left_join(emp |> rename(jugador_id = eur_id, person = acb_id), by = "jugador_id") |>
  mutate(person = coalesce(person, jugador_id)) |>
  left_join(names_all, by = c("person" = "jugador_id")) |>
  left_join(team, by = c("jugador_id", "temporada")) |>
  left_join(jerseys, by = "equip_id") |>
  left_join(facts, by = c("jugador_id", "temporada")) |>
  left_join(box, by = c("jugador_id", "temporada")) |>
  mutate(pir = coalesce(pir, pir_g)) |>
  transmute(unit = paste(jugador_id, temporada, sep = "|"), person, first, surname,
            name = str_squish(paste(first, surname)), source_name = nom,
            league = if_else(lliga == "ACB", "ACB", "EuroLeague"), season = temporada,
            team, base, second, pattern, number_color,
            number = coalesce(shirt_number, ""), pir, across(all_of(VARS$variable)),
            pos, age, height, across(all_of(BOX)), ready)

# What the app needs to look for twins in one league or one season, with the same engine as
# 06_twins.R: position group, height, the 18 z-scores and the median distances (D47)
engine <- z |>
  left_join(heights, by = "jugador_id") |>
  transmute(unit = paste(jugador_id, temporada, sep = "|"),
            group = match(grup, c("exterior", "aler", "interior")) - 1L, height = alcada_cm,
            across(all_of(paste0("z_", VARS$variable))))
SCALE <- scale$mediana[match(c("total", "Dieta de tir", "Creació", "Rebot", "Activitat defensiva",
                               "Pes a l'atac", "Nivell"), scale$dimensio)]
stopifnot(!anyNA(SCALE), !anyDuplicated(engine$unit), !anyNA(select(engine, starts_with("z_"))))

tw <- twins |>
  transmute(unit = paste(jugador_id, temporada, sep = "|"), rank = rang,
            twin = paste(twin_id, twin_temporada, sep = "|"), similarity = similitud,
            across(all_of(unname(SIMS)))) |>
  arrange(unit, rank)

# 4. Search list: one entry per person, with every spelling of his name ----------
people <- units |>
  arrange(desc(season)) |>
  summarise(name = first(name), teams = paste(head(unique(team), 3), collapse = ", "),
            alias = paste(unique(source_name), collapse = " "), .by = person) |>
  # Without accents too, so that "garcia" finds "García"
  mutate(alias = paste(alias, stringi::stri_trans_general(name, "Latin-ASCII"))) |>
  # Alphabetical, with Álex next to Alex and not after Zoran
  arrange(str_to_lower(stringi::stri_trans_general(name, "Latin-ASCII")), person)

# 5. Checks ----------------------------------------------------------------------
stopifnot(!anyDuplicated(units$unit), !anyNA(units$name), all(units$name != ""),
          !anyNA(units$team), !anyNA(units$base), !anyNA(units$pir),
          length(BOX) == 22, !anyNA(units[c("g", "pts", "pir_g")]), all(units$pir == units$pir_g),
          all(tw$unit %in% units$unit), all(tw$twin %in% units$unit), !anyNA(tw),
          all(count(tw, unit)$n == 7), setequal(unique(tw$unit), units$unit[units$ready]),
          !anyNA(units[units$ready, VARS$variable]), all(units$season[!units$ready] == SO_FAR))
cat(sprintf("%d player-seasons, %d people, %d twins. Without twins yet: %d player-seasons\n",
            sum(units$ready), nrow(people), nrow(tw), sum(!units$ready)))
cat("Without a shirt number:\n")
print(units |> filter(number == "") |> select(name, season, team))
cat(sprintf("Without position: %d, age: %d, height: %d. Ages from %d to %d\n", sum(is.na(units$pos)),
            sum(is.na(units$age)), sum(is.na(units$height)), min(units$age, na.rm = TRUE),
            max(units$age, na.rm = TRUE)))
cat("Different people with the same name:\n")
print(people |> filter(name %in% name[duplicated(name)]))

# Season in progress and the day of its download, for the notes of the app (D46)
updated <- readr::read_csv(sprintf("data/raw/acb/acb_jugadors_%s.csv", SO_FAR),
                           show_col_types = FALSE)$EXTRACTED_AT |> as.Date() |> max()
updated <- paste(as.integer(format(updated, "%d")), month.name[as.integer(format(updated, "%m"))],
                 format(updated, "%Y"))   # in English on any computer
stopifnot(SO_FAR %in% units$season, units$g[units$season == SO_FAR & units$ready] >= 5)
cat(sprintf("Season in progress: %s, updated %s\n", SO_FAR, updated))

saveRDS(list(units = units, twins = tw, people = people, vars = VARS, sims = SIMS,
             box = BOX, engine = engine, scale = SCALE, so_far = SO_FAR, updated = updated),
        "app/twintwin/app_data.rds")
cat("Saved: app/twintwin/app_data.rds\n")
