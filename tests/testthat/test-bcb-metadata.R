# Tests for the bundled bcb_metadata table and the series each level returns.

bcb_row <- function(code) {
  metadata <- realestatebr::bcb_metadata
  metadata[metadata$code_bcb == code, ]
}

# Codes returned by a hierarchy level, without calling the API
bcb_level <- function(table) {
  local_mocked_bindings(
    download_bcb_series = function(codes_bcb, ...) {
      tibble::tibble(
        date = as.Date("2026-01-01"),
        value = 1,
        code_bcb = codes_bcb
      )
    }
  )
  get_bcb_series(table = table, quiet = TRUE)
}

test_that("labor force, employment and disposable income are secondary series", {
  secondary <- bcb_level("secondary")
  primary <- bcb_level("primary")
  new_series <- c(
    forca_trabalho = 24378,
    pessoas_ocupadas = 24379,
    renda_disponivel_dessaz = 29027
  )

  expect_false(any(new_series %in% primary$code_bcb))
  expect_equal(
    secondary$name_simplified[match(new_series, secondary$code_bcb)],
    names(new_series)
  )
})

test_that("the new series state their unit and first observation", {
  expect_equal(bcb_row(24378)$unit, "People (thousand)")
  expect_equal(bcb_row(24379)$unit, "People (thousand)")
  expect_equal(bcb_row(29027)$unit, "R$ (million)")

  expect_equal(bcb_series_first_date(24378), as.Date("2012-03-01"))
  expect_equal(bcb_series_first_date(24379), as.Date("2012-03-01"))
  expect_equal(bcb_series_first_date(29027), as.Date("2003-03-01"))
})

test_that("disposable income is labeled as real, adjusted and smoothed", {
  income <- bcb_row(29027)

  expect_match(income$name, "real", ignore.case = TRUE)
  expect_match(income$name, "seasonally adjusted", ignore.case = TRUE)
  expect_match(income$name, "3-month moving average", ignore.case = TRUE)
  expect_match(income$name_pt, "valores constantes", ignore.case = TRUE)
  expect_match(income$name_pt, "com ajuste sazonal", ignore.case = TRUE)
  expect_match(income$name_pt, "média móvel trimestral", ignore.case = TRUE)
})

test_that("each series appears once in bcb_metadata", {
  expect_equal(anyDuplicated(realestatebr::bcb_metadata$code_bcb), 0L)
  expect_equal(anyDuplicated(realestatebr::bcb_metadata$name_simplified), 0L)
})

test_that("bcb_metadata has no C1 control characters", {
  is_text <- vapply(realestatebr::bcb_metadata, is.character, logical(1))
  text <- unlist(realestatebr::bcb_metadata[is_text])
  has_control <- vapply(
    text,
    \(x) any(utf8ToInt(enc2utf8(x)) %in% 0x80:0x9f),
    logical(1)
  )

  expect_equal(unname(text[has_control]), character())
})

test_that("the total services index is labeled as not seasonally adjusted", {
  services <- bcb_row(23982)

  # The short name is misleading but kept, because existing code filters on it
  expect_equal(services$name_simplified, "pms_total_dessaz")
  expect_match(services$name, "not seasonally adjusted", ignore.case = TRUE)
  expect_match(services$name_pt, "sem ajuste sazonal", ignore.case = TRUE)
})

test_that("average earnings are labeled as main job only", {
  expect_match(bcb_row(24382)$name, "main job")
  expect_match(bcb_row(24382)$name_pt, "trabalho principal")
})

test_that("index labels state the current base period", {
  for (code in c(28503, 28509, 28511)) {
    labels <- c(bcb_row(code)$name, bcb_row(code)$name_pt)
    expect_no_match(labels, "2012=100")
    expect_match(bcb_row(code)$name_pt, "2022=100")
  }
  expect_match(bcb_row(11752)$name, "Jun/1994=100", fixed = TRUE)
})

test_that("the retail sales label names Brazil correctly", {
  expect_match(bcb_row(28473)$name_pt, "Brasil", fixed = TRUE)
})

test_that("bcb_metadata matches its source CSV", {
  csv <- test_path("../../data-raw/bcb_metadata.csv")
  skip_if_not(file.exists(csv), "Source data unavailable in installed package")

  # A mismatch means the CSV was edited without rebuilding the .rda
  source_table <- readr::read_csv(csv, col_types = "dccccccDDci")
  # Subsetting drops the column specification that readr attaches
  expect_identical(realestatebr::bcb_metadata, source_table[])
})
