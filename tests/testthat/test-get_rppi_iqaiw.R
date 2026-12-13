# Tests for the IQAIW fetcher. Only the HTTP request is replaced: the page is
# read from an excerpt of the real one (see fixtures/iqaiw/PROVENANCE.md).

read_iqaiw_fixture <- function() {
  path <- testthat::test_path("fixtures", "iqaiw", "page_excerpt.html.fixture")
  lines <- readLines(path, encoding = "UTF-8", warn = FALSE)
  return(paste(lines, collapse = "\n"))
}

fetch_iqaiw_from <- function(html, reference_date = as.Date("2026-12-12")) {
  local_mocked_bindings(download_iqaiw_page = function() html)
  result <- get_rppi_iqaiw(
    quiet = TRUE,
    max_retries = 0L,
    reference_date = reference_date
  )
  return(result)
}

test_that("IQAIW returns the published series for every city and room count", {
  iqaiw <- fetch_iqaiw_from(read_iqaiw_fixture())

  expect_named(
    iqaiw,
    c("date", "name_muni", "rooms", "index", "chg", "acum12m")
  )
  expect_s3_class(iqaiw$date, "Date")
  expect_setequal(
    iqaiw$name_muni,
    c(
      "Belo Horizonte",
      "Brasília",
      "Curitiba",
      "Porto Alegre",
      "Rio de Janeiro",
      "São Paulo"
    )
  )
  expect_setequal(iqaiw$rooms, c("total", "1", "2", "3"))
  expect_false(anyNA(iqaiw$index))
  expect_identical(anyDuplicated(iqaiw[c("date", "name_muni", "rooms")]), 0L)

  # Sao Paulo went from R$ 45.89/m2 (2019-05) to R$ 75.07/m2 (2026-11); the
  # page reports changes of -0.13% (month) and 6.42% (12 months).
  spo <- iqaiw[iqaiw$name_muni == "São Paulo" & iqaiw$rooms == "total", ]
  expect_identical(range(spo$date), as.Date(c("2019-05-01", "2026-11-01")))
  expect_identical(spo$index[[1]], 100)

  latest <- spo[spo$date == as.Date("2026-11-01"), ]
  expect_equal(latest$index, 163.587, tolerance = 1e-5)
  expect_equal(latest$chg, -0.0013)
  expect_equal(latest$acum12m, 0.0642)
})

test_that("IQAIW errors when the page no longer carries the full dataset", {
  page <- read_iqaiw_fixture()

  # Only the selected city's payload is left
  no_payload <- sub(
    "<script>console\\.log\\(.*?</script>",
    "",
    page,
    perl = TRUE
  )
  expect_error(fetch_iqaiw_from(no_payload), "IQAIW data format has changed")

  broken_json <- sub("{\"bhe\":", "{\"bhe\"", page, fixed = TRUE)
  expect_error(fetch_iqaiw_from(broken_json), "IQAIW data format has changed")

  renamed_column <- gsub("variacao_12m", "var_12m", page, fixed = TRUE)
  expect_error(
    fetch_iqaiw_from(renamed_column),
    "IQAIW data format has changed.*variacao_12m"
  )
})

test_that("IQAIW errors when the set of cities changes", {
  page <- read_iqaiw_fixture()

  # An unmapped city replaces Curitiba: one code is unknown and one is missing
  other_city <- sub("\"cur\":{", "\"gyn\":{", page, fixed = TRUE)
  expect_error(fetch_iqaiw_from(other_city), "gyn")
  expect_error(fetch_iqaiw_from(other_city), "cur")
})

test_that("IQAIW errors when a series has stopped updating", {
  page <- read_iqaiw_fixture()

  expect_no_error(fetch_iqaiw_from(page, as.Date("2027-04-30")))
  expect_error(
    fetch_iqaiw_from(page, as.Date("2027-05-01")),
    "older than 180 days"
  )

  # One city stops while the others keep updating
  stopped_city <- sub(
    "{\"data\":\"2026-11-01\",\"preco_medio\":46.85",
    "{\"data\":\"2026-11-01\",\"preco_medio\":null",
    page,
    fixed = TRUE
  )
  stopped_city <- sub(
    "{\"data\":\"2026-10-01\",\"preco_medio\":46.72",
    "{\"data\":\"2026-10-01\",\"preco_medio\":null",
    stopped_city,
    fixed = TRUE
  )
  expect_error(fetch_iqaiw_from(stopped_city), "Belo Horizonte")
})

test_that("IQAIW errors when a column is missing from a single table", {
  page <- read_iqaiw_fixture()

  # sub() changes only the first table, which holds Belo Horizonte's totals
  first_table <- regmatches(page, regexpr("\"cidade\":\\[[^]]*\\]", page))
  renamed <- gsub("variacao_12m", "var_12m", first_table, fixed = TRUE)

  expect_error(
    fetch_iqaiw_from(sub(first_table, renamed, page, fixed = TRUE)),
    "IQAIW data format has changed.*variacao_12m"
  )
})

test_that("IQAIW errors on undated or repeated observations", {
  page <- read_iqaiw_fixture()
  latest <- "{\"data\":\"2026-11-01\",\"preco_medio\":46.85"

  for (bad_date in c("null", "\"nov/2026\"")) {
    undated <- sub(
      latest,
      paste0("{\"data\":", bad_date, ",\"preco_medio\":46.85"),
      page,
      fixed = TRUE
    )
    expect_error(fetch_iqaiw_from(undated), "without a valid date")
  }

  repeated <- sub(
    latest,
    "{\"data\":\"2026-10-01\",\"preco_medio\":46.85",
    page,
    fixed = TRUE
  )
  expect_error(fetch_iqaiw_from(repeated), "repeated")
})
