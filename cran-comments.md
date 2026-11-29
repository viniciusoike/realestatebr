## Submission

This minor release adds SNIC cement production and consumption, municipal
IPTU and ITBI revenue from SICONFI, and PNAD Contínua housing data. It also
fixes compatibility with GetBCBData 0.9.5 and moves the IBGE downloads to the
SIDRA API.

## R CMD check results

0 errors | 0 warnings | 1 note

* Several URLs return 403 Forbidden to automated requests but open normally
  in a web browser:
  - `sidra.ibge.gov.br`, `apisidra.ibge.gov.br`, and `www.ibge.gov.br`, which
    IBGE serves behind a Cloudflare browser challenge;
  - `www3.bcb.gov.br/sgspub`, the Central Bank of Brazil time-series portal;
  - `viniciusoike.r-universe.dev/realestatebr`, the package's r-universe page.

* "SNIC", flagged as possibly misspelled in DESCRIPTION, is the acronym of the
  Brazilian National Cement Industry Union (Sindicato Nacional da Indústria do
  Cimento), the source of the new cement data.
