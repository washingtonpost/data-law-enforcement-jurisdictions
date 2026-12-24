library(arrow)
library(geoarrow)

all_gpkgs <- list.files("data/by_state/gpkg/", full.names = TRUE)

all_files <- lapply(all_gpkgs, \(fp) {
  dat <- sf::read_sf(fp) |>
    as_arrow_table()
})


tbl <- arrow::concat_tables(!!!all_files)

arrow::write_parquet(
  tbl,
  "data/jurisdictions.parquet",
  compression = "zstd",
  compression_level = 19
)

generalized <- lapply(all_gpkgs, \(fp) {
  state_name <- strsplit(tools::file_path_sans_ext(basename(fp)), "_")[[1]][2]
  crs_m <- switch(state_name, AK = 3338, HI = 6633, 5070)

  dat <- sf::read_sf(fp) |>
    sf::st_transform(crs_m) |>
    sf::st_simplify(preserveTopology = TRUE, dTolerance = 20)

  dat[!sf::st_is_empty(dat), ] |>
    sf::st_cast("MULTIPOLYGON") |>
    sf::st_transform(4326) |>
    as_arrow_table()
})

arrow::write_parquet(
  arrow::concat_tables(!!!generalized),
  "data/jurisdictions_generalized.parquet",
  chunk_size = 250,
  compression = "zstd",
  compression_level = 19
)
