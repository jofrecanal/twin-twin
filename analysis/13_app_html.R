# analysis/13_app_html.R
# PT6 · The app in one HTML file that opens with a double click, without R.
# It puts together app_data.rds (analysis/12_app_data.R), the look of the Shiny app
# (app/twintwin/www/style.css and jersey.js, jerseys in app.R) and app/html/page.js + search.css.
# Writes app/html/twin-twin.html. Not in Git: all the data of the app is inside the file.
# Rscript analysis/13_app_html.R public  writes app/html/twin-twin-public.html, the version to publish
# without the leagues' permission: the jersey window only has games and PIR, and the other
# stats per game are not in the file (FONTS.md, rule 2).
# Run it again whenever 12_app_data.R or the look changes.
library(jsonlite)
PUBLIC <- "public" %in% commandArgs(trailingOnly = TRUE)
OUT <- if (PUBLIC) "app/html/twin-twin-public.html" else "app/html/twin-twin.html"

read_text <- function(f) paste(readLines(f, encoding = "UTF-8", warn = FALSE), collapse = "\n")
d <- readRDS("app/twintwin/app_data.rds")
for (x in c("units", "twins", "people", "vars")) d[[x]] <- as.data.frame(d[[x]])

# Jersey shapes: the same ones as in app/twintwin/app.R
shapes <- new.env()
for (e in parse("app/twintwin/app.R", encoding = "UTF-8")) {
  if (is.call(e) && identical(e[[1]], as.name("<-")) &&
      deparse(e[[2]])[1] %in% c("OUTLINE", "TRIM", "INSIDE", "COLLAR", "TEE", "TEE_TRIM", "PATTERNS")) eval(e, shapes)
}
stopifnot(length(ls(shapes)) == 7)

# Latest season first, and the EuroLeague before the ACB, so a player opens like in Shiny
u  <- d$units[order(d$units$season, d$units$league, decreasing = TRUE), ]
p  <- d$people
tw <- d$twins[order(match(d$twins$unit, u$unit), d$twins$rank), ]
round0 <- function(x) floor(x + 0.5)      # the percentages shown, rounded only once
teams <- unique(u[c("team", "base", "second", "pattern", "number_color")])
key   <- function(x) do.call(paste, c(x[names(teams)], sep = "|"))
stopifnot(!anyDuplicated(u$unit), !anyDuplicated(p$person), all(table(tw$unit) == 7))

one   <- unbox
V     <- as.matrix(u[d$vars$variable]);        storage.mode(V) <- "integer"
S     <- round0(as.matrix(tw[unname(d$sims)])); storage.mode(S) <- "integer"
k_per <- match(u$person, p$person) - 1L
k_tea <- match(key(u), key(teams)) - 1L
k_twi <- match(tw$twin, u$unit) - 1L
B     <- as.matrix(u[d$box])
if (PUBLIC) B[, setdiff(colnames(B), c("g", "pir_g"))] <- NA
g     <- d$engine[match(u$unit, d$engine$unit), ]
Z     <- round(100 * as.matrix(as.data.frame(g)[paste0("z_", d$vars$variable)]), 3)   # z-scores x 100
stopifnot(!anyNA(k_per), !anyNA(k_tea), !anyNA(k_twi), !anyNA(V[u$ready, ]), !anyNA(S))

data <- list(
  so_far = one(d$so_far), updated = one(d$updated),
  first_season = one(min(u$season)), last_season = one(max(u$season)),
  shapes = list(outline = one(shapes$OUTLINE), trim = one(shapes$TRIM),
                inside = one(shapes$INSIDE), collar = one(shapes$COLLAR),
                tee = one(shapes$TEE), tee_trim = one(shapes$TEE_TRIM),
                patterns = lapply(as.list(shapes$PATTERNS), one)),
  dimensions = lapply(names(d$sims), function(n) {
    i <- which(d$vars$dimension == n)
    list(name = one(n), stats = lapply(i, function(k)
      list(one(d$vars$label[k]), one(k - 1L), one(d$vars$variable[k] == "valoracio_partit"))))
  }),
  teams  = lapply(seq_len(nrow(teams)), function(i) unname(unlist(teams[i, ]))),
  people = lapply(seq_len(nrow(p)), function(i) c(p$name[i], p$teams[i], p$alias[i])),
  units  = lapply(seq_len(nrow(u)), function(i) list(
    one(u$unit[i]), one(k_per[i]), one(u$first[i]), one(u$surname[i]),
    one(as.integer(u$league[i] == "ACB")), one(u$season[i]), one(k_tea[i]), one(u$number[i]),
    one(u$pir[i]), unname(V[i, ]),
    c(list(one(u$pos[i]), one(u$age[i]), one(u$height[i])), lapply(unname(B[i, ]), one)))),
  scale  = d$scale,
  engine = lapply(seq_len(nrow(u)), function(i) if (u$ready[i])
    c(list(one(g$group[i]), one(as.numeric(g$height[i]))), lapply(unname(Z[i, ]), one)) else one(NA)),
  twins  = lapply(split(seq_len(nrow(tw)), factor(tw$unit, levels = u$unit)), function(r)
    lapply(r, function(i) list(one(k_twi[i]), one(as.integer(round0(tw$similarity[i]))),
                               unname(S[i, ])))) |> unname())
json <- gsub("<", "\\u003c", toJSON(data, digits = 4, na = "null"), fixed = TRUE)

# The fonts go inside the file: same look without internet, and nothing is asked from Google
base64 <- function(f) base64_enc(readBin(f, "raw", file.size(f)))
LATIN <- "U+0000-00FF,U+0131,U+0152-0153,U+2000-206F,U+2212"
EXT   <- "U+0100-0130,U+0132-0151,U+0154-017F,U+0218-021B"
font <- function(family, file, css) sprintf(
  "@font-face{font-family:'%s';src:url(data:font/woff2;base64,%s) format('woff2');font-display:block;%s}",
  family, gsub("\\s", "", base64(file.path("app/html/fonts", file))), css)
fonts <- c(
  font("Archivo", "archivo-latin.woff2", paste0("font-weight:700 900;font-stretch:70% 100%;unicode-range:", LATIN)),
  font("Archivo", "archivo-latin-ext.woff2", paste0("font-weight:700 900;font-stretch:70% 100%;unicode-range:", EXT)),
  font("Inter", "inter-latin.woff2", paste0("font-weight:400 700;unicode-range:", LATIN)),
  font("Inter", "inter-latin-ext.woff2", paste0("font-weight:400 700;unicode-range:", EXT)),
  font("JetBrains Mono", "jetbrains-mono.woff2", "font-weight:700"))
logo <- gsub("\\s", "", base64("app/html/logo.svg"))
html <- c(
  '<!DOCTYPE html>', '<html lang="en">', '<head>', '<meta charset="utf-8">',
  '<title>Twin Twin</title>',
  '<meta name="viewport" content="width=device-width, initial-scale=1">',
  '<meta name="description" content="Find basketball players who play alike in the ACB and the EuroLeague, season by season.">',
  '<meta name="theme-color" content="#12C46B">',
  paste0('<link rel="icon" type="image/svg+xml" href="data:image/svg+xml;base64,', logo, '">'),
  "<style>", fonts, read_text("app/twintwin/www/style.css"), read_text("app/html/search.css"), read_text("app/html/card.css"), "</style>",
  '</head>', '<body>', '<noscript>Twin Twin needs JavaScript to work.</noscript>', '<main class="page">',
  '<div class="side">', '<div class="search"><label for="person">Find a player</label>',
  '<input id="person" type="text" role="combobox" placeholder="Type a name" autocomplete="off" autocorrect="off" spellcheck="false" aria-expanded="false" aria-controls="options" aria-autocomplete="list">',
  '<svg class="chevron" aria-hidden="true" viewBox="0 0 18 18"><path d="M4 7l5 5 5-5"></path></svg>',
  '<ul id="options" role="listbox" aria-label="Players" hidden></ul></div>',
  '<div class="welcome"><h1>Twin Twin</h1><p>Type a name and see his twins.</p></div>',
  '<div id="seasons"></div>', '<div id="hero"></div>', '</div>',
  '<div class="main"><div id="twins"></div></div>', '</main>',
  "<script>", paste0("const DATA = ", json, ";"),
  "const CARD = null;",   # the card maker, locked with a password (analysis/14_lock_card.py)
  read_text("app/html/page.js"),
  read_text("app/twintwin/www/jersey.js"), "</script>",
  '</body>', '</html>')
con <- file(OUT, open = "wb")   # always UTF-8, on any computer
writeLines(enc2utf8(html), con, useBytes = TRUE)
close(con)
cat(sprintf("Saved: %s (%.1f MB, %d player-seasons)\n", OUT, file.size(OUT) / 1e6, sum(u$ready)))
