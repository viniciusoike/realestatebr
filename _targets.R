# _targets.R
# Modernized Data Pipeline using {targets}
#
# This pipeline uses the modern get_dataset() architecture to update
# cached data on a weekly schedule. It's designed to be:
# - Registry-driven: Uses inst/extdata/datasets.yaml as source of truth
# - Modular: Easy to add/remove datasets
# - Reliable: Proper error handling and validation
# - Maintainable: Clean separation of concerns

library(targets)
library(tarchetypes)

# Load package for access to get_dataset() and other functions
tar_option_set(
  packages = c("realestatebr", "dplyr", "readr", "cli"),
  format = "rds",
  error = "continue"
)

# Source helper functions
source("data-raw/pipeline/targets_helpers.R")
source("data-raw/pipeline/validation.R")

# Helper functions -------------------------------------------------------

#' Fetch Dataset Using Modern Architecture
#'
#' Wrapper function that uses get_dataset() to download and return the latest
#' data for a given dataset. Uses appropriate source based on dataset capabilities.
#'
#' @param dataset_name Name of dataset (e.g., "abecip", "abrainc")
#' @param table Optional table within dataset
#' @param source Data source - "fresh" for downloadable datasets, "github" for manual-only
#' @return Dataset (tibble or list)
fetch_dataset <- function(dataset_name, table = NULL, source = "fresh") {
  cli::cli_inform(
    "Fetching {dataset_name}{if(!is.null(table)) paste0(' (', table, ')') else ''}..."
  )

  # Use get_dataset with specified source
  # Most datasets use source="fresh" for real-time downloads
  # Manually-updated datasets (FGV, NRE-IRE) use source="github" to access cache
  data <- get_dataset(
    name = dataset_name,
    table = table,
    source = source
  )

  cli::cli_alert_success("Fetched {dataset_name}")
  return(data)
}

# ============================================================================
# PIPELINE TARGETS
# ============================================================================

list(
  # ========================================================================
  # WEEKLY UPDATES - High-priority datasets updated every Monday
  # ========================================================================

  # ---- BCB Series - Macroeconomic Indicators ----
  tar_target(
    name = bcb_series_data,
    command = fetch_dataset("bcb_series", table = "full"),
    cue = tar_cue_age(
      name = bcb_series_data,
      age = as.difftime(6, units = "days")
    )
  ),
  tar_target(
    name = bcb_series_cache,
    command = save_to_cache(bcb_series_data, "bcb_series")
  ),
  tar_target(
    name = bcb_series_validation,
    command = validate_dataset(bcb_series_data, "bcb_series")
  ),

  # ---- BCB Real Estate - Real Estate Market Data ----
  tar_target(
    name = bcb_realestate_data,
    command = fetch_dataset("bcb_realestate"),
    cue = tar_cue_age(
      name = bcb_realestate_data,
      age = as.difftime(6, units = "days")
    )
  ),
  tar_target(
    name = bcb_realestate_cache,
    command = save_to_cache(bcb_realestate_data, "bcb_realestate")
  ),
  tar_target(
    name = bcb_realestate_validation,
    command = validate_dataset(bcb_realestate_data, "bcb_realestate")
  ),

  # ---- FGV IBRE - Economic Indicators ----
  # NOTE: FGV data is manually updated (no API available)
  # Update data-raw/xgdvConsulta.csv from https://autenticacao-ibre.fgv.br/ProdutosDigitais/
  # then run tar_make() — the file tracker will detect the change and reprocess.
  # Also run data-raw/fgv_clean.R to rebuild the bundled copy in R/sysdata.rda,
  # which get_dataset("fgv_ibre", source = "fresh") and rppi IVAR read.
  tar_target(
    name = fgv_ibre_file,
    command = "data-raw/xgdvConsulta.csv",
    format = "file"
  ),
  tar_target(
    name = fgv_ibre_data,
    command = realestatebr:::fetch_fgv_local(fgv_ibre_file)
  ),
  tar_target(
    name = fgv_ibre_cache,
    command = save_to_cache(fgv_ibre_data, "fgv_ibre")
  ),
  tar_target(
    name = fgv_ibre_validation,
    command = validate_dataset(fgv_ibre_data, "fgv_ibre")
  ),

  # ---- ABECIP - Housing Credit Indicators ----
  tar_target(
    name = abecip_sbpe_data,
    command = fetch_dataset("abecip", table = "sbpe"),
    cue = tar_cue_age(
      name = abecip_sbpe_data,
      age = as.difftime(6, units = "days")
    )
  ),
  tar_target(
    name = abecip_sbpe_cache,
    command = save_to_cache(abecip_sbpe_data, "abecip_sbpe")
  ),
  tar_target(
    name = abecip_units_data,
    command = fetch_dataset("abecip", table = "units"),
    cue = tar_cue_age(
      name = abecip_units_data,
      age = as.difftime(6, units = "days")
    )
  ),
  tar_target(
    name = abecip_units_cache,
    command = save_to_cache(abecip_units_data, "abecip_units")
  ),
  # NOTE: CGI data has no public API and requires manual updates.
  # Download the updated Excel from ABECIP, replace inst/extdata/abecip_cgi.xlsx,
  # then commit — the file tracker detects the change and re-caches automatically.
  tar_target(
    name = abecip_cgi_file,
    command = "inst/extdata/abecip_cgi.xlsx",
    format = "file"
  ),
  tar_target(
    name = abecip_cgi_data,
    command = realestatebr:::load_abecip_cgi(abecip_cgi_file)
  ),
  tar_target(
    name = abecip_cgi_cache,
    command = save_to_cache(abecip_cgi_data, "abecip_cgi")
  ),
  tar_target(
    name = abecip_cgi_validation,
    command = validate_dataset(abecip_cgi_data, "abecip")
  ),
  tar_target(
    name = abecip_cache,
    command = c(abecip_sbpe_cache, abecip_units_cache, abecip_cgi_cache)
  ),
  tar_target(
    name = abecip_validation,
    command = validate_dataset(abecip_sbpe_data, "abecip")
  ),

  # ---- ABRAINC - Primary Market Indicators ----
  tar_target(
    name = abrainc_indicator_data,
    command = fetch_dataset("abrainc", table = "indicator"),
    cue = tar_cue_age(
      name = abrainc_indicator_data,
      age = as.difftime(6, units = "days")
    )
  ),
  tar_target(
    name = abrainc_indicator_cache,
    command = save_to_cache(abrainc_indicator_data, "abrainc_indicator")
  ),
  tar_target(
    name = abrainc_radar_data,
    command = fetch_dataset("abrainc", table = "radar"),
    cue = tar_cue_age(
      name = abrainc_radar_data,
      age = as.difftime(6, units = "days")
    )
  ),
  tar_target(
    name = abrainc_radar_cache,
    command = save_to_cache(abrainc_radar_data, "abrainc_radar")
  ),
  tar_target(
    name = abrainc_leading_data,
    command = fetch_dataset("abrainc", table = "leading"),
    cue = tar_cue_age(
      name = abrainc_leading_data,
      age = as.difftime(6, units = "days")
    )
  ),
  tar_target(
    name = abrainc_leading_cache,
    command = save_to_cache(abrainc_leading_data, "abrainc_leading")
  ),
  tar_target(
    name = abrainc_cache,
    command = c(
      abrainc_indicator_cache,
      abrainc_radar_cache,
      abrainc_leading_cache
    )
  ),
  tar_target(
    name = abrainc_validation,
    command = validate_dataset(abrainc_indicator_data, "abrainc")
  ),

  # ---- SECOVI-SP - São Paulo Market Data ----
  tar_target(
    name = secovi_data,
    command = fetch_dataset("secovi"),
    cue = tar_cue_age(
      name = secovi_data,
      age = as.difftime(6, units = "days")
    )
  ),
  # If the whole download fails, secovi_data errors and the current release
  # asset stays published. Series missing from a partial download are kept
  # from the release asset.
  tar_target(
    name = secovi_publish,
    command = fill_missing_series(
      secovi_data,
      cache_name = "secovi_sp",
      key_cols = c("variable", "name")
    )
  ),
  tar_target(
    name = secovi_cache,
    command = {
      realestatebr:::validate_secovi_freshness(secovi_publish)
      save_to_cache(secovi_publish, "secovi_sp")
    }
  ),
  tar_target(
    name = secovi_validation,
    command = validate_dataset(secovi_publish, "secovi")
  ),

  # ---- RPPI Sale - Residential Property Price Index (Sale) ----
  tar_target(
    name = rppi_sale_data,
    command = fetch_dataset("rppi", table = "sale"),
    cue = tar_cue_age(
      name = rppi_sale_data,
      age = as.difftime(6, units = "days")
    )
  ),
  tar_target(
    name = rppi_sale_cache,
    command = save_to_cache(rppi_sale_data, "rppi_sale")
  ),
  tar_target(
    name = rppi_sale_validation,
    command = validate_dataset(rppi_sale_data, "rppi_sale")
  ),

  # ---- RPPI Rent - Residential Property Price Index (Rent) ----
  tar_target(
    name = rppi_rent_data,
    command = fetch_dataset("rppi", table = "rent"),
    cue = tar_cue_age(
      name = rppi_rent_data,
      age = as.difftime(6, units = "days")
    )
  ),
  tar_target(
    name = rppi_rent_cache,
    command = save_to_cache(rppi_rent_data, "rppi_rent")
  ),
  tar_target(
    name = rppi_rent_validation,
    command = validate_dataset(rppi_rent_data, "rppi_rent")
  ),
  tar_target(
    name = rppi_all_data,
    command = dplyr::bind_rows(
      sale = rppi_sale_data,
      rent = rppi_rent_data,
      .id = "transaction_type"
    )
  ),
  tar_target(
    name = rppi_all_cache,
    command = save_to_cache(rppi_all_data, "rppi_all")
  ),
  tar_target(
    name = rppi_all_validation,
    command = validate_dataset(rppi_all_data, "rppi_all")
  ),

  # ---- RPPI Individual Indices ----
  tar_map(
    values = tibble::tribble(
      ~table      , ~cache_name      ,
      "fipezap"   , "rppi_fipe"      ,
      "ivgr"      , "rppi_ivgr"      ,
      "igmi"      , "rppi_igmi"      ,
      "iqa"       , "rppi_iqa"       ,
      "iqaiw"     , "rppi_iqaiw"     ,
      "ivar"      , "rppi_ivar"      ,
      "secovi_sp" , "rppi_secovi_sp"
    ),
    names = table,
    # tar_map() cannot take an age cue (it would look up the unsuffixed
    # name), and a 6-day age on a weekly schedule rebuilds every run anyway.
    tar_target(
      name = rppi_data,
      command = fetch_dataset("rppi", table = table),
      cue = tar_cue(mode = "always")
    ),
    tar_target(
      name = rppi_cache,
      command = save_to_cache(rppi_data, cache_name)
    )
  ),

  # ========================================================================
  # MONTHLY UPDATES - Lower-priority datasets updated less frequently
  # ========================================================================

  # ---- BIS RPPI - International Property Price Data ----
  tar_target(
    name = bis_rppi_data,
    command = fetch_dataset("rppi_bis"),
    cue = tar_cue_age(
      name = bis_rppi_data,
      age = as.difftime(30, units = "days")
    )
  ),
  tar_target(
    name = bis_rppi_cache,
    command = save_to_cache(bis_rppi_data, "bis_selected")
  ),
  tar_target(
    name = bis_rppi_validation,
    command = validate_dataset(bis_rppi_data, "rppi_bis")
  ),
  # One download serves the four detailed tables, so the age cue sits on a
  # plain target and only the cache writes are mapped.
  tar_target(
    name = bis_detailed_data,
    command = purrr::imap(
      realestatebr:::clean_bis_detailed(
        realestatebr:::download_bis_detailed(quiet = TRUE, max_retries = 3L),
        quiet = TRUE
      ),
      \(table, period) {
        realestatebr:::attach_dataset_metadata(
          table,
          source = "web",
          category = paste0("detailed_", period)
        )
      }
    ),
    cue = tar_cue_age(
      name = bis_detailed_data,
      age = as.difftime(30, units = "days")
    )
  ),
  tar_map(
    values = tibble::tibble(
      period = c("monthly", "quarterly", "annual", "halfyearly"),
      cache_name = paste0("rppi_bis_detailed_", period)
    ),
    names = period,
    tar_target(
      name = bis_detailed_cache,
      command = save_to_cache(bis_detailed_data[[period]], cache_name)
    )
  ),

  # ---- SINAPI - Construction Costs and Indices ----
  tar_target(
    name = sinapi_data,
    command = fetch_dataset("sinapi"),
    cue = tar_cue_age(
      name = sinapi_data,
      age = as.difftime(6, units = "days")
    )
  ),
  tar_target(
    name = sinapi_cache,
    command = save_to_cache(sinapi_data, "sinapi")
  ),
  tar_target(
    name = sinapi_validation,
    command = validate_dataset(sinapi_data, "sinapi")
  ),

  # ---- PIM-PF - Construction-input Production ----
  tar_target(
    name = pim_pf_construction_data,
    command = fetch_dataset("pim_pf_construction"),
    cue = tar_cue_age(
      name = pim_pf_construction_data,
      age = as.difftime(6, units = "days")
    )
  ),
  tar_target(
    name = pim_pf_construction_cache,
    command = save_to_cache(
      pim_pf_construction_data,
      "pim_pf_construction"
    )
  ),
  tar_target(
    name = pim_pf_construction_validation,
    command = validate_dataset(
      pim_pf_construction_data,
      "pim_pf_construction"
    )
  ),

  # ========================================================================
  # ANNUAL UPDATES - Annual datasets refreshed on IBGE's release schedule
  # ========================================================================

  # ---- PAIC - Construction Industry Data (new 2024-onward series) ----
  # Annual release (usually June); the 180-day cue matches the registry's
  # warn window instead of the weekly SINAPI cue.
  tar_target(
    name = paic_activity_data,
    command = fetch_dataset("paic", table = "activity"),
    cue = tar_cue_age(
      name = paic_activity_data,
      age = as.difftime(180, units = "days")
    )
  ),
  tar_target(
    name = paic_activity_cache,
    command = save_to_cache(paic_activity_data, "paic_activity")
  ),
  tar_target(
    name = paic_activity_validation,
    command = validate_dataset(paic_activity_data, "paic_activity")
  ),
  tar_target(
    name = paic_size_data,
    command = fetch_dataset("paic", table = "size"),
    cue = tar_cue_age(
      name = paic_size_data,
      age = as.difftime(180, units = "days")
    )
  ),
  tar_target(
    name = paic_size_cache,
    command = save_to_cache(paic_size_data, "paic_size")
  ),
  tar_target(
    name = paic_size_validation,
    command = validate_dataset(paic_size_data, "paic_size")
  ),
  tar_target(
    name = paic_state_data,
    command = fetch_dataset("paic", table = "state"),
    cue = tar_cue_age(
      name = paic_state_data,
      age = as.difftime(180, units = "days")
    )
  ),
  tar_target(
    name = paic_state_cache,
    command = save_to_cache(paic_state_data, "paic_state")
  ),
  tar_target(
    name = paic_state_validation,
    command = validate_dataset(paic_state_data, "paic_state")
  ),
  tar_target(
    name = paic_cache,
    command = c(paic_activity_cache, paic_size_cache, paic_state_cache)
  ),

  # ---- PNAD Housing ------------------------------------------------------
  tar_target(
    name = pnad_housing_tenure_data,
    command = fetch_dataset("pnad_housing", table = "tenure"),
    cue = tar_cue_age(
      name = pnad_housing_tenure_data,
      age = as.difftime(180, units = "days")
    )
  ),
  tar_target(
    name = pnad_housing_tenure_validation,
    command = validate_dataset(
      pnad_housing_tenure_data,
      "pnad_housing_tenure"
    )
  ),
  tar_target(
    name = pnad_housing_tenure_cache,
    command = {
      assert_validation_passed(pnad_housing_tenure_validation)
      save_to_cache(pnad_housing_tenure_data, "pnad_housing_tenure")
    }
  ),
  tar_target(
    name = pnad_housing_dwelling_type_data,
    command = fetch_dataset("pnad_housing", table = "dwelling_type"),
    cue = tar_cue_age(
      name = pnad_housing_dwelling_type_data,
      age = as.difftime(180, units = "days")
    )
  ),
  tar_target(
    name = pnad_housing_dwelling_type_validation,
    command = validate_dataset(
      pnad_housing_dwelling_type_data,
      "pnad_housing_dwelling_type"
    )
  ),
  tar_target(
    name = pnad_housing_dwelling_type_cache,
    command = {
      assert_validation_passed(pnad_housing_dwelling_type_validation)
      save_to_cache(
        pnad_housing_dwelling_type_data,
        "pnad_housing_dwelling_type"
      )
    }
  ),
  tar_target(
    name = pnad_housing_household_size_data,
    command = fetch_dataset("pnad_housing", table = "household_size"),
    cue = tar_cue_age(
      name = pnad_housing_household_size_data,
      age = as.difftime(180, units = "days")
    )
  ),
  tar_target(
    name = pnad_housing_household_size_validation,
    command = validate_dataset(
      pnad_housing_household_size_data,
      "pnad_housing_household_size"
    )
  ),
  tar_target(
    name = pnad_housing_household_size_cache,
    command = {
      assert_validation_passed(pnad_housing_household_size_validation)
      save_to_cache(
        pnad_housing_household_size_data,
        "pnad_housing_household_size"
      )
    }
  ),
  tar_target(
    name = pnad_housing_mean_household_size_data,
    command = fetch_dataset("pnad_housing", table = "mean_household_size"),
    cue = tar_cue_age(
      name = pnad_housing_mean_household_size_data,
      age = as.difftime(180, units = "days")
    )
  ),
  tar_target(
    name = pnad_housing_mean_household_size_validation,
    command = validate_dataset(
      pnad_housing_mean_household_size_data,
      "pnad_housing_mean_household_size"
    )
  ),
  tar_target(
    name = pnad_housing_mean_household_size_cache,
    command = {
      assert_validation_passed(pnad_housing_mean_household_size_validation)
      save_to_cache(
        pnad_housing_mean_household_size_data,
        "pnad_housing_mean_household_size"
      )
    }
  ),
  tar_target(
    name = pnad_housing_household_composition_data,
    command = fetch_dataset("pnad_housing", table = "household_composition"),
    cue = tar_cue_age(
      name = pnad_housing_household_composition_data,
      age = as.difftime(180, units = "days")
    )
  ),
  tar_target(
    name = pnad_housing_household_composition_validation,
    command = validate_dataset(
      pnad_housing_household_composition_data,
      "pnad_housing_household_composition"
    )
  ),
  tar_target(
    name = pnad_housing_household_composition_cache,
    command = {
      assert_validation_passed(pnad_housing_household_composition_validation)
      save_to_cache(
        pnad_housing_household_composition_data,
        "pnad_housing_household_composition"
      )
    }
  ),
  tar_target(
    name = pnad_housing_cache,
    command = c(
      pnad_housing_tenure_cache,
      pnad_housing_dwelling_type_cache,
      pnad_housing_household_size_cache,
      pnad_housing_mean_household_size_cache,
      pnad_housing_household_composition_cache
    )
  ),

  # Pipeline summary -------------------------------------------------------

  tar_target(
    name = pipeline_summary,
    command = {
      cli::cli_inform("Generating pipeline summary...")

      # Collect all cache files
      cache_files <- c(
        bcb_series_cache,
        bcb_realestate_cache,
        fgv_ibre_cache,
        abecip_cache,
        abrainc_cache,
        secovi_cache,
        rppi_sale_cache,
        rppi_rent_cache,
        rppi_all_cache,
        rppi_cache_fipezap,
        rppi_cache_ivgr,
        rppi_cache_igmi,
        rppi_cache_iqa,
        rppi_cache_iqaiw,
        rppi_cache_ivar,
        rppi_cache_secovi_sp,
        bis_rppi_cache,
        bis_detailed_cache_monthly,
        bis_detailed_cache_quarterly,
        bis_detailed_cache_annual,
        bis_detailed_cache_halfyearly,
        sinapi_cache,
        pim_pf_construction_cache,
        paic_cache,
        pnad_housing_cache
      )

      # Collect all validations
      validations <- list(
        bcb_series = bcb_series_validation,
        bcb_realestate = bcb_realestate_validation,
        fgv_ibre = fgv_ibre_validation,
        abecip = abecip_validation,
        abecip_cgi = abecip_cgi_validation,
        abrainc = abrainc_validation,
        secovi = secovi_validation,
        rppi_sale = rppi_sale_validation,
        rppi_rent = rppi_rent_validation,
        rppi_all = rppi_all_validation,
        bis_rppi = bis_rppi_validation,
        sinapi = sinapi_validation,
        pim_pf_construction = pim_pf_construction_validation,
        paic_activity = paic_activity_validation,
        paic_size = paic_size_validation,
        paic_state = paic_state_validation,
        pnad_housing_tenure = pnad_housing_tenure_validation,
        pnad_housing_dwelling_type = pnad_housing_dwelling_type_validation,
        pnad_housing_household_size = pnad_housing_household_size_validation,
        pnad_housing_mean_household_size = pnad_housing_mean_household_size_validation,
        pnad_housing_household_composition = pnad_housing_household_composition_validation
      )

      summary_info <- list(
        timestamp = Sys.time(),
        datasets_updated = c(
          "bcb_series",
          "bcb_realestate",
          "fgv_ibre",
          "abecip",
          "abecip_cgi",
          "abrainc",
          "secovi",
          "rppi_sale",
          "rppi_rent",
          "rppi_all",
          "rppi_fipezap",
          "rppi_ivgr",
          "rppi_igmi",
          "rppi_iqa",
          "rppi_iqaiw",
          "rppi_ivar",
          "rppi_secovi_sp",
          "bis_rppi",
          "rppi_bis_detailed_monthly",
          "rppi_bis_detailed_quarterly",
          "rppi_bis_detailed_annual",
          "rppi_bis_detailed_halfyearly",
          "sinapi",
          "pim_pf_construction",
          "paic_activity",
          "paic_size",
          "paic_state",
          "pnad_housing_tenure",
          "pnad_housing_dwelling_type",
          "pnad_housing_household_size",
          "pnad_housing_mean_household_size",
          "pnad_housing_household_composition"
        ),
        weekly_datasets = c(
          "bcb_series",
          "bcb_realestate",
          "fgv_ibre",
          "abecip",
          "abrainc",
          "secovi",
          "rppi_sale",
          "rppi_rent",
          "rppi_all",
          "rppi_fipezap",
          "rppi_ivgr",
          "rppi_igmi",
          "rppi_iqa",
          "rppi_iqaiw",
          "rppi_ivar",
          "rppi_secovi_sp",
          "sinapi",
          "pim_pf_construction"
        ),
        manual_datasets = c(
          "fgv_ibre",
          "abecip_cgi"
        ),
        monthly_datasets = c(
          "bis_rppi",
          "rppi_bis_detailed_monthly",
          "rppi_bis_detailed_quarterly",
          "rppi_bis_detailed_annual",
          "rppi_bis_detailed_halfyearly"
        ),
        annual_datasets = c(
          "paic_activity",
          "paic_size",
          "paic_state",
          "pnad_housing_tenure",
          "pnad_housing_dwelling_type",
          "pnad_housing_household_size",
          "pnad_housing_mean_household_size",
          "pnad_housing_household_composition"
        ),
        cache_files = cache_files,
        validations = validations
      )

      cli::cli_alert_success(
        "Pipeline completed: {length(summary_info$datasets_updated)} dataset(s) processed"
      )

      summary_info
    }
  )
)
