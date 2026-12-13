# Discover MCMV source files ----
#
# The Ministry dates each release's file names irregularly, and those dates
# differ from the ones inside the files. Discovery therefore matches name
# prefixes on the landing page and reads the snapshot version from the data,
# never from the file name.

mcmv_landing_url <- paste0(
  "https://www.gov.br/cidades/pt-br/acesso-a-informacao/acoes-e-programas/",
  "habitacao/programa-minha-casa-minha-vida/",
  "bases-de-dados-do-programa-minha-casa-minha-vida"
)

mcmv_source_prefixes <- c(
  financing = "view_dados_abertos_fgts_analitico_",
  financing_summary = "view_dados_abertos_fgts_sintetico_",
  subsidized_projects = "view_dados_abertos_ogu_"
)

# Page links ----

discover_mcmv_sources <- function(html, base_url = mcmv_landing_url) {
  page <- xml2::read_html(paste(html, collapse = "\n"))
  hrefs <- xml2::xml_attr(xml2::xml_find_all(page, "//a[@href]"), "href")
  hrefs <- unique(xml2::url_absolute(trimws(hrefs), base_url))
  file_names <- basename(sub("[?#].*$", "", hrefs))

  urls <- vapply(
    names(mcmv_source_prefixes),
    function(table) {
      pattern <- paste0(
        "^",
        mcmv_source_prefixes[[table]],
        ".+[.](csv|zip|rar)$"
      )
      matched <- grepl(pattern, file_names, ignore.case = TRUE)
      found <- hrefs[matched]
      if (length(found) == 0L) {
        cli::cli_abort(c(
          "Found no {.val {table}} file on the MCMV page.",
          "i" = "Links searched for the prefix {.val {mcmv_source_prefixes[[table]]}}."
        ))
      }
      if (length(found) == 1L) {
        return(found)
      }
      return(newest_mcmv_vintage(found, file_names[matched], table))
    },
    character(1)
  )
  return(urls)
}

# The page keeps older releases next to the current one. File names carry the
# release date as the first eight digits after the prefix, so the newest date
# wins. Older files may share a date. Undated names, or two files sharing the
# newest date, abort, because picking one would be a guess.
newest_mcmv_vintage <- function(urls, file_names, table) {
  prefix <- mcmv_source_prefixes[[table]]
  stamp <- substr(file_names, nchar(prefix) + 1L, nchar(prefix) + 8L)
  stamp[!grepl("^[0-9]{8}$", stamp)] <- NA
  dates <- as.Date(stamp, format = "%Y%m%d")
  newest <- which(dates == max(dates))
  if (anyNA(dates) || length(newest) != 1L) {
    cli::cli_abort(c(
      "Found {length(urls)} {.val {table}} files on the MCMV page and cannot tell which is newest.",
      "i" = "Each file name must start with a YYYYMMDD date after {.val {prefix}}, and only one file may carry the newest date.",
      stats::setNames(urls, rep("*", length(urls)))
    ))
  }
  cli::cli_warn(c(
    "Found {length(urls)} {.val {table}} files on the MCMV page; using the newest, {.file {file_names[[newest]]}}.",
    "i" = "Ignored: {.file {file_names[-newest]}}."
  ))
  return(urls[[newest]])
}

# Change detection ----

mcmv_sources_changed <- function(urls, manifest) {
  if (is.null(manifest)) {
    return(TRUE)
  }
  published <- vapply(
    names(urls),
    function(table) {
      url <- manifest$source$files[[table]]$url
      if (is.null(url)) NA_character_ else url
    },
    character(1)
  )
  return(!identical(unname(published), unname(urls)))
}

mcmv_get <- function(url) httr::GET(url)

read_mcmv_manifest <- function(latest_url) {
  read_json <- function(url, missing_ok = FALSE) {
    response <- mcmv_get(url)
    if (missing_ok && httr::status_code(response) == 404L) {
      return(NULL)
    }
    httr::stop_for_status(response)
    return(jsonlite::fromJSON(
      httr::content(response, as = "text", encoding = "UTF-8"),
      simplifyVector = FALSE
    ))
  }

  latest <- read_json(latest_url, missing_ok = TRUE)
  if (is.null(latest)) {
    cli::cli_inform("No published MCMV snapshot found at {.url {latest_url}}.")
    return(NULL)
  }
  manifest_url <- latest$manifest_url
  if (
    !is.character(manifest_url) ||
      length(manifest_url) != 1L ||
      is.na(manifest_url) ||
      !nzchar(manifest_url)
  ) {
    cli::cli_abort("MCMV latest pointer has no valid {.field manifest_url}.")
  }
  manifest <- read_json(manifest_url)
  files <- manifest$source$files
  if (
    !is.list(files) ||
      !all(vapply(
        names(mcmv_source_prefixes),
        function(table) {
          url <- files[[table]]$url
          is.character(url) && length(url) == 1L && !is.na(url) && nzchar(url)
        },
        logical(1)
      ))
  ) {
    cli::cli_abort("MCMV manifest has invalid {.field source.files} URLs.")
  }
  return(manifest)
}

# Snapshot version ----

mcmv_reference_version <- function(path) {
  lines <- read_mcmv_head(path)
  # Releases differ in encoding. The field needed here is ASCII, so reading
  # everything as Latin-1 is safe.
  fields <- lapply(iconv(lines, "latin1", "UTF-8"), function(line) {
    return(scan(
      text = line,
      what = "",
      sep = ";",
      quote = "\"",
      quiet = TRUE,
      encoding = "UTF-8"
    ))
  })
  header <- fields[[1]]
  # The version is logged publicly. A shifted row could put a birth date there.
  if (length(fields[[2]]) != length(header)) {
    cli::cli_abort("The first row of {.path {path}} does not match its columns.")
  }
  value <- fields[[2]][match("data_referencia", header)]
  if (is.na(value)) {
    cli::cli_abort("{.path {path}} has no {.field data_referencia} column.")
  }
  version <- sub("^(\\d{2})/(\\d{2})/(\\d{4})$", "\\3-\\2-\\1", value)
  reference <- as.Date(version, format = "%Y-%m-%d")
  if (is.na(reference) || !grepl("^\\d{4}-\\d{2}-\\d{2}$", version)) {
    cli::cli_abort(
      "Expected {.field data_referencia} as DD/MM/YYYY or YYYY-MM-DD."
    )
  }
  return(version)
}

read_mcmv_head <- function(path) {
  extension <- tolower(tools::file_ext(path))
  if (extension == "csv") {
    lines <- readLines(path, n = 2L, warn = FALSE)
  } else if (extension %in% c("zip", "rar")) {
    if (!nzchar(Sys.which("bsdtar"))) {
      cli::cli_abort("Install bsdtar to read MCMV archives.")
    }
    con <- pipe(paste("bsdtar -xOf", shQuote(path)), open = "r")
    on.exit(close(con), add = TRUE)
    lines <- readLines(con, n = 2L, warn = FALSE)
  } else {
    cli::cli_abort("Expected a CSV, ZIP, or RAR file, not {.path {path}}.")
  }
  if (length(lines) < 2L) {
    cli::cli_abort("{.path {path}} has no data rows.")
  }
  return(lines)
}
