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

# Frozen data ------------------------------------------------------------------

frozen_calls <- list(
  list(name = "secovi", table = NULL, asset = "secovi_sp"),
  list(name = "secovi", table = "rent", asset = "secovi_sp"),
  list(name = "rppi", table = "secovi_sp", asset = "rppi_secovi_sp")
)

test_that("frozen data comes from the release with a notice", {
  withr::defer(clear_session_cache())
  snapshot <- tibble::tibble(
    date = as.Date("2024-07-01"),
    category = "rent",
    value = 1
  )

  for (call in frozen_calls) {
    local_mocked_bindings(
      fetch_github_release_asset = function(cached_name, ...) {
        expect_identical(cached_name, call$asset)
        return(snapshot)
      }
    )

    clear_session_cache()
    messages <- capture_messages(
      result <- get_dataset(call$name, table = call$table)
    )
    expect_equal(result, snapshot)
    expect_match(messages, "data is frozen", all = FALSE)

    clear_session_cache()
    expect_silent(get_dataset(call$name, table = call$table, quiet = TRUE))
  }
})

test_that("live and snapshot-only data carry no frozen notice", {
  withr::defer(clear_session_cache())
  local_mocked_bindings(
    fetch_github_release_asset = function(...) tibble::tibble(value = 1)
  )

  for (table in c("fipezap", "sale", "rent", "all")) {
    messages <- capture_messages(get_dataset("rppi", table = table))
    expect_no_match(messages, "frozen")
  }
  expect_no_match(capture_messages(get_dataset("siconfi_taxes")), "frozen")
})

test_that("discontinued abrainc tables say when they end and keep fresh downloads", {
  withr::defer(clear_session_cache())
  local_mocked_bindings(
    fetch_github_release_asset = function(...) tibble::tibble(from = "github"),
    get_abrainc_indicators = function(...) tibble::tibble(from = "fresh")
  )
  ends <- c(radar = "June 2023", leading = "December 2022")

  for (source in c("github", "fresh")) {
    for (table in names(ends)) {
      messages <- capture_messages(
        result <- get_dataset("abrainc", table, source = source)
      )
      expect_equal(result$from, source)
      expect_match(messages, "no\\s+longer\\s+updated", all = FALSE)
      expect_match(messages, sub(" ", "\\\\s+", ends[[table]]), all = FALSE)
      expect_silent(get_dataset("abrainc", table, quiet = TRUE))
    }

    messages <- capture_messages(get_dataset("abrainc", source = source))
    expect_no_match(messages, "no\\s+longer")
  }
})

test_that("source fresh on frozen data points to the default source", {
  for (call in frozen_calls) {
    error <- expect_error(
      get_dataset(call$name, table = call$table, source = "fresh"),
      "SECOVI-SP retired the source pages"
    )
    expect_match(conditionMessage(error), "frozen")
    expect_match(conditionMessage(error), "source = \"auto\"", fixed = TRUE)
    expect_no_match(conditionMessage(error), "data-raw pipeline")
  }
})

test_that("a failed release download of frozen data never advises fresh", {
  withr::defer(clear_session_cache())
  clear_session_cache()
  local_mocked_bindings(fetch_github_release_asset = function(...) NULL)

  for (call in frozen_calls) {
    for (source in c("auto", "github")) {
      expect_no_warning(
        error <- expect_error(
          get_dataset(call$name, table = call$table, source = source),
          "GitHub release"
        )
      )
      expect_no_match(conditionMessage(error), "source ?= ?['\"]fresh")
      expect_no_match(conditionMessage(error), "data-raw pipeline")
    }
  }
})

test_that("the other rppi tables keep their fresh download", {
  withr::defer(clear_session_cache())
  clear_session_cache()
  local_mocked_bindings(
    fetch_github_release_asset = function(...) NULL,
    get_rppi = function(table, ...) tibble::tibble(table = table)
  )

  for (table in c("sale", "rent", "all", "ivgr")) {
    fresh <- get_dataset("rppi", table, source = "fresh", quiet = TRUE)
    expect_equal(fresh$table, table)

    clear_session_cache()
    auto <- get_dataset("rppi", table, quiet = TRUE)
    expect_equal(auto$table, table)
  }
})

test_that("a missing release asset of frozen data names the table and what to do", {
  withr::defer(clear_session_cache())
  clear_session_cache()
  local_mocked_bindings(fetch_github_release_asset = function(...) NULL)

  error <- expect_error(
    get_dataset("rppi", "secovi_sp", source = "github", quiet = TRUE)
  )
  message <- conditionMessage(error)
  expect_match(message, "secovi_sp")
  expect_match(message, "retry later")
})
