#' Get FGV IBRE Indicators
#'
#' @description
#' Returns the FGV IBRE indicators bundled with the package: construction
#' confidence, capacity utilization, INCC construction costs, IVAR rents, and
#' consumer confidence. FGV data has no public API, so the maintainer exports
#' the series manually and rebuilds the bundled copy (`data-raw/fgv_clean.R`).
#'
#' @param table Character. Which dataset to return: "indicators" (default) or "all".
#' @param quiet Logical. If `TRUE`, suppresses progress messages.
#'
#' @return Tibble with FGV IBRE indicators. Includes metadata attributes:
#'   source, download_time.
#'
#' @keywords internal
get_fgv_ibre <- function(
  table = "indicators",
  quiet = FALSE
) {
  valid_tables <- c("indicators")

  validate_dataset_params(
    table,
    valid_tables,
    quiet,
    max_retries = 3,
    allow_all = TRUE
  )

  return(attach_dataset_metadata(
    fgv_data,
    source = "bundled",
    category = table
  ))
}

# Load FGV Local CSV -------------------------------------------------------

#' Load FGV IBRE Data from a Local CSV Export
#'
#' Reads and tidies the semicolon-delimited CSV downloaded from the FGV IBRE
#' portal (<https://autenticacao-ibre.fgv.br/ProdutosDigitais/>). Called by the
#' targets pipeline when the local file changes.
#'
#' @param path Path to the CSV file (e.g. `"data-raw/xgdvConsulta.csv"`).
#' @return Tibble with columns: date, name_simplified, value, name_series,
#'   code_series, unit, source.
#' @keywords internal
#' @noRd
fetch_fgv_local <- function(path) {
  fgv_raw <- readr::read_delim(
    path,
    delim = ";",
    locale = readr::locale(decimal_mark = ",", encoding = "ISO-8859-1"),
    na = " - ",
    col_types = readr::cols(
      Data = readr::col_character(),
      .default = readr::col_double()
    ),
    show_col_types = FALSE
  )

  headers <- setdiff(names(fgv_raw), "Data")
  codes <- as.numeric(stringr::str_extract(headers, "(?<=\\()\\d{7}(?=\\))"))
  bad <- is.na(codes) | duplicated(codes) | !codes %in% fgv_dict$code_series

  if (any(bad)) {
    cli::cli_abort(c(
      "Every FGV export column needs a unique series code listed in {.code fgv_dict}.",
      "x" = "Problem column{?s}: {.val {headers[bad]}}.",
      "i" = "Add new codes to {.code fgv_dict} and {.code fgv_key} in {.file R/get_fgv_ibre.R}."
    ))
  }

  fgv_raw <- fgv_raw |>
    dplyr::mutate(
      Data = suppressWarnings(readr::parse_date(Data, format = "%m/%Y"))
    )

  if (anyNA(fgv_raw$Data)) {
    cli::cli_abort(
      "The FGV export has a date that is not in MM/YYYY format."
    )
  }

  names(fgv_raw) <- c("date", codes)

  fgv_coded <- fgv_raw |>
    tidyr::pivot_longer(
      -date,
      names_to = "code_series",
      names_transform = as.numeric
    )

  fgv_data <- fgv_coded |>
    dplyr::left_join(fgv_dict, by = "code_series") |>
    dplyr::left_join(fgv_key, by = "code_series") |>
    dplyr::select(
      date,
      name_simplified,
      value,
      name_series,
      code_series,
      unit,
      source
    ) |>
    dplyr::filter(!is.na(value))

  fgv_data <- attach_dataset_metadata(fgv_data, source = "web")

  return(fgv_data)
}

# fmt: skip
fgv_key <- tibble::tribble(
  ~code_series,      ~name_simplified,
       1463201,         "ivar_brazil",
       1463202,      "ivar_sao_paulo",
       1463203, "ivar_rio_de_janeiro",
       1463204, "ivar_belo_horizonte",
       1463205,   "ivar_porto_alegre",
       1428409,                "nuci",
       1416233,              "ie_cst",
       1416234,             "isa_cst",
       1416232,              "ic_cst",
       1464783,      "incc_brasil_di",
       1465235,         "incc_brasil",
       1464331,      "incc_brasil_10",
       1000379,    "incc_1o_decendio",
       1000366,    "incc_2o_decendio",
       1000370,                "incc",
       1481532,             "nuci_sa",
       1006982,                 "icc",
       1006983,             "isa_icc",
       1006984,              "ie_icc"
)
# fmt: skip
fgv_dict <- tibble::tibble(
  id_series = 1:19,
  code_series = c(
    1463201, 1463202, 1463203, 1463204, 1463205, 1428409, 1416233, 1416234, 1416232,
    1464783, 1465235, 1464331, 1000379, 1000366, 1000370, 1481532, 1006982, 1006983,
    1006984
  ),
  name_series = c(
    "\u00cdndice de Varia\u00e7\u00e3o de Alugu\u00e9is Residenciais (IVAR) - M\u00e9dia Nacional",
    "\u00cdndice de Varia\u00e7\u00e3o de Alugu\u00e9is Residenciais (IVAR) - S\u00e3o Paulo",
    "\u00cdndice de Varia\u00e7\u00e3o de Alugu\u00e9is Residenciais (IVAR) - Rio de Janeiro",
    "\u00cdndice de Varia\u00e7\u00e3o de Alugu\u00e9is Residenciais (IVAR) - Belo Horizonte",
    "\u00cdndice de Varia\u00e7\u00e3o de Alugu\u00e9is Residenciais (IVAR) - Porto Alegre",
    "Sondagem da Constru\u00e7\u00e3o \u2013 N\u00edvel de Utiliza\u00e7\u00e3o da Capacidade Instalada sem ajuste sazonal",
    "IE-CST Com ajuste Sazonal - \u00cdndice de Expectativas da Constru\u00e7\u00e3o",
    "ISA-CST Com ajuste Sazonal - \u00cdndice da Situa\u00e7\u00e3o Atual da Constru\u00e7\u00e3o",
    "ICST Com ajuste Sazonal - \u00cdndice de Confian\u00e7a da Constru\u00e7\u00e3o",
    "INCC - Brasil - DI",
    "INCC - Brasil",
    "INCC - Brasil-10",
    "INCC - 1o Decendio",
    "INCC - 2o Decendio",
    "INCC - Fechamento Mensal",
    "Sondagem da Constru\u00e7\u00e3o \u2013 N\u00edvel de Utiliza\u00e7\u00e3o da Capacidade Instalada com ajuste sazonal",
    "\u00cdndice de Confian\u00e7a do Consumidor com Ajuste Sazonal",
    "\u00cdndice de Confian\u00e7a do Consumidor - Situa\u00e7\u00e3o Presente com Ajuste Sazonal",
    "\u00cdndice de Confian\u00e7a do Consumidor - Expectativas com Ajuste Sazonal"
  ),
  source = c(
    "FGV", "FGV", "FGV", "FGV", "FGV", "FGV", "FGV-SONDA", "FGV-SONDA", "FGV-SONDA",
    "FGV-INCC", "FGV-INCC", "FGV-INCC", "FGV-INCC", "FGV-INCC", "FGV-INCC", "FGV",
    "FGV-SONDA", "FGV-SONDA", "FGV-SONDA"
  ),
  unit = c(
    "Indice", "Indice", "Indice", "Indice", "Indice", "Percentual", "Indicador",
    "Indicador", "Indicador", "\u00cdndice", "\u00cdndice", "\u00cdndice", "Percentual",
    "Percentual", "Percentual", "Percentual", "Indicador", "Indicador", "Indicador"
  )
)
