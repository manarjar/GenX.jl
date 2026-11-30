@doc raw"""
    write_planning_reserve_margin(path::AbstractString, inputs::Dict, setup::Dict, EP::AbstractModel)

Write planning reserve margin (PRM) results:

- `PRM_resource_capacity.csv`: per-resource contribution (ELCC x capacity) to its zone's requirement.
  For co-located VRE_STOR resources it shows each component's power capacity (solar DC, wind,
  storage power capacity, DC-coupled converted with `EtaInverter`) and the grid connection (POI) capacity `eTotalCap`.
- `PRM_constraint.csv`: one row per PRM zone with every component of the constraint
  `Accredited_Capacity + Slack >= Requirement`, and the shadow price.

Accredited capacity of VRE_STOR resources is evaluated post-solve as min(blend, POI capacity):
the auxiliary variable `vELCC_VRE_STOR` is only bounded from above, so in a non-binding zone its
solver value can be anywhere below that and is not used for reporting.

All quantities are reported in MW, \$/MW-yr and \$ regardless of `ParameterScale`.
"""
function write_planning_reserve_margin(path::AbstractString, inputs::Dict, setup::Dict,
        EP::AbstractModel)
    df_res = write_prm_resource_capacity(path, inputs, setup, EP)
    write_prm_constraint(path, inputs, setup, EP, df_res)
end

function write_prm_constraint(path::AbstractString, inputs::Dict, setup::Dict,
        EP::AbstractModel, df_res::DataFrame)
    scale_factor = setup["ParameterScale"] == 1 ? ModelScalingFactor : 1
    PRM_Z = sort(collect(keys(inputs["PRM"])))
    has_slack = haskey(inputs, "PRM_slack")
    zone_slack(z) = has_slack && haskey(inputs["PRM_slack"], z)

    requirement = [inputs["PRM"][z] for z in PRM_Z] .* scale_factor          # MW
    accredited = [sum(df_res.PRM_Capacity_MW[df_res.Zone .== z]; init = 0.0)
                  for z in PRM_Z]                                             # MW
    slack = [zone_slack(z) ? value(EP[:vPRMSlack][z]) : 0.0 for z in PRM_Z] .* scale_factor

    # Shadow price: dual of (ObjScale * eObj) -> divide by ObjScale; M$/GW-yr -> $/MW-yr
    price = has_duals(EP) ?
            [dual(EP[:cPRM][z]) for z in PRM_Z] ./ setup["ObjScale"] .* scale_factor :
            fill(NaN, length(PRM_Z))

    slack_price = [zone_slack(z) ? inputs["PRM_slack"][z] : NaN for z in PRM_Z] .*
                  scale_factor                                                # $/MW-yr
    penalty = [zone_slack(z) ? value(EP[:eCPRMSlack][z]) : 0.0 for z in PRM_Z] .*
              scale_factor^2                                                  # M$ -> $

    df = DataFrame(Zone = PRM_Z,
        Requirement_MW = requirement,
        Accredited_Capacity_MW = accredited,
        Slack_MW = slack,
        Price_per_MWyr = price,
        Slack_PriceCap_per_MWyr = slack_price,
        Slack_Penalty = penalty)

    CSV.write(joinpath(path, "PRM_constraint.csv"), df)
    return df
end

function write_prm_resource_capacity(path::AbstractString, inputs::Dict, setup::Dict,
        EP::AbstractModel)
    gen = inputs["RESOURCES"]
    G = inputs["G"]
    VRE_STOR = inputs["VRE_STOR"]
    VS_SOLAR = get(inputs, "VS_SOLAR", Int[])
    VS_WIND = get(inputs, "VS_WIND", Int[])
    VS_STOR = get(inputs, "VS_STOR", Int[])
    scale_factor = setup["ParameterScale"] == 1 ? ModelScalingFactor : 1

    # eTotalCap is the grid connection (POI) capacity for VRE_STOR resources (inverter is eTotalCap_DC)
    end_cap = value.(EP[:eTotalCap]) .* scale_factor

    cap_solar = [y in VS_SOLAR ? value(EP[:eTotalCap_SOLAR][y]) * scale_factor : missing
                 for y in 1:G]
    cap_wind = [y in VS_WIND ? value(EP[:eTotalCap_WIND][y]) * scale_factor : missing
                for y in 1:G]
    cap_stor_dis = [y in VS_STOR ? value(EP[:ePRMStorDischargeCap_VRE_STOR][y]) * scale_factor :
                    missing
                    for y in 1:G]

    # Co-located: min(blended ELCC capacity, grid connection capacity)
    prm_cap = [y in VRE_STOR ?
               min(value(EP[:eELCC_VRE_STOR_blend][y]) * scale_factor, end_cap[y]) :
               elcc(gen[y], tag = 1) * end_cap[y]
               for y in 1:G]

    zone = [zone_id(gen[y]) for y in 1:G]
    share = [haskey(inputs["PRM"], zone[y]) && inputs["PRM"][zone[y]] > 0 ?
             prm_cap[y] / (inputs["PRM"][zone[y]] * scale_factor) * 100 : missing
             for y in 1:G]

    df = DataFrame(Resource = inputs["RESOURCE_NAMES"],
        Zone = zone,
        ELCC_1 = [elcc(gen[y], tag = 1) for y in 1:G],
        ELCC_2_VS_Stor = [elcc(gen[y], tag = 2) for y in 1:G],
        End_Cap_MW = end_cap,
        VS_Solar_Cap_MW = cap_solar,
        VS_Wind_Cap_MW = cap_wind,
        VS_Stor_Cap_MW = cap_stor_dis,
        PRM_Capacity_MW = prm_cap,
        Pct_of_Zonal_PRM_Req = share)

    CSV.write(joinpath(path, "PRM_resource_capacity.csv"), df)
    return df
end
