# Get FGV IBRE Indicators

Returns the FGV IBRE indicators bundled with the package: construction
confidence, capacity utilization, INCC construction costs, IVAR rents,
and consumer confidence. FGV data has no public API, so the maintainer
exports the series manually and rebuilds the bundled copy
(`data-raw/fgv_clean.R`).

## Usage

``` r
get_fgv_ibre(table = "indicators", quiet = FALSE)
```

## Arguments

- table:

  Character. Which dataset to return: "indicators" (default) or "all".

- quiet:

  Logical. If `TRUE`, suppresses progress messages.

## Value

Tibble with FGV IBRE indicators. Includes metadata attributes: source,
download_time.
