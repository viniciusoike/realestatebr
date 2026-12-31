secovi_builder <- function() {
  path <- test_path("..", "..", "data-raw", "secovi", "build_snapshot.R")
  skip_if_not(file.exists(path), "Source-only SECOVI builder is not installed")
  env <- new.env(parent = globalenv())
  sys.source(path, env)
  return(env)
}

# Two pages of the September 2026 report, as pdftools::pdf_text() returns them.
september_pages <- function() {
  lines <- readLines(
    test_path("fixtures", "secovi", "pmi-2026-09.txt"),
    encoding = "UTF-8"
  )
  break_at <- which(lines == "\f")
  return(c(
    paste(lines[seq_len(break_at - 1)], collapse = "\n"),
    paste(lines[-seq_len(break_at)], collapse = "\n")
  ))
}

value_of <- function(data, variable, name) {
  return(data$value[data$variable == variable & data$name == name])
}

shift_month <- function(data, month, value = data$value) {
  data$date <- as.Date(month)
  data$value <- value
  return(data)
}

# Reading a report -------------------------------------------------------------

test_that("a monthly report gives every launch and sales series", {
  report <- secovi_builder()$parse_secovi_report(september_pages())

  expect_named(report, c("date", "category", "variable", "name", "value"))
  expect_equal(nrow(report), 18)
  expect_equal(unique(report$date), as.Date("2026-09-01"))

  expect_equal(value_of(report, "launches", "unidades"), 14547)
  expect_equal(
    value_of(report, "launches", "vgv_potencial_em_r_milhoes"),
    5702.7
  )
  expect_equal(value_of(report, "supply", "saldo_unidades"), 100825)
  expect_equal(value_of(report, "sales", "unidades"), 10765)
  expect_equal(value_of(report, "sales", "vgv_em_milhoes_de_r"), 4407.8)
  expect_equal(value_of(report, "sales", "vso_vendas_sobre_oferta"), 9.6)
  expect_equal(value_of(report, "sales_1rooms", "unidades"), 3459)
  expect_equal(value_of(report, "sales_2rooms", "vgv_em_milhoes_de_r"), 2532.8)
  expect_equal(value_of(report, "sales_3rooms", "vso_vendas_sobre_oferta"), 3)
  expect_equal(value_of(report, "sales_4rooms", "unidades"), 71)
})

test_that("the month comes from the summary, not from the stock dates", {
  # The May 2026 report prints April's dates next to May's stock.
  pages <- sub("30/09/2026", "31/08/2026", september_pages(), fixed = TRUE)
  pages <- sub("31/08/2026", "31/07/2026", pages, fixed = TRUE)

  report <- secovi_builder()$parse_secovi_report(pages)

  expect_equal(unique(report$date), as.Date("2026-09-01"))
})

test_that("a report whose figures do not add up is refused", {
  b <- secovi_builder()
  pages <- september_pages()

  sales <- sub(
    "10.765\n           OF",
    "10.766\n           OF",
    pages,
    fixed = TRUE
  )
  expect_false(identical(sales, pages))
  expect_error(b$parse_secovi_report(sales), "add up")

  stock <- sub(
    "7.196     3.023      100.825",
    "7.196     3.023      100.925",
    pages,
    fixed = TRUE
  )
  expect_false(identical(stock, pages))
  expect_error(b$parse_secovi_report(stock), "add up")
})

test_that("a report without the expected tables is refused", {
  b <- secovi_builder()
  pages <- september_pages()

  expect_error(b$parse_secovi_report(pages[1]), "table")
  expect_error(b$parse_secovi_report(pages[2]), "table")
  expect_error(
    b$parse_secovi_report(sub("VSO   Venda", "XXX   Venda", pages)),
    "VSO"
  )
})

test_that("a report with a changed layout is refused", {
  b <- secovi_builder()
  pages <- september_pages()
  swap <- function(from, to) {
    changed <- sub(from, to, pages)
    expect_false(identical(changed, pages))
    return(changed)
  }

  bedrooms <- swap("1 dorm     2 dorms", "2 dorms    1 dorm ")
  expect_error(b$parse_secovi_report(bedrooms), "bedroom")

  summary <- swap("MENSAL       NO ANO", "NO ANO       MENSAL")
  expect_error(b$parse_secovi_report(summary), "summary")
})

test_that("a summary that disagrees with the market table is refused", {
  b <- secovi_builder()
  pages <- september_pages()

  # Monthly and year-to-date launches trade places.
  launches <- sub(
    "14.547      105.908",
    "105.908     14.547 ",
    pages,
    fixed = TRUE
  )
  expect_false(identical(launches, pages))
  expect_error(b$parse_secovi_report(launches), "summary")

  # The launch VGV is only in the summary, so it has to fit the year to date.
  vgl <- sub(
    "5.702,7     51.480,5",
    "51.480,5    5.702,7 ",
    pages,
    fixed = TRUE
  )
  expect_false(identical(vgl, pages))
  expect_error(b$parse_secovi_report(vgl), "summary")
})

test_that("a month printed before the summary is ignored", {
  pages <- september_pages()
  pages[1] <- paste0("Compared with (ago/26)\n", pages[1])

  report <- secovi_builder()$parse_secovi_report(pages)

  expect_equal(unique(report$date), as.Date("2026-09-01"))
})

# Extending the frozen data ----------------------------------------------------

test_that("new months extend their series and leave the rest unchanged", {
  b <- secovi_builder()
  report <- b$parse_secovi_report(september_pages())
  august <- shift_month(report, "2026-08-01", report$value + 1)
  condo <- tibble::tibble(
    date = as.Date("2026-08-01"),
    category = "condo",
    variable = "icon",
    name = "total",
    value = 900
  )
  frozen <- dplyr::bind_rows(condo, august)

  extended <- b$extend_secovi(frozen, dplyr::bind_rows(august, report))

  expect_equal(nrow(extended), nrow(frozen) + 18)
  expect_equal(
    dplyr::semi_join(extended, frozen, by = names(frozen)),
    frozen
  )
  expect_equal(extended$date[extended$variable == "icon"], condo$date)
  sales <- extended[
    extended$variable == "sales" & extended$name == "unidades",
  ]
  expect_equal(sales$date, as.Date(c("2026-08-01", "2026-09-01")))
  # Each variable stays in one block, as in the published file.
  expect_equal(rle(extended$variable)$values, unique(frozen$variable))
})

test_that("reports that disagree with published months are refused", {
  b <- secovi_builder()
  report <- b$parse_secovi_report(september_pages())
  frozen <- shift_month(report, "2026-08-01")
  revised <- shift_month(report, "2026-08-01", report$value + 1)

  expect_error(
    b$extend_secovi(frozen, dplyr::bind_rows(revised, report)),
    "differ"
  )
})

test_that("published amounts with more decimals than the report still match", {
  b <- secovi_builder()
  report <- b$parse_secovi_report(september_pages())
  frozen <- shift_month(report, "2026-08-01")
  launch_vgv <- frozen$name == "vgv_potencial_em_r_milhoes"
  frozen$value[launch_vgv] <- frozen$value[launch_vgv] + 0.01

  extended <- b$extend_secovi(
    frozen,
    dplyr::bind_rows(shift_month(report, "2026-08-01"), report)
  )

  published <- extended[extended$date == as.Date("2026-08-01"), ]
  expect_equal(published$value, frozen$value)
})

test_that("counts and rates have to match exactly", {
  b <- secovi_builder()
  report <- b$parse_secovi_report(september_pages())
  august <- shift_month(report, "2026-08-01")
  frozen <- august
  vso <- frozen$name == "vso_vendas_sobre_oferta"
  frozen$value[vso] <- frozen$value[vso] + 0.04

  expect_error(
    b$extend_secovi(frozen, dplyr::bind_rows(august, report)),
    "differ"
  )
})

test_that("a published month without one of the series is refused", {
  b <- secovi_builder()
  report <- b$parse_secovi_report(september_pages())
  august <- shift_month(report, "2026-08-01")
  july <- shift_month(report, "2026-07-01")
  frozen <- dplyr::bind_rows(july, august)
  frozen <- frozen[
    !(frozen$name == "vgv_potencial_em_r_milhoes" &
      frozen$date == as.Date("2026-07-01")),
  ]

  expect_error(
    b$extend_secovi(frozen, dplyr::bind_rows(july, august, report)),
    "missing"
  )
})

test_that("reports that leave a gap or overlap no month are refused", {
  b <- secovi_builder()
  report <- b$parse_secovi_report(september_pages())
  july <- shift_month(report, "2026-07-01")

  expect_error(b$extend_secovi(july, report), "overlap")
  expect_error(b$extend_secovi(july, dplyr::bind_rows(july, report)), "gap")
})

# Downloading the reports ------------------------------------------------------

# A folder that stands in for the SECOVI-SP site, with one report.
fake_site <- function(content = "report") {
  site <- withr::local_tempdir(.local_envir = parent.frame())
  dir.create(file.path(site, "2026"))
  file <- file.path(site, "2026", "202601-pmi.pdf")
  writeLines(content, file)
  return(list(
    url = paste0("file://", site, "/"),
    reports = tibble::tibble(
      month = "2026-01",
      path = "2026/202601-pmi.pdf",
      sha256 = unname(tools::sha256sum(file))
    )
  ))
}

test_that("reports are downloaded into a folder that does not exist yet", {
  skip_if_not(getRversion() >= "4.5.0", "tools::sha256sum() needs R 4.5")
  skip_on_os("windows")
  b <- secovi_builder()
  site <- fake_site()
  report_dir <- file.path(withr::local_tempdir(), "new", "reports")

  paths <- b$download_secovi_reports(report_dir, site$reports, site$url)

  expect_equal(paths, file.path(report_dir, "202601-pmi.pdf"))
  expect_equal(readLines(paths), "report")
})

test_that("an incomplete download is refused and can be tried again", {
  skip_if_not(getRversion() >= "4.5.0", "tools::sha256sum() needs R 4.5")
  skip_on_os("windows")
  b <- secovi_builder()
  whole <- fake_site()
  partial <- fake_site("rep")
  report_dir <- withr::local_tempdir()

  expect_error(
    b$download_secovi_reports(report_dir, whole$reports, partial$url),
    "2026-01"
  )
  expect_length(list.files(report_dir, all.files = TRUE, no.. = TRUE), 0)

  paths <- b$download_secovi_reports(report_dir, whole$reports, whole$url)
  expect_equal(readLines(paths), "report")
})

test_that("a wrong file already in the folder is named in the error", {
  skip_if_not(getRversion() >= "4.5.0", "tools::sha256sum() needs R 4.5")
  b <- secovi_builder()
  site <- fake_site()
  report_dir <- withr::local_tempdir()
  writeLines("rep", file.path(report_dir, "202601-pmi.pdf"))

  expect_error(
    b$download_secovi_reports(report_dir, site$reports, site$url),
    "Delete\\s.*202601-pmi\\.pdf"
  )
})

test_that("a report that cannot be saved is an error", {
  skip_if_not(getRversion() >= "4.5.0", "tools::sha256sum() needs R 4.5")
  skip_on_os("windows")
  b <- secovi_builder()
  b$file.rename <- function(from, to) FALSE
  site <- fake_site()

  expect_error(
    b$download_secovi_reports(withr::local_tempdir(), site$reports, site$url),
    "Cannot save"
  )
})

test_that("the build saves the extended data in a folder that does not exist", {
  skip_if_not_installed("pdftools")
  b <- secovi_builder()
  september <- september_pages()
  august <- sub("(set/26)", "(ago/26)", september, fixed = TRUE)
  b$secovi_reports <- tibble::tibble(month = c("2026-08", "2026-09"))
  b$download_secovi_reports <- function(report_dir) c("august", "september")
  local_mocked_bindings(
    pdf_text = function(pdf, ...) {
      if (pdf == "august") august else september
    },
    .package = "pdftools"
  )
  dir <- withr::local_tempdir()
  published <- file.path(dir, "published.rds")
  output <- file.path(dir, "new", "folder", "secovi_sp.rds")
  saveRDS(b$parse_secovi_report(august), published)

  suppressMessages(b$build_secovi_snapshot(published, dir, output))

  saved <- readRDS(output)
  expect_equal(nrow(saved), 36)
  expect_equal(max(saved$date), as.Date("2026-09-01"))
})
