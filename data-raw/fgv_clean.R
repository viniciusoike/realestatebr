# FGV Data is currently not acessible via API
# The temporary solution is to download the data from
# https://extra-ibre.fgv.br/IBRE/sitefgvdados/consulta.aspx
#
# FGV IBRE index methodology reference (indiceie-novametodologia6.pdf):
# https://extra-ibre.fgv.br/IBRE/sitefgvdados/

# Roteiro para update manual:

# 1. Ir para https://autenticacao-ibre.fgv.br/ProdutosDigitais/
# 2. Fazer login
# 3. Inserir as séries: IVAR, Sondagem da Construção, INCC, Sondagem do
#    Consumidor, nesta ordem. Os códigos estão em `fgv_dict`
#    (R/get_fgv_ibre.R); uma série nova precisa entrar lá antes de rodar este
#    script.
# 4. Salvar a exportação em data-raw/xgdvConsulta.csv e rodar este script.

devtools::load_all()

fgv_data <- fetch_fgv_local("data-raw/xgdvConsulta.csv")

missing_series <- setdiff(fgv_key$name_simplified, fgv_data$name_simplified)
if (length(missing_series) > 0) {
  cli::cli_abort("The FGV export lacks {.val {missing_series}}.")
}

# sysdata stores the plain tibble; get_fgv_ibre() tags it on load
attr(fgv_data, "source") <- NULL
attr(fgv_data, "download_time") <- NULL
attr(fgv_data, "download_info") <- NULL

usethis::use_data(fgv_data, internal = TRUE, overwrite = TRUE)
