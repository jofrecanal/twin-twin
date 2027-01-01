# app/twintwin/app.R
# PT6 · Twin Twin, the public app (D40, D42).
# Search for a player, choose one of his seasons and see his 7 twins in the other league.
# Tap a twin to see why (6 dimensions) and tap a dimension to see its stats.
# - Data: app_data.rds (analysis/12_app_data.R; not in Git).
# - Look: www/style.css. Opening and closing: www/app.js (nothing goes back to the server).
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
START <- "EUR_005928|2025-26"   # Campazzo, the card shown when the app opens

# --- Jerseys: seen from behind, drawn on a 64 x 72 grid (D42) ---
OUTLINE <- "M16 3L25 3Q32 8 39 3L48 3Q47 21 58 27L58 69L6 69L6 27Q17 21 16 3Z"
TRIM <- "M16 3L16.1 6.5L15.9 9.7L15.5 12.7L14.9 15.5L14 18L12.9 20.3L11.5 22.3L9.9 24.1L8.1 25.7L6 27L6 30.4L6.9 30.3L7.8 29.9L10.3 28.3L12.5 26.4L14.3 24.2L15.7 22.2L17.2 19.1L18.2 16.2L18.9 13.2L19.3 9.9L19.5 6.4L19.4 3ZM39 3L37.6 3.9L36.2 4.6L34.8 5.1L33.4 5.4L32 5.5L30.6 5.4L29.2 5.1L27.8 4.6L26.4 3.9L25 3L21.6 3.1L21.9 4.4L22.4 5.2L23.2 5.9L24.9 6.9L26.7 7.8L28.5 8.4L30.4 8.8L32.2 8.9L34.1 8.7L35.5 8.4L37.3 7.8L39.1 6.9L41.4 5.4L42 4.7L42.3 3.7L42.4 3ZM58 27L55.9 25.7L54.1 24.1L52.5 22.3L51.1 20.3L50 18L49.1 15.5L48.5 12.7L48.1 9.7L47.9 6.5L48 3L44.6 3L44.5 6.4L44.7 9.9L45.2 13.5L45.8 16.2L46.8 19.1L48.1 21.8L49.9 24.6L51.9 26.7L54.1 28.6L56.8 30.2L58 30.4Z"
PATTERNS <- c(
  plain = "",
  stripes = "M28.8 4.9L26.4 3.9L25 3L22.2 3L22.2 69L28.8 69ZM39 3L37.6 3.9L35.2 4.9L35.2 69L41.8 69L41.8 3ZM54.1 24.1L52.5 22.3L51.1 20.3L50 18L49.1 15.5L48.5 12.7L48.2 11L48.2 69L54.8 69L54.8 24.7ZM15.8 69L15.8 11L15.5 12.7L14.9 15.5L14 18L12.9 20.3L11.5 22.3L9.9 24.1L9.2 24.7L9.2 69Z",
  halves = "M58 69L58 27L55.9 25.7L54.1 24.1L52.5 22.3L51.1 20.3L50 18L49.1 15.5L48.5 12.7L48.1 9.7L47.9 6.5L48 3L39 3L37.6 3.9L36.2 4.6L34.8 5.1L33.4 5.4L32 5.5L32 69Z",
  sides = "M55.9 25.7L54 24L50.5 24L50.5 69L58 69L58 27ZM13.5 69L13.5 24L10 24L8.1 25.7L6 27L6 69Z",
  v = "M58 28.6L32 50L6 28.6L6 42.8L32 66L58 42.8Z"
)

jersey <- function(u, width) {
  label <- if (nzchar(u$number)) paste0("Number ", u$number, ", ", u$team) else u$team
  tags$svg(
    class = "jersey", role = "img", `aria-label` = label,
    width = width, height = round(width * 72 / 64), viewBox = "0 0 64 72",
    tags$path(d = OUTLINE, fill = u$base),
    if (nzchar(PATTERNS[[u$pattern]])) tags$path(d = PATTERNS[[u$pattern]], fill = u$second),
    tags$path(d = TRIM, fill = u$second),
    tags$path(d = OUTLINE, fill = "none", stroke = "#0B0E0C", `stroke-opacity` = "0.4",
              `stroke-width` = "1.8", `stroke-linejoin` = "round"),
    tags$text(x = "32", y = "57", `text-anchor` = "middle", fill = u$number_color,
              stroke = u$base, u$number)
  )
}

unit <- function(id) as.list(units[id, ])
pct  <- function(x) paste0(floor(x + 0.5), "%")
chevron <- function() tags$svg(
  class = "chevron", `aria-hidden` = "true", viewBox = "0 0 18 18", tags$path(d = "M4 7l5 5 5-5"))

# A button that opens the block under it (www/app.js)
fold <- function(head, body, class) {
  div(class = paste("fold", class),
      tags$button(type = "button", class = "tap fold-button", `aria-expanded` = "false", head),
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
    head = tagList(
      jersey(tw, if (is_top) 52 else 42),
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
      div(class = "hero-team", jersey(me, 96),
          div(span(class = "season", me$season),
              span(class = "league", me$league, br(), me$team))))
}

twin_list <- function(id) {
  me <- unit(id)
  tw <- twins[twins$unit == id, ]
  shown <- floor(tw$similarity + 0.5)
  top <- shown == max(shown)          # a tie is the same percentage on screen
  other <- if (me$league == "ACB") "EuroLeague" else "ACB"
  tagList(
    h2(paste0("Who played like that in the ", other, "?"), span(class = "hint", "Tap a twin to see why.")),
    lapply(seq_len(nrow(tw)), function(i) twin_row(as.list(tw[i, ]), me, top[i], sum(top) > 1)),
    div(class = "foot",
        "100% is identical, 50% is a typical pair of players.", br(),
        "Data: acb.com and Euroleague, regular seasons 2016-17 to 2025-26.")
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
      tags$script(src = version("app.js"))),
    tags$main(class = "page",
      # One column on phones; on wide screens, the player on the left and his twins on the right
      div(class = "side",
          selectizeInput("person", "Find a player", choices = NULL, width = "100%"),
          uiOutput("seasons"),
          uiOutput("hero")),
      div(class = "main", uiOutput("twins")))
  )
}

server <- function(input, output, session) {
  current <- reactiveVal(NULL)

  # Opening card: the one in the link, if it exists
  observe({
    q <- parseQueryString(isolate(session$clientData$url_search))
    id <- paste(q$player, q$season, sep = "|")
    if (length(id) != 1 || !id %in% units$unit) id <- START
    current(id)
    # Two people can share a name, so the list also shows their last teams
    updateSelectizeInput(session, "person", server = TRUE, selected = units[id, "person"],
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

  # A new player opens at his latest season (the EuroLeague first if he played both)
  observeEvent(input$person, {
    req(input$person %in% people$person)
    if (identical(units[current(), "person"], input$person)) return()
    mine <- units[units$person == input$person, ]
    current(mine$unit[order(mine$season, mine$league, decreasing = TRUE)][1])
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
        paste0(if (nrow(mine) == 1) "You can see " else "Choose when to see ",
               now$name, "\u2019s twins", if (nrow(mine) == 1) " for this season:" else ":")),
      div(class = "step", role = "group", `aria-label` = "League",
          span(class = "step-name", "League"),
          div(class = "leagues", lapply(leagues, function(l)
            choice("league-tab", target(l), l, l == now$league)))),
      div(class = "step", role = "group", `aria-label` = "Season",
          span(class = "step-name", "Season"),
          div(class = "seasons-list", lapply(seq_len(nrow(here)), function(i)
            choice("season-tab", here$unit[i], here$season[i], here$unit[i] == current())))),
      p(class = "seasons-note", "Seasons when he played very little are not included."))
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
