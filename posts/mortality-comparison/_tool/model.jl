# The computation of interactive_notebooks/MortalityTableComparison.jl, compiled to WebAssembly.
#
# The notebook's cells are kept as they are where that is possible. What differs:
# - the tables are not read by `MortalityTables.table` (files, and mort.soa.org for an ID), which a
#   page cannot do: the page has their rates (tables.jl) and gives the module the two tables it
#   compares, a number at a time (`load_*`). They become `SelectUltimateTable`s, as the package's;
# - a rate a table does not have is `NaN` here and `missing` in the package, and a table without
#   select rates has an empty `select`, so that every table has one type;
# - `life_expectancy` is `curtate_life_expectancy`, its name from MortalityTables 3;
# - where the notebook's cells throw (an issue age the select table does not have), the results
#   here are `NaN`, or empty, for the page to leave a gap.

using MortalityTables, OffsetArrays

const Rates = OffsetVector{Float64,Vector{Float64}}
const Select = OffsetVector{Rates,Vector{Rates}}
const Table = MortalityTables.SelectUltimateTable{Select,Rates}

# ╔═╡ 4694f4aa (notebook cell; the row's own bounds are checked too: a table may lack a row, and
# an age the table does not have is `NaN`, not `missing`)
function life_expectancies(table,select,age_range)
    map(age_range) do age
        if checkbounds(Bool, select ? table.select : table.ultimate, age) &&
           checkbounds(Bool, select ? table.select[age] : table.ultimate, age)
            age + curtate_life_expectancy(select ? table.select[age] : table.ultimate,age)
        else
            NaN
        end
    end
end

# ╔═╡ ad6c9830
function rate_ratio(a, a_select,b, b_select, issue_age,duration)
    att_age = issue_age + duration - 1
    a = a_select ? a.select[issue_age][att_age] : a.ultimate[att_age]
    b = b_select ? b.select[issue_age][att_age] : b.ultimate[att_age]
    return b / a
end

"Whether `table` has the rate that `rate_ratio` reads."
function has_rate(table, select, issue_age, att_age)
    select || return checkbounds(Bool, table.ultimate, att_age)
    return checkbounds(Bool, table.select, issue_age) && checkbounds(Bool, table.select[issue_age], att_age)
end

"The rates from `issue_age` on that the first plot draws (cell d60bc480), or none if the table lacks them."
function rates_from(table, select, issue_age)
    if select
        has_rate(table, true, issue_age, issue_age) || return Float64[]
        return table.select[issue_age][issue_age:end]
    else
        has_rate(table, false, issue_age, issue_age) || return Float64[]
        return table.ultimate[issue_age:end]
    end
end

# ---------- the two tables, as the page gives them ----------

mutable struct Slot
    table::Table
    has_select::Bool
    # the table being loaded
    ultimate::Rates
    rows::Vector{Rates}
    first_issue_age::Int
end

empty_rates() = OffsetVector(Float64[], 0)
Slot() = Slot(Table(OffsetVector(Rates[], 0), empty_rates(), MortalityTables.TableMetaData()), false,
              empty_rates(), Rates[], 0)

const SLOTS = [Slot(), Slot()]    # table A, table B

"Start a table: `n_ultimate` ultimate rates from `first_age`, and `n_issue_ages` select rows from `first_issue_age`."
function load_begin(slot::Int32, first_age::Int32, n_ultimate::Int32, first_issue_age::Int32, n_issue_ages::Int32)::Int32
    s = SLOTS[slot]
    s.ultimate = OffsetVector(fill(NaN, n_ultimate), first_age - 1)
    s.rows = [OffsetVector(Float64[], first_issue_age + k - 2) for k in 1:n_issue_ages]
    s.first_issue_age = first_issue_age
    return Int32(0)
end

"The ultimate rate `i` (from 1). All of them come before the rows."
load_ultimate(slot::Int32, i::Int32, rate::Float64)::Int32 = (parent(SLOTS[slot].ultimate)[i] = rate; Int32(0))

"""
Start the select row `k` (from 1): `n` rates of its own from its issue age, to come by `load_rate`,
and then, if `tail` is not 0, the ultimate rates to the end of the table.
"""
function load_row(slot::Int32, k::Int32, n::Int32, tail::Int32)::Int32
    s = SLOTS[slot]
    issue_age = s.first_issue_age + k - 1
    rates = fill(NaN, n)
    if tail != 0
        for age in (issue_age + n):lastindex(s.ultimate)
            push!(rates, s.ultimate[age])
        end
    end
    s.rows[k] = OffsetVector(rates, issue_age - 1)
    return Int32(length(rates))
end

"The rate `j` (from 1) of the select row `k`."
load_rate(slot::Int32, k::Int32, j::Int32, rate::Float64)::Int32 = (parent(SLOTS[slot].rows[k])[j] = rate; Int32(0))

"The table is whole: it is the slot's table from now on."
function load_end(slot::Int32)::Int32
    s = SLOTS[slot]
    s.table = Table(OffsetVector(s.rows, s.first_issue_age - 1), s.ultimate, MortalityTables.TableMetaData())
    s.has_select = !isempty(s.rows)
    return Int32(0)
end

# ---------- the comparison ----------

const LIFE_AGES = 20:100     # cell 54c92a0c's `age_range`
const ISSUE_AGES = 25:80     # cell 378a33f2's `issue_ages`

mutable struct Results
    rates_a::Vector{Float64}
    rates_b::Vector{Float64}
    le_a::Vector{Float64}
    le_b::Vector{Float64}
    ratio::Matrix{Float64}      # an issue age of ISSUE_AGES per row, a duration per column
end

const RESULTS = Results(Float64[], Float64[], Float64[], Float64[], zeros(length(ISSUE_AGES), 0))

"""
Run the notebook's cells for the two loaded tables, with select rates if asked for and the
table has them, at `issue_age`; returns the number of durations of the ratios.
"""
function compare(select_a::Int32, select_b::Int32, issue_age::Int32)::Int32
    table_a, table_b = SLOTS[1].table, SLOTS[2].table
    sel_a = select_a != 0 && SLOTS[1].has_select
    sel_b = select_b != 0 && SLOTS[2].has_select
    age = Int(issue_age)

    # ╔═╡ d60bc480
    RESULTS.rates_a = rates_from(table_a, sel_a, age)
    RESULTS.rates_b = rates_from(table_b, sel_b, age)

    # ╔═╡ 54c92a0c
    RESULTS.le_a = life_expectancies(table_a, sel_a, LIFE_AGES)
    RESULTS.le_b = life_expectancies(table_b, sel_b, LIFE_AGES)

    # ╔═╡ 378a33f2
    issue_ages = ISSUE_AGES
    ω = min(omega(table_b.ultimate), omega(table_a.ultimate))
    durations = 1:(ω-80)
    RESULTS.ratio = [has_rate(table_a, sel_a, ia, ia + dur - 1) && has_rate(table_b, sel_b, ia, ia + dur - 1) ?
                     rate_ratio(table_a, sel_a, table_b, sel_b, ia, dur) : NaN
                     for ia in issue_ages, dur in durations]
    return Int32(length(durations))
end

"The number of rates of table `slot` from the issue age, and the rate at duration `i`."
n_rates(slot::Int32)::Int32 = Int32(length(slot == 1 ? RESULTS.rates_a : RESULTS.rates_b))
rate(slot::Int32, i::Int32)::Float64 = (slot == 1 ? RESULTS.rates_a : RESULTS.rates_b)[i]
"The age and the life expectancy of table `slot` at the age `i` (from 1) of LIFE_AGES."
life_expectancy_at(slot::Int32, i::Int32)::Float64 = (slot == 1 ? RESULTS.le_a : RESULTS.le_b)[i]
"The ratio of the rates, B over A, at the issue age `i` (from 1) of ISSUE_AGES and the duration `j`."
ratio(i::Int32, j::Int32)::Float64 = RESULTS.ratio[i, j]

const ENTRIES = [(load_begin, (Int32, Int32, Int32, Int32, Int32)), (load_ultimate, (Int32, Int32, Float64)),
                 (load_row, (Int32, Int32, Int32, Int32)), (load_rate, (Int32, Int32, Int32, Float64)),
                 (load_end, (Int32,)), (compare, (Int32, Int32, Int32)), (n_rates, (Int32,)),
                 (rate, (Int32, Int32)), (life_expectancy_at, (Int32, Int32)), (ratio, (Int32, Int32))]
