# Three Zones with co-located VRE+Storage and Planning Reserve Margin

This example system shows the annual ELCC-based planning reserve margin (`PlanningReserveMargin: 1`) together with the co-located VRE+storage module of GenX. It runs a three-zone model (Massachusetts, Connecticut, Maine) with standalone gas, solar, wind and 4-hour batteries, plus co-located solar+storage and wind+storage resources.

Each zone's accredited capacity must meet the requirement in `policies/Planning_reserve_margin.csv` (1.15 x zonal peak demand of the time-domain-reduced data). ELCC values are given per MW in `resources/policy_assignments/Resource_elcc.csv`: `ELCC_1` for standalone resources and for the solar/wind part of co-located resources, `ELCC_2` for the storage discharge capacity of co-located resources (`Power_to_Energy x` energy capacity). Co-located accreditation is capped at the resource's grid connection capacity. Standalone batteries have `Min_Duration = Max_Duration = 4` so that their ELCC matches a 4-hour battery. Unmet requirement in zones listed in `policies/Planning_reserve_margin_slack.csv` is penalized at `PriceCap` ($/MW-yr).

Results are written to `PRM_constraint.csv` (constraint components, surplus, `Tight`/`Binding` flags and shadow price per zone) and `PRM_resource_capacity.csv` (accredited capacity contribution per resource).

To run the model, first navigate to the example directory:

- Using a Julia REPL:

```bash
$ julia
julia> cd("example_systems/15_three_zones_w_colocated_VRE_storage_prm/")
```

- Using a terminal or command prompt:
```bash
$ cd example_systems/15_three_zones_w_colocated_VRE_storage_prm/
``` 
   
Next, ensure that your settings in `settings/genx_settings.yml` are correct. The linear clustering unit commitment method (settings["UCommit"] = 2) is used. The default settings use the solver `HiGHS`, time domain reduced input data (`TimeDomainReduction: 1`) minimum and maximum capacity requirement policies (`MinCapReq: 1`, `MaxCapReq: 1`), a capacity reserve margin, an energy share requirement (such as renewable portfolio standard (RPS) or clean electricity standard (CES) policies), and a CO2 emissions cap (see the documentation for more details). Each policy is specified in the corresponding file inside the `policies` folder. A mass-based carbon cap of 50 gCO<sub>2</sub> per kWh is specified in the `policies/CO2_cap.csv` input file.

Once the settings are confirmed, run the model with the `Run.jl` script in the example directory:

- Using a Julia REPL (recommended)
```julia
julia> include("Run.jl")
```
- Using a terminal or command prompt:
```bash
$ julia Run.jl
```

Once the model has completed, results will write to the `results` directory.
