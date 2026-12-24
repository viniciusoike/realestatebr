#' Get Dataset
#'
#' Unified interface for accessing all realestatebr datasets. Resolves data
#' from the package's GitHub release assets when possible (fast, pre-processed,
#' updated weekly by CI) and falls back to a fresh download from the original
#' source. Repeated calls within one R session are served from an in-memory
#' memo to avoid redundant network traffic.
#'
#' @importFrom cli cli_inform cli_warn cli_abort
#' @importFrom yaml read_yaml
#' @importFrom tibble tibble
#'
#' @param name Character. Dataset name (see \code{\link{list_datasets}} for
#'   options). Each dataset has its own help topic documenting tables and
#'   columns: \link{abecip}, \link{abrainc}, \link{bcb_realestate},
#'   \link{bcb_series}, \link{cement}, \link{fgv_ibre}, \link{paic},
#'   \link{pnad_housing}, \link{pim_pf_construction}, \link{rppi},
#'   \link{rppi_bis}, \link{secovi}, \link{siconfi_taxes}, and \link{sinapi}.
#' @param table Character. Table within a multi-table dataset; see
#'   \code{\link{list_datasets}} for the tables of each dataset. `NULL` returns
#'   the dataset's default table. `"all"` returns every table, as a named list
#'   for most datasets and as one combined tibble for datasets that already
#'   stack their tables, such as `bcb_series`, `bcb_realestate`, `rppi`, and
#'   `secovi`.
#' @param source Character. Data source preference:
#'   \describe{
#'     \item{"auto"}{Use the in-session memo if available, otherwise GitHub releases, otherwise fresh download (default).}
#'     \item{"github"}{Pre-processed asset from the package's GitHub release.}
#'     \item{"fresh"}{Fresh download from the original source. Not available
#'       for data served only from the release, such as \link{secovi}.}
#'   }
#'   Use \code{\link{clear_session_cache}} to drop the in-session memo.
#' @param date_start,date_end Optional first and last dates to retain, as a
#'   `Date` or a `"YYYY-MM-DD"` string. They filter the `date` column after the
#'   dataset is loaded. Datasets without a `date` column, such as annual tables
#'   indexed by `year`, raise an error.
#' @param quiet Logical. If `TRUE`, suppresses informational messages. Errors
#'   and warnings are still shown.
#' @param ... Additional arguments passed to the internal function when a
#'   fresh download is required. Retained for compatibility with the 1.0.1
#'   interface.
#'
#' @return A tibble or named list, depending on the dataset. Use
#'   \code{\link{get_dataset_info}} to inspect the expected structure.
#'
#' @details
#' To restrict a time series to a date window, use `date_start` and `date_end`
#' or filter the returned `date` column with \code{dplyr::filter()}.
#'
#' @examplesIf interactive()
#' abecip_data <- get_dataset("abecip")
#'
#' sbpe_data <- get_dataset("abecip", table = "sbpe")
#'
#' bcb_data <- get_dataset("bcb_series", quiet = TRUE)
#'
#' bcb_recent <- get_dataset(
#'   "bcb_series",
#'   date_start = as.Date("2020-01-01")
#' )
#'
#' @seealso [query_dataset()] for large relational datasets,
#'   \code{\link{list_datasets}} for available datasets,
#'   \code{\link{get_dataset_info}} for dataset details,
#'   \code{\link{clear_session_cache}} to drop the in-session memo.
#'   For table and column documentation of each dataset, see the dataset
#'   help topics: \link{abecip}, \link{abrainc}, \link{bcb_realestate},
#'   \link{bcb_series}, \link{cement}, \link{fgv_ibre}, \link{paic},
#'   \link{pnad_housing}, \link{pim_pf_construction}, \link{rppi},
#'   \link{rppi_bis}, \link{secovi}, \link{siconfi_taxes}, and \link{sinapi}.
#'
#' @export
get_dataset <- function(
  name,
  table = NULL,
  source = "auto",
  date_start = NULL,
  date_end = NULL,
  quiet = FALSE,
  ...
) {
  if (!rlang::is_string(name) || !nzchar(name)) {
    cli::cli_abort("{.arg name} must be a single dataset name.")
  }
  if (!is.null(table) && (!rlang::is_string(table) || !nzchar(table))) {
    cli::cli_abort("{.arg table} must be a single table name or `NULL`.")
  }
  sources <- c("auto", "github", "fresh")
  if (!is.null(source) && !rlang::is_string(source)) {
    cli::cli_abort("{.arg source} must be one of {.or {.val {sources}}}.")
  }
  # match.arg() keeps the 1.2.0 behaviour: NULL means "auto" and unambiguous
  # prefixes such as "f" are accepted.
  source <- tryCatch(
    match.arg(source, choices = sources),
    error = function(cnd) {
      cli::cli_abort("{.arg source} must be one of {.or {.val {sources}}}.")
    }
  )

  date_start <- normalize_dataset_date(date_start, "date_start")
  date_end <- normalize_dataset_date(date_end, "date_end")

  if (!is.null(date_start) && !is.null(date_end) && date_start > date_end) {
    cli::cli_abort("{.arg date_start} must be on or before {.arg date_end}.")
  }

  if ("cached" %in% names(list(...))) {
    cli::cli_abort("unused argument {.arg cached}")
  }

  if (!rlang::is_bool(quiet)) {
    cli::cli_abort("{.arg quiet} must be `TRUE` or `FALSE`.")
  }

  registry <- load_dataset_registry()
  if (!name %in% names(registry$datasets)) {
    materialized <- vapply(
      registry$datasets,
      \(dataset) {
        !identical(dataset$status, "hidden") &&
          identical(dataset$access_mode %||% "materialized", "materialized")
      },
      logical(1)
    )
    available <- paste(
      sort(names(registry$datasets)[materialized]),
      collapse = ", "
    )
    cli::cli_abort("Dataset '{name}' not found. Available: {available}")
  }

  dataset_info <- registry$datasets[[name]]

  if (!is.null(dataset_info$status) && dataset_info$status == "hidden") {
    cli::cli_abort(c(
      "Dataset {.val {name}} is not available in this version.",
      "i" = "The remote data snapshot has not been published."
    ))
  }

  access_mode <- dataset_info$access_mode %||% "materialized"
  if (access_mode != "materialized") {
    cli::cli_abort(c(
      "Dataset {.val {name}} uses lazy query access.",
      "i" = "Use {.code query_dataset(\"{name}\")} instead."
    ))
  }

  table_info <- validate_and_resolve_table(name, dataset_info, table)
  resolved_table <- table_info$resolved_table

  if (source == "auto") {
    result <- get_dataset_with_fallback(
      name,
      dataset_info,
      resolved_table,
      quiet,
      ...
    )
  } else {
    result <- get_dataset_from_source(
      name,
      dataset_info,
      source,
      resolved_table,
      quiet,
      ...
    )
  }

  data <- filter_dataset_date_range(result$data, date_start, date_end)

  if (!is.null(data) && !quiet) {
    show_import_message(name, table_info, result$tier)

    frozen_reason <- dataset_info$frozen_reason %||%
      if (!is.null(resolved_table)) {
        dataset_info$categories[[resolved_table]]$frozen_reason
      }
    if (!is.null(frozen_reason)) {
      cli::cli_inform(c("!" = "{frozen_reason}"))
    }
  }

  return(data)
}

#' Get Dataset with Fallback Strategy
#'
#' Auto strategy: in-session memo -> GitHub release -> fresh download.
#'
#' @return A list with elements `data` and `tier`, where `tier` names the
#'   source that served the data.
#' @keywords internal
get_dataset_with_fallback <- function(
  name,
  dataset_info,
  table,
  quiet,
  ...
) {
  memoed <- memo_get(memo_key(name, table))
  if (!is.null(memoed)) {
    return(list(data = memoed, tier = "memo"))
  }

  errors <- list()
  cache_only <- get_cache_only_entry(dataset_info, table)

  result <- rlang::try_fetch(
    get_dataset_from_source(
      name,
      dataset_info,
      "github",
      table,
      quiet,
      ...
    ),
    error = function(cnd) {
      errors$github <<- cnd$message
      if (!quiet && is.null(cache_only)) {
        cli::cli_warn(
          "GitHub release unavailable for {name}, downloading from the
           original source."
        )
      }
      NULL
    }
  )

  if (!is.null(result$data)) {
    return(result)
  }

  # Cache-only data is never rebuilt from the source: the release snapshot
  # is the only delivery, so no source='fresh' advice here either.
  if (!is.null(cache_only)) {
    abort_cache_only(
      name,
      table,
      cache_only,
      advice = "Update the package or retry later.",
      github_error = errors$github %||% "Not attempted"
    )
  }

  result <- rlang::try_fetch(
    get_dataset_from_source(
      name,
      dataset_info,
      "fresh",
      table,
      quiet,
      ...
    ),
    error = function(cnd) {
      errors$fresh <<- cnd$message
      if (!quiet) {
        cli::cli_warn("Fresh download failed: {cnd$message}")
      }
      NULL
    }
  )

  if (!is.null(result$data)) {
    return(result)
  }

  cli::cli_abort(paste(
    "All data sources failed for dataset '{name}':",
    "- GitHub release: {errors$github %||% 'Not attempted'}",
    "- Fresh download: {errors$fresh %||% 'Not attempted'}",
    "",
    "Troubleshooting:",
    "1. Check your internet connection",
    "2. Try source='fresh' to force a fresh download",
    "3. Check dataset availability with list_datasets()",
    sep = "\n"
  ))
}

#' Get Dataset from Specific Source
#'
#' @return A list with elements `data` and `tier`.
#' @keywords internal
get_dataset_from_source <- function(
  name,
  dataset_info,
  source,
  table,
  quiet,
  ...
) {
  data <- switch(
    source,
    "github" = get_from_github_cache(name, dataset_info, table, quiet),
    "fresh" = get_from_internal_function(
      name,
      dataset_info,
      table,
      quiet,
      ...
    )
  )

  if (!is.null(data)) {
    memo_set(memo_key(name, table), data)
  }

  return(list(data = data, tier = source))
}

#' Get Data from GitHub Release Cache
#'
#' Downloads the appropriate asset into a tempfile and returns the
#' deserialised object, applying table filtering where applicable.
#'
#' @keywords internal
get_from_github_cache <- function(name, dataset_info, table, quiet = FALSE) {
  cached_files <- dataset_info$cached_file
  if (
    identical(table, "all") &&
      is.list(cached_files) &&
      is.null(cached_files$all)
  ) {
    tables <- names(cached_files)
    return(stats::setNames(
      lapply(
        tables,
        \(table) get_from_github_cache(name, dataset_info, table, quiet)
      ),
      tables
    ))
  }

  cached_name <- get_cached_name(name, dataset_info, table)

  if (is.null(cached_name)) {
    cli::cli_abort("No GitHub release asset available for dataset '{name}'")
  }

  data <- fetch_github_release_asset(cached_name, quiet = quiet)

  if (is.null(data)) {
    cli::cli_abort(c(
      if (is.null(table)) {
        "Dataset '{name}' not found in GitHub release"
      } else {
        "Dataset '{name}' table '{table}' not found in GitHub release"
      },
      "i" = if (is.null(get_cache_only_entry(dataset_info, table))) {
        "Try source='fresh' to download from the original source"
      } else {
        "Update the package or retry later"
      }
    ))
  }

  data <- apply_table_filtering(data, name, table)

  return(data)
}

#' Get Data from Internal Function
#'
#' Calls dataset-specific internal functions for a fresh download from the
#' original source. Their step-by-step progress messages are suppressed
#' unless debug mode is on, since `get_dataset()` reports the source itself.
#'
#' @keywords internal
get_from_internal_function <- function(
  name,
  dataset_info,
  table,
  quiet = FALSE,
  ...
) {
  # Cache-only data has no fresh path at all: the fresh request must name
  # the reason and the release cache instead of a missing function.
  cache_only <- get_cache_only_entry(dataset_info, table)
  if (!is.null(cache_only)) {
    abort_cache_only(
      name,
      table,
      cache_only,
      advice = "Use the default source, {.code source = \"auto\"}."
    )
  }

  internal_function <- dataset_info$dataset_function

  if (is.null(internal_function) || internal_function == "") {
    cli::cli_abort(
      "No internal function available for fresh download of '{name}'"
    )
  }

  args <- list(...)
  args$quiet <- quiet || !is_debug_mode()

  if (internal_function == "get_rppi") {
    args$table <- table %||% "sale"
  } else if (!is.null(table)) {
    args$table <- table
  } else if (supports_table_all(internal_function)) {
    args$table <- "all"
  }

  func <- get(internal_function, mode = "function")
  data <- do.call(func, args)

  return(data)
}

#' Find the registry entry that makes a table cache-only
#'
#' `cache_only` applies to a whole dataset or to one of its tables. An entry
#' with a `frozen_reason` holds data that its source no longer updates; it is
#' not `cache_only` while the source file can still be downloaded.
#'
#' @return The dataset or table entry, or `NULL` when a fresh download exists.
#' @noRd
get_cache_only_entry <- function(dataset_info, table) {
  if (isTRUE(dataset_info$cache_only)) {
    return(dataset_info)
  }

  table_info <- if (!is.null(table)) dataset_info$categories[[table]]
  if (isTRUE(table_info$cache_only)) {
    return(table_info)
  }

  return(NULL)
}

#' Abort because a table is served only from the release cache
#'
#' @noRd
abort_cache_only <- function(
  name,
  table,
  cache_only,
  advice,
  github_error = NULL
) {
  reason <- cache_only$frozen_reason %||%
    "The data-raw pipeline builds it from files that are never in the
     repository."

  cli::cli_abort(
    c(
      if (is.null(table)) {
        "{name} is served only from the release cache."
      } else {
        "{name} table {.val {table}} is served only from the release cache."
      },
      "x" = if (!is.null(github_error)) "GitHub release: {github_error}",
      "i" = "{reason}",
      "i" = advice
    ),
    call = rlang::caller_env()
  )
}

#' Normalize a date filter supplied to `get_dataset()`.
#'
#' @noRd
normalize_dataset_date <- function(value, argument) {
  if (is.null(value)) {
    return(NULL)
  }

  if (length(value) != 1L || is.na(value)) {
    cli::cli_abort("{.arg {argument}} must be a single valid date.")
  }

  parsed <- if (inherits(value, "Date")) {
    value
  } else if (is.character(value) && grepl("^\\d{4}-\\d{2}-\\d{2}$", value)) {
    as.Date(value, format = "%Y-%m-%d")
  } else {
    as.Date(NA)
  }

  if (is.na(parsed)) {
    cli::cli_abort(
      "{.arg {argument}} must be a {.cls Date} or a {.val YYYY-MM-DD} string."
    )
  }

  return(parsed)
}

#' Apply a date range to materialized dataset output when possible.
#'
#' @noRd
filter_dataset_date_range <- function(
  data,
  date_start = NULL,
  date_end = NULL
) {
  if (is.null(date_start) && is.null(date_end)) {
    return(data)
  }

  if (is.data.frame(data) && "date" %in% names(data)) {
    data_date <- tryCatch(as.Date(data$date), error = function(error) NULL)

    if (is.null(data_date) || any(is.na(data_date) & !is.na(data$date))) {
      cli::cli_abort(
        "The dataset's date column must contain valid dates to apply a date filter."
      )
    }

    keep <- !is.na(data_date)
    if (!is.null(date_start)) {
      keep <- keep & data_date >= date_start
    }
    if (!is.null(date_end)) {
      keep <- keep & data_date <= date_end
    }

    data <- data[keep, , drop = FALSE]
    return(data)
  }

  if (is.data.frame(data)) {
    period <- intersect(c("year", "period"), names(data))
    cli::cli_abort(c(
      "This dataset has no {.field date} column, so {.arg date_start} and \\
       {.arg date_end} cannot be applied.",
      "i" = if (length(period) > 0L) {
        "Filter the {.field {period[[1]]}} column instead."
      }
    ))
  }

  if (is.list(data) && !is.data.frame(data)) {
    data <- lapply(
      data,
      filter_dataset_date_range,
      date_start = date_start,
      date_end = date_end
    )
  }

  return(data)
}

#' Apply Table Filtering to Loaded Dataset
#'
#' @keywords internal
apply_table_filtering <- function(data, name, table) {
  if (is.null(table) || table == "all") {
    return(data)
  }

  if (is.list(data) && !inherits(data, "data.frame")) {
    if (table %in% names(data)) {
      return(data[[table]])
    } else {
      available_tables <- paste(names(data), collapse = ", ")
      cli::cli_abort("Table '{table}' not found. Available: {available_tables}")
    }
  }

  if (name == "secovi" && "category" %in% names(data)) {
    valid_tables <- c("condo", "rent", "launch", "sale")
    if (table %in% valid_tables) {
      data <- dplyr::filter(data, .data$category == table)
      if (nrow(data) == 0) {
        cli::cli_abort("No data found for SECOVI table '{table}'")
      }
      return(data)
    } else {
      cli::cli_abort(
        "Invalid SECOVI table: '{table}'. Valid options: {paste(valid_tables, collapse = ', ')}"
      )
    }
  }

  if (name == "bcb_realestate" && "category" %in% names(data)) {
    category_mapping <- c(
      "accounting" = "contabil",
      "application" = "direcionamento",
      "indices" = "indices",
      "sources" = "fontes",
      "units" = "imoveis"
    )

    target_category <- category_mapping[[table]]
    if (!is.null(target_category)) {
      data <- dplyr::filter(data, .data$category == target_category)
      if (nrow(data) == 0) {
        cli::cli_abort("No data found for BCB Real Estate table '{table}'")
      }
      return(data)
    } else {
      valid_tables <- names(category_mapping)
      cli::cli_abort(
        "Invalid BCB Real Estate table: '{table}'. Valid options: {paste(valid_tables, collapse = ', ')}, all"
      )
    }
  }

  if (name == "bcb_series" && "code_bcb" %in% names(data)) {
    valid_tables <- c("core", "primary", "secondary", "tertiary", "full")

    if (table %in% valid_tables) {
      codes_bcb <- resolve_bcb_hierarchy(table)
      data <- dplyr::filter(data, .data$code_bcb %in% codes_bcb)

      cols_select <- c("date", "code_bcb", "name_simplified", "value")
      cols_present <- intersect(cols_select, names(data))
      data <- dplyr::select(data, dplyr::all_of(cols_present))

      if (nrow(data) == 0) {
        cli::cli_abort("No data found for BCB Series table '{table}'")
      }
      return(data)
    } else {
      cli::cli_abort(
        "Invalid BCB Series table: '{table}'. Valid options: {paste(valid_tables, collapse = ', ')}, all"
      )
    }
  }

  return(data)
}

#' Build Memo Key for Dataset + Table
#'
#' @keywords internal
memo_key <- function(name, table) {
  paste(name, table %||% "_default_", sep = ":")
}

#' Get Cached Asset Stem for Dataset
#'
#' Maps a dataset name (and optional table) to the asset stem used in GitHub
#' releases — i.e. the file name without extension.
#'
#' @keywords internal
get_cached_name <- function(name, dataset_info, table = NULL) {
  cached_file <- dataset_info$cached_file

  if (!is.null(cached_file)) {
    if (is.character(cached_file)) {
      return(gsub("\\.(rds|csv\\.gz)$", "", basename(cached_file)))
    } else if (is.list(cached_file)) {
      if (!is.null(table) && table %in% names(cached_file)) {
        selected_file <- cached_file[[table]]
        return(gsub("\\.(rds|csv\\.gz)$", "", basename(selected_file)))
      }
      if (
        !is.null(table) && (table == "all" || !table %in% names(cached_file))
      ) {
        return(NULL)
      }
      first_file <- cached_file[[1]]
      return(gsub("\\.(rds|csv\\.gz)$", "", basename(first_file)))
    }
  }

  name_mapping <- list(
    "abecip" = "abecip",
    "abrainc_indicators" = "abrainc",
    "bcb_realestate" = "bcb_realestate",
    "secovi" = "secovi_sp",
    "rppi_bis" = "bis_selected",
    "rppi" = if (
      !is.null(table) &&
        table %in%
          c("fipezap", "igmi", "ivgr", "iqa", "iqaiw", "ivar", "secovi_sp")
    ) {
      switch(
        table,
        "fipezap" = "rppi_fipe",
        "igmi" = "rppi_igmi",
        "ivgr" = "rppi_ivgr",
        "iqa" = "rppi_iqa",
        "iqaiw" = "rppi_iqaiw",
        "ivar" = "rppi_ivar",
        "secovi_sp" = "rppi_secovi_sp"
      )
    } else {
      "rppi_fipe"
    },
    "bcb_series" = "bcb_series",
    "b3_stocks" = "b3_stocks",
    "fgv_ibre" = "fgv_ibre"
  )

  return(name_mapping[[name]])
}

#' Check if Internal Function Supports table="all"
#'
#' @keywords internal
supports_table_all <- function(func_name) {
  functions_with_table <- c(
    "get_abecip_indicators",
    "get_abrainc_indicators",
    "get_bcb_realestate",
    "get_rppi_bis",
    "get_bcb_series",
    "get_fgv_ibre",
    "get_paic",
    "get_pnad_housing"
  )

  return(func_name %in% functions_with_table)
}

#' Get Available Tables from Dataset Info
#'
#' @keywords internal
get_available_tables <- function(dataset_info) {
  categories <- dataset_info$categories
  if (is.null(categories)) {
    return(NULL)
  }
  return(names(categories))
}

#' Validate and Resolve Table Parameter
#'
#' @keywords internal
validate_and_resolve_table <- function(name, dataset_info, table = NULL) {
  available_tables <- get_available_tables(dataset_info)

  if (is.null(available_tables)) {
    if (!is.null(table)) {
      cli::cli_warn(
        "Dataset '{name}' has only one table. Ignoring table parameter."
      )
    }
    return(list(
      resolved_table = NULL,
      available_tables = NULL,
      is_default = TRUE
    ))
  }

  if (is.null(table)) {
    if (!is.null(dataset_info$default_table)) {
      resolved_table <- dataset_info$default_table
    } else {
      resolved_table <- available_tables[1]
    }
    return(list(
      resolved_table = resolved_table,
      available_tables = available_tables,
      is_default = TRUE
    ))
  }

  if (table != "all" && !table %in% available_tables) {
    available_str <- paste(available_tables, collapse = "', '")
    cli::cli_abort(
      "Invalid table '{table}' for dataset '{name}'. Available tables: '{available_str}', 'all'."
    )
  }

  return(list(
    resolved_table = table,
    available_tables = available_tables,
    is_default = FALSE
  ))
}

#' Show Dataset Import Message
#'
#' Reports the dataset, the table served, and the source that answered, in a
#' single message. Datasets resolved to their default table also list the
#' other tables available.
#'
#' @param tier Character. One of "memo", "github", or "fresh".
#' @keywords internal
show_import_message <- function(name, table_info, tier) {
  origin <- switch(
    tier,
    "memo" = "the session cache",
    "github" = "GitHub releases",
    "fresh" = "the original source"
  )

  imported_table <- table_info$resolved_table

  if (is.null(table_info$available_tables)) {
    cli::cli_inform("Loaded {name} from {origin}.")
    return(invisible())
  }

  msg <- "Loaded {name} table {.val {imported_table}} from {origin}."

  if (!table_info$is_default) {
    cli::cli_inform(msg)
    return(invisible())
  }

  other_tables <- setdiff(table_info$available_tables, imported_table)

  if (length(other_tables) == 0) {
    cli::cli_inform(msg)
    return(invisible())
  }

  cli::cli_inform(c(msg, "*" = "Other tables: {.val {other_tables}}."))

  return(invisible())
}
