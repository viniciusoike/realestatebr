# realestatebr Data Dictionary

This document profiles every materialized dataset in the package (the lazy
`query_dataset()` datasets — CNO, SINAPI, and similar — are excluded). It is
the starting point for two follow-up efforts:

1. **Schema standardization**: renaming and harmonizing columns across
   datasets where the concepts match.
2. **Data dictionaries**: giving every dataset a machine-readable dictionary
   with column name, type, description, original column name, unique values,
   and missing values.

Profile date: 2026-09-15, from the `cache-latest` GitHub release. Missing
value counts and unique value sets will drift as data is updated; treat them
as indicative.

Legend: `missing` = number of `NA` values; `n_unique` = number of distinct
non-missing values; `values` lists the full set when small enough to be
useful, otherwise a summary.

---

## abecip

`get_dataset("abecip", table = ...)` returns one tibble per category.

### abecip/sbpe — SBPE Monetary Flows

540 rows x 15 columns. Monthly, Jan 1982–present.

| column              | type    | missing | n_unique | notes                                                        |
|---------------------|---------|---------|----------|--------------------------------------------------------------|
| `date`              | Date    | 0       | 540      | Reference month, first day of month. 1982-01 to 2026-08.      |
| `sbpe_inflow`       | numeric | 4       | 536      | R$ million.                                                  |
| `sbpe_outflow`      | numeric | 4       | 536      | R$ million.                                                  |
| `sbpe_netflow`      | numeric | 0       | 537      | R$ million.                                                  |
| `sbpe_netflow_pct`  | numeric | 3       | 537      | Share of savings stock.                                      |
| `sbpe_yield`        | numeric | 4       | 525      | R$ million.                                                  |
| `sbpe_stock`        | numeric | 4       | 536      | R$ million.                                                  |
| `rural_inflow`      | numeric | 233     | 307      | R$ million. Missing before rural series started.              |
| `rural_outflow`     | numeric | 233     | 307      | R$ million.                                                  |
| `rural_netflow`     | numeric | 229     | 308      | R$ million.                                                  |
| `rural_netflow_pct` | numeric | 232     | 308      |                                                              |
| `rural_yield`       | numeric | 233     | 307      | R$ million.                                                  |
| `rural_stock`       | numeric | 233     | 307      | R$ million.                                                  |
| `total_stock`       | numeric | 233     | 307      | R$ million.                                                  |
| `total_netflow`     | numeric | 229     | 308      | R$ million.                                                  |

The `rural_*` and `total_*` missingness is structural: the rural savings
series begins later than SBPE (2003 vs 1982).

### abecip/units — Financed Units

294 rows x 7 columns. Monthly, Jan 2002–present.

| column                 | type    | missing | n_unique | notes           |
|------------------------|---------|---------|----------|-----------------|
| `date`                 | Date    | 0       | 294      | Reference month. |
| `units_construction`   | numeric | 0       | 293      | Units count.    |
| `units_acquisition`    | numeric | 0       | 293      | Units count.    |
| `units_total`          | numeric | 0       | 293      | Units count.    |
| `currency_construction`| numeric | 0       | 294      | R$ million.     |
| `currency_acquisition` | numeric | 0       | 294      | R$ million.     |
| `currency_total`       | numeric | 0       | 294      | R$ million.     |

### abecip/cgi — Home Equity Loans (CGI)

84 rows x 8 columns. Monthly, Jan 2017–Dec 2023 (stale: source file is
manual and currently ends 2023).

| column               | type    | missing | n_unique | notes                    |
|----------------------|---------|---------|----------|--------------------------|
| `year`               | numeric | 0       | 7        | 2017–2023.               |
| `date`               | Date    | 0       | 84       | Reference month.         |
| `new_contracts`      | numeric | 0       | 83       | Contracts count.         |
| `stock_contracts`    | numeric | 0       | 84       | Contracts count.         |
| `loan`               | numeric | 0       | 84       | R$.                      |
| `outstanding_balance`| numeric | 0       | 84       | R$.                      |
| `average_term`       | numeric | 0       | 75       | Months.                  |
| `default_rate`       | numeric | 0       | 21       | Percent.                 |

---

## abrainc

`get_dataset("abrainc", table = ...)` returns one tibble per category.

### abrainc/indicator — Market Indicators

3,576 rows x 6 columns. Quarterly panel in long format.

| column          | type      | missing | n_unique | values |
|-----------------|-----------|---------|----------|--------|
| `date`          | Date      | 0       | 149      | Reference quarter. |
| `year`          | numeric   | 0       | 13       |        |
| `category`      | character | 0       | 6        | `delivered`, `distratado`, `new_units`, `sold`, `supply`, `value` |
| `variable`      | character | 0       | 8        | `market_rate`, `new_units`, `new_units_cpi`, `other`, `sale`, `sale_cpi`, `social_housing`, `total` |
| `value`         | numeric   | 180     | 2979     | Units or R$ depending on category. |
| `variable_label`| character | 0       | 8        | Human-readable label. |

### abrainc/radar — Business Radar

2,820 rows x 12 columns. Monthly, 0–10 standardized index.

| column              | type      | missing | n_unique | values |
|---------------------|-----------|---------|----------|--------|
| `date`              | Date      | 0       | 234      | Reference month. |
| `year`              | numeric   | 0       | 20       |        |
| `category`          | character | 0       | 4        | `credit`, `demand`, `macro`, `sector` |
| `variable`          | character | 0       | 12       | `activity`, `atractivity`, `confidence`, `employment`, `finance_condition`, `input_costs`, `interest`, `new_units`, `real_concession`, `real_estate_investing`, `real_estate_prices`, `wage` |
| `source`            | character | 0       | 8        | `BCB`, `BCB, IBGE`, `BM&F, BCB`, `CAGED, IBGE, FGV`, `FGV`, `FipeZap`, `FipeZap, BM&F, BCB`, `IBGE` |
| `value`             | numeric   | 0       | 2786     | 0–10 score. |
| `avg_category`      | numeric   | 0       | 4        | Full-sample category average. |
| `avg_year_category` | numeric   | 0       | 80       | Yearly category average. |
| `avg_year_variable` | numeric   | 0       | 240      | Yearly variable average. |
| `ma3`               | numeric   | 24      | 2796     | 3-month moving average. |
| `ma6`               | numeric   | 60      | 2760     | 6-month moving average. |
| `variable_label`    | character | 0       | 12       | Human-readable label. |

### abrainc/leading — Leading Indicator

9,972 rows x 6 columns. Monthly, São Paulo building permits.

| column          | type      | missing | n_unique | values |
|-----------------|-----------|---------|----------|--------|
| `date`          | Date      | 0       | 276      | Reference month. |
| `year`          | numeric   | 0       | 23       |        |
| `variable`      | character | 0       | 6        | `alvaras_prop`, `alvaras_prop_12m`, `alvaras_total`, `alvaras_total_12m`, `leading_index`, `leading_index_12m` |
| `zone`          | character | 0       | 6        | `Centro`, `Total`, `Zona Leste`, `Zona Norte`, `Zona Oeste`, `Zona Sul` |
| `value`         | numeric   | 336     | 5059     | Unit depends on variable (%, count, or index). |
| `variable_label`| character | 0       | 6        | Human-readable label. |

---

## bcb_realestate

`get_dataset("bcb_realestate")` returns a single long-format tibble;
403,140 rows x 13 columns. Monthly, 2013–present. The series identity is
spread across `category`, `type`, and `v1`–`v5`; `series_info` is the
underscore-joined identifier.

| column        | type      | missing | n_unique | notes |
|---------------|-----------|---------|----------|-------|
| `date`        | Date      | 0       | 147      | End-of-month reference date. |
| `category`    | character | 0       | 6        | `contabil`, `credito`, `direcionamento`, `fontes`, `imoveis`, `indices` |
| `type`        | character | 0       | 24       | e.g. `estoque`, `contratacao`, `financiamento`, `aplicacao`, `garantia`, `sbpe`, `cri`, `lci`, `ivg-r`, `selic` |
| `v1`          | character | 0       | 30       | Component 1: measure or dimension, e.g. `saldo`, `carteira`, `contratado`, `taxa`, `inadimplencia`, `ltv`, `parcela`, `casa`, `apartamento`, `residencial`, `comercial`, `total` |
| `v2`          | character | 1046    | 37       | Component 2: borrower type (`pf`, `pj`), segment (`residencial`, `comercial`, `imobiliario`), or state UF. |
| `v3`          | character | 36591   | 45       | Component 3: credit line (`sfh`, `fgts`, `home-equity`, `livre`, `prefixado`, `ipca`, `cdi`, `tr`) or state UF. |
| `v4`          | character | 42471   | 38       | Component 4: credit line or state UF. |
| `v5`          | character | 200686  | 29       | Component 5: state UF or `br`. |
| `series_info` | character | 0       | 3594     | Full underscore-joined series identifier. |
| `value`       | numeric   | 0       | 164254   | R$, units, or percent depending on series. |
| `year`        | numeric   | 0       | 13       |        |
| `month`       | numeric   | 0       | 12       | 1–12. |
| `abbrev_state`| character | 0       | 28       | Two-letter UF, `br` for national. |

The `v1`–`v5` naming is the weakest part of the schema — positional names
with shifting meanings. Any standardization effort should start here.

---

## bcb_series

`get_dataset("bcb_series")` returns a single long-format tibble (table
`core` shown; 19,131 rows x 4 columns). Mixed frequencies.

| column           | type      | missing | n_unique | notes |
|------------------|-----------|---------|----------|-------|
| `date`           | Date      | 0       | 10718    | Frequency varies by series. |
| `code_bcb`       | numeric   | 0       | 40       | SGS numeric code. |
| `name_simplified`| character | 0       | 40       | Short identifier; see `bcb_metadata` for full names and units. |
| `value`          | numeric   | 0       | 4206     | Unit varies by series. |

---

## fgv_ibre

`get_dataset("fgv_ibre")` returns a single long-format tibble.

| column           | type      | notes |
|------------------|-----------|-------|
| `date`           | Date      | Reference month. |
| `name_simplified`| character | Short series identifier, e.g. `incc_brasil_di`, `ivar_brazil`, `ic_cst`. |
| `value`          | numeric   | Unit varies by series. |
| `name_series`    | character | Full series name in Portuguese. |
| `code_series`    | character | FGV series code. |
| `unit`           | character | `index`, `percent`, or `indicator`. |
| `source`         | character | FGV survey of origin, e.g. `FGV-INCC`, `FGV-SONDA`. |

---

## rppi

`get_dataset("rppi", table = ...)` returns one tibble per category.

### rppi/sale — Stacked Sale Indices

14,711 rows x 6 columns. Monthly.

| column     | type      | missing | n_unique | values |
|------------|-----------|---------|----------|--------|
| `source`   | character | 0       | 3        | `FipeZap`, `IGMI-R`, `IVG-R` |
| `date`     | Date      | 0       | 306      | Reference month. |
| `name_muni`| character | 0       | 57       | City or aggregate. |
| `index`    | numeric   | 5160    | 9477     | Index level (source-specific base). |
| `chg`      | numeric   | 5223    | 9180     | Month-on-month change. |
| `acum12m`  | numeric   | 5982    | 8725     | 12-month accumulated change. |

### rppi/rent — Stacked Rent Indices

13,677 rows x 6 columns. Monthly.

Same schema as `sale`; `source` in `FipeZap`, `IQAIW`, `IVAR`.

### rppi/all — All Indices Combined

28,388 rows x 7 columns. Monthly.

Same as `sale`/`rent` plus `transaction_type` (`rent`, `sale`).

### rppi/fipezap — FIPE-ZAP Index

689,472 rows x 7 columns. Monthly, long format.

| column      | type      | missing | n_unique | values |
|-------------|-----------|---------|----------|--------|
| `date`      | Date      | 0       | 224      | Reference month. |
| `name_muni` | character | 0       | 57       | City or aggregate. |
| `market`    | character | 0       | 2        | `commercial`, `residential` |
| `rent_sale` | character | 0       | 2        | `rent`, `sale` |
| `variable`  | character | 0       | 5        | `acum12m`, `chg`, `index`, `price_m2`, `yield` |
| `rooms`     | character | 0       | 5        | `1`, `2`, `3`, `4`, `total` |
| `value`     | numeric   | 560414  | 128821   | Unit depends on `variable`. |

### rppi/ivgr — IVGR

304 rows x 5 columns. Monthly, national.

| column     | type      | missing | n_unique | notes |
|------------|-----------|---------|----------|-------|
| `date`     | Date      | 0       | 304      | Reference month. |
| `name_geo` | character | 0       | 1        | Always `Brazil`. |
| `index`    | numeric   | 0       | 303      | Index level. |
| `chg`      | numeric   | 1       | 303      | Month-on-month change. |
| `acum12m`  | numeric   | 12      | 295      | 12-month accumulated change. |

### rppi/igmi — IGMI

1,639 rows x 5 columns. Monthly.

| column     | type      | missing | n_unique | values |
|------------|-----------|---------|----------|--------|
| `date`     | Date      | 0       | 149      | Reference month. |
| `name_muni`| character | 0       | 11       | `Belo Horizonte`, `Brasil`, `Brasília`, `Curitiba`, `Fortaleza`, `Goiânia`, `Porto Alegre`, `Recife`, `Rio De Janeiro`, `Salvador`, `São Paulo` |
| `index`    | numeric   | 12      | 1612     |        |
| `chg`      | numeric   | 23      | 1309     |        |
| `acum12m`  | numeric   | 144     | 1491     |        |

### rppi/iqa — IQA (QuintoAndar)

96 rows x 5 columns. Monthly.

| column     | type      | missing | n_unique | values |
|------------|-----------|---------|----------|--------|
| `date`     | Date      | 0       | 48       | Reference month. |
| `name_muni`| character | 0       | 2        | `Rio De Janeiro`, `São Paulo` |
| `index`    | numeric   | 0       | 95       |        |
| `chg`      | numeric   | 2       | 94       |        |
| `acum12m`  | numeric   | 24      | 72       |        |

### rppi/iqaiw — IQAIW (QuintoAndar ImovelWeb)

1,660 rows x 6 columns. Monthly.

| column     | type      | missing | n_unique | values |
|------------|-----------|---------|----------|--------|
| `date`     | Date      | 0       | 76       | Reference month. |
| `name_muni`| character | 0       | 6        | `Belo Horizonte`, `Brasília`, `Curitiba`, `Porto Alegre`, `Rio de Janeiro`, `São Paulo` |
| `rooms`    | character | 0       | 4        | `1`, `2`, `3`, `total` |
| `index`    | numeric   | 0       | 1637     |        |
| `chg`      | numeric   | 24      | 1636     |        |
| `acum12m`  | numeric   | 288     | 1372     |        |

### rppi/ivar — IVAR

455 rows x 5 columns. Monthly.

| column     | type      | missing | n_unique | values |
|------------|-----------|---------|----------|--------|
| `date`     | Date      | 0       | 91       | Reference month. |
| `name_muni`| character | 91      | 4        | `Belo Horizonte`, `Porto Alegre`, `Rio De Janeiro`, `São Paulo` |
| `index`    | numeric   | 0       | 447      |        |
| `chg`      | numeric   | 5       | 450      |        |
| `acum12m`  | numeric   | 60      | 395      |        |

The 91 missing `name_muni` values are structural: IVAR's national aggregate
rows arrive without a city name.

### rppi/secovi_sp — SECOVI-SP Index

236 rows x 5 columns. Monthly, São Paulo.

| column     | type      | missing | n_unique | notes |
|------------|-----------|---------|----------|-------|
| `date`     | Date      | 0       | 236      | Reference month. |
| `name_muni`| character | 0       | 1        | Always `São Paulo`. |
| `index`    | numeric   | 0       | 230      |        |
| `chg`      | numeric   | 1       | 230      |        |
| `acum12m`  | numeric   | 12      | 223      |        |

---

## rppi_bis

`get_dataset("rppi_bis", table = ...)` returns one tibble per category.

### rppi_bis/selected — Selected Series

96,868 rows x 8 columns. Quarterly.

| column          | type      | missing | n_unique | values |
|-----------------|-----------|---------|----------|--------|
| `date`          | Date      | 0       | 397      | Reference quarter, first day. |
| `ref_area_code` | character | 0       | 61       | Country/area code (aggregates use BIS codes). |
| `ref_area_name` | character | 0       | 61       | Country/area name. |
| `unit`          | character | 0       | 2        | `index`, `yoy_chg` |
| `unit_name`     | character | 0       | 2        | `Index, 2010 = 100`, `Year-on-year changes, in per cent` |
| `is_nominal`    | integer   | 0       | 2        | `1` = nominal, `0` = real (CPI-deflated). |
| `series_code`   | character | 0       | 244      | BIS series identifier. |
| `value`         | numeric   | 61216   | 34351    | Index or percent change. |

### rppi_bis/detailed_* — Detailed Monthly/Quarterly/Annual/Half-yearly

The four detailed tables share a schema with frequency-specific columns
(`month`, `quarter`, `semester`) and small variations in coverage.

Columns common to all four:

| column                            | type      | notes |
|-----------------------------------|-----------|-------|
| `date`                            | Date      | Reference period. |
| `year`                            | numeric   | Reference year. |
| `series_code`                     | character | Always `BIS:WS_DPP(1.0)`. |
| `ref_area_code`                   | character | Country/area code. |
| `ref_area_name`                   | character | Country/area name. |
| `covered_area_code`               | character | Coverage code (whole country, big cities, etc.). |
| `covered_area_name`               | character | Coverage description. |
| `re_type_code` / `re_type_name`   | character | Property type (all, flats, houses, land, mixed). |
| `re_vintage_code` / `re_vintage_name` | integer/character | New vs existing vs all. |
| `compiling_org_code` / `compiling_org_name` | integer/character | Compiling organization. |
| `priced_unit_code` / `priced_unit_name` | integer/character | Priced unit (dwelling, m², pure price). |
| `seas_adjust_code` / `seas_adjust_name` | integer/character | Seasonal adjustment. |
| `value`                           | numeric   | Series value. |
| `collection_collection_indicator` | character | e.g. `A: Average of observations through period`, `E: End of period`. |
| `obs_status_observation_status`   | character | e.g. `A: Normal value`, `B: Break`, `M: Missing`. |

Notable deviations:

- `detailed_monthly` and `detailed_quarterly` include
  `obs_pre_break_pre_break_observation`, which is almost entirely missing
  (>99.9%) — a candidate for dropping.
- `detailed_annual` and `detailed_halfyearly` omit
  `seas_adjust_*` and/or `collection_*` columns in some combinations.
- The doubled suffixes (`collection_collection_indicator`,
  `obs_pre_break_pre_break_observation`) come from SDMX column flattening
  and are candidates for renaming.
- The yaml registry documents `unit_code`/`unit_mult_code` columns that no
  longer appear in the release assets; the registry is slightly out of date
  relative to the data.

---

## secovi

`get_dataset("secovi")` returns a single long-format tibble; 9,704 rows
x 5 columns. Monthly, 2004–present (402 distinct months).

| column     | type      | missing | n_unique | values |
|------------|-----------|---------|----------|--------|
| `date`     | Date      | 0       | 402      | Reference month. |
| `category` | character | 0       | 4        | `condo`, `launch`, `rent`, `sale` |
| `variable` | character | 0       | 12       | `acao_locaticia`, `default_condominio`, `icon`, `launches`, `rent_price`, `sales`, `sales_1rooms`–`sales_4rooms`, `supply`, `tipos_de_garantia` |
| `name`     | character | 0       | 19       | Breakdown dimension; values are Portuguese (e.g. `unidades`, `vgv_em_milhoes_de_r`, `acao_ordinaria_despejo`, `total`). |
| `value`    | numeric   | 3       | 5468     | Unit varies by variable. |

`variable` x `name` combinations (34 total) define the effective unit of
each observation. For example, `launches` x `unidades` is a count, while
`launches` x `vgv_potencial_em_r_milhoes` is R$ millions.

---

## Standardization decisions (2026-09-16)

Agreed plan, in effect:

- **All rppi tables go long** (`source`, `date`, `name_muni`, `variable`,
  `value`; `all` keeps `transaction_type`) in the next release. The current
  wide schema emits a deprecation warning once per session. `fipezap` is
  already long and unchanged.
- **Per-index rppi tables now carry a `source` column** with the same
  publisher labels as the stacked tables.
- **City names are standardized** across tiers: `Brasil` -> `Brazil`,
  title-case spellings harmonized (`Rio De Janeiro`), and ivar's NA
  national-aggregate rows are labeled `Brazil`.
- **Minimal geography renames**: only ivgr's `name_geo` -> `name_muni`
  (deprecation warning now, rename next release). `zone`, `abbrev_state`,
  and `ref_area_name` stay because they describe different geography
  levels.
- **Breaking changes follow a deprecate-first policy**: keep the old
  schema for one release with warnings, then change.
- **Registry-only prune**: the `datasets.yaml` BIS detailed column list was
  corrected (removed stale `availability_*`/`unit_*`/`unit_mult_*`, added
  `covered_area_*` and obs/collection columns) and abecip cgi coverage was
  updated to Jan 2017-Dec 2023.

Remaining items from the original plan: bcb_realestate's `v1`-`v5`
structure and the derived `year`/`month`/`quarter` columns still need
decisions.


Cross-dataset inconsistencies to address in the schema effort:

1. **Date column**: `date` is consistent everywhere — good.
2. **Value column**: most long tables use `value`, but the RPPI per-index
   tables use `index`/`chg`/`acum12m` (wide measures in columns). Decide
   whether to keep the wide RPPI schema or melt into long form.
3. **Geography**: `name_muni` (rppi), `name_geo` (rppi/ivgr), `zone`
   (abrainc/leading), `abbrev_state` (bcb_realestate), `ref_area_name`
   (rppi_bis). A common geography vocabulary would help.
4. **Source identifier**: `source` in rppi stacked tables, abrainc/radar,
   and fgv_ibre is consistent in name.
5. **Category/variable pairs**: `category`+`variable` (abrainc, secovi,
   bcb_realestate) vs `variable`+`name` (secovi) vs `type`+`v1`–`v5`
   (bcb_realestate). bcb_realestate's `v1`–`v5` is the main offender.
6. **Redundant `year`/`month` columns**: present in abrainc, bcb_realestate,
   and rppi_bis detailed tables but derivable from `date`. Candidate for
   removal or systematic retention.
7. **Labels**: `variable_label` appears in abrainc tables only. FGV uses
   `name_series`; BCB series uses the separate `bcb_metadata` table.
