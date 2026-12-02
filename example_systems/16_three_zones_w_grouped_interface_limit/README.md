# Three Zones with a Grouped Interface Limit

This example system shows how to use grouped interface limits in GenX. It is a one-year model with hourly resolution and three zones: Massachusetts (MA), Connecticut (CT) and Maine (ME). Resources are natural gas, solar PV, wind and lithium-ion battery storage. Transmission network expansion is on (`NetworkExpansion: 1`).

## Grouped interface limit

A grouped interface limit caps the **net (signed) sum of flows** on a set of lines in every hour, in addition to each line's own capacity limit:

```math
-\varphi^{group}_{g} \leq \sum_{l \in \mathcal{L}_{g}} \Phi_{l,t} \leq \varphi^{group}_{g}, \quad \forall g, \forall t
```

It is set up with two inputs:

- `system/Network.csv`: one `Group_*` column per group. A line belongs to the group if its entry in that column is non-zero. In this example both lines are in `Group_1`:

  | Line | Path | Line_Max_Flow_MW | Group_1 |
  |---|---|---|---|
  | 1 | MA_to_CT | 2950 | 1 |
  | 2 | MA_to_ME | 2000 | 1 |

- `system/Grouped_interface_limit.csv`: the limit for each group, in MW. Group names must match the `Group_*` column names in `Network.csv`.

  | Group | Limit |
  |---|---|
  | Group_1 | 2000 |

Flows are added with their signs, following each line's `Start_Zone` → `End_Zone` direction. 

## Running the example

To run the model, first navigate to the example directory:

- Using a Julia REPL:

```bash
$ julia
julia> cd("example_systems/16_three_zones_w_grouped_interface_limit/")
```

- Using a terminal or command prompt:
```bash
$ cd example_systems/16_three_zones_w_grouped_interface_limit/
```

Next, check the settings in `settings/genx_settings.yml`. Once the settings are confirmed, run the model with the `Run.jl` script in the example directory:

- Using a Julia REPL (recommended)
```julia
julia> include("Run.jl")
```
- Using a terminal or command prompt:
```bash
$ julia Run.jl
```

Once the model has completed, results will write to the `results` directory.
