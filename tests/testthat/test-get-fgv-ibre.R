fgv_fixture <- function() {
  testthat::test_path("fixtures", "fgv_ibre_export.csv")
}

new_fgv_series <- c("nuci_sa", "icc", "isa_icc", "ie_icc")

test_that("fetch_fgv_local names every series in the FGV export", {
  fgv <- fetch_fgv_local(fgv_fixture())

  expect_named(
    fgv,
    c(
      "date",
      "name_simplified",
      "value",
      "name_series",
      "code_series",
      "unit",
      "source"
    )
  )
  expect_false(anyNA(fgv$name_simplified))
  expect_false(anyNA(fgv$name_series))
  expect_true(all(new_fgv_series %in% fgv$name_simplified))
  expect_true("nuci" %in% fgv$name_simplified)
})

test_that("fetch_fgv_local reads values with comma decimals", {
  fgv <- fetch_fgv_local(fgv_fixture())

  nov <- fgv[fgv$date == as.Date("2026-11-01"), ]
  value_of <- function(series) nov$value[nov$name_simplified == series]

  expect_equal(value_of("nuci"), 77.4)
  expect_equal(value_of("nuci_sa"), 77.5)
  expect_equal(value_of("icc"), 83.5)
  expect_equal(value_of("isa_icc"), 79.9)
  expect_equal(value_of("ie_icc"), 86.9)
  expect_equal(value_of("incc_brasil_di"), 1307.004)
})

test_that("fetch_fgv_local drops empty cells but keeps partial months", {
  fgv <- fetch_fgv_local(fgv_fixture())

  dec <- fgv[fgv$date == as.Date("2026-12-01"), ]

  expect_equal(dec$name_simplified, "incc_1o_decendio")
  expect_equal(dec$value, 0.2)
})

test_that("fetch_fgv_local rejects series missing from the dictionary", {
  path <- withr::local_tempfile(fileext = ".csv")
  writeLines(
    c("Data;Serie nova(9999999)", "01/2026;1,5"),
    path,
    useBytes = TRUE
  )

  expect_error(fetch_fgv_local(path), "9999999")
})

write_fgv_export <- function(lines) {
  path <- withr::local_tempfile(fileext = ".csv", .local_envir = parent.frame())
  writeLines(lines, path, useBytes = TRUE)
  path
}

test_that("fetch_fgv_local rejects a series exported twice", {
  path <- write_fgv_export(c(
    "Data;ICC(1006982);ICC de novo(1006982)",
    "01/2026;80,1;80,1"
  ))

  expect_error(fetch_fgv_local(path), "1006982")
})

test_that("fetch_fgv_local names columns without a series code", {
  path <- write_fgv_export(c(
    "Data;ICC(1006982);Coluna sem codigo",
    "01/2026;80,1;1,0"
  ))

  expect_error(fetch_fgv_local(path), "Coluna sem codigo")
})

test_that("fetch_fgv_local rejects dates outside the MM/YYYY format", {
  path <- write_fgv_export(c(
    "Data;ICC(1006982)",
    "2026-01;80,1"
  ))

  expect_error(fetch_fgv_local(path), "date")
})

test_that("get_dataset falls back to the bundled series when GitHub fails", {
  withr::defer(clear_session_cache())
  clear_session_cache()
  local_mocked_bindings(fetch_github_release_asset = function(...) NULL)

  fgv <- suppressWarnings(get_dataset("fgv_ibre", quiet = TRUE))

  expect_true(all(new_fgv_series %in% fgv$name_simplified))
})

test_that("get_fgv_ibre returns the bundled series", {
  fgv <- get_fgv_ibre(quiet = TRUE)

  expect_s3_class(fgv, "tbl_df")
  expect_identical(attr(fgv, "source"), "bundled")
  expect_true(all(new_fgv_series %in% fgv$name_simplified))
  expect_true(all(fgv_key$name_simplified %in% fgv$name_simplified))
})

test_that("get_dataset serves bundled FGV data on a fresh request", {
  withr::defer(clear_session_cache())
  clear_session_cache()

  fgv <- get_dataset("fgv_ibre", source = "fresh", quiet = TRUE)

  expect_true(all(new_fgv_series %in% fgv$name_simplified))
})
