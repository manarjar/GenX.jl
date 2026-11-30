@doc raw"""
    load_planning_reserve_margin!(setup::Dict, path::AbstractString, inputs::Dict)

Read input parameters related to the planning reserve margin (PRM) constraint:

- `Planning_reserve_margin.csv` (required): `Network_zones`, `PRM_Requirement_MW` (annual accredited capacity requirement, MW).
- `Planning_reserve_margin_slack.csv` (optional): `Network_zones`, `PriceCap` (penalty for unmet requirement, \$/MW-yr).
"""
function load_planning_reserve_margin!(setup::Dict, path::AbstractString, inputs::Dict)
    scale_factor = setup["ParameterScale"] == 1 ? ModelScalingFactor : 1

    filename = "Planning_reserve_margin.csv"
    df = load_dataframe(joinpath(path, filename))
    req = df[!, :PRM_Requirement_MW] ./ scale_factor  # MW -> GW if scaled
    inputs["PRM"] = Dict(Int.(df[!, :Network_zones]) .=> req)
    println(filename * " Successfully Read!")

    filename = "Planning_reserve_margin_slack.csv"
    if isfile(joinpath(path, filename))
        df = load_dataframe(joinpath(path, filename))
        price = df[!, :PriceCap] ./ scale_factor # $/MW-yr -> M$/GW-yr if scaled
        inputs["PRM_slack"] = Dict(Int.(df[!, :Network_zones]) .=> price)
        missing_zones = setdiff(keys(inputs["PRM_slack"]), keys(inputs["PRM"]))
        if !isempty(missing_zones)
            error("$filename lists zone(s) $(collect(missing_zones)) that have no requirement in Planning_reserve_margin.csv")
        end
        println(filename * " Successfully Read!")
    end
end
