mcmv_discovery <- function() {
  testthat::skip_if_not(
    file.exists(testthat::test_path(
      "..",
      "..",
      "data-raw",
      "mcmv",
      "discover_sources.R"
    )),
    "Source-only MCMV builder is not installed"
  )
  root <- normalizePath(testthat::test_path("..", ".."))
  env <- new.env(parent = globalenv())
  withr::with_dir(root, sys.source("data-raw/mcmv/discover_sources.R", env))
  return(env)
}

landing_html <- function(extra = character()) {
  html <- readLines(test_path("fixtures/mcmv/landing.html"), encoding = "UTF-8")
  closing <- which(html == "  </body>")
  return(c(html[seq_len(closing - 1)], extra, html[closing:length(html)]))
}

mcmv_response <- function(status, body = "{}") {
  structure(
    list(
      status_code = status,
      content = charToRaw(body),
      headers = list(`content-type` = "application/json"),
      url = "https://example.test/latest.json"
    ),
    class = "response"
  )
}

test_that("discovery finds one data file per table on the landing page", {
  d <- mcmv_discovery()
  urls <- d$discover_mcmv_sources(landing_html())
  expect_named(urls, c("financing", "financing_summary", "subsidized_projects"))
  expect_match(
    urls[["financing"]],
    "/view_dados_abertos_fgts_analitico_20261127[.]zip$"
  )
  expect_match(
    urls[["financing_summary"]],
    "/view_dados_abertos_fgts_sintetico_20261130[.]zip$"
  )
  expect_match(
    urls[["subsidized_projects"]],
    "/view_dados_abertos_ogu_20261127[.]zip$"
  )
})

test_that("discovery ignores repeated links to the same file", {
  d <- mcmv_discovery()
  html <- landing_html()
  repeated <- grep("view_dados_abertos_fgts_analitico_", html, value = TRUE)
  urls <- d$discover_mcmv_sources(c(html[1:4], repeated, html[-(1:4)]))
  expect_length(urls, 3L)
})

test_that("discovery fails when a table has no link", {
  d <- mcmv_discovery()
  html <- landing_html()
  expect_error(
    d$discover_mcmv_sources(grep(
      "view_dados_abertos_ogu_",
      html,
      value = TRUE,
      invert = TRUE
    )),
    "subsidized_projects"
  )
})

test_that("discovery picks the newest vintage and warns about older ones", {
  d <- mcmv_discovery()
  newer <- '<a href="https://www.gov.br/arquivos/view_dados_abertos_ogu_20270131.zip">x</a>'
  older <- '<a href="https://www.gov.br/arquivos/view_dados_abertos_ogu_20251231.zip">x</a>'
  expect_warning(
    urls <- d$discover_mcmv_sources(landing_html(c(older, newer))),
    "view_dados_abertos_ogu_20251231[.]zip"
  )
  expect_identical(
    urls[["subsidized_projects"]],
    "https://www.gov.br/arquivos/view_dados_abertos_ogu_20270131.zip"
  )
  expect_match(
    urls[["financing"]],
    "/view_dados_abertos_fgts_analitico_20261127[.]zip$"
  )
})

test_that("discovery ignores repeated dates among older vintages", {
  d <- mcmv_discovery()
  older <- c(
    '<a href="https://www.gov.br/arquivos/view_dados_abertos_ogu_20250101.zip">x</a>',
    '<a href="https://www.gov.br/arquivos/view_dados_abertos_ogu_20250101_v2.zip">x</a>',
    '<a href="https://www.gov.br/arquivos/view_dados_abertos_ogu_20270131.zip">x</a>'
  )
  expect_warning(
    urls <- d$discover_mcmv_sources(landing_html(older)),
    "newest"
  )
  expect_match(urls[["subsidized_projects"]], "_20270131[.]zip$")
})

test_that("discovery fails when vintages cannot be ordered by date", {
  d <- mcmv_discovery()
  same_day <- '<a href="https://www.gov.br/arquivos/view_dados_abertos_ogu_20261127_v2.zip">x</a>'
  expect_error(
    d$discover_mcmv_sources(landing_html(same_day)),
    "subsidized_projects"
  )
  undated <- '<a href="https://www.gov.br/arquivos/view_dados_abertos_ogu_final.zip">x</a>'
  expect_error(
    d$discover_mcmv_sources(landing_html(undated)),
    "subsidized_projects"
  )
})

test_that("discovery resolves relative links against the page URL", {
  d <- mcmv_discovery()
  html <- landing_html()
  html <- sub(
    "https://www.gov.br/cidades/pt-br/acesso-a-informacao/acoes-e-programas/habitacao/programa-minha-casa-minha-vida/arquivos/",
    "arquivos/",
    html,
    fixed = TRUE
  )
  urls <- d$discover_mcmv_sources(
    html,
    base_url = "https://www.gov.br/cidades/mcmv/"
  )
  expect_identical(
    urls[["financing_summary"]],
    "https://www.gov.br/cidades/mcmv/arquivos/view_dados_abertos_fgts_sintetico_20261130.zip"
  )
})

test_that("changes are detected against the published manifest", {
  d <- mcmv_discovery()
  urls <- d$discover_mcmv_sources(landing_html())
  manifest <- list(
    source = list(
      files = lapply(
        as.list(urls),
        function(url) list(url = url)
      )
    )
  )
  expect_false(d$mcmv_sources_changed(urls, manifest))
  newer <- "https://www.gov.br/arquivos/view_dados_abertos_ogu_20270131.zip"
  changed <- urls
  changed[["subsidized_projects"]] <- newer
  expect_true(d$mcmv_sources_changed(changed, manifest))
  expect_true(d$mcmv_sources_changed(urls, NULL))
  manifest$source$files$financing$url <- NULL
  expect_true(d$mcmv_sources_changed(urls, manifest))
})

test_that("only a confirmed missing latest pointer means no snapshot", {
  d <- mcmv_discovery()
  d$mcmv_get <- function(url) mcmv_response(404L)
  expect_message(expect_null(d$read_mcmv_manifest(
    "https://example.test/latest.json"
  )))

  d$mcmv_get <- function(url) mcmv_response(503L)
  expect_error(d$read_mcmv_manifest("https://example.test/latest.json"))

  d$mcmv_get <- function(url) cli::cli_abort("network failed")
  expect_error(
    d$read_mcmv_manifest("https://example.test/latest.json"),
    "network failed"
  )
})

test_that("invalid latest pointers and manifests fail discovery", {
  d <- mcmv_discovery()
  latest_url <- "https://example.test/latest.json"
  manifest_url <- "https://example.test/manifest.json"

  d$mcmv_get <- function(url) mcmv_response(200L, "{")
  expect_error(d$read_mcmv_manifest(latest_url))

  d$mcmv_get <- function(url) mcmv_response(200L, '{"dataset":"mcmv"}')
  expect_error(d$read_mcmv_manifest(latest_url), "manifest_url")

  pointer <- sprintf('{"manifest_url":"%s"}', manifest_url)
  d$mcmv_get <- function(url) {
    if (identical(url, latest_url)) {
      mcmv_response(200L, pointer)
    } else {
      mcmv_response(404L)
    }
  }
  expect_error(d$read_mcmv_manifest(latest_url))

  d$mcmv_get <- function(url) {
    if (identical(url, latest_url)) {
      mcmv_response(200L, pointer)
    } else {
      mcmv_response(200L, "{")
    }
  }
  expect_error(d$read_mcmv_manifest(latest_url))

  d$mcmv_get <- function(url) {
    if (identical(url, latest_url)) {
      mcmv_response(200L, pointer)
    } else {
      mcmv_response(200L, "{}")
    }
  }
  expect_error(d$read_mcmv_manifest(latest_url), "source")
})

test_that("a published manifest is read from the latest pointer", {
  d <- mcmv_discovery()
  latest_url <- "https://example.test/latest.json"
  manifest_url <- "https://example.test/manifest.json"
  urls <- d$discover_mcmv_sources(landing_html())
  manifest <- list(
    source = list(files = lapply(as.list(urls), function(url) list(url = url)))
  )
  pointer <- jsonlite::toJSON(
    list(manifest_url = manifest_url),
    auto_unbox = TRUE
  )
  body <- jsonlite::toJSON(manifest, auto_unbox = TRUE)
  d$mcmv_get <- function(url) {
    if (identical(url, latest_url)) {
      mcmv_response(200L, pointer)
    } else {
      mcmv_response(200L, body)
    }
  }
  expect_false(d$mcmv_sources_changed(urls, d$read_mcmv_manifest(latest_url)))
})

test_that("snapshot version comes from the reference date inside the file", {
  d <- mcmv_discovery()
  expect_identical(
    d$mcmv_reference_version(test_path("fixtures/mcmv/financing_july.csv")),
    "2026-07-24"
  )
  csv <- test_path("fixtures/mcmv/financing_november.csv")
  expect_identical(d$mcmv_reference_version(csv), "2026-11-19")

  skip_if(!nzchar(Sys.which("bsdtar")), "bsdtar is not installed")
  dir <- withr::local_tempdir()
  file.copy(csv, file.path(dir, "analitico.csv"))
  archive <- file.path(dir, "analitico.zip")
  withr::with_dir(
    dir,
    system2("bsdtar", c("-a", "-cf", "analitico.zip", "analitico.csv"))
  )
  expect_no_warning(version <- d$mcmv_reference_version(archive))
  expect_identical(version, "2026-11-19")

  bad <- file.path(dir, "bad.csv")
  for (date in c("11/24/2026", "2026-24-11", "26-11-19", "20261119")) {
    writeLines(c('"data_referencia";"cod_ibge"', paste0(date, ";110020")), bad)
    expect_error(d$mcmv_reference_version(bad), "DD/MM/YYYY")
  }

  # The version is logged publicly, so a birth date must never take its place.
  header <- '"hash_contrato";"data_referencia";"dte_nascimento"'
  writeLines(c(header, '"a;1981-12-31";"2026-11-19";1981-12-31'), bad)
  expect_identical(d$mcmv_reference_version(bad), "2026-11-19")
  writeLines(c(header, '"a";1981-12-31'), bad)
  error <- expect_error(d$mcmv_reference_version(bad), "columns")
  expect_no_match(conditionMessage(error), "1981")
})

test_that("the hosted build reports a refused source after retries", {
  workflow <- test_path("../../.github/workflows/build_mcmv_snapshot.yml")
  skip_if_not(file.exists(workflow))
  skip_on_os("windows")
  python <- Sys.which("python3")
  skip_if_not(nzchar(python))

  steps <- yaml::read_yaml(workflow)$jobs[["build-mcmv"]]$steps
  download <- Filter(function(step) identical(step$shell, "python"), steps)
  dir <- withr::local_tempdir()
  withr::local_dir(dir)
  writeLines(download[[1]]$run, "download.py")
  writeLines(
    c(
      "#!/bin/sh",
      'case " $* " in',
      '  *" --fail "*" --retry "*" --retry-all-errors "*" --write-out %{http_code} "*) ;;',
      "  *) exit 2 ;;",
      "esac",
      'printf "%s" "$FAKE_HTTP_STATUS"',
      '[ "$FAKE_HTTP_STATUS" = 200 ] || exit "$FAKE_CURL_EXIT"'
    ),
    "curl"
  )
  Sys.chmod("curl", "0755")
  withr::local_envvar(c(
    PATH = paste(dir, Sys.getenv("PATH"), sep = .Platform$path.sep),
    MCMV_FINANCING_URL = "https://example.test/analytical-source.zip?download=1",
    MCMV_SUMMARY_URL = "https://example.test/summary.zip",
    MCMV_PROJECTS_URL = "https://example.test/projects.zip",
    GITHUB_STEP_SUMMARY = file.path(dir, "summary.md")
  ))
  run_download <- function(code, curl_exit = "22") {
    withr::local_envvar(FAKE_HTTP_STATUS = code, FAKE_CURL_EXIT = curl_exit)
    return(suppressWarnings(system2(
      python,
      "download.py",
      stdout = TRUE,
      stderr = TRUE
    )))
  }

  # curl reports a refused HTTP/2 download with exit code 56 instead of 22.
  for (curl_exit in c("22", "56")) {
    forbidden <- run_download("403", curl_exit)
    expect_gt(attr(forbidden, "status"), 0L)
    expect_true(file.exists("summary.md"))
    summary <- paste(readLines("summary.md"), collapse = "\n")
    expect_match(summary, "source access.*HTTP 403.*analytical-source[.]zip")
    expect_match(summary, "validate.*locally")
    unlink("summary.md")
  }

  missing <- run_download("404")
  expect_gt(attr(missing, "status"), 0L)
  expect_false(file.exists("summary.md"))

  expect_null(attr(run_download("200"), "status"))
  expect_false(file.exists("summary.md"))
})
