# Washington Post law enforcement jurisdiction explorer
#
# Browse the jurisdiction boundaries in this repository on an interactive map: pick a state
# (and optionally a county), color by agency type, search by name or ORI, click a shape for its
# details, and download the table you are looking at.
#
# It reads only this repository's files (data/jurisdictions_generalized.parquet, data/jurisdictions_lookup.csv,
# data/ori_geoid_crosswalk.csv) plus explorer/county_names.csv. No API keys. Map tiles come from
# OpenStreetMap and Esri and are fetched by your browser.
#
# Run from the top folder of the repository:
#   install.packages(c("shiny", "leaflet", "sf", "DT", "arrow", "geoarrow", "dplyr"))   # once
#   shiny::runApp("explorer")
#
# Shapes are simplified (about 20 m) for drawing only; analysis should use the files in data/.

library(shiny)
library(leaflet)
library(sf)
library(DT)
library(geoarrow)

sf_use_s2(FALSE)

# ---- find the repository's data folder ----------------------------------------------------
DATA_DIR <- Sys.getenv("JURIS_DATA_DIR", "")
if (!nzchar(DATA_DIR)) {
  cand <- c(file.path("..", "data"), "data") # runApp("explorer") runs from explorer/
  DATA_DIR <- cand[file.exists(file.path(cand, "jurisdictions_lookup.csv"))][1]
}
if (is.na(DATA_DIR)) {
  stop(
    "Can't find data/jurisdictions_lookup.csv. Run shiny::runApp(\"explorer\") ",
    "from the repository's top folder, or set JURIS_DATA_DIR."
  )
}

read_chr <- function(f, chr_cols) {
  x <- utils::read.csv(f, colClasses = "character", na.strings = "")
  num <- setdiff(names(x), chr_cols)
  for (k in num) {
    x[[k]] <- suppressWarnings(as.numeric(x[[k]]))
  }
  x
}
lookup <- read_chr(
  file.path(DATA_DIR, "jurisdictions_lookup.csv"),
  c(
    "ori",
    "agency_name",
    "state",
    "role",
    "covered_by_ori",
    "operated_by_ori",
    "operated_by_name",
    "is_contract",
    "build_rule",
    "main_geo_level",
    "main_geoid"
  )
)
xw <- read_chr(
  file.path(DATA_DIR, "ori_geoid_crosswalk.csv"),
  c("ori", "geo_level", "geoid", "coverage")
)
xw_cty <- xw[
  xw$geo_level == "county",
  c("ori", "geoid", "pop", "share_of_ori", "share_of_geo")
]
names(xw_cty)[2] <- "county_geoid"
cnames_f <- if (file.exists("county_names.csv")) {
  "county_names.csv"
} else {
  file.path("explorer", "county_names.csv")
}
cnames <- if (file.exists(cnames_f)) {
  read_chr(cnames_f, c("county_geoid", "county_name"))
} else {
  data.frame(county_geoid = character(), county_name = character())
}

PARQUET <- file.path(DATA_DIR, "jurisdictions_generalized.parquet")
if (!file.exists(PARQUET)) {
  stop("Can't find ", PARQUET)
}
juris <- arrow::open_dataset(PARQUET)
states <- juris |>
  dplyr::distinct(state) |>
  dplyr::collect() |>
  as.data.frame() |>
  getElement("state") |>
  sort()

ROLE_LABEL <- c(
  municipal = "City or town police",
  sheriff = "Sheriff",
  county_police = "County police",
  tribal = "Tribal police",
  state_police = "State police",
  county_other = "Other county agency"
)
ROLE_COLOR <- c(
  municipal = "#4C78A8",
  sheriff = "#F58518",
  county_police = "#B279A2",
  tribal = "#54A24B",
  state_police = "#E45756",
  county_other = "#9D9D9D"
)
fmt <- function(x, d = 0) {
  ifelse(is.na(x), "–", formatC(x, format = "f", digits = d, big.mark = ","))
}

# ---- shapes: read a state once, keep the last few in memory -----------
.cache <- new.env()
.order <- character()
state_shapes <- function(st) {
  if (is.null(.cache[[st]])) {
    g <- juris |>
      dplyr::filter(state == !!st) |>
      st_as_sf()
    .cache[[st]] <- g
    .order <<- c(setdiff(.order, st), st)
    while (length(.order) > 2) {
      rm(list = .order[1], envir = .cache)
      .order <<- .order[-1]
    }
  }
  .cache[[st]]
}

# ---- UI -----------------------------------------------------------------------------------
ui <- fluidPage(
  tags$head(tags$style(HTML(
    "
    .tiles{display:flex;gap:12px;margin:6px 0 12px}
    .tile{flex:1;border:1px solid #ddd;border-radius:6px;padding:8px 12px}
    .tile .v{font-size:20px;font-weight:600}.tile .l{font-size:12px;color:#555}
    .note{font-size:12px;color:#666}
    .map-wrap{position:relative}
    .busy{display:none;position:absolute;inset:0;z-index:1000;background:rgba(255,255,255,.6);
      align-items:center;justify-content:center;font-size:14px;color:#333}
    html.shiny-busy .busy{display:flex}
  "
  ))),
  titlePanel("Washington Post law enforcement jurisdictions explorer"),
  sidebarLayout(
    sidebarPanel(
      width = 3,
      selectInput(
        "state",
        "State",
        choices = states,
        selected = if ("DC" %in% states) "DC" else states[1]
      ),
      selectInput("county", "County", choices = NULL),
      checkboxGroupInput(
        "roles",
        "Agency types",
        choices = setNames(names(ROLE_LABEL), ROLE_LABEL),
        selected = names(ROLE_LABEL)
      ),
      textInput(
        "find",
        "Find an agency or ORI",
        placeholder = "e.g. Hartford or CT0006400"
      ),
      checkboxInput(
        "contract",
        "Only contract jurisdictions (policed by another agency)",
        FALSE
      ),
      downloadButton("dl", "Download table (CSV)"),
      hr(),
      div(
        class = "note",
        "Each shape is the land an agency is responsible for, as used for FBI crime reporting. ",
        "Click a shape or a table row for details. County view shows every agency with ",
        "land in that county, with the population of its part.",
        tags$br(),
        tags$br(),
        "Shapes are simplified for display. Use the files in data/ for analysis.",
        tags$br(),
        tags$br(),
        "Email andrew.tran@washpost.com for edits or suggestions."
      )
    ),
    mainPanel(
      width = 9,
      uiOutput("tiles"),
      div(
        class = "map-wrap",
        leafletOutput("map", height = 560),
        div(class = "busy", "Loading shapes… large states take a few seconds")
      ),
      br(),
      DTOutput("tbl")
    )
  )
)

# ---- server -------------------------------------------------------------------------------
server <- function(input, output, session) {
  find_d <- debounce(reactive(input$find), 400)

  observeEvent(input$state, {
    oris <- lookup$ori[lookup$state == input$state]
    g <- xw_cty$county_geoid[xw_cty$ori %in% oris]
    fips <- names(which.max(table(substr(g, 1, 2)))) # the state's own counties only
    g <- unique(g[substr(g, 1, 2) == fips])
    nm <- cnames$county_name[match(g, cnames$county_geoid)]
    nm <- ifelse(is.na(nm), g, nm)
    o <- order(nm)
    updateSelectInput(
      session,
      "county",
      choices = c("All counties" = "ALL", setNames(g[o], nm[o]))
    )
  })

  rows <- reactive({
    req(input$state, input$county)
    s <- lookup[lookup$state == input$state, ]
    if (input$county != "ALL") {
      c1 <- xw_cty[
        xw_cty$county_geoid == input$county,
        c("ori", "pop", "share_of_ori", "share_of_geo")
      ]
      names(c1) <- c(
        "ori",
        "pop_in_county",
        "share_of_agency_in_county",
        "share_of_county"
      )
      s <- merge(s, c1, by = "ori")
    }
    s <- s[s$role %in% input$roles, ]
    if (isTRUE(input$contract)) {
      s <- s[toupper(s$is_contract) == "TRUE", ]
    }
    q <- find_d()
    if (isTruthy(q)) {
      q <- tolower(trimws(q))
      s <- s[
        grepl(q, tolower(s$agency_name), fixed = TRUE) |
          grepl(q, tolower(s$ori), fixed = TRUE) |
          grepl(q, tolower(s$operated_by_name), fixed = TRUE),
      ]
    }
    s[order(-s$pop_2020), ]
  })

  shapes <- reactive({
    g <- state_shapes(input$state)
    g[g$ori %in% rows()$ori, ]
  })

  output$tiles <- renderUI({
    s <- rows()
    pop <- if (input$county == "ALL") {
      sum(s$pop_2020, na.rm = TRUE)
    } else {
      sum(s$pop_in_county, na.rm = TRUE)
    }
    tile <- function(v, l) {
      div(class = "tile", div(class = "v", v), div(class = "l", l))
    }
    div(
      class = "tiles",
      tile(fmt(nrow(s)), "jurisdictions shown"),
      tile(
        fmt(pop),
        if (input$county == "ALL") {
          "residents (2020 Census)"
        } else {
          "residents in this county (2020)"
        }
      ),
      tile(fmt(sum(s$role == "sheriff")), "sheriffs"),
      tile(fmt(sum(toupper(s$is_contract) == "TRUE")), "contract jurisdictions")
    )
  })

  output$map <- renderLeaflet({
    leaflet(options = leafletOptions(preferCanvas = TRUE)) |>
      addTiles(
        group = "OpenStreetMap",
        attribution = "&copy; OpenStreetMap contributors"
      ) |>
      addTiles(
        urlTemplate = "https://server.arcgisonline.com/ArcGIS/rest/services/Canvas/World_Light_Gray_Base/MapServer/tile/{z}/{y}/{x}",
        group = "Light gray",
        attribution = "Tiles &copy; Esri"
      ) |>
      addTiles(
        urlTemplate = "https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}",
        group = "Satellite",
        attribution = "Tiles &copy; Esri"
      ) |>
      addLayersControl(
        baseGroups = c("Light gray", "OpenStreetMap", "Satellite"),
        options = layersControlOptions(collapsed = TRUE)
      ) |>
      addLegend(
        "bottomright",
        colors = unname(ROLE_COLOR),
        labels = unname(ROLE_LABEL),
        title = "Agency type",
        opacity = 0.8
      ) |>
      setView(-96, 38, 4)
  })

  popup_html <- function(g) {
    op <- ifelse(
      !is.na(g$operated_by_ori) & g$operated_by_ori != g$ori,
      sprintf(
        "<br/>Patrolled by: %s (%s)",
        htmltools::htmlEscape(g$operated_by_name),
        g$operated_by_ori
      ),
      ""
    )
    sprintf(
      "<b>%s</b><br/>ORI: %s<br/>Type: %s%s<br/>2020 population: %s<br/>Land area: %s sq mi<br/>Built by: %s",
      htmltools::htmlEscape(g$agency_name),
      g$ori,
      ROLE_LABEL[g$role],
      op,
      fmt(g$pop_2020),
      fmt(g$land_area_sq_mi, 1),
      htmltools::htmlEscape(g$build_rule)
    )
  }

  observe({
    g <- shapes()
    p <- leafletProxy("map") |> clearShapes()
    if (!nrow(g)) {
      return()
    }
    bb <- unname(st_bbox(g))
    p |>
      addPolygons(
        data = g,
        layerId = g$ori,
        group = "juris",
        fillColor = unname(ROLE_COLOR[g$role]),
        fillOpacity = 0.4,
        color = "#333",
        weight = 0.6,
        label = g$agency_name,
        popup = popup_html(g),
        highlightOptions = highlightOptions(
          weight = 2.5,
          color = "#000",
          bringToFront = TRUE
        )
      ) |>
      fitBounds(bb[1], bb[2], bb[3], bb[4])
  })

  table_data <- reactive({
    s <- rows()
    cols <- c(
      "ori",
      "agency_name",
      "role",
      "operated_by_name",
      "is_contract",
      "build_rule",
      "pop_2020",
      "pop_in_county",
      "share_of_county",
      "land_area_sq_mi",
      "main_geoid"
    )
    s[, intersect(cols, names(s))]
  })

  output$tbl <- renderDT({
    s <- table_data()
    nice <- c(
      ori = "ORI",
      agency_name = "Agency",
      role = "Type",
      operated_by_name = "Patrolled by",
      is_contract = "Contract",
      build_rule = "Built by",
      pop_2020 = "Population (2020)",
      pop_in_county = "Population in county",
      share_of_county = "Share of county",
      land_area_sq_mi = "Land sq mi",
      main_geoid = "Main Census GEOID"
    )
    datatable(
      s,
      rownames = FALSE,
      selection = "single",
      filter = "top",
      colnames = unname(nice[names(s)]),
      options = list(pageLength = 15, scrollX = TRUE)
    ) |>
      formatRound(intersect(c("pop_2020", "pop_in_county"), names(s)), 0) |>
      formatRound("land_area_sq_mi", 1) |>
      formatPercentage(intersect("share_of_county", names(s)), 1)
  })

  observeEvent(input$tbl_rows_selected, {
    ori <- table_data()$ori[input$tbl_rows_selected]
    g <- shapes()
    g <- g[g$ori == ori, ]
    if (nrow(g)) {
      bb <- unname(st_bbox(g))
      leafletProxy("map") |>
        fitBounds(bb[1], bb[2], bb[3], bb[4]) |>
        addPopups(
          lng = mean(bb[c(1, 3)]),
          lat = mean(bb[c(2, 4)]),
          popup = popup_html(g)
        )
    }
  })

  output$dl <- downloadHandler(
    filename = function() {
      paste0(
        "jurisdictions_",
        input$state,
        if (input$county != "ALL") paste0("_", input$county),
        ".csv"
      )
    },
    content = function(file) {
      utils::write.csv(table_data(), file, row.names = FALSE, na = "")
    }
  )
}

shinyApp(ui, server)
