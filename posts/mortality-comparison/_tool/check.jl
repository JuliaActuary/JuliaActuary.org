# Native results for check.mjs to compare the module's with: julia +1.13 --project=. check.jl
# These are the notebook's own expressions on the package's own tables (`MortalityTables.table`),
# not model.jl's: where one of them throws or is `missing`, the module is to give NaN, or no rates.
using MortalityTables

const A = "1975-80 Modified Basic Table with Milliman Extension - Male, ALB"   # the notebook's defaults
const B = "2015 VBT Male Non-Smoker RR100 ALB"
const CASES = [
    (A, B, true, true, 50),
    (A, B, false, true, 30),
    (A, B, true, true, 18),                 # an issue age before A's select rows
    (A, B, true, true, 99),                 # and one after both tables'
    ("2001 CSO Select and Ultimate - Male Nonsmoker, ANB",          # rows with missing rates
     "2001 VBT Select and Ultimate - Male Nonsmoker, ALB", true, true, 40),
    ("1955-60 Basic Table -  Male, ANB", B, true, true, 35),        # missing rows
    ("1975-80 Mortality Tables with Manulife Extensions - Male, Age Nearest Birthday", B, true, true, 60),  # rows past the ultimate's end
    ("1980 CSO Basic Table – Male, ANB", B, true, true, 45),        # no select rates
    (B, "1980 CSO Basic Table – Male, ANB", true, false, 45),
]

nan(x) = coalesce(x, NaN)
nb_rates(t, sel, age) = try Float64[nan(x) for x in (sel ? t.select[age] : t.ultimate)[age:end]] catch; Float64[] end
nb_life(t, sel, age) = try nan(age + curtate_life_expectancy(sel ? t.select[age] : t.ultimate, age)) catch; NaN end
function nb_ratio(a, sel_a, b, sel_b, issue_age, duration)   # the notebook's rate_ratio
    att_age = issue_age + duration - 1
    try
        ra = sel_a ? a.select[issue_age][att_age] : a.ultimate[att_age]
        rb = sel_b ? b.select[issue_age][att_age] : b.ultimate[att_age]
        nan(rb / ra)
    catch
        NaN
    end
end
json(v) = "[" * join((isnan(x) ? "null" : repr(x) for x in v), ",") * "]"

open(joinpath(@__DIR__, "expected.json"), "w") do io
    println(io, "[")
    for (i, (name_a, name_b, sel_a, sel_b, issue_age)) in enumerate(CASES)
        a, b = MortalityTables.table(name_a), MortalityTables.table(name_b)
        sa = sel_a && a isa MortalityTables.SelectUltimateTable    # "use select rates (if available)"
        sb = sel_b && b isa MortalityTables.SelectUltimateTable
        ω = min(omega(b.ultimate), omega(a.ultimate))
        durations = 1:(ω-80)
        r = [nb_ratio(a, sa, b, sb, ia, dur) for ia in 25:80, dur in durations]
        print(io, "{\"a\":", repr(name_a), ",\"b\":", repr(name_b), ",\"sel_a\":", sel_a, ",\"sel_b\":", sel_b,
              ",\"issue_age\":", issue_age, ",\"durations\":", length(durations),
              ",\"rates_a\":", json(nb_rates(a, sa, issue_age)), ",\"rates_b\":", json(nb_rates(b, sb, issue_age)),
              ",\"le_a\":", json([nb_life(a, sa, age) for age in 20:100]), ",\"le_b\":", json([nb_life(b, sb, age) for age in 20:100]),
              ",\"ratio\":", json(vec(permutedims(r))), "}")
        println(io, i < length(CASES) ? "," : "")
    end
    println(io, "]")
end
println("expected.json written: ", length(CASES), " cases")
