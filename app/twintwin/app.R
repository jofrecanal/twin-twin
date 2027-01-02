# app/twintwin/app.R
# PT6 · Twin Twin, the public app (D40, D42).
# Search for a player, choose one of his seasons and see his 7 twins in the other league.
# Tap a twin to see why (6 dimensions) and tap a dimension to see its stats.
# Tap a jersey to see that player: facts and stats per game of the season (D45).
# - Data: app_data.rds (analysis/12_app_data.R; not in Git).
# - Look: www/style.css. Opening and closing: www/app.js and www/jersey.js (nothing goes back
#   to the server).
# - Direct link to a card: ?player=EUR_005928&season=2025-26
# Local use (RStudio Console): shiny::runApp("app/twintwin")

library(shiny)

d <- readRDS("app_data.rds")
# Plain data frames: tibbles behave differently when dplyr is loaded (as in RStudio)
for (x in c("units", "twins", "people", "vars")) d[[x]] <- as.data.frame(d[[x]])
units  <- d$units
twins  <- d$twins
people <- d$people
rownames(units) <- units$unit

# --- Jerseys: seen from the front, drawn on a 64 x 72 grid (D42, D45) ---
OUTLINE <- "M16 3L23 3C23.5 13 27 18 32 18C37 18 40.5 13 41 3L48 3Q47 21 58 27L58 69L6 69L6 27Q17 21 16 3Z"
TRIM <- "M16 3L16.1 6.5L15.9 9.7L15.5 12.7L14.9 15.5L14 18L12.9 20.3L11.5 22.3L9.9 24.1L8.1 25.7L6 27L6 30L6.8 29.9L7.6 29.5L10 28L12.2 26.1L14 24L15.4 21.9L16.8 19L17.8 16.2L18.5 13.1L18.9 9.9L19.1 6.4L19 3ZM41 3L40.8 5.1L40.3 8.7L39.4 11.8L38.2 14.2L37.5 15.2L35.9 16.8L35 17.3L34 17.7L32 18L30 17.7L29 17.3L27.3 16.1L26.5 15.2L25.2 13.1L24.1 10.3L23.4 7L23 3L20 3L20.4 7.4L21.3 11.3L22.6 14.6L23.4 16L24.3 17.3L26.2 19.1L27.5 19.9L29.1 20.6L30.7 20.9L33.3 20.9L34.9 20.6L36.5 19.9L37.6 19.2L38.6 18.4L39.9 17L40.8 15.7L41.6 14.3L42.8 11.1L43.6 7.4L44 3ZM58 27L55.9 25.7L54.1 24.1L52.5 22.3L51.1 20.3L50 18L49.1 15.5L48.5 12.7L48.1 9.7L47.9 6.5L48 3L45 3L44.9 6.4L45.1 9.9L45.6 13.4L46.2 16.2L47.2 19L48.4 21.6L50.2 24.3L52.1 26.4L54.3 28.2L56.9 29.8L58 30Z"
INSIDE <- "M23 3Q32 7 41 3C40.5 13 37 18 32 18C27 18 23.5 13 23 3Z"   # the back, seen through the neck
COLLAR <- "M23 3Q32 7 41 3L40.9 6Q32 10 23.1 6Z"
TEE <- "M19 3L23 3C23.5 13 27 18 32 18C37 18 40.5 13 41 3L45 3Q52 5 55.5 10.5L63 25.5L53 30.5L51 27L51 69L13 69L13 27L11 30.5L1 25.5L8.5 10.5Q12 5 19 3Z"   # with short sleeves (Granada)
TEE_TRIM <- "M41 3L40.8 5.1L40.3 8.7L39.4 11.8L38.2 14.2L37.5 15.2L35.9 16.8L35 17.3L34 17.7L32 18L30 17.7L29 17.3L27.3 16.1L26.5 15.2L25.2 13.1L24.1 10.3L23.4 7L23 3L20 3L20.4 7.4L21.3 11.3L22.6 14.6L23.4 16L24.3 17.3L26.2 19.1L27.5 19.9L29.1 20.6L30.7 20.9L33.3 20.9L34.9 20.6L36.5 19.9L37.6 19.2L38.6 18.4L39.9 17L40.8 15.7L41.6 14.3L42.8 11.1L43.6 7.4L44 3ZM63 25.5L53 30.5L51.4 27.4L61.4 22.4ZM1 25.5L11 30.5L12.6 27.4L2.6 22.4Z"
PATTERNS <- c(
  plain = "",
  stripes = "M28.1 16.8L26.5 15.2L25.8 14.2L24.6 11.8L23.7 8.7L23.4 7L23 3L22.2 3L22.2 69L28.8 69L28.8 17.2ZM41 3L40.6 7L40.3 8.7L39.4 11.8L38.8 13.1L37.5 15.2L36.7 16.1L35.2 17.2L35.2 69L41.8 69L41.8 3ZM54.1 24.1L52.5 22.3L51.1 20.3L50 18L49.1 15.5L48.5 12.7L48.2 11L48.2 69L54.8 69L54.8 24.7ZM15.8 69L15.8 11L15.5 12.7L14.9 15.5L14 18L12.9 20.3L11.5 22.3L9.9 24.1L9.2 24.7L9.2 69Z",
  halves = "M58 69L58 27L55.9 25.7L54.1 24.1L52.5 22.3L51.1 20.3L50 18L49.1 15.5L48.5 12.7L48.1 9.7L47.9 6.5L48 3L41 3L40.8 5.1L40.3 8.7L39.4 11.8L38.2 14.2L37.5 15.2L35.9 16.8L35 17.3L34 17.7L32 18L32 69Z",
  sides = "M55.9 25.7L54 24L50.5 24L50.5 69L58 69L58 27ZM13.5 69L13.5 24L10 24L8.1 25.7L6 27L6 69Z",
  top = "M6 27Q17 21 16 3L23 3C23.5 13 27 18 32 18C37 18 40.5 13 41 3L48 3Q47 21 58 27L58 31.5L6 31.5Z",
  tee = "M13 27L18.5 27L18.5 69L13 69ZM51 27L45.5 27L45.5 69L51 69Z",
  v = "M58 28.6L32 50L6 28.6L6 42.8L32 66L58 42.8Z"
)

jersey <- function(u, width) {
  label <- if (nzchar(u$number)) paste0("Number ", u$number, ", ", u$team) else u$team
  tee <- u$pattern == "tee"
  outline <- if (tee) TEE else OUTLINE
  tags$svg(
    class = "jersey", role = "img", `aria-label` = label,
    width = width, height = round(width * 72 / 64), viewBox = "0 0 64 72",
    tags$path(d = INSIDE, fill = u$base),
    tags$path(d = INSIDE, fill = "#0B0E0C", `fill-opacity` = "0.38"),
    tags$path(d = COLLAR, fill = if (u$pattern == "top") u$base else u$second),
    tags$path(d = COLLAR, fill = "#0B0E0C", `fill-opacity` = "0.22"),
    tags$path(d = outline, fill = u$base),
    if (nzchar(PATTERNS[[u$pattern]])) tags$path(d = PATTERNS[[u$pattern]], fill = u$second),
    tags$path(d = if (tee) TEE_TRIM else TRIM, fill = if (u$pattern == "top") u$base else u$second),
    tags$path(d = "M23 3Q32 7 41 3", fill = "none", stroke = "#0B0E0C", `stroke-opacity` = "0.4",
              `stroke-width` = "1.6"),
    tags$path(d = outline, fill = "none", stroke = "#0B0E0C", `stroke-opacity` = "0.4",
              `stroke-width` = "1.8", `stroke-linejoin` = "round"),
    tags$text(x = "32", y = "56", `text-anchor` = "middle", fill = u$number_color,
              stroke = u$base, u$number)
  )
}

# The jersey as a button: www/jersey.js opens it with the facts and stats of that season
jersey_button <- function(u, width) {
  player <- list(first = u$first, surname = u$surname, season = u$season, team = u$team,
                 league = u$league, number = u$number, base = u$base, second = u$second,
                 pattern = u$pattern, ink = u$number_color, pos = u$pos, age = u$age,
                 height = u$height, s = unname(unlist(u[d$box])))
  tags$button(type = "button", class = "jersey-button", `aria-haspopup` = "dialog",
              `aria-label` = paste0("See ", u$name, ", ", u$season),
              `data-player` = jsonlite::toJSON(player, auto_unbox = TRUE, na = "null", digits = 1),
              jersey(u, width))
}

unit <- function(id) as.list(units[id, ])
pct  <- function(x) paste0(floor(x + 0.5), "%")
chevron <- function() tags$svg(
  class = "chevron", `aria-hidden` = "true", viewBox = "0 0 18 18", tags$path(d = "M4 7l5 5 5-5"))

# A button that opens the block under it (www/app.js)
# `before`: something next to that button, such as the jersey, that opens on its own
fold <- function(head, body, class, before = NULL) {
  button <- tags$button(type = "button", class = "tap fold-button", `aria-expanded` = "false", head)
  div(class = paste("fold", class),
      if (is.null(before)) button else div(class = "fold-row", before, button),
      div(class = "fold-body", div(class = "fold-inner", body)))
}

# --- One stat: the player (green dot) against his twin (red ring) ---
stat_row <- function(v, me, tw) {
  var <- v$variable
  a <- me[[var]]; b <- tw[[var]]
  real <- var == "valoracio_partit"   # PIR: the real figure; the others go from 0 to 100
  show <- function(u, x) if (real) sprintf("%.1f", u$pir) else x
  div(class = "stat",
      div(class = "stat-text", span(v$label),
          span(class = "stat-values", span(class = "green", show(me, a)), " / ",
               span(class = "red", show(tw, b)))),
      div(class = "track", `aria-hidden` = "true",
          span(class = "dot", style = paste0("left:", a, "%")),
          span(class = "ring", style = paste0("left:", b, "%"))))
}

dimension_row <- function(dim, sim, me, tw) {
  vars <- d$vars[d$vars$dimension == dim, ]
  fold(class = "dimension",
    head = tagList(span(class = "dimension-name", dim), span(class = "dimension-pct", pct(sim)),
                   chevron()),
    body = tagList(
      div(class = "legend",
          span(span(class = "key-dot"), paste(me$surname, me$season)),
          span(span(class = "key-ring"), paste(tw$surname, tw$season))),
      lapply(seq_len(nrow(vars)), function(i) stat_row(vars[i, ], me, tw))))
}

twin_row <- function(t, me, is_top, tied) {
  tw <- unit(t$twin)
  fold(class = if (is_top) "twin top" else "twin",
    before = jersey_button(tw, if (is_top) 52 else 42),
    head = tagList(
      span(class = "twin-text",
           if (is_top) span(class = "tag", if (tied) "Tied for closest twin" else "Closest twin"),
           span(class = "twin-name", tw$name),
           span(class = "twin-team", paste0(tw$season, ", ", tw$team))),
      span(class = "twin-pct", pct(t$similarity))),
    body = lapply(names(d$sims), function(dim) dimension_row(dim, t[[d$sims[[dim]]]], me, tw)))
}

# --- The two halves of the card: the player, and his 7 twins ---
hero <- function(id) {
  me <- unit(id)
  div(class = "hero",
      h1(span(class = "first", me$first),
         # Accented capitals (PÉREZ) need more room above
         span(class = if (grepl("[^ -~]", me$surname, perl = TRUE)) "surname accented" else "surname",
              me$surname)),
      div(class = "hero-team", jersey_button(me, 96),
          div(span(class = "season", me$season),
              span(class = "league", me$league, br(), me$team),
              if (me$season == d$so_far) span(class = "games", sprintf("So far: %d %s", as.integer(me$g), if (me$g == 1) "game" else "games")))))
}

source_note <- function() tagList(
  sprintf("Data: acb.com and Euroleague, regular seasons %s to %s.", min(units$season),
          max(units$season)), br(),
  sprintf("%s is still being played. Updated %s.", d$so_far, d$updated))

twin_list <- function(id) {
  me <- unit(id)
  # Season in progress: he can be found before he has played enough (D46)
  if (!me$ready) return(tagList(
    h2("No twins yet", span(class = "hint",
      "He has to play more first. His twins appear when he reaches 5 games and 15% of his team\u2019s minutes this season.")),
    div(class = "foot", source_note())))
  tw <- twins[twins$unit == id, ]
  shown <- floor(tw$similarity + 0.5)
  top <- shown == max(shown)          # a tie is the same percentage on screen
  other <- if (me$league == "ACB") "EuroLeague" else "ACB"
  tagList(
    h2(paste0("Who played like that in the ", other, "?"), span(class = "hint", "Tap a jersey to see the player, or his name to see why they are twins.")),
    lapply(seq_len(nrow(tw)), function(i) twin_row(as.list(tw[i, ]), me, top[i], sum(top) > 1)),
    div(class = "foot",
        "100% is identical, 50% is a typical pair of players.", br(),
        source_note())
  )
}

# --- Page ---
fonts <- paste0("https://fonts.googleapis.com/css2?family=Archivo:wdth,wght@62..125,400..900",
                "&family=Inter:wght@400;600;700&family=JetBrains+Mono:wght@700&display=swap")
version <- function(f) paste0(f, "?v=", as.integer(file.mtime(file.path("www", f))))

ui <- function(request) {
  fluidPage(
    title = "Twin Twin", lang = "en",
    tags$head(
      tags$meta(name = "viewport", content = "width=device-width, initial-scale=1"),
      tags$meta(name = "description",
                content = "Find a basketball player's twin in the other league: ACB and EuroLeague."),
      tags$link(rel = "stylesheet", href = fonts),
      tags$link(rel = "stylesheet", href = version("style.css")),
      tags$script(src = version("app.js")),
      tags$script(src = version("jersey.js"))),
    tags$main(class = "page",
      # One column on phones; on wide screens, the player on the left and his twins on the right
      div(class = "side",
          selectizeInput("person", "Find a player", choices = NULL, width = "100%"),
          # Only until a player is chosen (style.css)
          div(class = "welcome", h1("Twin Twin"), p("Type a name and see his twins.")),
          uiOutput("seasons"),
          uiOutput("hero")),
      div(class = "main", uiOutput("twins")))
  )
}

server <- function(input, output, session) {
  current <- reactiveVal(NULL)

  # Opening: the card in the link, if it exists; without one, only the search
  observe({
    q <- parseQueryString(isolate(session$clientData$url_search))
    id <- paste(q$player, q$season, sep = "|")
    if (length(id) != 1 || !id %in% units$unit) id <- NULL
    current(id)
    # Two people can share a name, so the list also shows their last teams
    updateSelectizeInput(session, "person", server = TRUE, selected = if (is.null(id)) "" else units[id, "person"],
      choices = data.frame(value = people$person, label = people$name, teams = people$teams,
                           alias = people$alias),
      options = list(
        searchField = c("label", "alias"), maxOptions = nrow(people),
        placeholder = "Type a name",
        # Tapping the box empties it, ready to type; leaving it empty brings the name back
        onFocus = I("function() { var v = this.getValue();
          if (v) { this.lastPick = this.options[v]; this.clear(true); this.refreshOptions(true); } }"),
        onBlur = I("function() { if (!this.getValue() && this.lastPick) {
          this.addOption(this.lastPick); this.setValue(this.lastPick.value, true); } }"),
        render = I("{option: function(x, esc) { return '<div class=\"option\"><span>' + esc(x.label) +
                    '</span><span class=\"option-teams\">' + esc(x.teams) + '</span></div>'; }}")))
  }) |> bindEvent(session$clientData$url_search, once = TRUE)

  # A new player opens at his latest season with twins, if he has any (the EuroLeague first if he played both)
  observeEvent(input$person, {
    req(input$person %in% people$person)
    if (!is.null(current()) && identical(units[current(), "person"], input$person)) return()
    mine <- units[units$person == input$person, ]
    current(mine$unit[order(mine$ready, mine$season, mine$league, decreasing = TRUE)][1])
  })

  observeEvent(input$unit, {
    req(input$unit %in% units$unit)
    current(input$unit)
  })

  observeEvent(current(), {
    key <- strsplit(current(), "|", fixed = TRUE)[[1]]
    updateQueryString(paste0("?player=", key[1], "&season=", key[2]), mode = "replace")
  })

  # Two steps: the league, then one of his seasons there. Seasons under 15% of the minutes
  # have no twins (D22)
  output$seasons <- renderUI({
    req(current())
    now  <- units[current(), ]
    mine <- units[units$person == now$person, ]
    mine <- mine[order(mine$season, decreasing = TRUE), ]
    leagues <- intersect(c("EuroLeague", "ACB"), mine$league)
    here <- mine[mine$league == now$league, ]
    # A league button opens the same season there or, if he has none, the latest one
    target <- function(l) {
      m <- mine[mine$league == l, ]
      if (now$season %in% m$season) m$unit[m$season == now$season] else m$unit[1]
    }
    choice <- function(class, id, label, on) tags$button(
      type = "button", class = paste("tap choice", class), `data-unit` = id,
      `aria-pressed` = if (on) "true" else "false", label)
    div(class = "seasons",
      p(class = "seasons-title",
        if (nrow(mine) > 1) paste0("Choose when to see ", now$name, "\u2019s twins:")
        else if (now$ready) paste0("You can see ", now$name, "\u2019s twins for this season:")
        else paste0(now$name, ", this season:")),
      div(class = "step", role = "group", `aria-label` = "League",
          span(class = "step-name", "League"),
          div(class = "leagues", lapply(leagues, function(l)
            choice("league-tab", target(l), l, l == now$league)))),
      div(class = "step", role = "group", `aria-label` = "Season",
          span(class = "step-name", "Season"),
          div(class = "seasons-list", lapply(seq_len(nrow(here)), function(i)
            choice("season-tab", here$unit[i], here$season[i], here$unit[i] == current())))),
      p(class = "seasons-note", "Past seasons when he played very little are not included."))
  })

  output$hero <- renderUI({
    req(current())
    hero(current())
  })

  output$twins <- renderUI({
    req(current())
    twin_list(current())
  })
}

shinyApp(ui, server)
