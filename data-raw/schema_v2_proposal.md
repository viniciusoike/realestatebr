# realestatebr 2.0.0 Schema Proposal

Status: draft for discussion. Branch `feature/schema-normalization`,
2026-09-16.

realestatebr 2.0.0 gives every materialized dataset one shared table
convention. All time series tables become long, use the same geography,
time, and measure columns, and follow a schema contract that the pipeline
enforces. This document specifies the convention (Phase 1) and the target
schema of each dataset (Phase 2).

Two phases sit outside this document. Phase 0 versions the GitHub release
cache (`cache-v2`) and turns the registry into an enforced contract. Phase 3
covers the migration vignette, NEWS, and the release. The lazy
`query_dataset()` datasets (CNO and similar) are out of scope.

The profile in `data_dictionary.md` describes the 1.x schemas this proposal
replaces.

---

## Decisions required before implementation

Phase 1 depends on three decisions. Each has a proposed default.

| Decision | Options | Proposed default |
|----------|---------|------------------|
| D1. Language of Brazilian geography names | IBGE Portuguese (`Brasil`, `São Paulo`) or English (`Brazil`) | IBGE Portuguese. Joins go through `code_geo`, so names only need to match the official source. |
| D2. Scale of rates and changes | Fraction (`0.012`) or percent (`1.2`) | Percent. BCB, FGV, BIS, SECOVI, and ABRAINC publish percent; only package-computed changes (rppi, abecip `netflow_pct`) need conversion. |
| D3. 1.x cache after release | Frozen at the 2.0.0 release date or still updated | Updated for six months, then frozen. |

The rest of this document assumes the defaults.

---

## Phase 1: Schema convention

### 1.1 Shape

Every time series table is long, with one numeric `value` column.

A column name must not encode a dimension value. `sbpe_inflow`,
`rural_inflow`, `alvaras_total_12m`, and `v1`–`v5` all break this rule.

Dimensions follow two rules.

- A dimension that crosses more than one variable gets its own column.
  `borrower_type` in BCB credit data crosses balance, rate, and delinquency,
  so it is a column.
- A breakdown that belongs to a single variable folds into the variable
  name. SECOVI rental lawsuits by type become `rental_lawsuits_eviction`,
  `rental_lawsuits_renewal`, and so on.

These rules keep tables free of sparse columns that apply to one variable
only, which is how `v1`–`v5` came about.

A table holds one frequency. Mixed-frequency catalogs (`bcb_series`) are the
exception and carry the frequency in their metadata.

Aggregates over a dimension use the value `"total"`, never `NA`. `NA` in a
dimension column means the dimension does not apply to that row.

### 1.2 Column order

Columns appear in this order.

1. `date`
2. Geography: `geo_level`, `code_geo`, `name_geo`
3. Dataset dimensions, in the order listed in the registry
4. `variable`
5. `unit`
6. `value`
7. Provenance, when the source has its own identifier: `series_code`

Every table carries the geography columns, including national-only tables.
Any two tables can then be joined or stacked without renaming.

### 1.3 Time

- `date` is a `Date`.
- Monthly, quarterly, half-yearly, and annual data use the first day of
  the reference period. `bcb_realestate` moves from end-of-month to
  first-of-month.
- Daily series keep the observation date.
- Derived calendar columns (`year`, `month`, `quarter`, `semester`) are
  dropped.

### 1.4 Geography

| column | type | values |
|--------|------|--------|
| `geo_level` | character | `country`, `region`, `state`, `municipality`, `zone`, `aggregate` |
| `code_geo` | character | See below. |
| `name_geo` | character | Official name for the level. |

Codes follow these rules.

- Countries use ISO 3166-1 alpha-2 (`BR`), which matches BIS `ref_area`.
- Brazilian regions, states, and municipalities use IBGE codes (`3`, `35`,
  `3550308`).
- BIS multi-country aggregates use BIS codes (`4T`, `XM`) with
  `geo_level = "aggregate"`.
- Sub-municipal zones without an official code use the municipality code and
  a snake_case suffix (`3550308_zona_sul`).

Names for Brazil and its subdivisions follow IBGE spelling (`Rio de Janeiro`,
`Caxias do Sul`). Names in the BIS tables follow BIS spelling.

The package ships a new `dim_geo` lookup with `geo_level`, `code_geo`,
`name_geo`, `abbrev_state`, and `code_parent`. It extends `dim_city` with
country, region, and state rows. Fetch functions map source names to codes
through explicit per-source lookups, and validation fails when a name has no
code. `standardize_city_names()` and its title-casing are removed.

### 1.5 Measures and units

`variable` identifies the measure. Names are English snake_case and unique
within a dataset. The registry documents every variable.

Measure suffixes are shared across datasets.

| suffix or name | meaning | 1.x names |
|----------------|---------|-----------|
| `index` | Index level | `index` |
| `chg` | Change from the previous period, percent | `chg` |
| `chg_yoy` | Change from the same period of the previous year, percent | `acum12m`, `yoy_chg`, `leading_index_12m` |
| `_12m` | Trailing 12-month sum | `alvaras_total_12m` |
| `_share` | Share of a total, percent | `alvaras_prop`, `tipos_de_garantia` |
| `price_m2` | Price per square meter | `price_m2`, `rent_price`, `est_price` |

`unit` takes a value from a controlled list.

| unit | meaning |
|------|---------|
| `index` | Index level. The base period is in the registry. |
| `percent` | Percent, including rates, shares, and changes. |
| `brl` | Brazilian reais |
| `brl_thousand` | Thousands of reais |
| `brl_million` | Millions of reais |
| `brl_m2` | Reais per square meter |
| `count` | Units, contracts, permits, or lawsuits |
| `m2` | Square meters |
| `months` | Months |
| `score` | Bounded score, such as the ABRAINC radar 0–10 scale |

Monetary values keep the scale of their source, and `unit` records it.
Values are nominal unless the variable name ends in `_real`.

### 1.6 Categorical vocabulary

Column names are English snake_case. Values of package-defined dimensions are
English snake_case ASCII. Proper nouns (geography names, institution names)
keep their official spelling.

Brazilian terms without a standard translation stay as lowercase acronyms:
`sbpe`, `sfh`, `fgts`, `mcmv`, `vgv`, `cri`, `lci`, `lh`, `lig`, `tr`, `cdi`,
`ipca`, `selic`.

The shared dimensions and their allowed values are listed below. A dataset
that needs one of these concepts uses this column and these values.

| column | values | used by |
|--------|--------|---------|
| `transaction_type` | `sale`, `rent` | rppi |
| `market` | `residential`, `commercial` | rppi |
| `property_type` | `apartment`, `house`, `total` | bcb_realestate |
| `rooms` | `1`, `2`, `3`, `4`, `4_plus`, `total` | rppi, secovi, bcb_realestate |
| `borrower_type` | `individual`, `company`, `total` | bcb_realestate |
| `credit_line` | `sfh`, `fgts`, `home_equity`, `market_rate`, `commercial`, `total` | bcb_realestate |
| `segment` | `residential`, `commercial`, `total` | bcb_realestate |
| `housing_program` | `market_rate`, `mcmv`, `other`, `total` | abrainc |
| `index_name` | rppi table names: `fipezap`, `ivgr`, `igmi_r`, `iqa`, `iqaiw`, `ivar`, `secovi_sp` | rppi |
| `provider` | Institutions that supply an input series | abrainc radar |
| `price_basis` | `nominal`, `real` | rppi_bis |

The column name `source` is retired. It meant an index name in rppi, an input
provider in the ABRAINC radar, and a survey in FGV IBRE. These concepts now
use `index_name`, `provider`, and `variable`.

`rooms = "4"` means exactly four bedrooms and `"4_plus"` means four or more.
Each source's documentation decides which applies.

### 1.7 Labels and metadata

Rows do not carry labels. `variable_label` (ABRAINC), `name_series` (FGV),
and `unit_name` (BIS) move to the registry. `get_dataset_info()` returns a
variable dictionary with `variable`, `unit`, `label`, `description`, and
`base_period` (for indices).

`bcb_metadata` stays as the SGS catalog and gets the same column names:
`series_code`, `variable`, `label`, `label_pt`, `unit`, `frequency`.

### 1.8 Registry contract

Each table entry in `datasets.yaml` declares its key, columns, and
variables. The pipeline and tests read this contract.

```yaml
rppi:
  tables:
    sale:
      key: [date, code_geo, index_name, variable]
      columns:
        date: {type: date, description: "First day of the reference month."}
        geo_level: {type: character, values: [country, municipality]}
        code_geo: {type: character}
        name_geo: {type: character}
        index_name: {type: character, values: [fipezap, igmi_r, ivgr]}
        transaction_type: {type: character, values: [sale]}
        variable: {type: character}
        unit: {type: character}
        value: {type: double}
      variables:
        index: {unit: index, label: "Price index"}
        chg: {unit: percent, label: "Monthly change"}
        chg_yoy: {unit: percent, label: "12-month change"}
```

The pipeline checks the following before an artifact is staged.

- Columns match the contract in name, order, and type.
- The declared key is unique.
- Every value in a `values` column is listed.
- Every `variable` is declared, and its `unit` matches the declaration.
- Every `code_geo` exists in `dim_geo`.
- `date` follows the frequency convention.

Documentation in `R/data-*.R` is generated from the contract, as it is now.

### 1.9 Table arguments

- Table names are English snake_case.
- Every category in the data is reachable through a table. In 1.x,
  `bcb_realestate` credit series (the `credito` category) can only be read
  through `table = "all"`.
- `table = "all"` stacks every table into one tibble when the tables share
  core columns. Dimension columns that do not apply to a table are `NA`.

### 1.10 Phase 1 deliverables

1. The convention above, moved into `AGENTS.md` or a developer vignette.
2. `dim_geo`, built in `data-raw/` from IBGE and ISO sources.
3. Contract helpers in `R/helpers_dataset.R` that read table contracts from
   the registry and validate a tibble against them.
4. A shared `as_long_table()` helper that orders columns, attaches `unit`
   from the contract, and adds geography from `dim_geo`.

---

## Phase 2: Dataset migrations

### 2.1 Order

Each dataset is one PR. The order puts a small pilot first, so problems in
the convention surface before the large tables.

1. `abecip`, the pilot. It is small, wide, and national.
2. `rppi`, the most used dataset.
3. `secovi`
4. `abrainc`
5. `fgv_ibre` and `bcb_series`, together, because both feed IVAR and IVG-R.
6. `bcb_realestate`, the largest redesign.
7. `rppi_bis`

### 2.2 Checklist for each PR

- The fetch function returns the 2.0 schema directly, with no read-time
  patching in `apply_table_filtering()`.
- The registry contract covers every table.
- `devtools::document()` regenerates the help topics.
- A contract test validates a fixture and, when online, the staged artifact.
- An equivalence test pivots the 2.0 table back to the 1.x shape and compares
  values with the 1.x `cache-latest` asset. Every 1.x value must survive
  apart from documented unit conversions.
- A before/after snippet goes into the draft migration vignette.

Series that appear in more than one dataset must agree. IVG-R appears in
`rppi`, `bcb_realestate`, and `bcb_series`; IVAR appears in `rppi` and
`fgv_ibre`; SECOVI rent appears in `rppi` and `secovi`. A pipeline check
compares the overlaps.

---

### 2.3 abecip

**Changes.** All three tables go long. `sbpe` gains an `account` dimension.
`netflow_pct` is no longer divided by 100. `cgi` drops `year`. All tables
carry `geo_level = "country"`, `code_geo = "BR"`, `name_geo = "Brasil"`.

**Table `sbpe`.** Key: `date, account, variable`.

| column | values |
|--------|--------|
| `account` | `sbpe`, `rural`, `total` |
| `variable` | `inflow`, `outflow`, `net_flow`, `net_flow_share`, `earnings`, `balance` |

| 1.x column | account | variable | unit |
|------------|---------|----------|------|
| `sbpe_inflow` | sbpe | inflow | brl_million |
| `sbpe_outflow` | sbpe | outflow | brl_million |
| `sbpe_netflow` | sbpe | net_flow | brl_million |
| `sbpe_netflow_pct` | sbpe | net_flow_share | percent |
| `sbpe_yield` | sbpe | earnings | brl_million |
| `sbpe_stock` | sbpe | balance | brl_million |
| `rural_*` | rural | same as sbpe | same as sbpe |
| `total_stock` | total | balance | brl_million |
| `total_netflow` | total | net_flow | brl_million |

`sbpe_yield` is renamed because it holds credited earnings in reais, not a
rate.

**Table `units`.** Key: `date, purpose, variable`.

| 1.x column | purpose | variable | unit |
|------------|---------|----------|------|
| `units_construction` | construction | financed_units | count |
| `units_acquisition` | acquisition | financed_units | count |
| `units_total` | total | financed_units | count |
| `currency_construction` | construction | financed_value | brl_million |
| `currency_acquisition` | acquisition | financed_value | brl_million |
| `currency_total` | total | financed_value | brl_million |

**Table `cgi`.** Key: `date, variable`. Variables: `new_contracts` (count),
`active_contracts` (count), `loan_amount` (brl), `outstanding_balance` (brl),
`average_term` (months), `default_rate` (percent).

**To verify.** The unit of `loan_amount` and `outstanding_balance` against
the source file, and whether `default_rate` is already in percent.

---

### 2.4 rppi

**Changes.** All tables share one schema. Stacked tables become filters of
the combined table. Changes are computed in percent. City names come from
`dim_geo`. `source` becomes `index_name`, `rent_sale` becomes
`transaction_type`, and `acum12m` becomes `chg_yoy`. The 1.x rppi warnings
and `finalize_rppi_table()` are removed.

**Schema for every table.** Key:
`date, code_geo, index_name, transaction_type, market, rooms, variable`.

| column | values |
|--------|--------|
| `date` | First day of the month. |
| `geo_level`, `code_geo`, `name_geo` | `country` or `municipality` |
| `index_name` | `fipezap`, `ivgr`, `igmi_r`, `iqa`, `iqaiw`, `ivar`, `secovi_sp` |
| `transaction_type` | `sale`, `rent` |
| `market` | `residential`, `commercial` |
| `rooms` | `1`, `2`, `3`, `4`, `total` |
| `variable` | `index`, `chg`, `chg_yoy`, `price_m2`, `rent_yield` |
| `unit` | `index`, `percent`, `brl_m2` |
| `value` | double |

**Content of each index.**

| index_name | transaction_type | market | rooms | variables |
|------------|------------------|--------|-------|-----------|
| fipezap | sale, rent | residential, commercial | 1–4, total | index, chg, chg_yoy, price_m2, rent_yield (rent only) |
| ivgr | sale | residential | total | index, chg, chg_yoy |
| igmi_r | sale | residential | total | index, chg, chg_yoy |
| iqa | rent | residential | total | price_m2, index, chg, chg_yoy |
| iqaiw | rent | residential | 1, 2, 3, total | price_m2, index, chg, chg_yoy |
| ivar | rent | residential | total | index, chg, chg_yoy |
| secovi_sp | rent | residential | total | index, chg, chg_yoy |

IQA and IQAIW keep the published `price_m2`, which 1.x discards. Their
`index` stays a package-computed rebase of `price_m2` (first observation =
100), and the registry says so.

**Tables.**

| table | content |
|-------|---------|
| `fipezap`, `ivgr`, `igmi_r`, `iqa`, `iqaiw`, `ivar`, `secovi_sp` | One index each. |
| `sale` | `transaction_type = "sale"`, `market = "residential"`, `rooms = "total"`, variables `index`, `chg`, `chg_yoy`, from fipezap, igmi_r, ivgr. |
| `rent` | The same filter for rent, from fipezap, iqaiw, ivar. |
| `all` | Every row from every index. |

`igmi` is renamed `igmi_r` to match the index name. Indices keep their own
base periods; the stacked tables do not rebase them.

**To verify.** Whether FipeZAP `rooms = "4"` means four or four or more, and
whether IVAR's national series is a weighted aggregate that belongs under
`BR`.

---

### 2.5 secovi

**Changes.** Portuguese `name` values become English variables. `name` is
dropped. Sales by bedroom move to a `rooms` column. All rows carry São Paulo
municipality geography (`3550308`).

Tables stay `condo`, `rent`, `launch`, `sale`. Key: `date, rooms, variable`.

| 1.x variable | 1.x name | rooms | 2.0 variable | unit |
|--------------|----------|-------|--------------|------|
| icon | total | total | condo_cost_index | index |
| icon | pessoal | total | condo_cost_index_staff | index |
| icon | tarifas | total | condo_cost_index_utilities | index |
| icon | conservacao_e_limpeza | total | condo_cost_index_cleaning | index |
| icon | manutencao_de_equipamentos | total | condo_cost_index_maintenance | index |
| icon | diversos | total | condo_cost_index_other | index |
| default_condominio | acao_por_falta_de_pagamento | total | condo_nonpayment_lawsuits | count |
| launches | unidades | total | launched_units | count |
| launches | vgv_potencial_em_r_milhoes | total | launched_vgv | brl_million |
| supply | saldo_unidades | total | supply_units | count |
| acao_locaticia | total | total | rental_lawsuits | count |
| acao_locaticia | acao_ordinaria_despejo | total | rental_lawsuits_eviction | count |
| acao_locaticia | acao_por_falta_de_pagamento | total | rental_lawsuits_nonpayment | count |
| acao_locaticia | acao_renovatoria | total | rental_lawsuits_renewal | count |
| acao_locaticia | acao_consignatoria | total | rental_lawsuits_consignment | count |
| rent_price | indice_de_locacao_residencial | total | rent_index | index |
| tipos_de_garantia | fiador_percent | total | guarantee_share_guarantor | percent |
| tipos_de_garantia | deposito_caucao_percent | total | guarantee_share_deposit | percent |
| tipos_de_garantia | seguro_fianca_percent | total | guarantee_share_insurance | percent |
| sales | unidades | total | sold_units | count |
| sales | vgv_em_milhoes_de_r | total | sold_vgv | brl_million |
| sales | vso_vendas_sobre_oferta | total | sales_over_supply | percent |
| sales_Nrooms | same as sales | N | same as sales | same |

**To verify.** Whether `sales_4rooms` means four or more bedrooms (`4_plus`),
and the scale of `vso_vendas_sobre_oferta`.

---

### 2.6 abrainc

**Changes.** Package-computed columns (`avg_category`, `avg_year_category`,
`avg_year_variable`, `ma3`, `ma6`) and `year` are dropped. `variable_label`
moves to the registry. Portuguese values are translated and `atractivity` is
corrected.

**Table `indicator`.** National geography. Key:
`date, housing_program, variable`.

| 1.x category | 1.x variable | 2.0 variable | housing_program | unit |
|--------------|--------------|--------------|-----------------|------|
| new_units | total, market_rate, social_housing, other | launched_units | total, market_rate, mcmv, other | count |
| sold | same | sold_units | same | count |
| delivered | same | delivered_units | same | count |
| distratado | same | cancelled_units | same | count |
| supply | same | supply_units | same | count |
| value | new_units | launched_value | total | brl_million |
| value | sale | sold_value | total | brl_million |
| value | new_units_cpi | launched_value_real | total | brl_million |
| value | sale_cpi | sold_value_real | total | brl_million |

**Table `radar`.** National geography. Key: `date, variable`. Columns add
`category` (`macro`, `credit`, `demand`, `sector`) and `provider` (the 1.x
`source`). All variables use `unit = "score"`. The renames are
`atractivity` → `attractiveness`, `real_concession` → `credit_concessions_real`,
`finance_condition` → `financing_conditions`, and
`real_estate_investing` → `real_estate_investment`.

**Table `leading`.** São Paulo geography. `Total` is the municipality
(`3550308`, `geo_level = "municipality"`) and the five zones use
`geo_level = "zone"`. Key: `date, code_geo, variable`.

| 1.x variable | 2.0 variable | unit |
|--------------|--------------|------|
| leading_index | leading_index | index |
| leading_index_12m | leading_index_chg_yoy | percent |
| alvaras_total | building_permits | count |
| alvaras_total_12m | building_permits_12m | count |
| alvaras_prop | building_permits_share | percent |
| alvaras_prop_12m | building_permits_12m_share | percent |

**To verify.** The unit of the `value` category (millions or reais), the
periodicity of `indicator`, and whether `leading_index_12m` is a change or a
12-month average.

---

### 2.7 fgv_ibre and bcb_series

**fgv_ibre.** Key: `date, code_geo, variable`. `name_simplified` becomes
`variable` and `code_series` becomes `series_code`. `name_series`, `unit`
(Portuguese, with both `Índice` and `Indice`), and `source` move to the
registry, which gets a controlled `unit` and a `survey` field. IVAR city
series move their city into the geography columns.

| 1.x name_simplified | geography | 2.0 variable | unit |
|---------------------|-----------|--------------|------|
| incc | BR | incc_chg | percent |
| incc_brasil | BR | incc | index |
| incc_brasil_di | BR | incc_di | index |
| incc_brasil_10 | BR | incc_10 | index |
| incc_1o_decendio | BR | incc_chg_first_decendial | percent |
| incc_2o_decendio | BR | incc_chg_second_decendial | percent |
| ic_cst | BR | construction_confidence | score |
| ie_cst | BR | construction_current_situation | score |
| isa_cst | BR | construction_expectations | score |
| nuci | BR | construction_capacity_utilization | percent |
| ivar_brazil | BR | ivar | index |
| ivar_sao_paulo, ivar_rio_de_janeiro, ivar_belo_horizonte, ivar_porto_alegre | municipality | ivar | index |

**To verify.** Whether `nuci` is the construction industry's capacity
utilization or the economy-wide figure.

**bcb_series.** Key: `date, variable`. `code_bcb` becomes `series_code`
(integer SGS code) and `name_simplified` becomes an English `variable`. The
full mapping is generated from `bcb_metadata`, which gains the same columns
(1.7). Tables `core`, `primary`, `secondary`, `tertiary`, and `full` stay.

Examples of the renames are listed below.

| 1.x | 2.0 |
|-----|-----|
| `fimob_pf_regulada` | `real_estate_credit_individual_regulated` |
| `atraso_fimob_pf_total` | `real_estate_credit_arrears_individual` |
| `comprometimento_renda_juros` | `household_debt_service_interest` |
| `taxa_tr` | `tr` |

The 1.x names encode borrower type and market segment, but a series catalog
should not grow dimension columns. The names stay flat.

**To verify.** Whether SGS monthly series are stamped first-of-month or
end-of-month (`bcb_metadata$first_value` suggests end-of-month).

---

### 2.8 bcb_realestate

**Changes.** `category`, `type`, `v1`–`v5`, `series_info`, `year`, `month`,
and `abbrev_state` are replaced by named dimensions. Dates move to
first-of-month. `abbrev_state` becomes state geography (`BR` for national).
Table names become English, and credit series get their own table.

**1.x defects fixed by the migration.**

- 636 rows have the string `NA` as their state token (`..._pf_fgts_NA`),
  which leaves those series without a usable geography.
- The `credito` category has no table.
- `application` returns the `direcionamento` category, which is directed
  credit, not credit applications.

**Core columns for every table.** `date`, geography (`country` or `state`),
the table's dimension columns, `variable`, `unit`, `value`.

**Table `credit`** (1.x `credito`). Key:
`date, code_geo, flow, borrower_type, credit_line, variable`.

| dimension | values | 1.x token |
|-----------|--------|-----------|
| `flow` | `stock`, `new` | `estoque`, `contratacao` |
| `borrower_type` | `individual`, `company` | `pf`, `pj` |
| `credit_line` | `sfh`, `fgts`, `home_equity`, `market_rate`, `commercial`, `total` | `sfh`, `fgts`, `home-equity`, `livre`, `comercial`, absent |

| 1.x stem | variable | unit |
|----------|----------|------|
| `contratado` | amount | brl |
| `carteira_credito` | balance | brl |
| `taxa` | interest_rate | percent |
| `ltv` | ltv | percent |
| `parcela` | installment | brl |
| `inadimplencia` | delinquency_rate | percent |
| `ativo_problematico` | problem_assets | brl |
| `indexador_{ipca,tr,cdi,prefixado,outros}` | indexer_share_{ipca,tr,cdi,fixed,other} | percent |
| `risco-operacao_{aa,a,b,c,d-mais}` | risk_share_{aa,a,b,c,d_plus} | percent |

Indexer and risk breakdowns fold into the variable name (rule 1.1). Indexer
series have no credit line and use `credit_line = "total"`.

**Table `directed_credit`** (1.x `application` / `direcionamento`). Key:
`date, code_geo, segment, variable`.

| 1.x token | 2.0 |
|-----------|-----|
| `aplicacao` | variable `total_allocation` |
| `aquisicao` | variable `acquisition` |
| `construcao` | variable `construction` |
| `reforma_ampliacao` | variable `renovation` |
| `residencial`, `comercial`, `imobiliario` | segment `residential`, `commercial`, `total` |

**Table `funding`** (1.x `sources` / `fontes`). Key: `date, variable`.
Variables: `sbpe_balance`, `cri_balance`, `lci_balance`, `lh_balance`,
`lig_balance`.

**Table `accounting`** (1.x `contabil`). Key: `date, segment, variable`.
Variables: `financing` (segments `residential`, `commercial`) and `bndu`
(segment `total`).

**Table `properties`** (1.x `units` / `imoveis`). Key:
`date, code_geo, property_type, rooms, variable`.

| 1.x stem | property_type | rooms | variable | unit |
|----------|---------------|-------|----------|------|
| `tipo_apartamento`, `tipo_casa` | apartment, house | total | financed_properties | count |
| `dormitorio_1` … `dormitorio_4_mais` | total | 1, 2, 3, 4_plus | financed_properties | count |
| `garantia_alienacao_fiduciaria` | total | total | financed_properties_fiduciary_lien | count |
| `garantia_hipoteca` | total | total | financed_properties_mortgage | count |
| `implantacao_condominio` | total | total | financed_properties_condominium | count |
| `implantacao_isolado` | total | total | financed_properties_standalone | count |
| `area_privativa` | total | total | private_area | m2 |
| `area_total` | total | total | total_area | m2 |
| `valor_avaliacao` | total | total | appraisal_value | brl |
| `valor_compra` | total | total | purchase_value | brl |

**Table `indices`.** National geography. Key: `date, variable`.

| 1.x stem | variable | unit |
|----------|----------|------|
| `ivg-r` | ivgr | index |
| `mvg-r` | mvgr | brl |
| `pib` | gdp | brl |
| `imobiliario_pib` | real_estate_credit_gdp_share | percent |
| `selic` | selic | percent |

**To verify against BCB documentation.** The meaning of `_NA` series; whether
`risco-operacao_pf_a` without a credit line is a total; the units of
`parcela`, `ativo_problematico`, `mvg-r`, and the area and value averages;
and whether the properties counts are flows or stocks.

---

### 2.9 rppi_bis

**Table `selected`.** Key: `date, code_geo, price_basis, variable`.

| 1.x | 2.0 |
|-----|-----|
| `ref_area_code`, `ref_area_name` | `code_geo`, `name_geo`, with `geo_level` `country` or `aggregate` |
| `is_nominal` (1/0) | `price_basis` (`nominal`, `real`) |
| `unit` (`index`, `yoy_chg`) | `variable` (`index`, `chg_yoy`) and `unit` (`index`, `percent`) |
| `unit_name` | registry |
| `series_code` | `series_code` |

**Tables `detailed_monthly`, `detailed_quarterly`, `detailed_halfyearly`,
`detailed_annual`.** All four share one schema. Key:
`date, series_code`.

| 1.x | 2.0 |
|-----|-----|
| `year`, `month`, `quarter`, `semester` | dropped |
| `ref_area_*` | geography columns |
| `covered_area_code`, `covered_area_name` | `covered_area` |
| `re_type_*` | `property_type` (extends the shared values) |
| `re_vintage_*` | `vintage` (`new`, `existing`, `total`) |
| `compiling_org_*` | `compiling_org` |
| `priced_unit_*` | `priced_unit` |
| `seas_adjust_*` | `seasonal_adjustment` (always present; `NA` when BIS omits it) |
| `collection_collection_indicator` | `collection` (`average`, `end_of_period`) |
| `obs_status_observation_status` | `obs_status` (`normal`, `break`, `missing`, ...) |
| `obs_pre_break_pre_break_observation` | dropped |
| `value` | `variable = "index"`, `unit = "index"`, `value` |

Each `_code`/`_name` pair collapses into one snake_case column. The BIS codes
remain in `series_code`, which is the SDMX key.

**To verify.** Whether `series_code` in the detailed tables is the full
series key. The 1.x profile shows the constant dataflow ID `BIS:WS_DPP(1.0)`,
which would leave the key without a unique identifier.
