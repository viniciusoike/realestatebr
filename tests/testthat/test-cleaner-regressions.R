test_that("SECOVI attaches each data table to its preceding year", {
  year <- function(value) {
    data.frame(X1 = "", X2 = "", X3 = paste("Ano:", value))
  }
  table <- function(value) {
    data.frame(X1 = c("MÊS", "JAN", "FEV"), X2 = c("Valor", value, value))
  }

  cleaned <- clean_secovi(list(
    year(2022),
    table("1,0"),
    table("2,0"),
    year(2023),
    table("3,0")
  ))

  expect_equal(
    cleaned$date,
    as.Date(c(
      "2022-01-01",
      "2022-02-01",
      "2022-01-01",
      "2022-02-01",
      "2023-01-01",
      "2023-02-01"
    ))
  )
  expect_error(clean_secovi(list(table("1,0"))), "year annotation")
  expect_error(
    clean_secovi(list(year("unknown"), table("1,0"))),
    "year annotation"
  )
})

test_that("Abrainc preserves missing series without treating spacers as series", {
  raw <- as.data.frame(rep(list(1), 31))
  raw[[1]] <- as.Date("2025-01-01")
  raw[c(6, 11, 16, 21, 26, 29)] <- NA_real_
  raw[[3]] <- NA_real_
  raw[[4]] <- 77

  cleaned <- suppressWarnings(clean_abrainc(list(indicator = raw), "indicator"))

  expect_true(is.na(cleaned$value[
    cleaned$category == "new_units" & cleaned$variable == "market_rate"
  ]))
  expect_equal(
    cleaned$value[
      cleaned$category == "new_units" & cleaned$variable == "social_housing"
    ],
    77
  )

  raw[[6]] <- 99
  expect_error(clean_abrainc(list(indicator = raw), "indicator"), "spacer")
})

test_that("ABECIP units preserve partial months and reject invalid dates", {
  raw <- tibble::tibble(
    date = c(
      "45658",
      "45689",
      "Total",
      NA_character_,
      "Source: ABECIP",
      "45720"
    ),
    units_construction = c(1, NA, 3, NA, NA, NA),
    units_acquisition = c(2, 4, 5, NA, NA, NA),
    units_total = c(3, 4, 8, NA, NA, NA),
    currency_construction = c(1, NA, 3, NA, NA, NA),
    currency_acquisition = c(2, 4, 5, NA, NA, NA),
    currency_total = c(3, 4, 8, NA, NA, NA)
  )
  local_mocked_bindings(read_excel = function(...) raw, .package = "readxl")

  cleaned <- clean_abecip_units("unused.xlsx")
  expect_equal(nrow(cleaned), 2L)
  expect_true(is.na(cleaned$units_construction[[2]]))
  expect_false(anyNA(cleaned$date))

  raw$date[[2]] <- "not a date"
  expect_error(clean_abecip_units("unused.xlsx"), "invalid date")
})

test_that("ABECIP SBPE drops template months with no reported flows", {
  raw <- tibble::tibble(
    date = c("46600", "46631", "46661", "Total"),
    sbpe_inflow = c(100, NA, NA, 100),
    sbpe_outflow = c(90, NA, NA, 90),
    sbpe_netflow = c(10, 0, 0, 10),
    sbpe_netflow_pct = c(5, 0, NA, 5),
    sbpe_yield = c(1, NA, NA, 1),
    sbpe_stock = c(1000, NA, NA, NA)
  )

  cleaned <- abecip_clean_sbpe_table(raw)

  expect_equal(cleaned$date, as.Date("2027-08-01"))
  expect_equal(cleaned$sbpe_netflow, 10)
})

test_that("ABECIP SBPE keeps months with any reported measure", {
  raw <- tibble::tibble(
    date = c("46600", "46631", "46661"),
    sbpe_inflow = c(100, NA, NA),
    sbpe_outflow = c(90, NA, NA),
    sbpe_netflow = c(10, 0, 0),
    sbpe_netflow_pct = c(5, 0, 0),
    sbpe_yield = c(1, 2, NA),
    sbpe_stock = c(1000, NA, NA)
  )
  expect_equal(nrow(abecip_clean_sbpe_table(raw)), 2L)

  raw$sbpe_inflow <- NA_real_
  expect_equal(nrow(abecip_clean_sbpe_table(raw)), 2L)
})

test_that("Abrainc drops rows the source sheet repeats", {
  months <- c(1, 2, 2, 3, 4, 5, 6)
  raw <- as.data.frame(rep(list(months), 13))
  raw[[1]] <- as.Date(sprintf("2015-%02d-01", months))

  cleaned <- suppressWarnings(clean_abrainc(list(radar = raw), "radar"))
  key <- cleaned[c("date", "category", "variable", "source")]

  expect_equal(anyDuplicated(key), 0L)
  expect_equal(nrow(cleaned), 6L * 12L)
  wage <- cleaned[cleaned$variable == "wage", ]
  expect_equal(wage$ma3, c(NA, NA, 2, 3, 4, 5))
})
