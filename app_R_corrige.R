# ============================================================
# CONFIGURATION PYTHON - AVANT TOUT CHARGEMENT DE PACKAGE
# ============================================================
Sys.setenv(
  RETICULATE_PYTHON = Sys.getenv(
    "RETICULATE_PYTHON",
    unset = "/opt/venv/bin/python"
  )
)

# ============================================================
# PROJET TSP - APPLICATION SHINY
# Nearest Neighbor
# Simulated Annealing
# Branch and Bound
# ============================================================

# 1. PACKAGES
packages <- c("shiny", "reticulate", "leaflet", "DT", "httr")

for (p in packages) {
  if (!requireNamespace(p, quietly = TRUE)) {
    install.packages(p)
  }
}

library(shiny)
library(reticulate)
library(leaflet)
library(DT)
library(httr)


# ============================================================
# 2. CONFIGURATION
# ============================================================

dossier_projet <- normalizePath(
  Sys.getenv("TSP_APP_DIR", unset = getwd()),
  winslash = "/",
  mustWork = FALSE
)

chemin_python <- Sys.getenv(
  "RETICULATE_PYTHON",
  unset = "/opt/venv/bin/python"
)

if (!dir.exists(dossier_projet)) {
  stop("Dossier projet introuvable.")
}

if (!file.exists(chemin_python)) {
  stop("Python introuvable.")
}

setwd(dossier_projet)

fichiers <- c(
  "test.py",
  "UK_Cities.csv"
)

for (f in fichiers) {
  if (!file.exists(file.path(dossier_projet, f))) {
    stop(paste("Fichier introuvable :", f))
  }
}

if (!file.exists(file.path(dossier_projet, "worldcities.csv")) &&
    !file.exists(file.path(dossier_projet, "worldcities(1).csv"))) {
  stop("Fichier World introuvable : worldcities.csv ou worldcities(1).csv")
}


# ============================================================
# 3. CONNEXION PYTHON
# ============================================================

# RETICULATE_PYTHON est défini tout en haut du fichier.
# Ne pas appeler use_python() ici : cela peut provoquer un conflit
# si reticulate a déjà initialisé Python dans la session R.

tsp_module <- reticulate::import_from_path(
  module = "test",
  path = dossier_projet,
  convert = TRUE
)


# ============================================================
# 4. FONCTIONS DE CONVERSION
# ============================================================

get_value <- function(x, key, default = NULL) {
  
  if (is.null(x)) return(default)
  
  if (is.list(x) && !is.null(x[[key]])) {
    return(x[[key]])
  }
  
  default
}


get_number <- function(x, key) {
  
  v <- get_value(x, key)
  
  if (is.null(v) || length(v) == 0) {
    return(NA_real_)
  }
  
  suppressWarnings(
    as.numeric(v[[1]])
  )
}


get_character <- function(x, key, default = "") {
  
  v <- get_value(x, key, default)
  
  if (is.null(v) || length(v) == 0) {
    return(default)
  }
  
  as.character(v[[1]])
}


get_vector <- function(x, key, type = "character") {
  
  v <- get_value(x, key)
  
  if (is.null(v) || length(v) == 0) {
    if (type == "numeric") return(numeric(0))
    return(character(0))
  }
  
  if (type == "numeric") {
    return(as.numeric(unlist(v)))
  }
  
  as.character(unlist(v))
}


convertir_resultat <- function(x) {
  
  if (reticulate::is_py_object(x)) {
    x <- reticulate::py_to_r(x)
  }
  
  list(
    dataset = get_character(x, "dataset"),
    algorithm = get_character(x, "algorithm"),
    distance = get_number(x, "distance"),
    execution_time = get_number(x, "execution_time"),
    number_cities = get_number(x, "number_cities"),
    route_names = get_vector(x, "route_names"),
    route_latitudes = get_vector(
      x, "route_latitudes", "numeric"
    ),
    route_longitudes = get_vector(
      x, "route_longitudes", "numeric"
    ),
    valid = isTRUE(get_value(x, "valid", FALSE))
  )
}


# Conversion des 3 résultats Python

convertir_comparaison <- function(x) {
  
  if (reticulate::is_py_object(x)) {
    x <- reticulate::py_to_r(x)
  }
  
  if (!is.list(x) || length(x) == 0) {
    stop("Résultats Python invalides.")
  }
  
  lignes <- lapply(x, function(z) {
    
    if (reticulate::is_py_object(z)) {
      z <- reticulate::py_to_r(z)
    }
    
    data.frame(
      Algorithme = get_character(
        z, "algorithm", "Inconnu"
      ),
      
      Distance_km = get_number(
        z, "distance"
      ),
      
      Temps_s = get_number(
        z, "execution_time"
      ),
      
      Nombre_villes = get_number(
        z, "number_cities"
      ),
      
      Valide = isTRUE(
        get_value(z, "valid", FALSE)
      ),
      
      Statut = get_character(
        z, "status", "Non disponible"
      ),
      
      stringsAsFactors = FALSE
    )
  })
  
  do.call(rbind, lignes)
}


# ============================================================
# 5. DISTANCE HAVERSINE
# ============================================================

distance_haversine <- function(lat1, lon1, lat2, lon2) {
  
  r <- 6371
  
  lat1 <- lat1 * pi / 180
  lon1 <- lon1 * pi / 180
  
  lat2 <- lat2 * pi / 180
  lon2 <- lon2 * pi / 180
  
  a <- sin((lat2-lat1)/2)^2 +
    cos(lat1) * cos(lat2) *
    sin((lon2-lon1)/2)^2
  
  a <- pmin(1, pmax(0, a))
  
  2 * r * atan2(sqrt(a), sqrt(1-a))
}


# ============================================================
# 6. GEOCODAGE
# ============================================================

geocoder_ville <- function(nom) {
  
  reponse <- httr::GET(
    "https://nominatim.openstreetmap.org/search",
    
    query = list(
      q = nom,
      format = "jsonv2",
      limit = 1
    ),
    
    httr::user_agent("TSP-Shiny-Student-Project"),
    httr::timeout(20)
  )
  
  httr::stop_for_status(reponse)
  
  data <- httr::content(
    reponse,
    as = "parsed",
    type = "application/json"
  )
  
  if (length(data) == 0) {
    stop(paste("Ville introuvable :", nom))
  }
  
  data.frame(
    city = nom,
    lat = as.numeric(data[[1]]$lat),
    lon = as.numeric(data[[1]]$lon)
  )
}


# ============================================================
# 7. INTERFACE UTILISATEUR
# ============================================================

ui <- fluidPage(
  
  tags$head(
    tags$style(HTML("
      body {
        background: #f3f6fb;
        font-family: Segoe UI, sans-serif;
        color: #183653;
      }

      .main-header {
        background: linear-gradient(120deg,#142b4a,#2463a6);
        color: white;
        padding: 25px;
        border-radius: 13px;
        margin: 15px 0 20px;
      }

      .panel {
        background: white;
        padding: 22px;
        border-radius: 13px;
        margin-bottom: 20px;
        box-shadow: 0 3px 14px rgba(20,43,74,.07);
      }

      .metric-card {
        background: white;
        padding: 20px;
        border-radius: 12px;
        border-left: 5px solid #229e9a;
        margin-bottom: 15px;
        min-height: 105px;
      }

      .metric-label {
        color: #718096;
        font-size: 14px;
      }

      .metric-value {
        font-size: 23px;
        font-weight: bold;
        margin-top: 8px;
      }

      .section-title {
        font-size: 19px;
        font-weight: bold;
        margin-bottom: 15px;
      }

      .hint {
        color: #718096;
        font-size: 13px;
      }

      .btn-primary {
        background: #2463a6;
        border: none;
      }

      .btn-success {
        background: #16834a;
        border: none;
      }

      .footer {
        text-align: center;
        padding: 15px;
        color: #8290a2;
      }
    "))
  ),
  
  div(
    class = "main-header",
    h1("TSP - Optimisation des trajets"),
    p("Comparaison des algorithmes d'optimisation combinatoire")
  ),
  
  fluidRow(
    
    column(
      3,
      
      div(
        class = "panel",
        
        div(
          class = "section-title",
          "Paramètres de simulation"
        ),
        
        selectInput(
          "dataset",
          "Choisir le dataset",
          
          choices = c(
            "UK Cities (49 villes)" = "UK_Cities",
            "World Cities (41 000 villes)" = "World_Cities"
          )
        ),
        
        selectInput(
          "algorithm",
          "Choisir l'algorithme",
          
          choices = c(
            "Nearest Neighbor",
            "Simulated Annealing",
            "Branch and Bound"
          )
        ),
        
        actionButton(
          "run",
          "Lancer l'optimisation",
          icon = icon("play"),
          class = "btn-primary",
          width = "100%"
        ),
        
        br(), br(),
        
        actionButton(
          "compare",
          "Comparer les 3 algorithmes",
          icon = icon("bar-chart"),
          class = "btn-success",
          width = "100%"
        ),
        
        br(), br(),
        
        p(
          class = "hint",
          "Nearest Neighbor et Simulated Annealing utilisent toutes les villes. Branch and Bound utilise exactement les 10 premières villes."
        ),
        
        hr(),
        
        div(
          class = "section-title",
          "Trajet personnalisé"
        ),
        
        textAreaInput(
          "custom_cities",
          "Entrez les villes (une par ligne)",
          rows = 6,
          placeholder = "Casablanca\nRabat\nMarrakech\nAgadir"
        ),
        
        actionButton(
          "run_custom",
          "Optimiser mon trajet",
          class = "btn-success",
          width = "100%"
        )
      )
    ),
    
    column(
      9,
      
      tabsetPanel(
        tabPanel(
          "Optimisation",
          fluidRow(
            column(
              4,
              div(
                class = "metric-card",
                div(class = "metric-label", "Distance totale"),
                div(
                  class = "metric-value",
                  textOutput("distance", inline = TRUE)
                )
              )
            ),
            column(
              4,
              div(
                class = "metric-card",
                div(class = "metric-label", "Temps d'exécution"),
                div(
                  class = "metric-value",
                  textOutput("temps", inline = TRUE)
                )
              )
            ),
            column(
              4,
              div(
                class = "metric-card",
                div(class = "metric-label", "Nombre de villes"),
                div(
                  class = "metric-value",
                  textOutput("nb_villes", inline = TRUE)
                )
              )
            )
          ),
          div(
            class = "panel",
            div(class = "section-title", "Carte du trajet"),
            leafletOutput("carte_tsp", height = "500px")
          ),
          div(
            class = "panel",
            div(class = "section-title", "Ordre de visite"),
            DTOutput("route_table")
          ),
          div(
            class = "panel",
            div(class = "section-title", "Résultats comparatifs"),
            uiOutput("comparison_section")
          )
        ),
        tabPanel(
          "Comparaison globale",
          div(
            class = "panel",
            h3("Comparaison globale des algorithmes"),
            p(
              "NN et SA utilisent toutes les villes. Branch and Bound utilise ",
              "10 villes pour UK ; il n'est pas exécuté sur les ~41 000 villes World."
            ),
            actionButton(
              "compare_global",
              "Lancer la comparaison globale",
              icon = icon("bar-chart"),
              class = "btn-success"
            ),
            br(), br(),
            DTOutput("global_comparison_table")
          )
        )
      )
    )
  ),
  div(
    class = "footer",
    "Projet académique - TSP"
  )
)


# ============================================================
# 8. SERVEUR
# ============================================================

server <- function(input, output, session) {
  
  resultat <- reactiveVal(NULL)
  
  comparaison <- eventReactive(input$compare, {
    
    tryCatch({
      
      withProgress(
        message = "Comparaison des algorithmes...",
        value = 0.5,
        {
          
          x <- tsp_module$comparer_algorithmes(
            as.character(input$dataset),
            FALSE
          )
          
          df <- convertir_comparaison(x)
          
          if (is.null(df) || nrow(df) != 3) {
            stop("Les trois résultats ne sont pas disponibles.")
          }
          
          df
        }
      )
      
    }, error = function(e) {
      
      message(
        "ERREUR COMPARAISON : ",
        conditionMessage(e)
      )
      
      showNotification(
        paste(
          "Erreur comparaison :",
          conditionMessage(e)
        ),
        type = "error",
        duration = NULL
      )
      
      NULL
    })
    
  }, ignoreInit = TRUE)
  
  
  # ==========================================================
  # COMPARAISON GLOBALE UK + WORLD
  comparaison_globale <- eventReactive(input$compare_global, {
    tryCatch({
      uk <- convertir_comparaison(
        tsp_module$comparer_algorithmes("UK_Cities", FALSE)
      )
      uk$Dataset <- "UK Cities"

      world <- convertir_comparaison(
        tsp_module$comparer_algorithmes("World_Cities", FALSE)
      )
      world$Dataset <- "World Cities"

      resultat_global <- rbind(uk, world)
      resultat_global[, c(
        "Dataset", "Algorithme", "Distance_km", "Temps_s",
        "Nombre_villes", "Valide", "Statut"
      )]
    }, error = function(e) {
      showNotification(
        paste("Erreur comparaison globale :", conditionMessage(e)),
        type = "error", duration = NULL
      )
      NULL
    })
  }, ignoreInit = TRUE)


  # EXECUTION SIMPLE
  # ==========================================================
  
  observeEvent(input$run, {
    
    resultat(NULL)
    
    tryCatch({
      
      withProgress(
        message = "Exécution de l'algorithme...",
        value = 0.5,
        {
          
          x <- tsp_module$run_tsp(
            as.character(input$dataset),
            as.character(input$algorithm),
            FALSE
          )
          
          resultat(convertir_resultat(x))
        }
      )
      
      showNotification(
        "Optimisation terminée.",
        type = "message"
      )
      
    }, error = function(e) {
      
      showNotification(
        paste("Erreur :", conditionMessage(e)),
        type = "error",
        duration = NULL
      )
      
      message(
        "Erreur run_tsp : ",
        conditionMessage(e)
      )
    })
  })
  
  
  # ==========================================================
  # TRAJET PERSONNALISE
  # ==========================================================
  
  observeEvent(input$run_custom, {
    
    resultat(NULL)
    
    tryCatch({
      
      noms <- unlist(
        strsplit(
          input$custom_cities,
          "\\r?\\n"
        )
      )
      
      noms <- trimws(noms)
      noms <- noms[nzchar(noms)]
      
      if (length(noms) < 2) {
        stop("Entrez au moins deux villes.")
      }
      
      if (anyDuplicated(tolower(noms))) {
        stop("Supprimez les villes en double.")
      }
      
      withProgress(
        message = "Recherche des villes...",
        value = 0,
        {
          
          liste <- vector("list", length(noms))
          
          for (i in seq_along(noms)) {
            
            liste[[i]] <- geocoder_ville(noms[i])
            
            incProgress(
              1 / length(noms),
              detail = paste("Recherche :", noms[i])
            )
            
            if (i < length(noms)) {
              Sys.sleep(1.1)
            }
          }
          
          villes <- do.call(rbind, liste)
          
          x <- tsp_module$run_tsp_custom(
            villes,
            as.character(input$algorithm),
            FALSE
          )
          
          resultat(convertir_resultat(x))
        }
      )
      
      showNotification(
        "Trajet personnalisé calculé.",
        type = "message"
      )
      
    }, error = function(e) {
      
      showNotification(
        paste("Erreur :", conditionMessage(e)),
        type = "error",
        duration = NULL
      )
      
      message(
        "Erreur trajet personnalisé : ",
        conditionMessage(e)
      )
    })
  })
  
  
  # ==========================================================
  # INDICATEURS
  # ==========================================================
  
  output$distance <- renderText({
    
    req(resultat())
    
    d <- resultat()$distance
    
    if (!is.finite(d)) {
      return("Non disponible")
    }
    
    paste(
      format(round(d, 2), big.mark = " "),
      "km"
    )
  })
  
  
  output$temps <- renderText({
    
    req(resultat())
    
    t <- resultat()$execution_time
    
    if (!is.finite(t)) {
      return("Non disponible")
    }
    
    paste(signif(t, 4), "s")
  })
  
  
  output$nb_villes <- renderText({
    
    req(resultat())
    
    if (!is.null(resultat()$number_cities) &&
        is.finite(resultat()$number_cities)) {
      return(as.integer(resultat()$number_cities))
    }
    
    max(0, length(resultat()$route_names) - 1)
  })
  
  
  # ==========================================================
  # CARTE
  # ==========================================================
  
  output$carte_tsp <- renderLeaflet({
    
    res <- resultat()
    
    carte <- leaflet() |> addTiles()
    
    if (is.null(res)) {
      
      return(
        carte |> setView(
          lng = -2,
          lat = 54,
          zoom = 5
        )
      )
    }
    
    noms <- res$route_names
    lat <- res$route_latitudes
    lon <- res$route_longitudes
    
    n <- length(noms)
    
    if (
      n < 2 ||
      length(lat) != n ||
      length(lon) != n ||
      any(!is.finite(lat)) ||
      any(!is.finite(lon))
    ) {
      return(carte)
    }
    
    carte <- carte |>
      addPolylines(
        lng = lon,
        lat = lat,
        color = "#168f91",
        weight = 3,
        opacity = 0.8
      )
    
    pas <- max(
      1,
      ceiling((n - 1) / 1000)
    )
    
    indices <- unique(
      c(
        seq(1, n - 1, by = pas),
        n - 1,
        n
      )
    )
    
    indices <- indices[
      indices >= 1 & indices <= n
    ]
    
    carte <- carte |>
      addCircleMarkers(
        lng = lon[indices],
        lat = lat[indices],
        radius = 4,
        color = "#174b83",
        label = noms[indices]
      ) |>
      addCircleMarkers(
        lng = lon[1],
        lat = lat[1],
        radius = 9,
        color = "#16834a",
        label = paste("Départ :", noms[1])
      ) |>
      fitBounds(
        min(lon),
        min(lat),
        max(lon),
        max(lat)
      )
    
    carte
  })
  
  
  # ==========================================================
  # TABLEAU DU CIRCUIT
  # ==========================================================
  
  output$route_table <- DT::renderDT({
    
    req(resultat())
    
    res <- resultat()
    
    noms <- res$route_names
    lat <- res$route_latitudes
    lon <- res$route_longitudes
    
    n <- length(noms)
    
    if (n < 2) {
      return(DT::datatable(data.frame()))
    }
    
    distances <- distance_haversine(
      lat[-n],
      lon[-n],
      lat[-1],
      lon[-1]
    )
    
    df <- data.frame(
      Ordre = seq_len(n),
      Ville = noms,
      Distance_vers_suivante_km = c(
        round(distances, 2),
        NA_real_
      ),
      stringsAsFactors = FALSE
    )
    
    DT::datatable(
      df,
      rownames = FALSE,
      options = list(
        pageLength = 15,
        scrollX = TRUE,
        deferRender = TRUE
      )
    )
    
  }, server = TRUE)
  
  
  output$global_comparison_table <- DT::renderDT({
    df <- comparaison_globale()
    req(df)

    affichage <- data.frame(
      Dataset = df$Dataset,
      Algorithme = df$Algorithme,
      Distance_km = round(df$Distance_km, 2),
      Temps_secondes = round(df$Temps_s, 4),
      Nombre_de_villes = as.integer(df$Nombre_villes),
      Valide = ifelse(df$Valide, "Oui", "Non"),
      Statut = df$Statut,
      stringsAsFactors = FALSE
    )

    affichage$Distance_km[!is.finite(affichage$Distance_km)] <- NA_real_
    affichage$Temps_secondes[!is.finite(affichage$Temps_secondes)] <- NA_real_

    DT::datatable(
      affichage,
      rownames = FALSE,
      options = list(
        pageLength = 10,
        searching = FALSE,
        lengthChange = FALSE,
        scrollX = TRUE
      )
    )
  }, server = FALSE)


  # ==========================================================
  # AFFICHAGE COMPARAISON
  # ==========================================================
  
  output$comparison_section <- renderUI({
    
    df <- comparaison()
    
    if (is.null(df)) {
      
      return(
        tags$p(
          "Cliquez sur Comparer les 3 algorithmes pour afficher les résultats."
        )
      )
    }
    
    tagList(
      
      DTOutput("comparison_table"),
      
      br(),
      
      fluidRow(
        
        column(
          6,
          plotOutput(
            "distance_plot",
            height = "350px"
          )
        ),
        
        column(
          6,
          plotOutput(
            "time_plot",
            height = "350px"
          )
        )
      )
    )
  })
  
  
  # ==========================================================
  # TABLEAU COMPARATIF
  # ==========================================================
  
  output$comparison_table <- DT::renderDT({
    
    df <- comparaison()
    
    req(df)
    
    affichage <- data.frame(
      
      Algorithme = as.character(
        df$Algorithme
      ),
      
      Distance_km = round(
        df$Distance_km,
        2
      ),
      
      Temps_secondes = round(
        df$Temps_s,
        4
      ),
      
      Nombre_de_villes = as.integer(df$Nombre_villes),
      
      Valide = ifelse(
        df$Valide,
        "Oui",
        "Non"
      ),
      
      Statut = as.character(
        df$Statut
      ),
      
      stringsAsFactors = FALSE
    )
    
    affichage$Distance_km[
      !is.finite(affichage$Distance_km)
    ] <- NA_real_
    
    affichage$Temps_secondes[
      !is.finite(affichage$Temps_secondes)
    ] <- NA_real_
    
    DT::datatable(
      affichage,
      rownames = FALSE,
      options = list(
        pageLength = 5,
        searching = FALSE,
        lengthChange = FALSE,
        scrollX = TRUE
      )
    )
    
  }, server = FALSE)
  
  
  # ==========================================================
  # GRAPHIQUE DISTANCE
  # ==========================================================
  
  output$distance_plot <- renderPlot({
    
    df <- comparaison()
    
    req(df)
    
    df <- df[
      is.finite(df$Distance_km),
      ,
      drop = FALSE
    ]
    
    if (nrow(df) == 0) {
      
      plot.new()
      
      text(
        0.5,
        0.5,
        "Aucune distance disponible"
      )
      
      return()
    }
    
    old <- par(
      mar = c(5, 12, 4, 2)
    )
    
    on.exit(par(old))
    
    barplot(
      rev(df$Distance_km),
      names.arg = rev(df$Algorithme),
      horiz = TRUE,
      las = 1,
      col = "#229e9a",
      border = NA,
      main = "Distance totale",
      xlab = "Distance (km)"
    )
  })
  
  
  # ==========================================================
  # GRAPHIQUE TEMPS
  # ==========================================================
  
  output$time_plot <- renderPlot({
    
    df <- comparaison()
    
    req(df)
    
    df <- df[
      is.finite(df$Temps_s),
      ,
      drop = FALSE
    ]
    
    if (nrow(df) == 0) {
      
      plot.new()
      
      text(
        0.5,
        0.5,
        "Aucun temps disponible"
      )
      
      return()
    }
    
    old <- par(
      mar = c(5, 12, 4, 2)
    )
    
    on.exit(par(old))
    
    barplot(
      rev(df$Temps_s),
      names.arg = rev(df$Algorithme),
      horiz = TRUE,
      las = 1,
      col = "#3978b8",
      border = NA,
      main = "Temps d'exécution",
      xlab = "Temps (secondes)"
    )
  })
  
}


# ============================================================
# 9. LANCEMENT APPLICATION
# ============================================================

shiny::shinyApp(
  ui = ui,
  server = server
)
