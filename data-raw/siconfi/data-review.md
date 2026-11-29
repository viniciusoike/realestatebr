# SICONFI data review

Internal note on implausible values in `siconfi_taxes`. Not shipped with the package.

## Verdict (2026-11-28)

The build reads and transforms the source correctly. Every flagged value equals the raw FINBRA record or the parsed DCA API checkpoint, so the outliers below are source values. We keep them as published.

## What we checked

- An independent scan of all 13 FINBRA ZIPs in `finbra/` matched `gross_revenue`, `other_deductions`, `tax_revenue`, and `current_revenue` for all 120,868 FINBRA rows in the snapshot.
- The same four fields matched all 22,096 API rows (2024 and 2025) against `checkpoints/dca_<code>_<year>.rds`.
- Each ZIP header holds one distinct exercise, covering 2013 through 2025, so no year is read twice.
- The selected FINBRA records have no duplicated account and value-kind keys, and all come from municipal prefeituras.
- Every published `net_revenue` equals gross minus deductions to the cent. The 247 negative deductions follow the documented formula and raise net revenue, as in Camaçari's 2013 IPTU.

## Outliers left for review

ZIP references give the file name suffix and the line within its CSV.

| Municipality | `code_muni` | Case | Raw evidence |
|---|---|---|---|
| Varginha (MG) | 3170701 | IPTU of R$944,681,002.72 and total tax revenue of R$2,654,395,791.86 in both 2022 and 2023; 2021 was R$54.2M and 2024 R$74.0M | ZIP `(9)` lines 249918 and 249921; ZIP `(10)` lines 692106 and 692109 |
| Plácido de Castro (AC) | 1200385 | IPTU rises from R$222,237.90 (2024) to R$193,899,369.85 (2025) | `dca_1200385_2024.rds`, `dca_1200385_2025.rds`; ZIP `(11)` line 622299, ZIP `(12)` line 616861 |
| Marechal Thaumaturgo (AC) | 1200351 | IPTU of R$140.56 (2019), R$12,789,229.42 (2020), R$5,741.56 (2021) | ZIP `(6)` line 368721, `(7)` line 384823, `(8)` line 386359 |
| Arraias (TO) | 1702406 | 2024 ITBI of R$2,876,982.23 against total tax revenue of −R$39,915,665.62 | `dca_1702406_2024.rds`; ZIP `(11)` lines 326800 and 326804 |
| Cariri do Tocantins (TO) | 1703867 | Negative gross IPTU of −R$131,415.61 in 2022 | ZIP `(9)` line 493998 |
| Centenário (TO) | 1704105 | 2021 IPTU of R$64,887.46 against total tax revenue of −R$746,884.86 | ZIP `(8)` lines 644908 and 644917 |

Exact repeats between 2022 and 2023 are rare, so Varginha is an isolated case: 6 of 5,251 municipalities repeat IPTU, 3 of 5,156 repeat ITBI, and 2 of 5,543 repeat total tax revenue.

Counts of sign problems, by published tax row:

| Problem | FINBRA | API |
|---|---|---|
| Negative `gross_revenue` (38) | 2022: 3 | 2024: 34, 2025: 1 |
| `gross_revenue` above `tax_revenue` (33) | 2016: 1, 2021: 2 | 2024: 30 |
| Negative `tax_revenue` (70) | 2021: 2 | 2024: 68 (34 municipality-years, repeated on both tax rows) |

Most 2024 negative tax totals are in Tocantins and Goiás.

## Open questions

- The checkpoints keep parsed values and item counts but not the original DCA response bodies. API rows without a FINBRA match therefore cannot be traced to the raw response. Saving response bodies in a future build would settle this.
- Whether to flag outliers for users, for example with a `value_status` code, is a data decision we have not taken.
