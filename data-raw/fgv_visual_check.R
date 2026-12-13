# Visual check of the FGV IBRE export -----------------------------------------

devtools::load_all()
library(ggplot2)

# Data ------------------------------------------------------------------------

new_series <- c("nuci_sa", "icc", "isa_icc", "ie_icc")

fgv <- fetch_fgv_local(here::here("data-raw/xgdvConsulta.csv")) |>
  dplyr::mutate(
    group = dplyr::if_else(name_simplified %in% new_series, "New", "Existing")
  )

# Plot ------------------------------------------------------------------------

has_ekio <- requireNamespace("ekioplot", quietly = TRUE)

group_colors <- if (has_ekio) {
  setNames(ekioplot::ekio_pal("full", n = 2), c("Existing", "New"))
} else {
  c(Existing = "gray40", New = "#D55E00")
}

p <- ggplot(fgv, aes(date, value, color = group)) +
  geom_line(linewidth = 0.4) +
  facet_wrap(~name_simplified, scales = "free_y", ncol = 4) +
  scale_color_manual(values = group_colors) +
  labs(x = NULL, y = NULL, color = NULL, title = "FGV IBRE series") +
  (if (has_ekio) ekioplot::theme_ekio() else theme_minimal()) +
  theme(legend.position = "top")

ggsave(
  here::here("data-raw/fgv_visual_check.png"),
  p,
  width = 16,
  height = 12,
  dpi = 120,
  bg = "white"
)
