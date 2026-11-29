# Tests for the public get_dataset() argument contract and messaging.
# These run offline by seeding the in-session memo.

test_that("get_dataset rejects removed cache argument", {
  expect_error(get_dataset("abecip", cached = TRUE), "unused argument")
})

test_that("get_dataset retains date filters for compatibility", {
  withr::defer(clear_session_cache())
  memo_set(
    memo_key("abecip", "sbpe"),
    tibble::tibble(
      date = as.Date(c("2019-01-01", "2020-01-01", "2021-01-01")),
      value = 1:3
    )
  )

  result <- get_dataset(
    "abecip",
    table = "sbpe",
    date_start = as.Date("2020-01-01"),
    date_end = as.Date("2020-12-31"),
    quiet = TRUE
  )

  expect_equal(result$date, as.Date("2020-01-01"))
  expect_equal(result$value, 2L)
})

test_that("get_dataset validates date filters", {
  expect_error(
    get_dataset("abecip", date_start = c("2020-01-01", "2020-02-01")),
    "single valid date"
  )
  expect_error(
    get_dataset(
      "abecip",
      date_start = as.Date("2021-01-01"),
      date_end = as.Date("2020-01-01")
    ),
    "on or before"
  )
  expect_error(get_dataset("abecip", quiet = "yes"), "must be")
})

test_that("get_dataset lists materialized datasets alphabetically", {
  error <- rlang::catch_cnd(
    get_dataset("aaa", quiet = TRUE),
    classes = "error"
  )

  expected <- paste(
    "Dataset 'aaa' not found. Available:",
    "abecip, abrainc, bcb_realestate, bcb_series, cement, fgv_ibre, paic,",
    "pim_pf_construction, pnad_housing, rppi, rppi_bis, secovi,",
    "siconfi_taxes, sinapi"
  )
  expect_match(error$message, expected, fixed = TRUE)
  expect_false(grepl("cno", error$message, fixed = TRUE))
})

test_that("get_dataset reports the source in a single message", {
  withr::defer(clear_session_cache())
  memo_set(memo_key("abecip", "sbpe"), tibble::tibble(date = Sys.Date()))

  expect_message(
    get_dataset("abecip", table = "sbpe"),
    "session cache"
  )
})

test_that("get_dataset lists other tables only for the default table", {
  withr::defer(clear_session_cache())
  memo_set(memo_key("abecip", "sbpe"), tibble::tibble(date = Sys.Date()))
  memo_set(memo_key("abecip", "cgi"), tibble::tibble(date = Sys.Date()))

  expect_message(get_dataset("abecip"), "Other tables")

  msg <- capture_messages(get_dataset("abecip", table = "cgi"))
  expect_length(msg, 1)
  expect_false(any(grepl("Other tables", msg)))
})

test_that("get_dataset is silent when quiet is TRUE", {
  withr::defer(clear_session_cache())
  memo_set(memo_key("abecip", "sbpe"), tibble::tibble(date = Sys.Date()))

  expect_silent(get_dataset("abecip", table = "sbpe", quiet = TRUE))
})

test_that("every RPPI table maps to a release asset", {
  registry <- load_dataset_registry()
  rppi_info <- registry$datasets$rppi
  expected <- c(
    sale = "rppi_sale",
    rent = "rppi_rent",
    all = "rppi_all",
    fipezap = "rppi_fipe",
    ivgr = "rppi_ivgr",
    igmi = "rppi_igmi",
    iqa = "rppi_iqa",
    iqaiw = "rppi_iqaiw",
    ivar = "rppi_ivar",
    secovi_sp = "rppi_secovi_sp"
  )

  actual <- vapply(
    names(expected),
    \(table) get_cached_name("rppi", rppi_info, table),
    character(1)
  )

  expect_equal(actual, expected)
})

test_that("auto source falls back to a fresh download when the release fails", {
  withr::defer(clear_session_cache())
  clear_session_cache()
  fresh <- tibble::tibble(date = as.Date("2020-01-01"), value = 1)
  local_mocked_bindings(
    fetch_github_release_asset = function(...) NULL,
    get_fgv_ibre = function(...) fresh
  )

  expect_warning(
    result <- get_dataset("fgv_ibre", quiet = FALSE),
    "GitHub release unavailable"
  ) |>
    suppressMessages()

  expect_identical(result, fresh)
})

test_that("get_dataset rejects malformed name, table and source", {
  expect_error(get_dataset(NULL), "name")
  expect_error(get_dataset(NA_character_), "name")
  expect_error(get_dataset(c("abecip", "abrainc")), "name")
  expect_error(get_dataset("abecip", table = c("sbpe", "units")), "table")
  expect_error(get_dataset("abecip", table = NA_character_), "table")
  expect_error(get_dataset("abecip", source = "foo"), "source")
  expect_error(get_dataset("abecip", source = NA_character_), "source")
})

test_that("date filters accept only Date objects and ISO date strings", {
  withr::defer(clear_session_cache())
  memo_set(
    memo_key("abecip", "sbpe"),
    tibble::tibble(date = as.Date(c("2019-01-01", "2020-06-01")), value = 1:2)
  )

  iso <- get_dataset("abecip", "sbpe", date_start = "2020-01-01", quiet = TRUE)
  expect_equal(iso$value, 2L)

  expect_error(get_dataset("abecip", date_start = "01/02/2020"), "YYYY-MM-DD")
  expect_error(get_dataset("abecip", date_start = 2020), "YYYY-MM-DD")
  expect_error(get_dataset("abecip", date_end = "2020-13-01"), "YYYY-MM-DD")
})

test_that("date filters abort on datasets without a date column", {
  withr::defer(clear_session_cache())
  memo_set(
    memo_key("siconfi_taxes", NULL),
    tibble::tibble(year = 2020:2021, value = 1:2)
  )

  expect_error(
    get_dataset("siconfi_taxes", date_start = "2021-01-01", quiet = TRUE),
    "year"
  )
})

test_that("rppi_bis returns every table for table = 'all'", {
  local_mocked_bindings(
    download_bis_selected = function(...) "selected.csv",
    clean_bis_selected = function(...) tibble::tibble(table = "selected"),
    download_bis_detailed = function(...) "detailed.csv",
    clean_bis_detailed = function(...) {
      list(
        monthly = tibble::tibble(table = "monthly"),
        quarterly = tibble::tibble(table = "quarterly"),
        annual = tibble::tibble(table = "annual"),
        halfyearly = tibble::tibble(table = "halfyearly")
      )
    }
  )

  result <- get_rppi_bis(table = "all", quiet = TRUE)

  expect_named(
    result,
    c(
      "selected",
      "detailed_monthly",
      "detailed_quarterly",
      "detailed_annual",
      "detailed_halfyearly"
    )
  )
  expect_equal(result$detailed_annual$table, "annual")
})

test_that("source keeps match.arg semantics for NULL and unambiguous prefixes", {
  withr::defer(clear_session_cache())
  memo_set(
    memo_key("abecip", "sbpe"),
    tibble::tibble(date = as.Date("2020-01-01"))
  )

  expect_s3_class(
    get_dataset("abecip", "sbpe", source = NULL, quiet = TRUE),
    "tbl_df"
  )
  expect_s3_class(
    get_dataset("abecip", "sbpe", source = "a", quiet = TRUE),
    "tbl_df"
  )
})
