#' Download macroeconomic time-series from BCB
#'
#' @details
#' Downloads macroeconomic time series from BCB. Series are organized by
#' relevance to the Brazilian real estate market using a four-level hierarchy.
#' The default ("core") returns the 40 most directly relevant series covering
#' real estate credit concession, interest rates, and delinquency. Use broader
#' levels to include macroeconomic context series.
#'
#' Each series is downloaded in full, from its first published observation to
#' the present. Filter the returned `date` column to restrict the window.
#'
#' @param table Character. Hierarchy level to return:
#'   \describe{
#'     \item{"core"}{Core real estate credit series (default, ~40 series).}
#'     \item{"primary"}{Core plus key macro series such as inflation rate (~59 series).}
#'     \item{"secondary"}{Primary plus broader macro context such as GDP, unemployment (~111 series).}
#'     \item{"tertiary"}{All series including less relevant and discontinued ones (~143 series).}
#'     \item{"full"}{Equivalent to "tertiary". Returns all available series.}
#'   }
#' @param quiet Logical. If `TRUE`, suppresses progress messages.
#' @param max_retries Integer. Maximum retry attempts for failed API calls.
#'   Defaults to 3.
#'
#' @source Brazilian Central Bank (BCB) Time Series Management System (SGS)
#' @return A 4-column `tibble` with columns `date`, `code_bcb`,
#'   `name_simplified`, and `value`. Series metadata is available in
#'   \code{\link{bcb_metadata}}.
#'
#' @importFrom cli cli_inform cli_warn cli_abort
#' @importFrom dplyr rename select left_join filter pull bind_rows join_by
#' @importFrom purrr map possibly compact map_lgl
#' @importFrom rlang try_fetch
#' @keywords internal
get_bcb_series <- function(
  table = "core",
  quiet = FALSE,
  max_retries = 3L
) {
  hierarchy_levels <- c("core", "primary", "secondary", "tertiary", "full")
  validate_dataset_params(
    table,
    hierarchy_levels,
    quiet,
    max_retries,
    allow_all = TRUE
  )

  codes_bcb <- resolve_bcb_hierarchy(table)

  if (!quiet) {
    cli::cli_inform(
      "Selected {length(codes_bcb)} BCB series (table: {.val {table}})"
    )
  }

  if (!quiet) {
    cli::cli_inform("Downloading BCB series from API...")
  }

  bcb_series <- download_bcb_series(
    codes_bcb = codes_bcb,
    quiet = quiet,
    max_retries = max_retries
  )

  cols_select <- c("date", "code_bcb", "name_simplified", "value")

  bcb_series <- dplyr::left_join(
    bcb_series,
    realestatebr::bcb_metadata,
    by = dplyr::join_by(code_bcb)
  )
  bcb_series <- dplyr::select(bcb_series, dplyr::all_of(cols_select))

  bcb_series <- attach_dataset_metadata(
    bcb_series,
    source = "web",
    category = table,
    extra_info = list(series_count = length(codes_bcb))
  )

  if (!quiet) {
    cli::cli_inform(
      "Successfully downloaded {nrow(bcb_series)} observations"
    )
  }

  return(bcb_series)
}

# Resolve BCB Hierarchy -------------------------------------------------------

#' Resolve BCB Hierarchy Level to Series Codes
#'
#' Maps a hierarchy level name to a vector of BCB series codes. The levels
#' are cumulative: "primary" includes all "core" series, "secondary" includes
#' all "primary" series, and so on.
#'
#' @param table Character. One of "core", "primary", "secondary", "tertiary",
#'   "full", or "all".
#' @return Integer vector of BCB series codes.
#' @keywords internal
resolve_bcb_hierarchy <- function(table) {
  hierarchy_map <- c(
    "core" = 1L,
    "primary" = 2L,
    "secondary" = 3L,
    "tertiary" = 4L,
    "full" = 4L,
    "all" = 4L
  )

  max_level <- hierarchy_map[[table]]

  codes_bcb <- realestatebr::bcb_metadata |>
    dplyr::filter(.data$hierarchy <= max_level) |>
    dplyr::pull(.data$code_bcb)

  return(codes_bcb)
}

# SGS API ---------------------------------------------------------------------

# Fallback start date for series with no recorded first observation.
BCB_SERIES_FLOOR <- as.Date("1980-01-01")

# Seconds to wait before each request, to stay clear of API rate limits.
SGS_PAUSE <- 1.5

#' Fetch a Single Series from the BCB SGS API
#'
#' SGS rejects requests covering more than ten years of a daily series, so the
#' full history is requested in windows. A window that still fails after the
#' retries raises an error, because returning the remaining windows would
#' silently shorten the series.
#'
#' @param code Numeric. BCB series code.
#' @param first_date Date. First period to request.
#' @param max_retries Integer. Maximum retry attempts per window.
#' @param quiet Logical. If `TRUE`, suppresses retry warnings.
#'
#' @return A tibble with columns `date`, `value`, and `code_bcb`.
#' @keywords internal
fetch_sgs_series <- function(
  code,
  first_date,
  max_retries = 3L,
  quiet = TRUE
) {
  windows <- sgs_windows(first_date, Sys.Date())

  results <- lapply(seq_len(nrow(windows)), function(i) {
    start <- windows$start[i]
    end <- windows$end[i]
    download_with_retry(
      fn = function() request_sgs_window(code, start, end),
      max_retries = max_retries,
      quiet = quiet,
      desc = paste0("BCB series ", code, " (", start, " to ", end, ")")
    )
  })

  series <- dplyr::bind_rows(results) |>
    dplyr::distinct() |>
    dplyr::mutate(code_bcb = code)

  if (nrow(series) == 0) {
    cli::cli_abort("BCB series {code} returned no observations.")
  }

  return(series)
}

#' Split a Period into Windows the SGS API Accepts
#'
#' @param first_date,last_date Date. Limits of the period.
#'
#' @return A tibble with columns `start` and `end`, one row per window.
#' @keywords internal
sgs_windows <- function(first_date, last_date) {
  start <- seq(first_date, last_date, by = "10 years")
  end <- c(start[-1] - 1, last_date)

  return(tibble::tibble(start = start, end = end))
}

#' Request One Window of a BCB Series
#'
#' SGS answers 404 with "Value(s) not found" when a window has no observations,
#' which happens on every run for discontinued series. Any other failure,
#' including a 404 from the gateway or an observation that cannot be parsed,
#' raises an error.
#'
#' @param code Numeric. BCB series code.
#' @param start,end Date. Limits of the window.
#'
#' @return A tibble with columns `date` and `value`, empty when the window has
#'   no observations.
#' @keywords internal
request_sgs_window <- function(code, start, end) {
  Sys.sleep(SGS_PAUSE)
  response <- httr::GET(
    paste0("https://api.bcb.gov.br/dados/serie/bcdata.sgs.", code, "/dados"),
    query = list(
      formato = "json",
      dataInicial = format(start, "%d/%m/%Y"),
      dataFinal = format(end, "%d/%m/%Y")
    ),
    httr::user_agent("realestatebr R package"),
    httr::timeout(60)
  )
  text <- httr::content(response, as = "text", encoding = "UTF-8")

  if (
    httr::status_code(response) == 404 &&
      grepl("Value(s) not found", text, fixed = TRUE)
  ) {
    return(tibble::tibble(date = as.Date(character()), value = numeric()))
  }
  httr::stop_for_status(response)

  observations <- jsonlite::fromJSON(text)
  if (!all(c("data", "valor") %in% names(observations))) {
    cli::cli_abort("The BCB API returned an unexpected response.")
  }

  date <- as.Date(observations$data, "%d/%m/%Y")
  value <- suppressWarnings(as.numeric(observations$valor))
  # An empty value is a missing observation, unlike text that fails to parse
  has_value <- !is.na(observations$valor) & observations$valor != ""
  if (anyNA(date) || anyNA(value[has_value])) {
    cli::cli_abort("The BCB API returned a date or value that is not valid.")
  }

  return(tibble::tibble(date = date, value = value))
}

#' Look Up the First Observation Date of a Series
#'
#' Reads `first_value` from \code{\link{bcb_metadata}} so each series is
#' requested from its own start rather than a shared floor.
#'
#' @param code Numeric. BCB series code.
#'
#' @return A `Date`.
#' @keywords internal
bcb_series_first_date <- function(code) {
  metadata <- realestatebr::bcb_metadata
  first_date <- metadata$first_value[metadata$code_bcb == code]

  if (length(first_date) != 1 || is.na(first_date)) {
    return(BCB_SERIES_FLOOR)
  }

  return(first_date)
}

# Download BCB Series ---------------------------------------------------------

#' Download BCB Series Data
#'
#' Uses `purrr::possibly()` to collect failures without aborting, then reports
#' any failed series after the full map completes.
#'
#' @param codes_bcb Vector of BCB series codes.
#' @param quiet Logical controlling messages.
#' @param max_retries Maximum number of retry attempts per request.
#'
#' @return A long-format tibble with columns `date`, `value`, and `code_bcb`.
#' @keywords internal
download_bcb_series <- function(
  codes_bcb,
  quiet,
  max_retries
) {
  safe_get <- purrr::possibly(
    function(code) {
      fetch_sgs_series(code, bcb_series_first_date(code), max_retries)
    },
    otherwise = NULL
  )

  results <- purrr::map(codes_bcb, function(code) {
    cli_debug("Downloading series {code}...")
    safe_get(code)
  })

  failed_codes <- codes_bcb[purrr::map_lgl(results, is.null)]

  if (length(failed_codes) > 0) {
    cli::cli_warn(c(
      "Failed to download {length(failed_codes)} series after {max_retries + 1} attempts",
      "x" = "Failed series codes: {paste(failed_codes, collapse = ', ')}",
      "i" = "Returning {length(codes_bcb) - length(failed_codes)}/{length(codes_bcb)} successful series"
    ))
  }

  successful <- purrr::compact(results)

  if (length(successful) == 0) {
    cli::cli_abort(c(
      "Failed to download ANY BCB series data",
      "x" = "All {length(codes_bcb)} series failed",
      "i" = "Check your internet connection and BCB API status"
    ))
  }

  combined <- dplyr::bind_rows(successful)

  if (!quiet) {
    cli::cli_inform(
      "Successfully downloaded {length(successful)}/{length(codes_bcb)} series"
    )
  }

  return(combined)
}
