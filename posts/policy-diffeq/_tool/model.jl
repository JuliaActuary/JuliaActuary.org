# The projection of posts/policy-diffeq, compiled to WebAssembly.
#
# The post's code is kept as it is: `policy_projection`, `params`, and a `DiscreteProblem` solved by
# `FunctionMap`. What differs:
# - the mortality table is read once, when the module is built, not in each call of `params`;
# - the integrator is built when the module is built and is a part of it, as in a juliac build:
#   `project` gives it the parameters, and calls `reinit!` and `solve!`. The post calls
#   `solve(prob, FunctionMap())` for each projection, which builds an integrator each time;
# - the packages are OrdinaryDiffEqFunctionMap and SciMLBase, the parts of DifferentialEquations
#   that the post's solve uses;
# - the results are kept in the integrator's solution, which the page reads one number at a time.

using Dates, MortalityTables, ActuaryUtilities
using OrdinaryDiffEqFunctionMap, SciMLBase, SciMLLogging

# ---- the post's code ----
function policy_projection(state, p, t)
    # grab the state from the inputs
    av = state[1]

    # calculated variables
    cur_date = p.issue_date + Day(t)
    dur = policy_duration(p.issue_date, cur_date)
    att_age = p.issue_age + dur - 1

    # lapse if AV <= 0
    lapsed = (av <= 0.0) & (t > 1)

    if !lapsed

        monthly_coi_rate = (1 - (1 - p.mort_assump[att_age])^(1 / 12))

        ## Periodic Policy elements

        # annual events
        if Dates.monthday(cur_date) == Dates.monthday(p.issue_date) ||
           cur_date == p.issue_date + Day(1) # OR first issue date

            premium = p.annual_prem
        else
            premium = 0.0
        end

        # monthly_events
        if Dates.day(cur_date) == Dates.day(p.issue_date)
            coi = max((p.face - av) * monthly_coi_rate, 0.0)
        else
            coi = 0.0
        end

        # daily events
        int(av) = av * ((1 + p.int_rate)^(1 / 365) - 1.0)

        # av
        new_av = max(0.0, av - coi + premium + int(av - coi))

        # new state
        return [new_av, premium, dur] # AV, Prem, Dur

    else
        # new state
        return [0.0, 0.0, dur] # AV, Prem, Dur

    end
end

const MORT_ASSUMP = MortalityTables.table("2001 CSO Super Preferred Select and Ultimate - Male Nonsmoker, ANB").ultimate

params(prem, int) = (
    int_rate=int,
    issue_date=Date(2010, 1, 1),
    face=1e6,
    issue_age=25,
    mort_assump=MORT_ASSUMP,
    projection_years=75,
    annual_prem=prem,
)

# ---- the problem and its integrator, built with the module ----
const P0 = params(8000.0, 0.08)
# the number of days to project
const DAYS = Dates.value(P0.issue_date + Year(P0.projection_years) - P0.issue_date)
# the [0.0,..] are the initial conditions for the tracked variables
const PROB = DiscreteProblem(DiscreteFunction{false,SciMLBase.FullSpecialize}(policy_projection),
                             [0.0, 0.0, 0], (0, DAYS), P0)
const INTEG = init(PROB, FunctionMap(); verbose=SciMLLogging.None())

mutable struct Ending
    av::Float64
    age::Float64
    lapse_day::Int
end
const ENDING = Ending(0.0, 0.0, -1)

"""
The post's `ending_av`, of the last projection: the account value at the end, and the attained age
at the end or at the lapse. Also the day of the lapse (-1 for none), for the page's plot.
"""
function ending()
    u = INTEG.sol.u
    end_av = u[end][1]
    if end_av == 0.0
        # +1 because the search starts at the 2nd point
        lapse_time = something(findfirst(i -> u[i][1] == 0.0, 2:length(u)), length(u) - 1) + 1
        lapse_day = INTEG.sol.t[lapse_time]
    else
        lapse_time = length(u)
        lapse_day = -1
    end
    duration = u[lapse_time][3]
    end_age = P0.issue_age + duration - 1.0
    return end_av, end_age, lapse_day
end

"""
Project the policy for an annual premium and a credit rate; returns the number of points of the
solution (the days, and the start). The ending values are kept for `end_av`, `end_age` and `lapse_day`.
"""
function project(prem::Float64, int::Float64)::Int32
    INTEG.p = params(prem, int)
    SciMLBase.reinit!(INTEG)
    SciMLBase.solve!(INTEG)
    ENDING.av, ENDING.age, ENDING.lapse_day = ending()
    return Int32(length(INTEG.sol.u))
end

# the state `k` (1: account value, 2: premium paid, 3: policy duration) at the point `i` of the last projection
state(i::Int32, k::Int32)::Float64 = INTEG.sol.u[i][k]
# the days since issue of the point `i`
day(i::Int32)::Float64 = Float64(INTEG.sol.t[i])
end_av()::Float64 = ENDING.av
end_age()::Float64 = ENDING.age
lapse_day()::Int32 = Int32(ENDING.lapse_day)

const ENTRIES = [(project, (Float64, Float64)), (state, (Int32, Int32)), (day, (Int32,)),
                 (end_av, ()), (end_age, ()), (lapse_day, ())]
