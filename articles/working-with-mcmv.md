# Working with MCMV

The Ministério das Cidades publishes open data on Minha Casa, Minha Vida
(MCMV) as three files. `realestatebr` normalizes them into three lazy
tables and queries them with DuckDB, so filters and aggregations run
before any data enter R memory. The financing table alone holds about
eight million rows.

The data are published by the Secretaria Nacional de Habitação (SNH)
under a [Creative Commons
Attribution](https://dadosabertos.cidades.gov.br/dataset/dados-do-programa-minha-casa-minha-vida-pmcmv)
license. Cite the Ministério das Cidades when you use them.

| Table | Grain |
|----|----|
| `financing` | One published financing contract, usually one housing unit |
| `financing_summary` | Official totals by municipality and year, with month and income band in some snapshots |
| `subsidized_projects` | One published project record financed by the federal budget (OGU) |

The [MCMV data
dictionary](https://viniciusoike.github.io/realestatebr/articles/mcmv-data-dictionary.md)
defines every column and documents how the source files changed across
releases.

## Open the dataset

Install the optional query dependencies once.

``` r

install.packages(c("DBI", "dbplyr", "duckdb"))
```

Open all three tables through one catalog.

``` r

library(realestatebr)
library(dplyr)

mcmv <- query_dataset("mcmv")
mcmv
```

## Aggregate before collecting

Each `financing` row reports one financed unit. Summing `units_financed`
therefore counts contracts, and summing `amount_financed` gives the
nominal credit volume.

``` r

yearly <- mcmv$financing |>
  filter(!is.na(contract_date)) |>
  mutate(year = year(contract_date)) |>
  group_by(year) |>
  summarise(
    units = sum(units_financed, na.rm = TRUE),
    amount_bn = sum(amount_financed, na.rm = TRUE) / 1e9
  ) |>
  arrange(year) |>
  collect()

tail(yearly, 4)
#> # A tibble: 4 × 3
#>    year  units amount_bn
#>   <dbl>  <dbl>     <dbl>
#> 1  2023 491209      74.4
#> 2  2024 605554      99.2
#> 3  2025 668555     116.
#> 4  2026 632047     119.
```

The last year is partial: it ends at the snapshot’s reference date. The
filter drops the few contracts that the source publishes without a date.
Amounts are nominal BRL. Deflate them before comparing years.

Filter on `state` or `code_muni_6` to restrict the query to a region.
The financing Parquet file is sorted by state and municipality, so
DuckDB reads only the relevant parts of it.

``` r

mcmv$financing |>
  filter(state == "SP", contract_date >= as.Date("2023-01-01")) |>
  group_by(name_muni) |>
  summarise(
    units = sum(units_financed, na.rm = TRUE),
    amount_mn = sum(amount_financed, na.rm = TRUE) / 1e6
  ) |>
  arrange(desc(units)) |>
  head(3) |>
  collect()
#> # A tibble: 3 × 3
#>   name_muni       units amount_mn
#>   <chr>           <dbl>     <dbl>
#> 1 SÃO PAULO      279807    56705.
#> 2 RIBEIRÃO PRETO  20314     3515.
#> 3 SOROCABA        20284     3568.
```

## Income band labels change between snapshots

`realestatebr` keeps income bands as published, and the Ministry changed
the labels in November 2026. A filter written for one snapshot can
therefore return zero rows in another, without an error.

| July 2026 (`2026-07-24`) | November 2026 (`2026-11-19`) |
|--------------------------|------------------------------|
| `1`                      | `Faixa 1`                    |
| `2`                      | `Faixa 2`                    |
| `3`                      | `Faixa 3`                    |
| `4` and missing          | `FORA MCMV/CVA`              |

The source does not document this correspondence. It is inferred from
the unit counts of contracts signed in 2025, which are nearly identical
in the two snapshots. The November snapshot no longer separates code `4`
from contracts without a band. In July, code `4` appeared only in
contracts signed from 2025 onward. To study that group, pin the July
snapshot as shown in [Snapshot versions](#snapshot-versions).

``` r

mcmv$financing |>
  filter(contract_date >= as.Date("2025-01-01")) |>
  mutate(year = year(contract_date)) |>
  group_by(year, income_band) |>
  summarise(units = sum(units_financed, na.rm = TRUE), .groups = "drop") |>
  arrange(year, income_band) |>
  collect()
#> # A tibble: 8 × 3
#>    year income_band    units
#>   <dbl> <chr>          <dbl>
#> 1  2025 FORA MCMV/CVA  36479
#> 2  2025 Faixa 1       238421
#> 3  2025 Faixa 2       194023
#> 4  2025 Faixa 3       199632
#> 5  2026 FORA MCMV/CVA  40760
#> 6  2026 Faixa 1       210905
#> 7  2026 Faixa 2       142530
#> 8  2026 Faixa 3       237852
```

Check the labels with `count(income_band)` before filtering on them.

## Use the summary for aggregate series

`financing_summary` holds the Ministry’s own totals. It is much smaller
than `financing`, so it answers aggregate questions faster. Its detail
depends on the snapshot.

| Snapshot     | Detail                                     |
|--------------|--------------------------------------------|
| `2026-07-24` | Municipality, year, month, and income band |
| `2026-11-19` | Municipality and year                      |

In the November snapshot, `contract_month`, `income_band`, and `region`
are missing in every row of the summary. Use `financing` for monthly
series or income bands.

In both snapshots, the summary agrees with the sums of `financing` at
the detail it publishes, to within BRL 0.01. `subsidy_total` equals the
sum of all four subsidy columns in `financing`: the FGTS and OGU
discounts plus the FGTS and OGU interest subsidies.

## Harmonize labels in your query

The package preserves source labels, including inconsistent
capitalization. `property_type`, for instance, contains `novo`, `Novo`,
and `NOVO`. Harmonize labels inside the query when your analysis needs
it.

``` r

mcmv$financing |>
  mutate(property_type = lower(property_type)) |>
  count(property_type) |>
  collect()
#> # A tibble: 3 × 2
#>   property_type       n
#>   <chr>           <dbl>
#> 1 usado         1576707
#> 2 <NA>            13864
#> 3 novo          6529510
```

`fgts_account_holder` mixes `S`/`N` with `1`/`0`, and most rows are `X`
or missing, depending on the snapshot. It is stored as text, not as a
logical column.

## Subsidized projects contain duplicates

`subsidized_projects` includes exact duplicate rows, and
`operation_code` is neither unique nor always present. Remove exact
duplicates before counting projects or units.

``` r

mcmv$subsidized_projects |>
  distinct() |>
  group_by(project_status) |>
  summarise(
    projects = n(),
    units_contracted = sum(units_contracted, na.rm = TRUE),
    units_delivered = sum(units_delivered, na.rm = TRUE),
    .groups = "drop"
  ) |>
  collect()
#> # A tibble: 3 × 4
#>   project_status       projects units_contracted units_delivered
#>   <chr>                   <dbl>            <dbl>           <dbl>
#> 1 Concluído               15776          1662858         1661476
#> 2 Não Concluído            7971           430937           36942
#> 3 Distratado/Cancelado      437            51791             713
```

[`distinct()`](https://dplyr.tidyverse.org/reference/distinct.html)
removes only identical rows. Records that repeat an operation code with
different values remain, and the source gives no rule for choosing
between them.

The unit columns satisfy
`units_contracted = units_delivered + units_outstanding + units_cancelled`
in every row where all four are reported. Some rows lack
`units_cancelled`; the package keeps it missing rather than filling in
zero.

## Joining tables

The tables share no contract or project identifier. Do not join
`financing` to `subsidized_projects` by project name. Compare them only
as aggregates, for instance by municipality and year, and keep in mind
that they cover different programs: `financing` covers FGTS-funded
credit, while `subsidized_projects` covers projects funded by the
federal budget.

`code_muni_6` is the six-digit IBGE municipality code, without the check
digit. To join with seven-digit codes, such as those in `geobr`, drop
the last digit of the seven-digit code.

## Snapshot versions

Every MCMV release replaces the full history, so the package publishes
each release as an immutable snapshot. `query_dataset("mcmv")` opens the
latest one, and its labels and detail can differ from the previous one.
Pin a version when an analysis must be reproducible.

``` r

mcmv_2026_07 <- query_dataset("mcmv", version = "2026-07-24")
close(mcmv_2026_07)
```

Close the catalog after the final query. Lazy tables obtained from it
become invalid after
[`close()`](https://rdrr.io/r/base/connections.html).

``` r

close(mcmv)
```
