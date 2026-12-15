# Tests for how the ABECIP fetchers find their spreadsheets. Only the HTTP
# requests are replaced: the pages are excerpts of the real ones (see
# fixtures/abecip/PROVENANCE.md).

read_abecip_fixture <- function(name) {
  path <- testthat::test_path(
    "fixtures",
    "abecip",
    paste0(name, ".html.fixture")
  )
  lines <- readLines(path, encoding = "UTF-8", warn = FALSE)
  return(paste(lines, collapse = "\n"))
}

# Serves `html` as the page and returns the URL of the file requested from it
requested_file <- function(fetch, html) {
  page <- xml2::read_html(html)
  requested <- NULL
  local_mocked_bindings(read_html = function(...) page, .package = "xml2")
  local_mocked_bindings(download_excel = function(url, ...) {
    requested <<- url
    rlang::abort("stop before reading the file", class = "file_requested")
  })
  tryCatch(
    fetch(quiet = TRUE, max_retries = 0L),
    file_requested = function(cnd) NULL
  )
  return(requested)
}

test_that("ABECIP SBPE requests the balance file, not the yield index", {
  expect_identical(
    requested_file(download_abecip_sbpe, read_abecip_fixture("sbpe")),
    "https://wp.abecip.org.br/wp-content/uploads/2026/12/5545f581-poupanca-saldo-historico-nov-2026.xlsx"
  )
})

test_that("ABECIP units requests the financing file", {
  expect_identical(
    requested_file(download_abecip_units, read_abecip_fixture("units")),
    "https://storage.googleapis.com/abeciporgbrbasico/2026/10/e5a54bce-financiamento-imobiliario-sbpe-set-2026.xlsx"
  )
})

test_that("ABECIP units finds the file under its December 2026 name", {
  # Link as published on abecip.org.br/financiamento-imobiliario, 2026-12-15
  page <- paste0(
    '<a href="/financiamento-imobiliario">Financiamento</a>',
    '<a class="ind__baixar" href="https://storage.googleapis.com/',
    'abeciporgbrbasico/2026/12/99b5f521-unidades_site.xlsx">',
    'Baixar planilha</a>'
  )
  expect_identical(
    requested_file(download_abecip_units, page),
    "https://storage.googleapis.com/abeciporgbrbasico/2026/12/99b5f521-unidades_site.xlsx"
  )
})

test_that("IGMI requests the historical series linked twice on the page", {
  expect_identical(
    requested_file(get_rppi_igmi, read_abecip_fixture("igmi")),
    "https://storage.googleapis.com/abeciporgbrbasico/2026/09/1903a927-igmi-r-serie-historica-agosto2026.xlsx"
  )
})

test_that("ABECIP links are resolved against the page before matching", {
  file_url <- "https://www.abecip.org.br/2026/financiamento-imobiliario-sbpe.xlsx"
  link <- function(href) sprintf('<a href="%s">Baixar</a>', href)

  from_root <- link("/2026/financiamento-imobiliario-sbpe.xlsx")
  expect_identical(requested_file(download_abecip_units, from_root), file_url)

  from_page <- link("2026/financiamento-imobiliario-sbpe.xlsx")
  expect_identical(requested_file(download_abecip_units, from_page), file_url)

  same_file_twice <- paste0(from_root, link(file_url))
  expect_identical(
    requested_file(download_abecip_units, same_file_twice),
    file_url
  )

  with_query <- link(paste0(file_url, "?v=2"))
  expect_identical(
    requested_file(download_abecip_units, with_query),
    paste0(file_url, "?v=2")
  )
})

test_that("ABECIP pages without exactly one matching file raise an error", {
  no_file <- '<a href="/financiamento-imobiliario">Financiamento</a>'
  expect_error(
    requested_file(download_abecip_units, no_file),
    "found 0"
  )

  two_files <- paste0(
    '<a href="/financiamento-imobiliario-ago-2026.xlsx">Agosto</a>',
    '<a href="/financiamento-imobiliario-set-2026.xlsx">Setembro</a>'
  )
  expect_error(
    requested_file(download_abecip_units, two_files),
    "found 2"
  )
})

# Serves the IGMI page and, for the spreadsheet request, a local workbook
fetch_igmi_from <- function(workbook, on_request = function(...) NULL) {
  page <- xml2::read_html(read_abecip_fixture("igmi"))
  local_mocked_bindings(read_html = function(...) page, .package = "xml2")
  local_mocked_bindings(
    GET = function(url, ...) {
      config <- Reduce(c, list(...))
      on_request(config)
      file.copy(workbook, config$output$path, overwrite = TRUE)
      structure(list(url = url, status_code = 200L), class = "response")
    },
    .package = "httr"
  )
  return(get_rppi_igmi(quiet = TRUE, max_retries = 0L))
}

test_that("IGMI reads its own sheet when another one comes first", {
  igmi <- fetch_igmi_from(
    testthat::test_path("fixtures", "abecip", "igmi_second_sheet.xlsx")
  )

  expect_setequal(igmi$name_muni, c("Brasil", "S\u00e3o Paulo"))
  expect_identical(
    range(igmi$date),
    as.Date(c("2024-01-01", "2025-01-01"))
  )
  latest <- igmi[igmi$date == as.Date("2025-01-01"), ]
  expect_equal(latest$index[latest$name_muni == "Brasil"], 224)
  expect_equal(latest$acum12m[latest$name_muni == "Brasil"], 0.12)
})

test_that("IGMI rejects a workbook without its sheet", {
  expect_error(
    fetch_igmi_from(readxl::readxl_example("datasets.xlsx")),
    "Missing expected sheets: IGMI-R ABECIP"
  )
})

test_that("ABECIP spreadsheet requests have a time limit", {
  timeout_ms <- NULL
  fetch_igmi_from(
    testthat::test_path("fixtures", "abecip", "igmi_second_sheet.xlsx"),
    on_request = function(config) timeout_ms <<- config$options$timeout_ms
  )
  expect_gt(timeout_ms, 0)
})
