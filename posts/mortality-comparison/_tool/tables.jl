# The rates of MortalityTables' tables, for the page: julia +1.13 --project=. tables.jl
# Writes tables.json.gz, which page.jl embeds and the page gives the module a table at a time.
#
# tables.json is {"names": [...], "ids": [...], "tables": [...]}, a table per name, in the order of
# the notebook's list. A table is {"u0": first age, "u": [ultimate rates]} and, with select rates,
# {"s0": first issue age, "s": [a row per issue age], "t": 1 or 0}. A row has the rates from its
# issue age that are its own; with "t": 1 the ultimate rates follow them to the end of the table
# (most of a select row is the ultimate rates again, which this leaves out), and with "t": 0 the
# row is whole. `null` is a rate, or a row, the table does not have.

using MortalityTables, OffsetArrays, CodecZlib

"A table in the form above, as (first age, ultimate, first issue age, rows, tail)."
function compact(t)
    u = t.ultimate
    # over a UnitRange, for a Vector: over the offset axis, a comprehension keeps the offset
    ultimate = Union{Missing,Float64}[u[a] for a in firstindex(u):lastindex(u)]
    hasproperty(t, :select) || return (firstindex(u), ultimate, 0, nothing, true)
    s = t.select
    # the rows end where the ultimate rates do, but for a few tables: those keep whole rows
    tail = all(r -> ismissing(r) || lastindex(r) == lastindex(u), s)
    rows = map(firstindex(s):lastindex(s)) do issue_age
        row = s[issue_age]
        ismissing(row) && return missing
        firstindex(row) == issue_age || error("a select row of issue age $issue_age that starts at $(firstindex(row))")
        n = lastindex(row)
        if tail
            while n >= issue_age && checkbounds(Bool, u, n) && isequal(row[n], u[n])
                n -= 1
            end
        end
        Union{Missing,Float64}[row[a] for a in issue_age:n]
    end
    return (firstindex(u), ultimate, firstindex(s), rows, tail)
end

"The table that the module makes of the compact form (model.jl's `load_*`), with NaN for `missing`."
function expand((u0, ultimate, s0, rows, tail))
    nan(x) = coalesce(x, NaN)
    u = OffsetVector(nan.(ultimate), u0 - 1)
    rows === nothing && return (u, nothing)
    select = map(enumerate(rows)) do (k, row)
        issue_age = s0 + k - 1
        ismissing(row) && return OffsetVector(Float64[], issue_age - 1)
        rates = nan.(row)
        tail && append!(rates, u[(issue_age + length(row)):end])
        OffsetVector(rates, issue_age - 1)
    end
    return (u, OffsetVector(select, s0 - 1))
end

"Whether `expand(compact(t))` has the rates of `t`."
function same_rates(t, (u, select))
    nan(x) = coalesce(x, NaN)
    isequal(nan.(t.ultimate), u) || return false
    hasproperty(t, :select) || return select === nothing
    axes(t.select) == axes(select) || return false
    return all(eachindex(select)) do issue_age
        row = t.select[issue_age]
        ismissing(row) ? isempty(select[issue_age]) : isequal(nan.(row), select[issue_age])
    end
end

function json_string(io, s)
    print(io, '"')
    for c in s
        c == '"' ? print(io, "\\\"") : c == '\\' ? print(io, "\\\\") :
        c < ' ' ? print(io, "\\u", string(UInt16(c), base=16, pad=4)) : print(io, c)
    end
    print(io, '"')
end
json_rates(io, v) = (print(io, "["); join(io, (ismissing(x) ? "null" : repr(x) for x in v), ","); print(io, "]"))

function write_tables(path)
    names = sort!(collect(keys(MortalityTables.table_source_map)))   # the notebook's `available_names`
    loaded = String[]
    forms = []
    for name in names
        # some of the names have no table that the package reads
        t = try MortalityTables.table(name) catch; continue end
        form = compact(t)
        same_rates(t, expand(form)) || error("the compact form of $name does not have its rates")
        push!(loaded, name)
        push!(forms, form)
    end
    io = IOBuffer()
    print(io, "{\"names\":[")
    for (i, name) in enumerate(loaded)
        i > 1 && print(io, ",")
        json_string(io, name)
    end
    print(io, "],\"ids\":[", join((MortalityTables.table_source_map[n] for n in loaded), ","), "],\"tables\":[")
    for (i, (u0, ultimate, s0, rows, tail)) in enumerate(forms)
        i > 1 && print(io, ",\n")
        print(io, "{\"u0\":", u0, ",\"u\":")
        json_rates(io, ultimate)
        if rows !== nothing
            print(io, ",\"s0\":", s0, ",\"t\":", tail ? 1 : 0, ",\"s\":[")
            for (k, row) in enumerate(rows)
                k > 1 && print(io, ",")
                ismissing(row) ? print(io, "null") : json_rates(io, row)
            end
            print(io, "]")
        end
        print(io, "}")
    end
    print(io, "]}")
    json = take!(io)
    gz = transcode(GzipCompressor(level=9), json)
    write(path, gz)
    println(basename(path), ": ", length(loaded), " tables of ", length(names), " names (",
            count(f -> f[4] !== nothing, forms), " with select rates), ", length(json), " bytes of JSON, ",
            length(gz), " compressed")
    return loaded
end

if abspath(PROGRAM_FILE) == @__FILE__
    write_tables(joinpath(@__DIR__, "tables.json.gz"))
end
