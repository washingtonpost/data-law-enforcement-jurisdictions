# Jurisdiction explorer

An interactive map of the boundaries in this repository. Pick a state and, if you like, a county;
filter by agency type or search by name or ORI; click a shape or a table row for details; and
download the table you are looking at.

It reads only this repository's files and needs no API keys. From the repository's top folder:

```r
install.packages(c("shiny", "leaflet", "sf", "DT"))   # once
shiny::runApp("explorer")
```

Shapes are simplified to about 20 m for drawing. Large states (Texas, North Carolina) take a few
seconds to load the first time. Use the files in `data/` for analysis.

`county_names.csv` holds Census county names for the county menu (Connecticut uses its eight
historical counties, as the crosswalk does).
