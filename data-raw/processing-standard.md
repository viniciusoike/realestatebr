# Processing standard: the silver layer

Every table that `get_dataset()` or `query_dataset()` returns is a silver table: the source data, cleaned to the guarantees below and otherwise unchanged. The raw files as downloaded (bronze) are never published. This file is internal and is not shipped with the package.

Datasets adopt the standard one at a time. A dataset complies once its cleaner meets every rule and its tables declare a `primary_key` in `inst/extdata/datasets.yaml`.

## Rules

1. **Declared key.** Each table declares the columns that identify a row as `primary_key` in the catalog. The help page states it. For tables that declare a key, pipeline validation blocks publication when a key column is missing or the key is duplicated.
2. **No repeated source rows.** The cleaner drops rows that the source repeats exactly and logs the count with `cli_debug()`. Pipeline validation blocks publication of any exact duplicate row.
3. **Types.** Dates are `Date` values on the first day of the period, and annual tables use an integer `year`. Numbers are parsed with an explicit locale, and no number is stored as text.
4. **Missing values.** Source placeholders such as blanks, `-`, `...`, or the 1900-01-01 sentinel become `NA`. When a source symbol carries meaning, as SIDRA's do, a `value_status` column keeps it.
5. **Text.** Labels are trimmed of surrounding and repeated whitespace and otherwise keep the source wording. Variants of one label are merged only through an explicit mapping, in a separate column, so the source label stays available.
6. **Published periods only.** Tables end at the last period the source has published. Template rows for future periods are dropped.
7. **Geography.** Geographic codes follow geobr: a seven-digit IBGE `code_muni` and a two-letter `abbrev_state`.

`data-raw/pipeline/validation.R` enforces rule 2 for every table the weekly pipeline publishes, and rule 1 for those that declare a key. Tables built outside that pipeline, such as `cno` and `mcmv`, and the other rules rely on each builder's or cleaner's own checks and tests.

## Source problems we keep

The standard fixes how we read the source, not what the source reports. Implausible values that match the raw files stay as published and are recorded in a review note, such as `data-raw/siconfi/data-review.md`.

## Compliance

| Dataset | Status | Notes |
|---|---|---|
| `abrainc` | Complies | The FIPE sheets repeat row 146 (2015-02 in Radar, 2011-02 in Leading); the cleaner drops it. |
| `cno` | Partial | `constructions` declares the primary key `cno`; the child tables declare only the foreign key `cno`. The silver view turns date sentinels and invalid Plus Codes into `NA`. |
| `mcmv` | Pending | Rule 5: `financing_program` has spelling variants of one program. Planned: a merged label column after 1.3.0. |
| Other datasets | Pending | No exact duplicate rows as of 2026-11-29. Primary keys are not yet declared. |
