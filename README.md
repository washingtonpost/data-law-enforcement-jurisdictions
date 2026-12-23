# U.S. police jurisdiction boundaries by FBI agency code

To connect Flock Safety camera locations to crime statistics for our story [We mapped all the Flock cameras across America. See the ones near you
](https://wapo.st/4B6RPY4), we needed to know which police department patrols each location. We found no national map of police jurisdictions, so we built one. This will have many applications beyond what we used for our initial analysis, so we wanted to share this data with others.

Using FBI records, supplemented with crime-reporting data, we matched every police agency to the city, county or reservation it is named for. Then we assigned every census block in the country to the most local department that polices it. County sheriffs were assigned to the land outside city or town limits. We researched hundreds of special cases manually, such as towns that pay the sheriff to patrol them, regional departments and tribal land. When they existed, we compared official jurisdiction maps with our versions in dozens of the largest cities and in places with the most Flock cameras. We also compared the FBI-reported populations of law enforcement jurisdictions with our reassembled census block populations to check accuracy. These boundaries are our best estimates based on available records, not official or legal boundaries, and they may change as cities annex land, departments open or close, and policing contracts begin or end. They reflect the data available as of December 2026.


## What this is

This repository maps the primary local police agency for every part of the 50 states and D.C. It covers 14,749 jurisdictions, one for each FBI agency code, or ORI (Originating Agency Identifier), so that FBI crime data can be mapped. The boundaries are estimates built from Census and FBI data. We found no federal agency that publishes a national map like it.

Think of it as a relationship file that connects places to the ORIs used in FBI crime statistics. We built it for the Washington Post story "[We mapped all the Flock cameras across America. See the ones near you.](https://wapo.st/4B6RPY4)" The camera data is in a separate repository, [data-flock-cameras](https://github.com/washingtonpost/data-flock-cameras).

**READ MORE ABOUT OUR METHODOLOGY [HERE](https://wapo.st/4ABQd7L)**


## Explore the map

![washington post jurisdictional map explorer app](explorer.png)


`explorer/` is a small R Shiny app for browsing the boundaries. From the repository's top folder,
run `install.packages(c("shiny", "leaflet", "sf", "DT"))` once, then `shiny::runApp("explorer")`.
Pick a state or county, search for an agency, click a shape for its details and download the table.
It uses only the files in this repository.


## What's here

```
README.md
LICENSE                      CC BY 4.0
data/
  jurisdictions_lookup.csv          one row per jurisdiction: ORI, name, type, operator, main Census GEOID, how it was built 
  ori_geoid_crosswalk.csv           ORI to Census places, county subdivisions and counties, with population shares 
  jurisdictions_simplified.gpkg     all jurisdictions, simplified to about 300 m, for national maps 
  jurisdictions_simplified.geojson   the simplified national file as GeoJSON

  by_state/gpkg/jurisdictions_XX.gpkg    full-resolution boundaries, one GeoPackage per state
  by_state/geojson/jurisdictions_XX.geojson  the state files as GeoJSON (WGS84, 6 decimals)

explorer/                                    interactive map: shiny::runApp("explorer")
```

## How the boundaries were built

1. **Agencies:** The list of agencies and their codes comes from the FBI's Law Enforcement Employees file, joined to the NIBRS batch header (which agency reports for which) and summary crime files.
2. **Matching agencies to places:** Each city or town police department is matched by name to the Census incorporated place, or, in states where towns and townships are governments, the county subdivision it is named for. The match is checked against the county and the population. Sheriffs and county police are matched to their county, and state police to their state. Hand-researched fixes, each with a source, override the automatic match.
3. **One agency per block:** Every 2020 Census block is placed in a piece of January 2026 Census geography (county × county subdivision × place, split by reservation and trust land). We assigned each piece of land to the most local police agency that covers it: a city, town or tribal department if there was one, then the county police or sheriff, and finally the state police. We corrected some assignments by hand where records showed a different agency was responsible.
4. **Reporting units:** When the FBI says another agency reports a department's crime (for example an inactive town department now covered by the sheriff), its land goes to that agency, so each shape matches the FBI's crime numbers. Cities that contract with a sheriff keep their own shape, with the sheriff recorded in `operated_by_ori`.
5. **Shapes:** Blocks are dissolved into one shape per agency. Shapes are trimmed only at the coast: ocean, bays, sounds and the Great Lakes are removed (Census TIGER water that lies outside the Census 1:500,000 state land outline). Rivers and inland lakes stay inside the shapes. Uninhabited water-separated slivers are dropped.

The shapes cover all 331,449,281 people counted in the 2020 Census in the 50 states and D.C.
We compared 101 of the boundaries, including the 50 jurisdictions with the most Flock cameras, with official city, county or state maps where they existed.


## Data dictionary

`by_state/jurisdictions_XX.gpkg` and `jurisdictions_simplified.gpkg` (layer `jurisdictions`,
NAD83 / EPSG:4269 for the state files, WGS84 / EPSG:4326 for the simplified file) and
`jurisdictions_lookup.csv` share these columns:

| column | meaning |
|---|---|
| `ori` | FBI agency code (9 characters). |
| `agency_name` | agency name. |
| `state` | two-letter state. |
| `role` | `municipal` (11,572), `sheriff` (2,879), `tribal` (142), `state_police` (112), `county_police` (43), `county_other` (1). |
| `covered_by_ori` | if another agency reports this agency's crime to the FBI, that agency's ORI. |
| `operated_by_ori`, `operated_by_name` | the agency that actually patrols (differs from `ori` for the 207 contract jurisdictions). |
| `is_contract` | TRUE when the area is policed under contract by another agency. |
| `build_rule` | why this land belongs to this agency: the rule or rules that assigned it. See the table below. |
| `pop_2020` | 2020 Census population inside the shape. |
| `land_area_sq_mi` | land area. |

### `build_rule` values

Each piece of land goes to the first rule that fits, in the order shown. A shape made of pieces assigned by different rules lists them all, separated by semicolons in alphabetical order (3,940 of the 14,749 shapes), so the counts below add up to more than the total.

| step | value | shapes | meaning |
|---|---|---|---|
| 1 | `override_place` | 51 | city or town assigned by hand after research |
| 2 | `place_pd` | 10,114 | the city, town or village has its own police department |
| 2 | `place_covered_by` | 1,023 | its department is inactive, and the FBI lists another agency as covering it |
| 3 | `tribal` | 143 | reservation or trust land policed by a tribal department |
| 4 | `override_cousub` | 55 | township or New England-style town assigned by hand after research |
| 5 | `cousub_pd` | 1,624 | the township or town has its own police department |
| 5 | `cousub_covered_by` | 196 | its department is inactive, and the FBI lists another agency as covering it |
| 6 | `override_county` | 8 | rest of the county assigned by hand after research |
| 7 | `county_police` | 42 | rest of the county, where there is an active county police department |
| 7 | `sheriff_residual` | 2,877 | rest of the county, assigned to the sheriff |
| 8 | `state_police_residual` | 84 | no local agency covers it, so it goes to the state police |
| after | `sliver_merged` | 2,945 | includes a fragment under 1 hectare that was handed to the neighbor sharing its longest border |

`jurisdictions_lookup.csv` adds `main_geo_level` and `main_geoid`: the Census place, county subdivision or county that best matches the agency.

The simplified file is for national maps only. Each shape was simplified on its own, so neighbors can show gaps or overlaps of up to a few hundred meters along shared borders, and parts under 0.25 sq km (other than an agency's largest part) were dropped. Use the state files for any point-in-polygon work.

`ori_geoid_crosswalk.csv` lists, for each ORI, the Census places, county subdivisions and counties it covers (`geo_level`, `geoid`, `coverage` = full, partial or zero_pop, `pop`), with `share_of_ori` (the share of the agency's population in that geography) and `share_of_geo` (the share of the geography's population the agency covers). Use it with [tigris](https://github.com/walkerke/tigris) or Census TIGER/Line files to rebuild approximate shapes, or to attach Census data:

```r
library(tigris); library(dplyr)
xw <- readr::read_csv("data/ori_geoid_crosswalk.csv", col_types = readr::cols(.default = "c"))
full_places <- filter(xw, geo_level == "place", coverage == "full")
ga <- places(state = "GA", year = 2020) |> inner_join(full_places, by = c("GEOID" = "geoid"))
```

## Sources

- **FBI:** Law Enforcement Employees file, NIBRS batch header, summary (Return A) agency list.
- **Jacob Kaplan**, Uniform Crime Reporting Program Data (openICPSR), for part of the agency list and the 9-character ORIs.
- **U.S. Census Bureau:** 2026 and 2020 TIGER/Line, 2020 P.L. 94-171 block counts and geography, 2020 cartographic boundary file (1:500,000).

## License

CC BY 4.0.

## Caveats

- Boundaries show the agency responsible for each block, not every agency with authority there. State police, university, transit and federal agencies, and tribal police in Public Law 280 states all can overlap these areas.
- Annexations after January 2026 are not reflected. Population is the 2020 count.
- County police versus sheriff: where a county has an active county police department, it takes the unincorporated land, and the sheriff gets none.
- These boundaries are our best estimates based on available records, not official or legal boundaries, and they may change as cities annex land, departments open or close, and policing contracts begin or end. 

## Contact 

Please reach out to [Andrew Ba Tran](mailto:andrew.tran@washpost.com) with any questions about the data, feedback, updated information or corrections. Before you do, take a moment to review the [Code of Conduct](CODE_OF_CONDUCT.MD)
