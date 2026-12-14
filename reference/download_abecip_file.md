# Download Abecip Excel File

Finds the spreadsheet linked on the given page by its file name, then
downloads it using the shared
[`download_excel()`](https://viniciusoike.github.io/realestatebr/reference/download_excel.md)
helper. Aborts unless exactly one file matches, so a page change cannot
select the wrong file.

## Usage

``` r
download_abecip_file(
  url_page,
  file_pattern,
  expected_sheets,
  file_prefix,
  quiet = FALSE,
  max_retries = 3L
)
```

## Arguments

- url_page:

  URL of the Abecip page containing the download link

- file_pattern:

  Regular expression matching part of the Excel file name

- expected_sheets:

  Sheets that the downloaded file must contain

- file_prefix:

  Prefix used in retry-attempt messages

- quiet:

  Logical controlling messages

- max_retries:

  Maximum number of retry attempts

## Value

Path to the downloaded temporary file
