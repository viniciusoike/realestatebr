# MCMV snapshot builder

`build_snapshot.R` converts one release of the Ministério das Cidades MCMV
open data into three Parquet tables and an immutable manifest. It normalizes
headers and types but keeps source rows, labels, duplicates, and missing
values.

## Validate locally

Download all three files linked in the source-update issue from a machine with
access to the Ministry's server. Run the builder from the package root with the
local CSV, ZIP, or RAR paths. Pass the issue's URLs as `source_urls` using the
same table names as `sources`. Use the financing file's `data_referencia` as
`version`. The `layouts` argument defaults to the November 2026 formats, so pass
it explicitly when the formats differ. Validation writes to its own
`output_dir`, which leaves the default directory free for the build that gets
published.

```r
source("data-raw/mcmv/build_snapshot.R")

sources <- c(
  financing = "data-raw/backlog/fgts/view_dados_abertos_fgts_analitico_20261127.zip",
  financing_summary = "data-raw/backlog/fgts/view_dados_abertos_fgts_sintetico_20261130.zip",
  subsidized_projects = "data-raw/backlog/fgts/view_dados_abertos_ogu_20261127.zip"
)
source_urls <- c(
  financing = "https://www.cidades.gov.br/images/stories/ArquivosSNH/ArquivosZIP/view_dados_abertos_fgts_analitico_20261127.zip",
  financing_summary = "https://www.gov.br/cidades/pt-br/acesso-a-informacao/acoes-e-programas/habitacao/programa-minha-casa-minha-vida/arquivos/view_dados_abertos_fgts_sintetico_20261130.zip",
  subsidized_projects = "https://www.gov.br/cidades/pt-br/acesso-a-informacao/acoes-e-programas/habitacao/programa-minha-casa-minha-vida/arquivos/view_dados_abertos_ogu_20261127.zip"
)

build_mcmv_snapshot(
  sources = sources,
  source_urls = source_urls,
  version = "2026-11-19",
  output_dir = "data-raw/mcmv_output/validation"
)
```

Review the generated manifest, including the checks described under
[Validation and output](#validation-and-output). Local validation ends with
this review. Its manifest records the license as unconfirmed, so do not publish
this build; [Publishing](#publishing) starts from a second, licensed build.

`build_initial_snapshot.R` runs this build and checks the row counts,
reconciliation, and project accounting observed for the July 2026 inputs.

## Layouts

The Ministry changes column sets, number and date formats, and text encoding
between releases, and headers alone do not reveal them. Each layout in
`mcmv_layouts()` therefore declares its headers and its formats.

| Table | Layouts |
|---|---|
| `financing` | `financing_legacy`, `financing_march`, `financing_july`, `financing_november` |
| `financing_summary` | `summary_annual`, `summary_monthly`, `summary_november` |
| `subsidized_projects` | `projects_march`, `projects_june`, `projects_november` |

The November files are ISO-8859-1 and the earlier ones are UTF-8. The Parquet
files are always UTF-8.

A layout also lists its `unpublished` headers, which the builder expects but
never writes. These are `hash_contrato`, `dt_termino_obra`, and
`dte_nascimento`. Borrower birth dates are withheld for privacy under every
layout, so `birth_date` is always `NULL`. The column itself must stay, because
released package versions reject any change to the Parquet schema.

The builder reads every column as text, then converts it according to the
layout. It aborts on unexpected headers, on values that fail to parse, on
timestamps that are not at midnight, and on text in another encoding. A new
source release that changes its format fails loudly; add a layout for it rather
than loosening the checks.

When DuckDB cannot read a row, its error quotes that row. The builder hides the
quote, because the row can hold borrower data and the workflow logs are public.
It reports only the line number.

## Validation and output

The output goes to `<output_dir>/<version>/`, and `output_dir` defaults to
`data-raw/mcmv_output`. The builder aborts rather than overwrite an existing
snapshot. Before publishing the staged directory, it checks that row counts and
record fingerprints match between the source and the Parquet files, and that the
Parquet schema matches the registry.

The manifest records the following for each table.

- Source URL, file hashes, layout, and number format.
- Columns absent from the release, and source columns left unpublished.
- Row counts, reference dates, and file checksums.
- A profile of missing values, duplicates, and value ranges.

It also records the unit accounting of `subsidized_projects`.
`units_outstanding` may be negative, because some projects deliver more units
than they contracted.

Finally, it records the reconciliation between `financing` and
`financing_summary`. A monthly summary must match exactly or the build aborts.
A November 2026 summary is annual and has its own reference date, so the
builder compares it by municipality and year and only records the differences.

`financing` is sorted by state, municipality, and contract date, so DuckDB can
skip row groups when users filter by region.

The builder needs `cli`, `DBI`, `digest`, DuckDB 1.5.5 or later, `jsonlite`,
and `yaml`, plus `bsdtar` for archives.

## Publishing

The manual `Build MCMV Snapshot` GitHub Actions workflow takes one URL and
layout per table, a version, and the dataset license. Every successful build
uploads a short-lived validation artifact. With `publish = true`, it also:

1. creates an immutable `mcmv-<version>` release with the manifest and
   Parquet files;
2. queries the published files remotely;
3. updates `latest.json` in the `mcmv-v1-latest` release.

If remote verification fails after the immutable release is created, rerun the
workflow with the same version and source inputs. It checks the existing
manifest and asset inventory before retrying verification and updating the
pointer; conflicting inputs cannot replace the release.

The Ministry's server has refused downloads from GitHub runners with HTTP 403.
The run summary names the blocked file. If you need to publish after validating
locally, follow the same publication order.

1. Confirm that the dataset license permits redistribution. Then build again
   with the `sources` and `source_urls` from the validation, the same version,
   and any `layouts` you passed. Omit `output_dir`, and record the reviewed
   license and its evidence URL in `source_license`. Review the new manifest
   before creating the release.

   ```r
   build_mcmv_snapshot(
     sources = sources,
     source_urls = source_urls,
     source_license = "<reviewed license>. Evidence: <https URL>",
     version = "2026-11-19"
   )
   ```

2. Create the immutable release, targeting the commit that built it.

   ```sh
   VERSION=2026-11-19
   DIR=data-raw/mcmv_output/$VERSION
   gh release create "mcmv-$VERSION" "$DIR"/*.parquet "$DIR/manifest.json" \
     --target "$(git rev-parse HEAD)" --title "MCMV snapshot $VERSION" \
     --notes "Validated full MCMV snapshot. Source attribution, license, dates, and anomalies are in manifest.json." \
     --latest=false
   ```

3. Query the release with the CRAN version of the package and compare the row
   counts with the manifest. Point the option
   `realestatebr.query_manifest_urls = c(mcmv = "<manifest URL>")` at the new
   release. If this check fails, do not create the release again. Compare the
   published manifest and assets with the local build, then repeat the check.

   ```sh
   gh release download "mcmv-$VERSION" -p manifest.json -O published.json
   gh release view "mcmv-$VERSION" --json assets > release.json
   ```

   ```r
   source("data-raw/mcmv/build_snapshot.R")
   validate_mcmv_existing_release(
     jsonlite::read_json("data-raw/mcmv_output/2026-11-19/manifest.json"),
     jsonlite::read_json("published.json"),
     jsonlite::read_json("release.json")$assets
   )
   ```

4. Only then update the pointer. Save the current one, write `latest.json` with
   `dataset`, `version`, and `manifest_url`, and upload it.

   ```sh
   gh release download mcmv-v1-latest -p latest.json -O latest.previous.json
   gh release upload mcmv-v1-latest latest.json --clobber
   ```

`--clobber` deletes the old pointer before uploading the new one. If the
upload fails, `query_dataset("mcmv")` stops working, so repeat it at once.

To undo a bad publication, rename `latest.previous.json` to `latest.json` and
upload it the same way. The package follows `manifest_url` and ignores
`version`, so changing only the version does not roll back.

Publishing requires a license with an evidence URL. When the version is left
empty, the workflow uses the `data_referencia` date inside the financing file.

## Discovering new releases

The dates in file names differ from the reference dates inside the files.
`discover_sources.R` matches one name prefix per table among the landing page's
links. When a prefix matches several files, it takes the newest and warns. The
prefixes last changed in November 2026, to `view_dados_abertos_`. Discovery
fails when a prefix matches nothing.

The weekly `Discover MCMV Sources` workflow compares the discovered URLs with
those in the latest published manifest. When they differ, it starts an
unpublished run of `Build MCMV Snapshot` and opens an issue named after the
three files. An existing issue with the same name stops the workflow from
repeating the build. Publishing stays manual.

Detection compares URLs only. If the Ministry replaces a file's content under
the same name, the workflow does not notice; run `Build MCMV Snapshot` by hand.
