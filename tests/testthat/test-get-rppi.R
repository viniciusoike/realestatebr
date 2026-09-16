test_that("finalize_rppi_table adds source labels to per-index tables", {
  .rppi_notices$long_format <- TRUE
  dat <- tibble::tibble(
    date = as.Date(c("2024-01-01", "2024-02-01")),
    name_muni = c("S\u00e3o Paulo", "S\u00e3o Paulo"),
    index = c(100, 101),
    chg = c(NA, 0.01),
    acum12m = c(NA, NA)
  )

  out <- suppressWarnings(finalize_rppi_table(dat, "secovi_sp"))

  expect_named(
    out,
    c("source", "date", "name_muni", "index", "chg", "acum12m")
  )
  expect_identical(unique(out$source), "SECOVI-SP")
  expect_identical(nrow(out), nrow(dat))
})

test_that("finalize_rppi_table does not add source to stacked tables", {
  .rppi_notices$long_format <- TRUE
  dat <- tibble::tibble(
    source = c("IVG-R", "IGMI-R"),
    date = as.Date(c("2024-01-01", "2024-01-01")),
    name_muni = c("Brazil", "S\u00e3o Paulo"),
    index = c(100, 100)
  )

  out <- suppressWarnings(finalize_rppi_table(dat, "sale"))

  expect_identical(sort(unique(out$source)), c("IGMI-R", "IVG-R"))
})

test_that("finalize_rppi_table leaves fipezap unchanged", {
  dat <- tibble::tibble(
    date = as.Date("2024-01-01"),
    name_muni = "S\u00e3o Paulo",
    market = "residential",
    rent_sale = "sale",
    variable = "index",
    rooms = "total",
    value = 100
  )

  out <- finalize_rppi_table(dat, "fipezap")

  expect_identical(names(out), names(dat))
  expect_false("source" %in% names(out))
})

test_that("finalize_rppi_table standardizes city names", {
  .rppi_notices$long_format <- TRUE
  dat <- tibble::tibble(
    date = as.Date(rep(c("2024-01-01", "2024-02-01"), 2)),
    name_muni = rep(c("Brasil", "rio de janeiro"), 2)
  )

  out <- suppressWarnings(finalize_rppi_table(dat, "iqaiw"))

  expect_setequal(unique(out$name_muni), c("Brazil", "Rio De Janeiro"))
})

test_that("finalize_rppi_table labels ivar national aggregates Brazil", {
  .rppi_notices$long_format <- TRUE
  dat <- tibble::tibble(
    date = as.Date(c("2024-01-01", "2024-01-01")),
    name_muni = c(NA, "Porto Alegre"),
    index = c(100, 100)
  )

  out <- suppressWarnings(finalize_rppi_table(dat, "ivar"))

  expect_false(anyNA(out$name_muni))
  expect_identical(out$name_muni[[1]], "Brazil")
})

test_that("format-change notice is emitted once per session", {
  .rppi_notices$long_format <- NULL
  .rppi_notices$name_geo <- NULL
  dat <- tibble::tibble(
    date = as.Date("2024-01-01"),
    name_geo = "Brazil",
    index = 100
  )

  expect_warning(finalize_rppi_table(dat, "ivgr"), "long format")

  # The name_geo notice is tracked separately from the long-format notice.
  .rppi_notices$name_geo <- NULL
  expect_warning(finalize_rppi_table(dat, "ivgr"), "name_muni")
  expect_no_warning(finalize_rppi_table(dat, "ivgr"))
  expect_no_warning(finalize_rppi_table(dat, "sale"))

  .rppi_notices$long_format <- NULL
  .rppi_notices$name_geo <- NULL
})

test_that("standardize_city_names harmonizes aggregate and city spellings", {
  x <- c("Brasil", "\u00cdndice FipeZAP", "rio de janeiro", "S\u00e3o Paulo")

  expect_identical(
    standardize_city_names(x),
    c("Brazil", "Brazil", "Rio De Janeiro", "S\u00e3o Paulo")
  )
})
