test_that("the targets store is saved only after successful publication", {
  workflow_path <- test_path(
    "..",
    "..",
    ".github",
    "workflows",
    "update_data_weekly.yml"
  )
  skip_if_not(
    file.exists(workflow_path),
    "Workflow is not included in the built package"
  )
  workflow <- yaml::read_yaml(workflow_path)
  steps <- workflow$jobs$`update-data`$steps
  names <- vapply(steps, `[[`, character(1), "name")

  upload <- match("Upload cached datasets to GitHub release", names)
  save <- match("Save targets store", names)
  report <- match("Report completion", names)

  expect_false(anyNA(c(upload, save, report)))
  expect_gt(save, upload)
  expect_lt(save, report)
  expect_match(steps[[save]]$`if`, "success\\(\\)")
})

test_that("failed targets do not block publishing the others", {
  workflow_path <- test_path(
    "..",
    "..",
    ".github",
    "workflows",
    "update_data_weekly.yml"
  )
  skip_if_not(
    file.exists(workflow_path),
    "Workflow is not included in the built package"
  )
  workflow <- yaml::read_yaml(workflow_path)
  steps <- workflow$jobs$`update-data`$steps
  names <- vapply(steps, `[[`, character(1), "name")

  pipeline <- steps[[match("Run targets pipeline", names)]]$run
  report <- steps[[match("Report completion", names)]]

  expect_no_match(pipeline, "cli_abort", fixed = TRUE)
  expect_match(pipeline, "targets_failed=true", fixed = TRUE)
  # A target removed from the pipeline must not keep failing later runs
  code <- gsub("(?m)^\\s*#.*$", "", pipeline, perl = TRUE)
  expect_match(code, "tar_make\\(.*tar_prune\\(.*tar_meta\\(")
  expect_equal(report$`if`, "always()")
  expect_match(report$run, "exit 1", fixed = TRUE)
})

test_that("age cues name the target they belong to", {
  targets_path <- test_path("..", "..", "_targets.R")
  skip_if_not(file.exists(targets_path), "Pipeline is not in the built package")

  # tar_map() evaluates a cue before it suffixes target names, so an age
  # cue inside it looks up a target that never exists and rebuilds every run.
  problems <- character()
  walk <- function(expr, in_map = FALSE) {
    if (!is.call(expr)) {
      return(invisible())
    }
    fn <- deparse(expr[[1]])
    if (fn == "tar_target") {
      cue <- expr$cue
      if (is.call(cue) && deparse(cue[[1]]) == "tar_cue_age") {
        target <- deparse(expr$name)
        if (in_map || !identical(deparse(cue$name), target)) {
          problems <<- c(problems, target)
        }
      }
    }
    for (arg in as.list(expr)[-1]) {
      walk(arg, in_map || fn == "tar_map")
    }
  }
  for (expr in parse(targets_path)) {
    walk(expr)
  }

  expect_identical(problems, character())
})

test_that("the pipeline always installs the checked-out package", {
  workflow_path <- test_path(
    "..",
    "..",
    ".github",
    "workflows",
    "update_data_weekly.yml"
  )
  skip_if_not(
    file.exists(workflow_path),
    "Workflow is not included in the built package"
  )
  steps <- yaml::read_yaml(workflow_path)$jobs$`update-data`$steps
  names <- vapply(steps, `[[`, character(1), "name")
  install <- steps[[match("Install package", names)]]$run

  # install_local() compares version numbers for local sources, so a cached
  # library holding the same version from an older commit would be kept.
  expect_match(install, "force = TRUE", fixed = TRUE)
})

test_that("the weekly pipeline neither rebuilds nor deletes frozen assets", {
  targets_path <- test_path("..", "..", "_targets.R")
  workflow_path <- test_path(
    "..",
    "..",
    ".github",
    "workflows",
    "update_data_weekly.yml"
  )
  skip_if_not(file.exists(targets_path), "Pipeline is not in the built package")

  expect_no_match(readLines(targets_path), "secovi", ignore.case = TRUE)
  expect_no_match(readLines(workflow_path), "secovi_sp\\.rds")
})
