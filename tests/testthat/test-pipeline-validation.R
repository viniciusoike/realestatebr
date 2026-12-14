pipeline_validation_env <- function() {
  path <- testthat::test_path("..", "..", "data-raw", "pipeline")
  testthat::skip_if_not(file.exists(file.path(path, "validation.R")))
  env <- new.env(parent = globalenv())
  sys.source(file.path(path, "validation.R"), env)
  sys.source(file.path(path, "targets_helpers.R"), env)
  return(env)
}

# One observation for each BCB series the package publishes
complete_bcb_series <- function() {
  return(tibble::tibble(
    date = as.Date("1982-01-01"),
    code_bcb = realestatebr::bcb_metadata$code_bcb,
    name_simplified = "rate",
    value = 1
  ))
}

test_that("pipeline required columns follow the current catalog", {
  env <- pipeline_validation_env()
  expect_identical(
    env$get_required_columns("bcb_series"),
    c("date", "code_bcb", "name_simplified", "value")
  )
  expect_identical(
    env$get_required_columns("bcb_realestate"),
    names(load_dataset_registry()$datasets$bcb_realestate$columns)
  )
  expect_identical(
    env$get_required_columns("abecip_units"),
    names(load_dataset_registry()$datasets$abecip$categories$units$columns)
  )
  expect_identical(
    env$get_required_columns("bis_selected"),
    names(load_dataset_registry()$datasets$rppi_bis$categories$selected$columns)
  )
})

test_that("malformed data cannot overwrite an existing cache", {
  env <- pipeline_validation_env()
  wrote <- FALSE
  env$save_dataset_to_cache <- function(...) {
    wrote <<- TRUE
  }
  invalid <- tibble::tibble(date = as.Date("2024-01-01"), value = 1)
  expect_error(env$save_to_cache(invalid, "bcb_series"), "Validation failed")
  expect_false(wrote)
})

test_that("valid historical negative and missing observations are preserved", {
  env <- pipeline_validation_env()
  dat <- complete_bcb_series()
  dat$value[1:2] <- c(-0.2, NA_real_)
  validation <- env$validate_dataset(dat, "bcb_series")
  expect_true(validation$structural_passed)
  expect_no_error(env$assert_validation_passed(validation))
  saved <- NULL
  env$save_dataset_to_cache <- function(data, name) {
    saved <<- data
    "cache.rds"
  }
  expect_identical(env$save_to_cache(dat, "bcb_series"), "cache.rds")
  expect_identical(saved, dat)
})

test_that("missing and non-Date observation dates block cache writes", {
  env <- pipeline_validation_env()
  dat <- complete_bcb_series()
  dat$date[1] <- NA
  expect_error(env$save_to_cache(dat, "bcb_series"), "Validation failed")
  dat$date <- "not a date"
  expect_error(env$save_to_cache(dat, "bcb_series"), "Validation failed")
})

test_that("a materialized cache rejects lists instead of tables", {
  env <- pipeline_validation_env()
  expect_error(
    env$save_to_cache(list(series = 1), "bcb_series"),
    "Validation failed"
  )
})

test_that("unknown names and unsupported list children fail predictably", {
  env <- pipeline_validation_env()
  expect_null(env$get_required_columns("unknown_dataset"))
  expect_false(
    env$validate_dataset(list(series = 1), "abrainc")$structural_passed
  )
})

test_that("malformed BCB types cannot overwrite an existing cache", {
  env <- pipeline_validation_env()
  wrote <- FALSE
  env$save_dataset_to_cache <- function(...) {
    wrote <<- TRUE
  }
  dat <- complete_bcb_series()
  for (column in c("code_bcb", "value")) {
    invalid <- dat
    invalid[[column]] <- "not numeric"
    expect_false(env$validate_dataset(invalid, "bcb_series")$structural_passed)
    expect_error(env$save_to_cache(invalid, "bcb_series"), "Validation failed")
    expect_false(wrote)
  }
})

test_that("a missing BCB series blocks cache writes", {
  env <- pipeline_validation_env()
  env$save_dataset_to_cache <- function(...) "cache.rds"
  dat <- complete_bcb_series()

  expect_identical(env$save_to_cache(dat, "bcb_series"), "cache.rds")
  expect_error(env$save_to_cache(dat[-1, ], "bcb_series"), "Validation failed")
})

test_that("tables declare their keys in the catalog", {
  env <- pipeline_validation_env()
  expect_identical(
    env$get_key_columns("abrainc_radar"),
    c("date", "category", "variable", "source")
  )
  expect_null(env$get_key_columns("unknown_dataset"))
})

test_that("exact duplicate rows and duplicated keys block cache writes", {
  env <- pipeline_validation_env()
  dat <- tibble::tibble(
    date = as.Date(c("2024-01-01", "2024-02-01")),
    year = 2024,
    category = "macro",
    variable = "activity",
    source = "BCB",
    value = c(1, 2),
    avg_category = 1,
    avg_year_category = 1,
    avg_year_variable = 1,
    ma3 = NA_real_,
    ma6 = NA_real_,
    variable_label = "Activity"
  )
  expect_true(env$validate_dataset(dat, "abrainc_radar")$structural_passed)

  repeated <- dat[c(1, 1, 2), ]
  expect_false(
    env$validate_dataset(repeated, "abrainc_radar")$structural_passed
  )

  same_key <- dat
  same_key$date[2] <- same_key$date[1]
  expect_false(
    env$validate_dataset(same_key, "abrainc_radar")$structural_passed
  )
})

test_that("exact duplicate rows block tables without a declared key", {
  env <- pipeline_validation_env()
  wrote <- FALSE
  env$save_dataset_to_cache <- function(...) {
    wrote <<- TRUE
  }
  dat <- complete_bcb_series()
  dat <- dplyr::bind_rows(dat, dat[1, ])
  expect_null(env$get_key_columns("bcb_series"))
  expect_error(env$save_to_cache(dat, "bcb_series"), "Validation failed")
  expect_false(wrote)
})

test_that("a declared key column missing from the data blocks publication", {
  env <- pipeline_validation_env()
  dat <- tibble::tibble(date = as.Date("2024-01-01"), value = 1)
  validation <- env$validate_dataset(dat, "abrainc_leading")
  expect_false(validation$checks$unique_key)
  expect_false(validation$structural_passed)
})
