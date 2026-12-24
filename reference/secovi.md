# SECOVI-SP Real Estate Market Data

São Paulo real estate market indicators including condominium fees,
rentals, launches, and sales.

Retrieve this dataset with
[`get_dataset()`](https://viniciusoike.github.io/realestatebr/reference/get_dataset.md)
using the name `"secovi"`.

    secovi <- get_dataset("secovi")
    secovi_condo <- get_dataset("secovi", table = "condo")

## Source

SECOVI-SP - Sindicato da Habitação

## Details

- **Source**: SECOVI-SP - Sindicato da Habitação

- **URL**: <https://datasecovisp.com.br/pesquisas>

- **Geography**: São Paulo

- **Frequency**: monthly (no longer updated)

- **Coverage**: 1993 to September 2026 (varies by variable)

- **Access mode**: `materialized`

- **Tables**: `"condo"`, `"rent"`, `"launch"`, `"sale"` (default:
  `"all"`)

Regional classifications are specific to the São Paulo metropolitan
area. SECOVI-SP retired the pages behind this dataset, so the data is
frozen at its last snapshot and `source = "fresh"` is not available. The
series end in September 2026 (`supply`, `launches`, `sales`, and
`sales_1rooms` to `sales_4rooms`), August 2026 (`icon`), December 2025
(`default_condominio` and `acao_locaticia`), and July 2024 (`rent_price`
and `tipos_de_garantia`). For the launch and sale series, August and
September 2026 come from the monthly market reports that SECOVI-SP
published, whose figures for January to July 2026 match the retired
pages. The URL above is the SECOVI-SP site that replaced those pages.

## Columns

All tables share the structure below; the `table` argument filters which
series are returned.

- date:

  Reference month.

- category:

  Market segment: condo, rent, launch, or sale.

- variable:

  Indicator within the category (e.g. icon, default_condominio,
  acao_locaticia).

- name:

  Breakdown dimension of the indicator (region, property type, or
  total).

- value:

  Indicator value; unit varies by variable.

## See also

[`get_dataset()`](https://viniciusoike.github.io/realestatebr/reference/get_dataset.md),
[`query_dataset()`](https://viniciusoike.github.io/realestatebr/reference/query_dataset.md),
[`list_datasets()`](https://viniciusoike.github.io/realestatebr/reference/list_datasets.md),
[`get_dataset_info()`](https://viniciusoike.github.io/realestatebr/reference/get_dataset_info.md)

Other datasets:
[`abecip`](https://viniciusoike.github.io/realestatebr/reference/abecip.md),
[`abrainc`](https://viniciusoike.github.io/realestatebr/reference/abrainc.md),
[`bcb_realestate`](https://viniciusoike.github.io/realestatebr/reference/bcb_realestate.md),
[`bcb_series`](https://viniciusoike.github.io/realestatebr/reference/bcb_series.md),
[`cement`](https://viniciusoike.github.io/realestatebr/reference/cement.md),
[`cno`](https://viniciusoike.github.io/realestatebr/reference/cno.md),
[`fgv_ibre`](https://viniciusoike.github.io/realestatebr/reference/fgv_ibre.md),
[`mcmv`](https://viniciusoike.github.io/realestatebr/reference/mcmv.md),
[`paic`](https://viniciusoike.github.io/realestatebr/reference/paic.md),
[`pim_pf_construction`](https://viniciusoike.github.io/realestatebr/reference/pim_pf_construction.md),
[`pnad_housing`](https://viniciusoike.github.io/realestatebr/reference/pnad_housing.md),
[`rppi`](https://viniciusoike.github.io/realestatebr/reference/rppi.md),
[`rppi_bis`](https://viniciusoike.github.io/realestatebr/reference/rppi_bis.md),
[`siconfi_taxes`](https://viniciusoike.github.io/realestatebr/reference/siconfi_taxes.md),
[`sinapi`](https://viniciusoike.github.io/realestatebr/reference/sinapi.md)
