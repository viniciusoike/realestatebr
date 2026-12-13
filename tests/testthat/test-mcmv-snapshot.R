mcmv_builder <- function() {
  testthat::skip_if_not(
    file.exists(testthat::test_path(
      "..",
      "..",
      "data-raw",
      "mcmv",
      "build_snapshot.R"
    )),
    "Source-only MCMV builder is not installed"
  )
  root <- normalizePath(testthat::test_path("..", ".."))
  env <- new.env(parent = globalenv())
  withr::with_dir(root, sys.source("data-raw/mcmv/build_snapshot.R", env))
  return(env)
}

test_that("known MCMV layouts preserve schema and parse explicit locales", {
  skip_if_not_installed("duckdb", "1.5.5")
  b <- mcmv_builder()
  con <- DBI::dbConnect(duckdb::duckdb())
  withr::defer(DBI::dbDisconnect(con, shutdown = TRUE))
  registry <- yaml::read_yaml(test_path("../../inst/extdata/datasets.yaml"))$datasets$mcmv
  for (layout in names(b$mcmv_layouts(registry))) {
    adapter <- b$mcmv_layouts(registry)[[layout]]
    path <- test_path("fixtures/mcmv", paste0(layout, ".csv"))
    b$create_mcmv_table(con, path, layout, registry, "fixture")
    dat <- DBI::dbGetQuery(con, "SELECT * FROM fixture")
    expect_equal(nrow(dat), 3L)
    expect_named(dat, unname(vapply(registry$categories[[adapter$table]]$source_columns, `[[`, "", "name")))
    if (adapter$table == "financing") {
      expect_equal(dat$birth_date, as.Date(rep(NA_character_, 3)))
    }
    if (layout == "financing_july") {
      expect_equal(dat$amount_financed[1], 144415.57)
      expect_equal(dat$project_name, rep(NA_character_, 3))
    }
    if (layout == "financing_march") expect_equal(dat$sex, rep(NA_character_, 3))
    if (layout == "summary_annual") {
      expect_equal(dat$code_muni_6[1], "110001")
      expect_equal(dat$contract_year[1], 2009L)
      expect_equal(dat$contract_month, rep(NA_integer_, 3))
    }
    if (grepl("projects_", layout)) expect_equal(dat$amount_contracted[1], 13898046.25)
    if (layout == "financing_november") {
      expect_equal(dat$reference_date, as.Date(rep("2026-11-19", 3)))
      expect_equal(dat$contract_date, as.Date(c("2026-01-01", "2026-01-02", "2026-01-03")))
      expect_equal(dat$name_muni, c("JI-PARAN\u00c1", "MACAP\u00c1", "IRANDUBA"))
      expect_equal(dat$subsidy_fgts_interest, c(20000.25, 0, 0))
      expect_equal(dat$project_name, rep(NA_character_, 3))
    }
    if (layout == "summary_november") {
      expect_equal(dat$reference_date, as.Date(rep("2026-11-27", 3)))
      expect_equal(dat$contract_year, c(2025L, 2026L, 2026L))
      expect_equal(dat$amount_financed, c(151340.11, 100000.5, 1009911.05))
      expect_equal(dat$income_band, rep(NA_character_, 3))
    }
    if (layout == "projects_november") {
      expect_equal(dat$reference_date, as.Date(rep("2026-10-31", 3)))
      expect_equal(dat$code_muni_6, c("520140", "330330", "330455"))
      expect_equal(dat$name_muni[1:2], c("Aparecida de Goi\u00e2nia", "Niter\u00f3i"))
    }
  }
})

test_that("the MCMV schema matches the one released clients accept", {
  # realestatebr 1.3.0 rejects snapshots with any other schema hash.
  b <- mcmv_builder()
  info <- yaml::read_yaml(test_path("../../inst/extdata/datasets.yaml"))$datasets$mcmv
  released <- "c833f97a3205d0b7890b2508bfcd51de47fef354b810eb25543f7c58f15007f9"
  expect_identical(b$snapshot_schema_hash(b$snapshot_schema(info$categories)), released)
  expect_identical(info$query_manifest$schema_sha256, released)
})

test_that("the November layouts reject unknown headers, wrong dates and other encodings", {
  skip_if_not_installed("duckdb", "1.5.5")
  b <- mcmv_builder()
  con <- DBI::dbConnect(duckdb::duckdb())
  withr::defer(DBI::dbDisconnect(con, shutdown = TRUE))
  info <- yaml::read_yaml(test_path("../../inst/extdata/datasets.yaml"))$datasets$mcmv
  path <- withr::local_tempfile(fileext = ".csv")
  read_latin1 <- function(layout) {
    lines <- readLines(test_path("fixtures/mcmv", paste0(layout, ".csv")), encoding = "latin1")
    return(enc2utf8(lines))
  }
  expect_rejected <- function(lines, layout, message, encoding = "latin1") {
    writeLines(iconv(lines, "UTF-8", encoding), path, useBytes = TRUE)
    expect_error(b$create_mcmv_table(con, path, layout, info, "fixture"), message)
  }
  financing <- read_latin1("financing_november")
  projects <- read_latin1("projects_november")

  expect_rejected(sub("hash_contrato", "cpf_mutuario", financing), "financing_november", "headers changed")
  expect_rejected(paste0(financing, ";x"), "financing_november", "headers changed")
  expect_rejected(sub("dt_termino_obra", "dt_entrega", projects), "projects_november", "headers changed")
  for (replacement in list(c("2026-11-19", "19/11/2026"), c("2026-01-01", "26-01-01"),
    c("2026-01-01", "2026-02-30"), c("1980-01-01", "01/01/1980"))) {
    expect_rejected(sub(replacement[1], replacement[2], financing, fixed = TRUE),
      "financing_november", "invalid numeric/date")
  }
  expect_rejected(financing, "financing_november", "not latin-1 encoded", encoding = "UTF-8")
  # UTF-8 lowercase accents are valid Latin-1 bytes, so DuckDB cannot reject them.
  expect_rejected(projects, "projects_november", "expects Latin-1", encoding = "UTF-8")

  # The source has a project with more units delivered than contracted.
  negative <- sub(";336;336;0;0;", ";336;416;-80;0;", projects, fixed = TRUE)
  writeLines(iconv(negative, "UTF-8", "latin1"), path, useBytes = TRUE)
  b$create_mcmv_table(con, path, "projects_november", info, "fixture")
  expect_equal(DBI::dbGetQuery(con, "SELECT units_outstanding FROM fixture")[[1]], c(-80L, 0L, 0L))
  expect_rejected(sub(";336;336;0;0;", ";336;-336;0;0;", projects, fixed = TRUE),
    "projects_november", "invalid numeric/date")
})

test_that("the November summary is compared with contracts by municipality and year", {
  skip_if_not_installed("duckdb", "1.5.5")
  b <- mcmv_builder()
  build <- function(summary_lines, financing = NULL) {
    financing_path <- test_path("fixtures/mcmv/financing_november.csv")
    if (!is.null(financing)) {
      lines <- readLines(financing_path, encoding = "latin1")
      financing_path <- withr::local_tempfile(fileext = ".csv")
      lines <- sub(financing[1], financing[2], enc2utf8(lines), fixed = TRUE)
      writeLines(iconv(lines, "UTF-8", "latin1"), financing_path, useBytes = TRUE)
    }
    summary_path <- withr::local_tempfile(fileext = ".csv")
    writeLines(iconv(summary_lines, "UTF-8", "latin1"), summary_path, useBytes = TRUE)
    path <- b$build_mcmv_snapshot(
      c(financing = financing_path, financing_summary = summary_path,
        subsidized_projects = test_path("fixtures/mcmv/projects_november.csv")),
      output_dir = withr::local_tempfile(), version = "2026-11-19",
      registry_path = test_path("../../inst/extdata/datasets.yaml"))
    return(jsonlite::read_json(path)$validation$reconciliation)
  }
  header <- readLines(test_path("fixtures/mcmv/summary_november.csv"), n = 1L)
  matching <- c(header,
    "2026-11-27;\"110012\";JI-PARAN\u00c1;RO;\"2026\";1;100.000,5;30.000,25",
    "2026-11-27;\"160030\";MACAP\u00c1;AP;\"2026\";1;110.000;0",
    "2026-11-27;\"130185\";IRANDUBA;AM;\"2026\";1;120.000;0")

  result <- build(matching)
  expect_identical(result$status, "compared")
  expect_identical(result$group_count, 3L)
  expect_identical(result$unmatched_groups, 0L)
  expect_identical(result$amount_mismatches, 0L)

  expect_identical(build(sub("110.000;0", "110.001;0", matching, fixed = TRUE))$amount_mismatches, 1L)
  expect_identical(build(matching[-4])$unmatched_groups, 1L)

  # A one-cent gap is within tolerance whatever its floating-point error.
  one_cent <- sub("110.000;0", "110.000,01;0", matching, fixed = TRUE)
  expect_identical(build(one_cent)$amount_mismatches, 0L)
  binary_gap <- build(sub("110.000;0", "262.144,01;0", matching, fixed = TRUE),
    financing = c("110.000;0;0;0;0", "262.144;0;0;0;0"))
  expect_identical(binary_gap$amount_mismatches, 0L)
  two_cents <- sub("110.000;0", "110.000,02;0", matching, fixed = TRUE)
  expect_identical(build(two_cents)$amount_mismatches, 1L)
})

test_that("build errors never print borrower data from a malformed source row", {
  skip_if_not_installed("duckdb", "1.5.5")
  b <- mcmv_builder()
  lines <- readLines(test_path("fixtures/mcmv/financing_november.csv"), encoding = "latin1")
  # The malformed row sits beyond the rows DuckDB samples to detect the format.
  bad_row <- sub("1980-01-01", "1981-12-31", sub("0{31}1", "SECRETHASH", lines[2]))
  # Row content that imitates DuckDB's own diagnostics must not get through either.
  bad_row <- sub("SECRETHASH", "File is not secrethash encoded", bad_row)
  bad_row <- sub("IRANDUBA|JI-PARAN.", "CSV Error on Line: 19811231", bad_row)
  lines <- c(lines, rep(lines[2], 30000), paste0(bad_row, ";extra"))
  financing <- withr::local_tempfile(fileext = ".csv")
  writeLines(iconv(enc2utf8(lines), "UTF-8", "latin1"), financing, useBytes = TRUE)

  error <- expect_error(b$build_mcmv_snapshot(
    c(financing = financing, financing_summary = test_path("fixtures/mcmv/summary_november.csv"),
      subsidized_projects = test_path("fixtures/mcmv/projects_november.csv")),
    output_dir = withr::local_tempfile(), version = "2026-11-19",
    registry_path = test_path("../../inst/extdata/datasets.yaml")))
  printed <- paste(c(conditionMessage(error), format(error), utils::capture.output(print(error))), collapse = " ")
  expect_no_match(printed, "secrethash|1981-12-31|19811231", ignore.case = TRUE)
  expect_match(printed, "financing")
  expect_match(printed, "30005")
  expect_null(error$parent)
})

test_that("November defaults withhold borrower data and name it in the manifest", {
  skip_if_not_installed("duckdb", "1.5.5")
  b <- mcmv_builder()
  output <- withr::local_tempfile()
  sources <- c(financing = "financing", financing_summary = "summary", subsidized_projects = "projects")
  sources[] <- test_path("fixtures/mcmv", paste0(sources, "_november.csv"))
  path <- b$build_mcmv_snapshot(sources, output_dir = output, version = "2026-11-19",
    registry_path = test_path("../../inst/extdata/datasets.yaml"))
  files <- jsonlite::read_json(path)$source$files
  expect_equal(unlist(files$financing$unpublished_columns), c("hash_contrato", "dte_nascimento"))
  expect_equal(unlist(files$financing$absent_columns), "project_name")
  expect_false(any(c("birth_date", "hash_contrato") %in% unlist(files$financing$available_columns)))
  expect_length(files$financing_summary$unpublished_columns, 0L)
  expect_equal(unlist(files$subsidized_projects$unpublished_columns), "dt_termino_obra")
  expect_equal(unlist(files$financing_summary$absent_columns), c("region", "contract_month", "income_band"))

  withr::local_options(realestatebr.query_manifest_urls = c(mcmv = path))
  catalog <- query_dataset("mcmv", version = "2026-11-19", quiet = TRUE)
  withr::defer(close(catalog))
  expect_false(any(c("hash_contrato", "dte_nascimento") %in% colnames(catalog$financing)))
  expect_false("dt_termino_obra" %in% colnames(catalog$subsidized_projects))
  financing <- dplyr::collect(catalog$financing)
  expect_true(all(is.na(financing$birth_date)))
  expect_setequal(financing$name_muni, c("JI-PARAN\u00c1", "MACAP\u00c1", "IRANDUBA"))
})

test_that("the build workflow offers every layout and defaults to the builder's", {
  b <- mcmv_builder()
  workflow <- test_path("../../.github/workflows/build_mcmv_snapshot.yml")
  skip_if_not(file.exists(workflow))
  # YAML 1.1 reads the `on` key as TRUE.
  inputs <- yaml::read_yaml(workflow)[["TRUE"]]$workflow_dispatch$inputs
  info <- yaml::read_yaml(test_path("../../inst/extdata/datasets.yaml"))$datasets$mcmv
  defaults <- eval(formals(b$build_mcmv_snapshot)$layouts)
  tables <- vapply(b$mcmv_layouts(info), `[[`, "", "table")
  keys <- c(financing = "financing_layout", financing_summary = "summary_layout",
    subsidized_projects = "projects_layout")
  for (table in names(keys)) {
    expect_identical(inputs[[keys[[table]]]]$default, defaults[[table]])
    expect_setequal(inputs[[keys[[table]]]]$options, names(tables)[tables == table])
  }
})

mcmv_july_layouts <- c(financing = "financing_july",
  financing_summary = "summary_monthly", subsidized_projects = "projects_june")

mcmv_fixture_sources <- function() {
  return(c(financing = test_path("fixtures/mcmv/financing_july.csv"),
    financing_summary = test_path("fixtures/mcmv/summary_monthly.csv"),
    subsidized_projects = test_path("fixtures/mcmv/projects_june.csv")))
}

test_that("MCMV adapters reject drift, invalid numerics and nonmidnight dates", {
  skip_if_not_installed("duckdb", "1.5.5")
  b <- mcmv_builder()
  con <- DBI::dbConnect(duckdb::duckdb())
  withr::defer(DBI::dbDisconnect(con, shutdown = TRUE))
  info <- yaml::read_yaml(test_path("../../inst/extdata/datasets.yaml"))$datasets$mcmv
  original <- readLines(test_path("fixtures/mcmv/financing_july.csv"))
  path <- tempfile(fileext = ".csv")
  withr::defer(unlink(path))
  for (replacement in list(c("cod_ibge", "unknown_column"),
    c("144.415,57", "144,415.57"), c("00:00:00.000", "12:00:00.000"))) {
    writeLines(gsub(replacement[1], replacement[2], original, fixed = TRUE), path)
    expect_error(b$create_mcmv_table(con, path, "financing_july", info, "fixture"),
      "headers changed|invalid numeric/date")
  }
  expect_error(b$create_mcmv_table(con, path, "unknown", info, "fixture"), "Unrecognized")
  expect_error(b$create_mcmv_table(con, test_path("fixtures/mcmv/projects_june.csv"),
    "projects_march", info, "fixture"), "invalid numeric/date")
  writeLines(sub(';"co_sexo"$', '', original[1]), path)
  expect_error(b$create_mcmv_table(con, path, "financing_july", info, "fixture"), "headers changed")
})

test_that("MCMV keeps categories, NULLs and exact repeated observations", {
  skip_if_not_installed("duckdb", "1.5.5")
  b <- mcmv_builder()
  con <- DBI::dbConnect(duckdb::duckdb())
  withr::defer(DBI::dbDisconnect(con, shutdown = TRUE))
  info <- yaml::read_yaml(test_path("../../inst/extdata/datasets.yaml"))$datasets$mcmv
  dat <- utils::read.csv2(test_path("fixtures/mcmv/financing_july.csv"),
    colClasses = "character", check.names = FALSE, na.strings = "")
  dat$bln_cotista <- c("S", "1", "unrecognized")
  dat$txt_compatibilidade_faixa_renda <- c("4", "Fora MCMV/CVA", NA)
  dat$txt_tipo_imovel <- c("Rural", "RURAL", " rural ")
  dat$data_assinatura_financiamento[3] <- NA
  dat[["vlr_subsidio_equil\u00edbrio_fgts"]][1] <- NA
  dat <- rbind(dat, dat[1, ])
  path <- tempfile(fileext = ".csv")
  withr::defer(unlink(path))
  utils::write.table(dat, path, sep = ";", row.names = FALSE, na = "", fileEncoding = "UTF-8")
  b$create_mcmv_table(con, path, "financing_july", info, "fixture")
  result <- DBI::dbGetQuery(con, "SELECT * FROM fixture")
  expect_equal(result$fgts_account_holder, dat$bln_cotista)
  expect_equal(result$income_band, dat$txt_compatibilidade_faixa_renda)
  expect_equal(result$property_type, dat$txt_tipo_imovel)
  expect_equal(as.list(result[1, ]), as.list(result[4, ]))
  expect_equal(sum(is.na(result$subsidy_fgts_interest)), 2L)
  expect_equal(sum(is.na(result$contract_date)), 1L)
})

test_that("MCMV snapshots use existing lazy catalog and manifest contracts", {
  skip_if_not_installed("duckdb", "1.5.5")
  b <- mcmv_builder()
  output <- tempfile("mcmv-snapshot-")
  withr::defer(unlink(output, recursive = TRUE))
  path <- b$build_mcmv_snapshot(mcmv_fixture_sources(), mcmv_july_layouts, output_dir = output,
    version = "2026-07-24", registry_path = test_path("../../inst/extdata/datasets.yaml"))
  withr::local_options(realestatebr.query_manifest_urls = c(mcmv = path))
  catalog <- query_dataset("mcmv", version = "2026-07-24", quiet = TRUE)
  withr::defer(close(catalog))
  expect_s3_class(catalog$financing, "tbl_lazy")
  result <- catalog$financing |>
    dplyr::filter(state == "RO") |>
    dplyr::summarise(units = sum(units_financed)) |>
    dplyr::collect()
  expect_equal(result$units, 3)
  owner <- attr(catalog, "connection_owner")
  close(catalog)
  close(catalog)
  expect_identical(DBI::dbIsValid(owner$connection), FALSE)
  expect_error(query_dataset("mcmv", version = "2025-01-01"), "not available")
  manifest <- jsonlite::read_json(path)
  expect_equal(manifest$tables$financing$rows, 3)
  expect_equal(unlist(manifest$source$files$financing$absent_columns), c("birth_date", "project_name"))
  expect_equal(manifest$tables$financing$reference_dates[[1]], "2026-07-24")
  expect_equal(manifest$tables$subsidized_projects$reference_dates[[1]], "2026-06-30")
  manifest$schema_sha256 <- paste(rep("0", 64), collapse = "")
  jsonlite::write_json(manifest, path, auto_unbox = TRUE)
  expect_error(query_dataset("mcmv"), "not compatible")
  expect_error(b$build_mcmv_snapshot(mcmv_fixture_sources(), mcmv_july_layouts, output_dir = output,
    version = "2026-07-24", registry_path = test_path("../../inst/extdata/datasets.yaml")), "already exists")
})

test_that("failed MCMV builds clean staging", {
  skip_if_not_installed("duckdb", "1.5.5")
  b <- mcmv_builder()
  output <- tempfile()
  withr::defer(unlink(output, recursive = TRUE))
  sources <- mcmv_fixture_sources()
  sources[1] <- "missing.csv"
  expect_error(b$build_mcmv_snapshot(sources, mcmv_july_layouts, output_dir = output,
    registry_path = test_path("../../inst/extdata/datasets.yaml")), "Missing source")
  expect_length(list.files(output, all.files = FALSE), 0L)
})

test_that("MCMV snapshots reject empty source tables", {
  skip_if_not_installed("duckdb", "1.5.5")
  b <- mcmv_builder()
  sources <- mcmv_fixture_sources()
  for (table in names(sources)) {
    output <- tempfile("mcmv-empty-")
    empty <- tempfile(fileext = ".csv")
    writeLines(readLines(sources[[table]], n = 1L), empty)
    changed <- sources
    changed[[table]] <- empty
    expect_error(
      b$build_mcmv_snapshot(changed, mcmv_july_layouts, output_dir = output,
        version = "2026-07-24", registry_path = test_path("../../inst/extdata/datasets.yaml")),
      "no rows|empty"
    )
    expect_length(list.files(output, all.files = FALSE), 0L)
    unlink(c(output, empty), recursive = TRUE)
  }
})

test_that("monthly MCMV summaries must reconcile before finalization", {
  skip_if_not_installed("duckdb", "1.5.5")
  b <- mcmv_builder()
  sources <- mcmv_fixture_sources()
  original <- readLines(sources[["financing_summary"]])
  for (changed_lines in list(
    sub("24/07/2026", "25/07/2026", original, fixed = TRUE),
    sub("144415.57", "144416.57", original, fixed = TRUE)
  )) {
    output <- tempfile("mcmv-reconciliation-")
    changed <- tempfile(fileext = ".csv")
    writeLines(changed_lines, changed)
    inputs <- sources
    inputs[["financing_summary"]] <- changed
    expect_error(
      b$build_mcmv_snapshot(inputs, mcmv_july_layouts, output_dir = output,
        version = "2026-07-24", registry_path = test_path("../../inst/extdata/datasets.yaml")),
      "reconciliation|reference dates"
    )
    expect_length(list.files(output, all.files = FALSE), 0L)
    unlink(c(output, changed), recursive = TRUE)
  }
})

test_that("historical annual MCMV summaries remain explicitly not comparable", {
  skip_if_not_installed("duckdb", "1.5.5")
  b <- mcmv_builder()
  sources <- mcmv_fixture_sources()
  sources[["financing_summary"]] <- test_path("fixtures/mcmv/summary_annual.csv")
  layouts <- c(financing = "financing_july", financing_summary = "summary_annual",
    subsidized_projects = "projects_june")
  output <- tempfile("mcmv-annual-")
  withr::defer(unlink(output, recursive = TRUE))
  path <- b$build_mcmv_snapshot(sources, layouts = layouts, output_dir = output,
    version = "2026-07-24", registry_path = test_path("../../inst/extdata/datasets.yaml"))
  expect_identical(jsonlite::read_json(path)$validation$reconciliation$status,
    "not comparable")
})

test_that("only an identical existing MCMV release can be promoted", {
  b <- mcmv_builder()
  candidate <- list(
    dataset = "mcmv", version = "2026-07-24", schema_version = 1L,
    schema_sha256 = "schema", retrieved_at = "first run",
    source = list(organization = "Ministry", url = "https://example.test/page",
      license = "Reviewed", files = list(
        financing = list(sha256 = "source", url = "https://example.test/source.csv",
          layout = "financing_july", source_rows = 3)
      )),
    tables = list(financing = list(rows = 3, record_fingerprint = "records",
      columns = list(list(name = "state", type = "VARCHAR")),
      files = list("financing.parquet"), bytes = 10, sha256 = "parquet"))
  )
  published <- candidate
  published$retrieved_at <- "earlier run"
  assets <- list(
    list(name = "financing.parquet", size = 10),
    list(name = "manifest.json", size = 20)
  )
  expect_invisible(b$validate_mcmv_existing_release(candidate, published, assets))

  published$source$files$financing$sha256 <- "other source"
  expect_error(b$validate_mcmv_existing_release(candidate, published, assets),
    "does not match")
  published <- candidate
  published$tables$financing$record_fingerprint <- "other records"
  expect_error(b$validate_mcmv_existing_release(candidate, published, assets),
    "does not match")
  published <- candidate
  expect_error(b$validate_mcmv_existing_release(candidate, published, assets[-1]),
    "assets")
  assets[[1]]$size <- 9
  expect_error(b$validate_mcmv_existing_release(candidate, published, assets),
    "assets")

  empty <- candidate
  empty$tables$financing$files <- list()
  expect_error(b$validate_mcmv_existing_release(empty, empty, assets[2]),
    "assets")
})

test_that("MCMV is listed and points to versioned GitHub releases", {
  expect_equal(sum(list_datasets()$name == "mcmv"), 1L)
  info <- get_dataset_info("mcmv")$technical_info$query_manifest
  expect_identical(
    info$latest_url,
    paste0(
      "https://github.com/viniciusoike/realestatebr/releases/",
      "download/mcmv-v1-latest/latest.json"
    )
  )
  expect_identical(
    info$version_url_template,
    paste0(
      "https://github.com/viniciusoike/realestatebr/releases/",
      "download/mcmv-{version}/manifest.json"
    )
  )
})

test_that("shared snapshot schema hashing preserves CNO checksum", {
  b <- mcmv_builder()
  info <- yaml::read_yaml(test_path("../../inst/extdata/datasets.yaml"))$datasets$cno
  expect_identical(b$snapshot_schema_hash(b$snapshot_schema(info$categories)),
    info$query_manifest$schema_sha256)
})
