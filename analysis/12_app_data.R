# analysis/12_app_data.R
# PT6 · Data for the public app (D40, D42): only what the cards show.
# - Player-seasons above the threshold: name, season, team, jersey, PIR per game and the
#   other 17 variables as percentiles (0 = lowest and 100 = highest of his league and season).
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
games <- dbGetQuery(con, "SELECT jugador_id, temporada, equip_id, partits, minuts
                          FROM estadistiques WHERE lliga <> 'NBA'")
dbDisconnect(con, shutdown = TRUE)
jerseys <- readr::read_csv("data/team_jerseys.csv", show_col_types = FALSE)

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
    "ACB_20211703", "O.D.",       "Anosike",
    "ACB_20209842", "E.J.",       "Rowland"), by = "jugador_id")

# 3. Player-seasons --------------------------------------------------------------
pct <- function(x) round(100 * rank(x) / length(x))
units <- z |>
  mutate(pir = round(valoracio_partit, 1)) |>
  group_by(lliga, temporada) |>
  mutate(across(all_of(VARS$variable), pct)) |>
  ungroup() |>
  left_join(emp |> rename(jugador_id = eur_id, person = acb_id), by = "jugador_id") |>
  mutate(person = coalesce(person, jugador_id)) |>
  left_join(names_all, by = c("person" = "jugador_id")) |>
  left_join(team, by = c("jugador_id", "temporada")) |>
  left_join(jerseys, by = "equip_id") |>
  transmute(unit = paste(jugador_id, temporada, sep = "|"), person, first, surname,
            name = str_squish(paste(first, surname)), source_name = nom,
            league = if_else(lliga == "ACB", "ACB", "EuroLeague"), season = temporada,
            team, base, second, pattern, number_color,
            number = coalesce(shirt_number, ""), pir, across(all_of(VARS$variable)))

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
  arrange(name)

# 5. Checks ----------------------------------------------------------------------
stopifnot(!anyDuplicated(units$unit), !anyNA(units$name), all(units$name != ""),
          !anyNA(units$team), !anyNA(units$base), !anyNA(units$pir),
          all(tw$unit %in% units$unit), all(tw$twin %in% units$unit), !anyNA(tw),
          all(count(tw, unit)$n == 7), setequal(unique(tw$unit), units$unit))
cat(sprintf("%d player-seasons, %d people, %d twins\n", nrow(units), nrow(people), nrow(tw)))
cat("Without a shirt number:\n")
print(units |> filter(number == "") |> select(name, season, team))
cat("Different people with the same name:\n")
print(people |> filter(name %in% name[duplicated(name)]))

saveRDS(list(units = units, twins = tw, people = people, vars = VARS, sims = SIMS),
        "app/twintwin/app_data.rds")
cat("Saved: app/twintwin/app_data.rds\n")
