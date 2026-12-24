# SECOVI-SP launch and sale series

`get_dataset("secovi")` is frozen because SECOVI-SP retired the pages it was scraped from. Its monthly market report (Pesquisa do Mercado Imobiliário, PMI) prints the same launch, stock, and sale figures, and `build_snapshot.R` uses the reports to extend those series to September 2026.

The builder reads the January to September 2026 reports. The figures for January to July must match the published data, and only August and September are added. The `condo` and `rent` tables are not in the reports.

The post for October 2026 links to a members-only edition, so the series stop there. Extending them needs access to the reports and permission from SECOVI-SP to publish the figures.

## Build

Run from the package root. The PDFs are downloaded to `report_dir` when missing and stay outside the repository.

```r
source("data-raw/secovi/build_snapshot.R")
build_secovi_snapshot(
  published_file = "<dir>/secovi_sp.rds", # from release secovi-2026-11-29
  report_dir = "<dir>/reports",
  output_file = "<dir>/new/secovi_sp.rds"
)
```

The script needs `pdftools` and R 4.5 or later.

## Publish

Every installed version from 1.3.0 reads `secovi_sp.rds` from the `cache-latest` release, so the upload reaches users at once. Keep a dated copy first.

```sh
gh release create secovi-2026-09 <dir>/new/secovi_sp.rds --latest=false --title "SECOVI-SP data to September 2026"
gh release upload cache-latest <dir>/new/secovi_sp.rds --clobber
```

To roll back, upload `secovi_sp.rds` from release `secovi-2026-11-29` to `cache-latest`.

## Notes on the reports

- The May 2026 report prints April's dates in the stock rows, so the month is read from the summary page.
- Opening stock can differ from the closing stock of the previous month because SECOVI-SP revises it. The series keeps the closing stock of each report.
- VGV is nominal. The charts of past months in each report are restated by INCC-DI, so only the figures of the report's own month are used.
