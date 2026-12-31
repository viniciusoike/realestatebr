# Extend the SECOVI-SP launch and sale series with the monthly reports ----

# SECOVI-SP retired the pages behind get_dataset("secovi"), but its monthly
# market report (Pesquisa do Mercado Imobiliario, PMI) prints the same figures.
# See data-raw/secovi/README.md for how to run and publish.

# Reports ----

# Public posts on secovi.com.br link to these files. Editions from October 2026
# onwards are for SECOVI-SP members, so they are not listed here.
secovi_reports <- tibble::tribble(
  ~month    , ~path                    , ~sha256                                                            ,
  "2026-01" , "2026/03/202601-pmi.pdf" , "eae587b5edf2b823624066b767258b6feb3ec58e7528572313f3cf0da86c610b" ,
  "2026-02" , "2026/04/202602-pmi.pdf" , "6f29e6ec4611ad049e5087346f5225f997e91914f3b2491734e6d5fcca999da0" ,
  "2026-03" , "2026/05/202603-pmi.pdf" , "459f532c5a5eabd5d0f8e3a8df5e98f7c6268a243e5bb66e8c692b7bfbf29cfa" ,
  "2026-04" , "2026/06/202604-pmi.pdf" , "7de9a3ceffdf7830fddd8c0d72e873325a58d50d927becb91fe3c5ecba229aed" ,
  "2026-05" , "2026/07/202605-pmi.pdf" , "711db4f3716808502f56c40c5fe2ea622e0f499a86a096d4f7b1cad7d66aabb5" ,
  "2026-06" , "2026/08/202606-pmi.pdf" , "5982c9e03331423b91669f34ce8f8eb3e5a76737f55b8c4dfa18cb5f439c7b13" ,
  "2026-07" , "2026/09/202607-pmi.pdf" , "9683c02c0ffd39e968451f635c8077acd20b46af59a62361ffbeab2900e02db1" ,
  "2026-08" , "2026/10/202608-pmi.pdf" , "54b47ddfd362c40d149e3138aebfa8266bac189d2a0e3e677ca571128ac8d33c" ,
  "2026-09" , "2026/11/202609-pmi.pdf" , "76f10f6775beaa7a284e70aa6150353cd3d9e5e11b8f5b31b0cbecf7847b4034"
)

secovi_key <- c("date", "category", "variable", "name")

# Read one report ----

# Numbers at the end of a line, in Brazilian format ("1.148,6").
read_secovi_numbers <- function(line, n, label) {
  tokens <- strsplit(trimws(line), " +")[[1]]
  values <- utils::tail(tokens, n)
  if (length(values) != n || !all(grepl("^[0-9.]+(,[0-9]+)?$", values))) {
    cli::cli_abort("Cannot read the {.val {label}} row of the SECOVI report.")
  }
  values <- gsub(".", "", values, fixed = TRUE)
  return(as.numeric(gsub(",", ".", values, fixed = TRUE)))
}

# The five columns of a table row: 1 to 4 bedrooms and the total.
read_secovi_row <- function(table, label, position = 1L, rows = 1L) {
  found <- grep(paste0("^ *", label, " "), table, value = TRUE)
  if (length(found) != rows) {
    cli::cli_abort(
      "Expected {rows} {.val {label}} row{?s} in the SECOVI report, found {length(found)}."
    )
  }
  return(read_secovi_numbers(found[[position]], 5L, label))
}

# The month as the summary heads its first column, "(set/26)". The dates in the
# stock rows are not reliable: the May 2026 report prints April's.
read_secovi_month <- function(line) {
  pattern <- "^ *\\(([a-z]{3})/([0-9]{2})\\)"
  found <- regmatches(line, regexec(pattern, line))[[1]]
  months <- strsplit("jan fev mar abr mai jun jul ago set out nov dez", " ")[[
    1
  ]]
  month <- match(found[2], months)
  if (is.na(month)) {
    cli::cli_abort("Cannot read the month of the SECOVI summary.")
  }
  return(as.Date(sprintf("20%s-%02d-01", found[[3]], month)))
}

# The summary table: month, year to date, 12 months, and average of the year.
# Labels sit one line above their figures. Stocks and rates have only a month.
read_secovi_summary <- function(lines) {
  header <- grep("^ *MENSAL +NO ANO +12 MESES", lines)
  if (length(header) != 1L) {
    cli::cli_abort("Cannot find the summary table in the SECOVI report.")
  }
  lines <- lines[-seq_len(header)]
  lines <- lines[grepl("[^ ]", lines)]

  read_figures <- function(label, n) {
    at <- grep(paste0("^ *", label), lines)
    if (length(at) == 0L) {
      cli::cli_abort("Cannot find {.val {label}} in the SECOVI summary.")
    }
    # Drops the unit, such as "(unidades)", that opens the line.
    figures <- sub("^.*\\)", "", lines[[at[[1]] + 1L]])
    figures <- strsplit(trimws(figures), " +")[[1]]
    return(read_secovi_numbers(
      paste(utils::head(figures, n), collapse = " "),
      n,
      label
    ))
  }

  launch_vgv <- read_figures("VGL ", 3L)
  if (is.unsorted(launch_vgv)) {
    cli::cli_abort(
      "The launch VGV in the SECOVI summary is above its year or 12-month total."
    )
  }
  return(list(
    month = read_secovi_month(lines[[1]]),
    launch_vgv = launch_vgv[[1]],
    totals = c(
      read_figures("Lan", 1L),
      read_figures("Vendas", 1L),
      read_figures("Oferta Final", 1L),
      read_figures("VSO - mensal", 1L),
      read_figures("VGV ", 1L)
    )
  ))
}

# The report prints totals and bedrooms, opening and closing stock, so a
# misread figure shows up as a sum that does not close.
check_secovi_report <- function(opening, launches, sales, closing, vgv, vso) {
  adds_up <- function(x, tolerance) abs(sum(x[1:4]) - x[[5]]) <= tolerance
  checks <- c(
    adds_up(opening, 0),
    adds_up(launches, 0),
    adds_up(sales, 0),
    adds_up(closing, 0),
    adds_up(vgv, 0.3),
    opening + launches - sales == closing,
    abs(100 * sales / (opening + launches) - vso) <= 0.051
  )
  if (!all(checks)) {
    cli::cli_abort("The figures in the SECOVI report do not add up.")
  }
  return(invisible(TRUE))
}

# `pages` is the output of pdftools::pdf_text().
parse_secovi_report <- function(pages) {
  lines <- unlist(strsplit(pages, "\n", fixed = TRUE))

  summary <- read_secovi_summary(lines)

  start <- grep("DESEMPENHO DO MERCADO - TOTAL", lines, fixed = TRUE)
  if (length(start) != 1L) {
    cli::cli_abort("Cannot find the market table in the SECOVI report.")
  }

  # The next table splits the same rows by project age and starts right after.
  table <- lines[seq(start, length(lines))]
  end <- grep("180 DIAS", table, fixed = TRUE)
  if (length(end) == 0L) {
    cli::cli_abort("Cannot find the end of the SECOVI market table.")
  }
  table <- table[seq_len(end[[1]] - 1L)]

  # One header for units, one for rates, and one for projects.
  headers <- grep(" dorm", table, value = TRUE)
  expected <- "1 dorm +2 dorms +3 dorms +4 dorms +Total *$"
  if (length(headers) != 3L || !all(grepl(expected, headers))) {
    cli::cli_abort("The bedroom columns of the SECOVI report changed.")
  }

  opening <- read_secovi_row(table, "OF", position = 1L, rows = 2L)
  closing <- read_secovi_row(table, "OF", position = 2L, rows = 2L)
  launches <- read_secovi_row(table, "UL")
  sales <- read_secovi_row(table, "UV")
  vso <- read_secovi_row(table, "VSO")
  vgv <- read_secovi_row(table, "VGV")
  check_secovi_report(opening, launches, sales, closing, vgv, vso)

  totals <- c(launches[[5]], sales[[5]], closing[[5]], vso[[5]], vgv[[5]])
  if (!identical(totals, summary$totals)) {
    cli::cli_abort("The SECOVI market table and summary show different totals.")
  }

  launch <- tibble::tribble(
    ~variable  , ~name                        , ~value             ,
    "supply"   , "saldo_unidades"             , closing[[5]]       ,
    "launches" , "unidades"                   , launches[[5]]      ,
    "launches" , "vgv_potencial_em_r_milhoes" , summary$launch_vgv
  )
  sale <- tibble::tibble(
    variable = rep(c(paste0("sales_", 1:4, "rooms"), "sales"), each = 3),
    name = rep(
      c("unidades", "vso_vendas_sobre_oferta", "vgv_em_milhoes_de_r"),
      times = 5
    ),
    value = c(rbind(sales, vso, vgv))
  )
  report <- dplyr::bind_rows(launch = launch, sale = sale, .id = "category")
  report <- dplyr::mutate(report, date = summary$month, .before = 1)
  return(report)
}

# Extend the published data ----

# Appends the months of `reports` that `published` does not have. Published rows
# never change, and months in both must match in every series. Amounts have a
# tolerance because some were published with two decimals and the report prints
# one. Unit counts and VSO have to be equal.
extend_secovi <- function(published, reports) {
  overlap <- dplyr::inner_join(
    reports,
    published,
    by = secovi_key,
    suffix = c("_report", "_published")
  )
  if (nrow(overlap) == 0L) {
    cli::cli_abort("The SECOVI reports overlap no published month.")
  }
  tolerance <- ifelse(grepl("^vgv_", overlap$name), 0.051, 1e-6)
  differs <- abs(overlap$value_report - overlap$value_published) > tolerance
  if (anyNA(differs) || any(differs)) {
    cli::cli_abort(
      "{sum(is.na(differs) | differs)} value{?s} in the SECOVI reports differ from the published data."
    )
  }

  new <- dplyr::anti_join(reports, published, by = secovi_key)
  absent <- sum(new$date <= max(overlap$date))
  if (absent > 0L) {
    cli::cli_abort(
      "{absent} value{?s} from the SECOVI reports {?is/are} missing in months already published."
    )
  }
  extended <- dplyr::bind_rows(published, new)
  extended <- dplyr::arrange(
    extended,
    match(.data$variable, unique(published$variable))
  )

  months <- extended |>
    dplyr::semi_join(new, by = c("category", "variable", "name")) |>
    dplyr::arrange(.data$date) |>
    dplyr::summarise(
      gap = any(diff(lubridate::year(date) * 12 + lubridate::month(date)) != 1),
      .by = c("category", "variable", "name")
    )
  if (any(months$gap)) {
    cli::cli_abort("The SECOVI reports leave a gap after the published data.")
  }
  return(extended)
}

# Build ----

# Download the reports missing from `report_dir` and return the paths of all.
# A file only gets its final name when its hash is right, so an interrupted
# download is tried again on the next run.
download_secovi_reports <- function(
  report_dir,
  reports = secovi_reports,
  site_url = "https://secovi.com.br/wp-content/uploads/"
) {
  dir.create(report_dir, recursive = TRUE, showWarnings = FALSE)
  paths <- file.path(report_dir, basename(reports$path))
  partial <- tempfile("partial-", tmpdir = report_dir)
  on.exit(unlink(partial), add = TRUE)

  for (i in seq_along(paths)) {
    file <- paths[[i]]
    if (!file.exists(file)) {
      utils::download.file(
        paste0(site_url, reports$path[[i]]),
        partial,
        mode = "wb",
        quiet = TRUE
      )
      file <- partial
    }
    if (!identical(unname(tools::sha256sum(file)), reports$sha256[[i]])) {
      cli::cli_abort(c(
        "The SECOVI report for {reports$month[[i]]} is incomplete or changed since the review.",
        i = if (file != partial) "Delete {.file {file}} to download it again."
      ))
    }
    if (file == partial && !file.rename(partial, paths[[i]])) {
      cli::cli_abort("Cannot save {.file {paths[[i]]}}.")
    }
  }
  return(paths)
}

# `report_dir` holds the PDFs, which are downloaded when missing.
build_secovi_snapshot <- function(published_file, report_dir, output_file) {
  paths <- download_secovi_reports(report_dir)

  parts <- lapply(paths, \(path) parse_secovi_report(pdftools::pdf_text(path)))
  months <- vapply(parts, \(part) format(part$date[[1]], "%Y-%m"), character(1))
  if (!identical(months, secovi_reports$month)) {
    cli::cli_abort("A SECOVI report covers a different month than expected.")
  }

  published <- readRDS(published_file)
  extended <- extend_secovi(published, dplyr::bind_rows(parts))
  dir.create(dirname(output_file), recursive = TRUE, showWarnings = FALSE)
  saveRDS(extended, output_file)
  cli::cli_inform(
    "Added {nrow(extended) - nrow(published)} rows, up to {max(months)}."
  )
  return(invisible(extended))
}
