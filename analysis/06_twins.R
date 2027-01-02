# analysis/06_twins.R
# PT5 · Twin engine v4, all seasons (D3, D24, D26, D28, D36-D39, D41)
# - The unit is the player-season (D37): Hezonja 2023-24 and Hezonja 2024-25 are two units.
# - Twins come from the other league and from any season. A player is never his own twin,
#   in any season, and each twin appears once per list, at his closest season.
# - The season in progress is one more season, in both directions: a past player can get a
#   current player as a twin. Only the % scale is fixed with the finished seasons, so the
#   same pair does not change its % because of other players' new games (D46).
# - Weighted Euclidean distance on the z-scores: every dimension weighs the same (D24).
# - Total distance = 80% style + 20% level (D3). v4 = v3 + PIR per game in the level (D41).
# - Position and height filter (D26, D28): no guard <-> big pairs; height within 7 cm
#   (widened 5 cm at a time if a unit has too few candidates); forward <-> big within 4 cm.
# - Same player across leagues: `emparellament` table (D36, extract/emparellar_jugadors.py).
# - Similarity by dimension (D40): same scale, with the median distance of each dimension.
# - Output: `twins_temporades` table in DuckDB. The old `twins` table (2025-26 only) is
#   kept, because 07, 10 and 11 still read it; `parells` is kept for traductor/.
# The comparison with Mahalanobis and PCA (D24) is in the Git history of this file.

library(DBI)
library(dplyr)
library(tidyr)
library(purrr)

W_ESTIL        <- 0.8   # D3
EN_CURS        <- "2026-27"   # season in progress (D46)
N_TOP          <- 3     # top 3, used in the checks
N_DESAR        <- 7     # twins stored for each unit, as on the app card (D39)
MARGE_ALCADA   <- 7     # cm (D26)
MARGE_ALER_INT <- 4     # cm, forward <-> big (D28)

con <- dbConnect(duckdb::duckdb(), "data/twintwin.duckdb")

dims <- dbGetQuery(con, "SELECT * FROM dimensions")
jug  <- dbGetQuery(con, "SELECT * FROM variables_z WHERE supera_llindar")
pl   <- dbGetQuery(con, "SELECT jugador_id, posicio, grup, alcada_cm FROM plantilles")
emp  <- dbGetQuery(con, "SELECT acb_id, eur_id FROM emparellament")

# 1. Weights: each variable counts 1 / (variables in its dimension) --------------
pesos <- dims |>
  group_by(tipus, dimensio) |>
  mutate(pes = 1 / n()) |>
  ungroup() |>
  mutate(col = paste0("z_", variable))
pesos_estil  <- pesos |> filter(tipus == "estil")
pesos_nivell <- pesos |> filter(tipus == "nivell")

# 2. Units: player-seasons above the threshold (D22) -----------------------------
# persona_id is the same for a player in both leagues (D36)
stopifnot(!anyDuplicated(pl$jugador_id), !anyDuplicated(emp$eur_id), !anyDuplicated(emp$acb_id))
jug <- jug |>
  left_join(pl, by = "jugador_id") |>
  left_join(emp |> rename(jugador_id = eur_id, persona_id = acb_id), by = "jugador_id") |>
  mutate(persona_id = coalesce(persona_id, jugador_id),
         unitat_id  = paste(jugador_id, temporada, sep = "|"))
stopifnot(!anyDuplicated(jug$unitat_id), !anyNA(jug[pesos$col]),
          all(na.omit(unique(jug$grup)) %in% c("exterior", "aler", "interior")))
cat("\n== Player-seasons above the threshold ==\n")
print(jug |> count(temporada, lliga) |> pivot_wider(names_from = lliga, values_from = n))

acb <- jug |> filter(lliga == "ACB")
eur <- jug |> filter(lliga == "EUROLIGA")

# 3. Distances (rows = ACB units, columns = EuroLeague units) --------------------
dist_ponderada <- function(p) {
  A  <- sweep(as.matrix(acb[p$col]), 2, sqrt(p$pes), `*`)
  B  <- sweep(as.matrix(eur[p$col]), 2, sqrt(p$pes), `*`)
  d2 <- outer(rowSums(A^2), rowSums(B^2), "+") - 2 * A %*% t(B)
  D  <- sqrt(pmax(d2, 0) / sum(p$pes))
  dimnames(D) <- list(acb$unitat_id, eur$unitat_id)
  D
}
d_estil  <- dist_ponderada(pesos_estil)
d_nivell <- dist_ponderada(pesos_nivell)
d_total  <- W_ESTIL * d_estil + (1 - W_ESTIL) * d_nivell

# 4. Position and height filter (D26, D28) ---------------------------------------
parella_grups <- function(x, y) outer(acb$grup, eur$grup, function(g1, g2)
  !is.na(g1) & !is.na(g2) & ((g1 == x & g2 == y) | (g1 == y & g2 == x)))
ext_int  <- parella_grups("exterior", "interior")
aler_int <- parella_grups("aler", "interior")
H <- abs(outer(acb$alcada_cm, eur$alcada_cm, "-"))
filtre <- function(marge) !ext_int & (is.na(H) | H <= marge) &
  (!aler_int | (!is.na(H) & H <= MARGE_ALER_INT))

mateixa_persona   <- outer(acb$persona_id, eur$persona_id, "==")   # never twins (D37)
mateixa_temporada <- outer(acb$temporada, eur$temporada, "==")

# Different people (not seasons) available to each row of P; `persones` = person of each column
n_persones <- function(P, persones) colSums(rowsum(t(P) + 0, persones) > 0)
curts_ae <- function(P) n_persones(P & !mateixa_persona, eur$persona_id) < N_DESAR
curts_ea <- function(P) n_persones(t(P & !mateixa_persona), acb$persona_id) < N_DESAR

# Each direction widens the margin only for its own units
base      <- filtre(MARGE_ALCADA)
permes_ae <- base
permes_ea <- base
curts_f0  <- sum(curts_ae(base))
curts_c0  <- sum(curts_ea(base))
for (marge in seq(MARGE_ALCADA + 5, 60, by = 5)) {
  curts_f <- curts_ae(permes_ae)
  curts_c <- curts_ea(permes_ea)
  if (!any(curts_f) && !any(curts_c)) break
  nou <- filtre(marge)
  permes_ae[curts_f, ] <- nou[curts_f, ]
  permes_ea[, curts_c] <- nou[, curts_c]
}
cat(sprintf("\n== Filter ==\nAllowed pairs: %.0f%%. Units with a wider margin: %d ACB, %d EuroLeague\n",
            100 * mean(base), curts_f0, curts_c0))

# 5. Similarity percentage (D38) -------------------------------------------------
# 100% = identical; 50% = the median pair among those that pass the filter; minimum 0%
# measured with the finished seasons only, so that the scale does not move every week (D46)
escala    <- base & !mateixa_persona & outer(acb$temporada != EN_CURS, eur$temporada != EN_CURS, "&")
D_TIPICA  <- median(d_total[escala])
similitud <- function(d) pmax(0, 100 - 50 * d / D_TIPICA)

# The same scale for each dimension, for the "why" of the app card (D40). Display only:
# the order of the twins depends on d_total alone.
COLS_SIM <- c(sim_tir = "Dieta de tir", sim_creacio = "Creació", sim_rebot = "Rebot",
              sim_defensa = "Activitat defensiva", sim_pes_atac = "Pes a l'atac",
              sim_nivell = "Nivell")
stopifnot(setequal(COLS_SIM, dims$dimensio))
sim_dims <- map(COLS_SIM, function(nom_dim) {
  D <- dist_ponderada(pesos |> filter(dimensio == nom_dim))
  pmax(100 - 50 * D / median(D[escala]), 0)   # matrix first: keeps its shape
})
# The app uses the same scale to look for twins in one league or one season (D47)
escala_app <- tibble(dimensio = c("total", unname(COLS_SIM)),
                     mediana = c(D_TIPICA, map_dbl(COLS_SIM, \(n)
                       median(dist_ponderada(pesos |> filter(dimensio == n))[escala]))))
dbWriteTable(con, "twins_escala", escala_app, overwrite = TRUE)
cat(sprintf("\n== Similarity ==\nMedian distance of an allowed pair (= 50%%): %.3f\n", D_TIPICA))

# 6. Validation: does a player find himself in the other league? ------------------
# a) same season only: comparable with D24-D28
# b) all seasons: is any of his own seasons in the other league first / in the top 3?
rang_propi <- function(D, P, propi, valid) {
  r <- map_int(seq_len(nrow(D)), function(i) {
    ok <- P[i, ] & valid[i, ]
    if (!any(propi[i, ] & valid[i, ])) return(NA_integer_)   # he never played there
    if (!any(propi[i, ] & ok)) return(9999L)                 # the filter leaves him out
    1L + sum(D[i, ok] < min(D[i, ok & propi[i, ]]))
  })
  r <- r[!is.na(r)]
  tibble(n = length(r), top1 = mean(r == 1), top3 = mean(r <= N_TOP), mediana = median(r))
}
totes <- matrix(TRUE, nrow(acb), nrow(eur))
validacio <- bind_rows(
  `same season | ACB -> EL`  = rang_propi(d_total, permes_ae, mateixa_persona, mateixa_temporada),
  `same season | EL -> ACB`  = rang_propi(t(d_total), t(permes_ea), t(mateixa_persona), t(mateixa_temporada)),
  `all seasons | ACB -> EL`  = rang_propi(d_total, permes_ae, mateixa_persona, totes),
  `all seasons | EL -> ACB`  = rang_propi(t(d_total), t(permes_ea), t(mateixa_persona), t(totes)),
  .id = "prova")
cat("\n== Validation: do players find themselves? ==\n")
print(validacio |> mutate(across(c(top1, top3), ~ round(.x, 2))))

# 7. Twins table -----------------------------------------------------------------
# `persones` = person of each column of D; only his closest season is kept (D37)
taula_twins <- function(D, De, Dn, P, persones, sims) {
  map_dfr(seq_len(nrow(D)), function(i) {
    ok  <- which(P[i, ])
    ok  <- ok[order(D[i, ok])]
    top <- head(ok[!duplicated(persones[ok])], N_DESAR)
    tibble(unitat_id = rownames(D)[i], rang = seq_along(top), twin_unitat_id = colnames(D)[top],
           d_total = unname(D[i, top]), d_estil = unname(De[i, top]),
           d_nivell = unname(Dn[i, top]),
           !!!map(sims, \(S) unname(S[i, top])))
  })
}
info <- jug |> select(unitat_id, jugador_id, persona_id, nom, lliga, temporada, equips,
                      posicio, alcada_cm)
twins <- bind_rows(
  taula_twins(d_total, d_estil, d_nivell, permes_ae & !mateixa_persona, eur$persona_id,
              sim_dims),
  taula_twins(t(d_total), t(d_estil), t(d_nivell), t(permes_ea & !mateixa_persona), acb$persona_id,
              map(sim_dims, t))) |>
  left_join(info, by = "unitat_id") |>
  left_join(info |> rename_with(~ paste0("twin_", .x)), by = "twin_unitat_id") |>
  rename(twin_id = twin_jugador_id) |>
  mutate(similitud = similitud(d_total),
         metode = "v4_totes_temporades") |>
  (\(t) {   # never himself, and never the same twin twice in a list
    stopifnot(!any(t$persona_id == t$twin_persona_id),
              !anyDuplicated(t[c("unitat_id", "twin_persona_id")]))
    t
  })() |>
  select(jugador_id, nom, lliga, temporada, equips, posicio, alcada_cm, rang,
         twin_id, twin_nom, twin_lliga, twin_temporada, twin_equips, twin_posicio,
         twin_alcada_cm, similitud, d_total, d_estil, d_nivell, metode, all_of(names(COLS_SIM)))

stopifnot(!anyNA(twins$twin_nom), all(is.finite(twins$d_total)))
dbWriteTable(con, "twins_temporades", twins, overwrite = TRUE)

cat(sprintf("\n== twins_temporades: %d rows, %d player-seasons ==\n",
            nrow(twins), nrow(distinct(twins, jugador_id, temporada))))
cat("Similarity of the first twin:\n"); print(summary(twins$similitud[twins$rang == 1]))

# 8. Examples --------------------------------------------------------------------
cat("\n== Examples ==\n")
for (nom_ex in c("HEZONJA, MARIO", "VEZENKOV, SASHA", "Facu Campazzo", "Marcelinho Huertas")) {
  twins |> filter(nom == nom_ex, temporada %in% c("2025-26", "2026-27"), rang <= N_TOP) |>
    transmute(nom, temporada, rang, twin_nom, twin_temporada, similitud = round(similitud)) |>
    arrange(temporada, rang) |> as.data.frame() |> print()
}

dbDisconnect(con, shutdown = TRUE)
