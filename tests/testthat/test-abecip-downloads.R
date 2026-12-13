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

test_that("IGMI requests the historical series linked twice on the page", {
  expect_identical(
    requested_file(get_rppi_igmi, read_abecip_fixture("igmi")),
    "https://storage.googleapis.com/abeciporgbrbasico/2026/09/1903a927-igmi-r-serie-historica-agosto2026.xlsx"
  )
})

test_that("ABECIP links relative to the site are completed", {
  html <- '<a href="/2026/financiamento-imobiliario-sbpe.xlsx">Baixar</a>'
  expect_identical(
    requested_file(download_abecip_units, html),
    "https://www.abecip.org.br/2026/financiamento-imobiliario-sbpe.xlsx"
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
