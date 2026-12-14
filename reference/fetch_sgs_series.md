# Fetch a Single Series from the BCB SGS API

SGS rejects requests covering more than ten years of a daily series, so
the full history is requested in windows. A window that still fails
after the retries raises an error, because returning the remaining
windows would silently shorten the series.

## Usage

``` r
fetch_sgs_series(code, first_date, max_retries = 3L, quiet = TRUE)
```

## Arguments

- code:

  Numeric. BCB series code.

- first_date:

  Date. First period to request.

- max_retries:

  Integer. Maximum retry attempts per window.

- quiet:

  Logical. If `TRUE`, suppresses retry warnings.

## Value

A tibble with columns `date`, `value`, and `code_bcb`.
