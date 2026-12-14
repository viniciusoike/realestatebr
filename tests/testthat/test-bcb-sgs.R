# Tests for the BCB SGS fetcher used by get_bcb_series() and get_rppi_ivgr().

# Stand-in for httr::GET(): `reply` takes the window's start date and returns
# the status and body that the API would send.
local_sgs_api <- function(reply, env = parent.frame()) {
  fake_get <- function(url, ..., query) {
    answer <- reply(as.Date(query$dataInicial, "%d/%m/%Y"))
    structure(
      list(
        url = url,
        status_code = answer$status,
        headers = list(),
        content = charToRaw(answer$body)
      ),
      class = "response"
    )
  }
  local_mocked_bindings(GET = fake_get, .package = "httr", .env = env)
  local_mocked_bindings(SGS_PAUSE = 0, .env = env)
}

sgs_data <- function(start) {
  body <- sprintf('[{"data":"%s","valor":"1.5"}]', format(start, "%d/%m/%Y"))
  return(list(status = 200L, body = body))
}

sgs_no_data <- list(
  status = 404L,
  body = '{"erro":{"status":404,"detail":"Value(s) not found"}}'
)

sgs_outage <- list(status = 503L, body = "<html>Service Unavailable</html>")

test_that("bcb_series_first_date reads the series start from metadata", {
  expected <- realestatebr::bcb_metadata$first_value[
    realestatebr::bcb_metadata$code_bcb == 432
  ]

  expect_equal(bcb_series_first_date(432), expected)
})

test_that("bcb_series_first_date falls back for unknown codes", {
  expect_equal(bcb_series_first_date(999999), BCB_SERIES_FLOOR)
})

test_that("sgs_windows covers every day in windows of up to ten years", {
  windows <- sgs_windows(as.Date("2001-03-01"), as.Date("2026-12-13"))

  expect_equal(
    windows$start,
    as.Date(c("2001-03-01", "2011-03-01", "2021-03-01"))
  )
  expect_equal(
    windows$end,
    as.Date(c("2011-02-28", "2021-02-28", "2026-12-13"))
  )
})

test_that("fetch_sgs_series joins the windows in the package schema", {
  local_sgs_api(sgs_data)

  series <- fetch_sgs_series(21340, as.Date("2001-03-01"))

  expect_named(series, c("date", "value", "code_bcb"))
  expect_equal(
    series$date[1:3],
    as.Date(c("2001-03-01", "2011-03-01", "2021-03-01"))
  )
  expect_type(series$value, "double")
  expect_true(all(series$code_bcb == 21340))
})

test_that("fetch_sgs_series skips windows the API reports as empty", {
  local_sgs_api(function(start) {
    if (start > as.Date("2015-01-01")) sgs_no_data else sgs_data(start)
  })

  series <- fetch_sgs_series(13421, as.Date("2001-03-01"))

  expect_equal(series$date, as.Date(c("2001-03-01", "2011-03-01")))
})

test_that("fetch_sgs_series raises an error when any window fails", {
  failures <- list(
    sgs_outage,
    # Gateway errors, unlike the API's own answer for an empty window
    list(status = 404L, body = "<html>Not Found</html>"),
    list(status = 404L, body = '{"error":"route not found"}'),
    list(status = 200L, body = "<html>Indisponivel</html>"),
    list(status = 200L, body = '{"erro":{"detail":"Erro interno"}}'),
    list(status = 200L, body = '[{"data":"2011-03-01","valor":"1"}]'),
    list(status = 200L, body = '[{"data":"01/03/2011","valor":"n/d"}]')
  )

  for (failure in failures) {
    local_sgs_api(function(start) {
      if (start == as.Date("2011-03-01")) failure else sgs_data(start)
    })
    expect_error(
      fetch_sgs_series(21340, as.Date("2001-03-01"), max_retries = 0),
      "21340.*2011-03-01"
    )
  }
})

test_that("fetch_sgs_series keeps observations published without a value", {
  local_sgs_api(function(start) {
    list(
      status = 200L,
      body = '[{"data":"01/01/2026","valor":null},{"data":"01/02/2026","valor":""},
        {"data":"01/03/2026","valor":"-0.2"}]'
    )
  })

  series <- fetch_sgs_series(21340, Sys.Date() - 30)

  expect_equal(series$value, c(NA, NA, -0.2))
})

test_that("fetch_sgs_series retries a failed window", {
  calls <- 0
  local_sgs_api(function(start) {
    calls <<- calls + 1
    if (calls == 1) sgs_outage else sgs_data(start)
  })

  series <- fetch_sgs_series(21340, Sys.Date() - 30, max_retries = 1)

  expect_equal(nrow(series), 1)
})

test_that("fetch_sgs_series raises an error when no window has data", {
  local_sgs_api(function(start) sgs_no_data)

  expect_error(
    fetch_sgs_series(21340, as.Date("2001-03-01")),
    "no observations"
  )
})

test_that("get_rppi_ivgr fails instead of returning a shortened index", {
  local_sgs_api(function(start) {
    if (start == as.Date("2001-03-01")) sgs_outage else sgs_data(start)
  })

  expect_error(get_rppi_ivgr(quiet = TRUE, max_retries = 0), "21340")
})

test_that("get_bcb_series leaves out a series with a failed window", {
  local_mocked_bindings(resolve_bcb_hierarchy = function(table) c(432, 13421))
  failed_start <- bcb_series_first_date(432)
  local_sgs_api(function(start) {
    if (start == failed_start) sgs_outage else sgs_data(start)
  })

  expect_warning(
    series <- get_bcb_series(quiet = TRUE, max_retries = 1),
    "432"
  )
  expect_equal(unique(series$code_bcb), 13421)
})

test_that("fetch_sgs_series returns the package schema", {
  skip_on_cran()
  skip_if_not_live()

  series <- fetch_sgs_series(21340, Sys.Date() - 365)

  expect_s3_class(series, "data.frame")
  expect_named(series, c("date", "value", "code_bcb"))
  expect_s3_class(series$date, "Date")
  expect_type(series$value, "double")
  expect_true(all(series$code_bcb == 21340))
  expect_false(anyNA(series$date))
})

test_that("fetch_sgs_series drops empty windows of a discontinued series", {
  skip_on_cran()
  skip_if_not_live()

  # 13421 (TR) ended in 2022, so its last window returns no data
  series <- fetch_sgs_series(13421, as.Date("2004-01-01"))

  expect_false(anyNA(series$date))
  expect_true(nrow(series) > 0)
})
