# FGV IBRE Construction, Rent, and Consumer Indicators

Monthly indicators from Fundação Getulio Vargas IBRE: construction
confidence and capacity utilization, INCC construction costs, IVAR
residential rents, and consumer confidence.

Retrieve this dataset with
[`get_dataset()`](https://viniciusoike.github.io/realestatebr/reference/get_dataset.md)
using the name `"fgv_ibre"`.

    fgv_ibre <- get_dataset("fgv_ibre")

## Source

FGV IBRE

## Details

- **Source**: FGV IBRE

- **URL**: <https://portalibre.fgv.br>

- **Geography**: Brazil

- **Frequency**: monthly

- **Coverage**: 1996-present

- **Access mode**: `materialized`

Technical economic terms; standard translations applied.

## Columns

- date:

  Reference month.

- name_simplified:

  Short series identifier (e.g. incc_brasil_di, ivar_brazil, ic_cst,
  nuci_sa, icc).

- value:

  Series value.

- name_series:

  Full series name in Portuguese.

- code_series:

  FGV series code.

- unit:

  Unit of the series (index, percent, or indicator).

- source:

  FGV survey of origin: FGV-INCC for construction costs, FGV-SONDA for
  the construction and consumer confidence indices, and FGV for IVAR and
  capacity utilization.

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
[`mcmv`](https://viniciusoike.github.io/realestatebr/reference/mcmv.md),
[`paic`](https://viniciusoike.github.io/realestatebr/reference/paic.md),
[`pim_pf_construction`](https://viniciusoike.github.io/realestatebr/reference/pim_pf_construction.md),
[`pnad_housing`](https://viniciusoike.github.io/realestatebr/reference/pnad_housing.md),
[`rppi`](https://viniciusoike.github.io/realestatebr/reference/rppi.md),
[`rppi_bis`](https://viniciusoike.github.io/realestatebr/reference/rppi_bis.md),
[`secovi`](https://viniciusoike.github.io/realestatebr/reference/secovi.md),
[`siconfi_taxes`](https://viniciusoike.github.io/realestatebr/reference/siconfi_taxes.md),
[`sinapi`](https://viniciusoike.github.io/realestatebr/reference/sinapi.md)
