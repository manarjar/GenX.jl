@doc raw"""
    planning_reserve_margin!(EP::AbstractModel, inputs::Dict, setup::Dict)

Annual (time-independent) planning reserve margin requirement based on ELCC-accredited capacity.
For each zone $z$ listed in `Planning_reserve_margin.csv`:

```math
\sum_{y \in \mathcal{G}_z \setminus \mathcal{VS}} ELCC_y \times \Delta^{total}_y
+ \sum_{y \in \mathcal{G}_z \cap \mathcal{VS}} \Delta^{ELCC}_y
+ s^{PRM}_z \geq REQ^{PRM}_z
```

For co-located (VRE+storage) resources the accredited capacity is blended and capped at the
grid connection (POI) capacity, `eTotalCap` (not the inverter, which is `eTotalCap_DC`):

```math
\Delta^{ELCC}_y \leq ELCC_{1,y} (\eta^{inverter}_y \Delta^{solar}_y + \Delta^{wind}_y) + ELCC_{2,y} \Delta^{discharge}_y, \qquad
\Delta^{ELCC}_y \leq \Delta^{grid}_y
```

ELCC tags in `Resource_elcc.csv`, all per MW of AC power capacity: `ELCC_1` standalone resources and
the solar/wind component of co-located resources, `ELCC_2` storage component of co-located
resources. Components a co-located resource does not have are skipped. 

The slack $s^{PRM}_z$ only exists for zones listed in `Planning_reserve_margin_slack.csv` and is
penalized at `PriceCap` (\$/MW-yr) in the objective.
"""
function planning_reserve_margin!(EP::AbstractModel, inputs::Dict, setup::Dict)
    println("Planning Reserve Margin Policies Module")
    gen = inputs["RESOURCES"]

    PRM_Z = sort(collect(keys(inputs["PRM"])))
    resources_by_zone = Dict(z => resources_in_zone_by_rid(gen, z) for z in PRM_Z)

    VRE_STOR = inputs["VRE_STOR"]
    VS_SOLAR = get(inputs, "VS_SOLAR", Int[])
    VS_WIND = get(inputs, "VS_WIND", Int[])
    VS_STOR = get(inputs, "VS_STOR", Int[])

    # Storage discharge power capacity (MW) of co-located resources
    @expression(EP, ePRMStorDischargeCap_VRE_STOR[y in VS_STOR],
        vre_stor_discharge_capacity(EP, inputs, y))

    # A single expression per resource so that every component present is counted: 
    # solar-only, wind-only, storage-only and hybrid (solar + wind + storage) VRE_STOR resources.
    @expression(EP, eELCC_VRE_STOR_blend[y in VRE_STOR], AffExpr(0.0))
    for y in VRE_STOR
        if y in VS_SOLAR
            add_to_expression!(eELCC_VRE_STOR_blend[y],
                elcc(gen[y], tag = 1) * by_rid_res(y, :etainverter, gen),
                EP[:eTotalCap_SOLAR][y])
        end
        if y in VS_WIND
            add_to_expression!(eELCC_VRE_STOR_blend[y], elcc(gen[y], tag = 1),
                EP[:eTotalCap_WIND][y])
        end
        if y in VS_STOR
            add_to_expression!(eELCC_VRE_STOR_blend[y], elcc(gen[y], tag = 2),
                ePRMStorDischargeCap_VRE_STOR[y])
        end
    end

    # Accredited capacity = min(blend, grid connection (POI) capacity); for VRE_STOR eTotalCap is the grid connection
    @variable(EP, vELCC_VRE_STOR[y in VRE_STOR]>=0)
    @constraint(EP, cELCC_blend[y in VRE_STOR],
        vELCC_VRE_STOR[y]<=eELCC_VRE_STOR_blend[y])
    @constraint(EP, cELCC_poi[y in VRE_STOR],
        vELCC_VRE_STOR[y]<=EP[:eTotalCap][y])

    # Accredited (ELCC-weighted) capacity per zone, before slack
    @expression(EP, ePRMCapacity[z in PRM_Z], AffExpr(0.0))
    for z in PRM_Z, y in resources_by_zone[z]
        if y in VRE_STOR
            add_to_expression!(ePRMCapacity[z], vELCC_VRE_STOR[y])
        else
            add_to_expression!(ePRMCapacity[z], elcc(gen[y], tag = 1), EP[:eTotalCap][y])
        end
    end

    # Left-hand side of the PRM constraint (accredited capacity + slack)
    @expression(EP, ePRM[z in PRM_Z], AffExpr(0.0))
    for z in PRM_Z
        add_to_expression!(ePRM[z], ePRMCapacity[z])
    end

    if haskey(inputs, "PRM_slack")
        PRM_SZ = sort(collect(keys(inputs["PRM_slack"])))
        @variable(EP, vPRMSlack[z in PRM_SZ]>=0)
        for z in PRM_SZ
            add_to_expression!(ePRM[z], vPRMSlack[z])
        end
        @expression(EP, eCPRMSlack[z in PRM_SZ], vPRMSlack[z]*inputs["PRM_slack"][z])
        @expression(EP, eTotalCPRMSlack, sum(eCPRMSlack[z] for z in PRM_SZ))
        add_to_expression!(EP[:eObj], eTotalCPRMSlack)
    end

    @constraint(EP, cPRM[z in PRM_Z], ePRM[z]>=inputs["PRM"][z])
end

"""
    vre_stor_discharge_capacity(EP, inputs, y)

Storage discharge power capacity in AC terms (MW, or GW if scaled) of co-located resource `y`:
`power_to_energy x eTotalCap_STOR` (MWh) for symmetric storage, the discharge capacity
expression for asymmetric storage, multiplied by `EtaInverter` for DC-coupled discharge.
DC and AC discharge are mutually exclusive per resource.
"""
function vre_stor_discharge_capacity(EP::AbstractModel, inputs::Dict, y::Int)
    gen = inputs["RESOURCES"]
    # DC-coupled discharge passes through the inverter -> AC terms via EtaInverter,
    # consistent with the capacity reserve margin and min/max capacity requirements
    eta = by_rid_res(y, :etainverter, gen)
    if y in get(inputs, "VS_ASYM_DC_DISCHARGE", Int[])
        return eta * EP[:eTotalCapDischarge_DC][y]
    elseif y in get(inputs, "VS_ASYM_AC_DISCHARGE", Int[])
        return 1.0 * EP[:eTotalCapDischarge_AC][y]
    elseif y in get(inputs, "VS_SYM_DC_DISCHARGE", Int[])
        return eta * by_rid_res(y, :power_to_energy_dc, gen) * EP[:eTotalCap_STOR][y]
    elseif y in get(inputs, "VS_SYM_AC_DISCHARGE", Int[])
        return by_rid_res(y, :power_to_energy_ac, gen) * EP[:eTotalCap_STOR][y]
    end
    return AffExpr(0.0)  # charge-only storage contributes no capacity
end
