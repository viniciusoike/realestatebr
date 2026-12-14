# Request One Window of a BCB Series

SGS answers 404 with "Value(s) not found" when a window has no
observations, which happens on every run for discontinued series. Any
other failure, including a 404 from the gateway or an observation that
cannot be parsed, raises an error.

## Usage

``` r
request_sgs_window(code, start, end)
```

## Arguments

- code:

  Numeric. BCB series code.

- start, end:

  Date. Limits of the window.

## Value

A tibble with columns `date` and `value`, empty when the window has no
observations.
