# The calculation of the Pluto notebook AAA_ESG.jl (JuliaActuary/Learn), which this post is about,
# for the page: its cells as they are, and the entry points the page calls (ENTRIES).
#
# What differs from the notebook:
# - `scenario` takes its random number generator, so that the page can seed it: a change of a
#   parameter then has the same random numbers, and the plots show the parameter's effect;
# - `@unpack` (UnPack.jl) is Julia's own `(; a, b) = params`;
# - the scenarios are made one after another, where the notebook's `ThreadsX.map` has threads,
#   which the page does not have, and only their 20-year rates are kept, which is what the
#   notebook plots;
# - `CTE` is here: ActuaryUtilities 2.2.3's, the notebook's version (the function has changed since);
# - the quantiles of the rate by month (`bands`) are new, for a plot of them where the notebook
#   draws every path.
# - the histograms' bins go on to 20%, where the notebook's end at 10% and leave out what is past it.
using Random, Statistics

# ╔═╡ 79cfe060: the notebook's starting curve
const start_curve = [0.0155, 0.0160, 0.0159, 0.0158, 0.0162, 0.0169, 0.0183, 0.0192, 0.0125, 0.0239]

# ╔═╡ 49419d10
# this is a function which takes a couple of input parameters and returns a named 
# tuple with all of the required parameters for the AAA ESG
full_params(τ₁=0.035,vol=0.11489
	) = (
	τ₁ = τ₁,   # Long term rate (LTR) mean reversion
	β₁ = 0.00509, # Mean reversion strength for the log of the LTR
	θ = 1,
	τ₂ = 0.01,    # Mean reversion point for the slope
	β₂ = 0.02685, # Mean reversion strength for the slope
	σ₂ = 0.04148, # Volatitlity of the slope
	τ₃ = 0.0287,  # mean reversion point for the vol of the log of LTR
	β₃ = 0.04001, # mean reversion strength for the log of the vol of the log of LTR
	σ₃ = vol, # vol of the stochastic vol process
	ρ₁₂ = -0.19197, # correlation of shocks to LTR and slope (long - short)
	ρ₁₃ = 0.0,  # correlation of shocks to long rate and volatility
	ρ₂₃ = 0.0,  # correlation of shocks to slope and volatility
	ψ = 0.25164,
	ϕ = 0.0002,
	r₂_min = 0.01, # soft floor on the short rate
	r₂_max = 0.4, # unused - maximum short rate
	r₁_min = 0.015, # soft floor on long rate before random shock
	r₁_max = 0.18, # soft cap on long rate before random shock
	κ = 0.25, # unused - when the short rate would be less than r₂_min it was κ * long 
	γ = 0.0, # unused - don't change from zero
	σ_init = 0.0287,
	months = 12 * 30,
	rate_floor = 0.0001, # absolute rate floor
	maturities = [0.25,0.5,1,2,3,5,7,10,20,30],
)

# ╔═╡ 4ff1ccc0
# This replicates the American Academy of Actuaries' scenario generator v7.1.202005
# No guarantees on the output!
function scenario(rng,start_curve,params)
	
	# unpack the params into the named variables
    (; τ₁,β₁,θ,τ₂,β₂,σ₂,τ₃,β₃,σ₃,ρ₁₂,ρ₁₃,ρ₂₃,ψ,ϕ,r₂_min,r₂_max,r₁_min,r₁_max,κ,γ,σ_init,months,rate_floor,maturities) = params
	
    # some constants
	const1 =  √(1-ρ₁₂^2)
	const2 = (ρ₂₃-ρ₁₂*ρ₁₃)/(const1)
	const3 = √(1-((ρ₂₃ - ρ₁₂*ρ₁₃)^2)/(1ρ₁₂^2)-ρ₁₃^2)
	const4 = β₃ * log(τ₃)
	const5 = β₁ * log(τ₁)
	
	# Nelson Siegel interpolation factors
	ns_interp = [(1 - exp(-0.4 * m)) / ( 0.4 * m) for m in maturities]
	
	
	# containers for hot values
	rates = zeros(months,10) # allocate initial 
	shock = zeros(3)
	ns_fitted = zeros(10)
	
	# initial values
	v_τ = log(σ_init) # long rate log vol
	σ_longvol = σ_init
	α_τ = start_curve[9]-start_curve[3]
	pertubation = 1.0
	
	r₁ = start_curve[9]
	r₂ = max(r₂_min,start_curve[3])
    
    b₁ = (r₂ - r₁) / (ns_interp[3] - ns_interp[9])
    b₀ = r₂ - b₁ * ns_interp[3]

	
	ns_fitted .= b₀ .+ b₁ .* ns_interp 
	start_diff = ns_fitted .- start_curve 
	
	for month in 1:months

		## Correlated Normals
        randn!(rng,shock)
        # shock .= norms'[:,month]
		shock_long  = shock[1]
		shock_short = shock[1] * ρ₁₂ + shock[2] * const1
		shock_vol   = shock[1] * ρ₁₃ + shock[2] * const2 + shock[3] * const3
			
		## Generator Process
		v_τ =(1-β₃) * v_τ + const4 + σ₃ * shock_vol
		σ_longvol = exp(v_τ)
		
        # moved this after r₁ because it uses the prior val
        
        
        α_τ_prior = α_τ
        α_τ =(1-β₂) * α_τ + β₂ * τ₂ + ϕ * (log(r₁) - log(τ₁)) + σ₂ * shock_short * r₁^θ
		
        ## Generator Results
        
        r_pre = (1-β₁)*log(r₁)+const5+ψ*(τ₂-α_τ_prior)
		r₁ = exp(clamp(r_pre,log(r₁_min),log(r₁_max)) + σ_longvol * shock_long)
		
		
		r₂ = max(r₁ - α_τ,r₂_min)
        
        
		## Nelson-Siegel Fitted Curve
		ns_fitted .= b₀ .+ b₁ .* ns_interp
		
        b₁ = (r₂ - r₁) / (ns_interp[3] - ns_interp[9])
        b₀ = r₂ - b₁ * ns_interp[3]
        
        ## Fully Interpolated Curve
		
		rates[month,:] .= max.(rate_floor, ns_fitted .- pertubation .* start_diff)
		
		# Update values for next loop
		pertubation = max(0.0,pertubation - 1/12)


	end
	
	return rates
end

"""
ActuaryUtilities 2.2.3's `CTE(v, p; rev)`, with Statistics' `quantile` (which StatsBase's is): the
mean of the values at or past the `p`th quantile of `v`, at the low end with `rev`.
"""
function CTE(v,p;rev=false)
    # filter has the "or approximately equalt to quantile" because
    # of floating point path might make the quantile slightly off from the right indexing 
    # e.g. if values should capture <= q, where q should be 10 but is calculated to be 
    # 9.99999...
    if rev
        q = quantile(v,1-p)
        filter = (v .<= q) .| (v .≈ q) 
    else
        q = quantile(v,p)
        filter = (v .>= q) .| (v .≈ q) 
    end    

    return sum(v[filter]) / sum(filter)

end

# ---------- the page's entry points ----------
const MONTHS = 12 * 30
const LONG = 9                              # the 20-year rate's column, the notebook's `s[:,9]`
const BINS = 0.:0.0025:.2                   # the notebook's histogram bins, which end at 0.1, to 0.2
const QUANTILES = (0.05, 0.25, 0.5, 0.75, 0.95)

mutable struct Results
    const rng::Xoshiro
    long::Matrix{Float64}       # the 20-year rate: a month per row, a scenario per column
    stats::Matrix{Float64}      # a scenario per column: the mean, the CTE70 and the CTE98 of its rates
    counts::Matrix{Int}         # the histograms of the three: a bin of BINS per row
    mean::Vector{Float64}       # by month: the mean of the scenarios' rates
    bands::Matrix{Float64}      # by month: their QUANTILES
end
const RESULTS = Results(Xoshiro(1), zeros(MONTHS, 0), zeros(3, 0), zeros(Int, length(BINS) - 1, 3),
                        zeros(MONTHS), zeros(MONTHS, length(QUANTILES)))

"""
Run the notebook's cells for `n` scenarios with the long term mean reversion point `τ₁` and the
process volatility `vol`, from the random numbers of `seed`.
"""
function simulate(n::Int32, τ₁::Float64, vol::Float64, seed::Int64)::Int32
    Random.seed!(RESULTS.rng, seed)
    # ╔═╡ 1a5bb1b0
    params = full_params(τ₁,vol)

    # ╔═╡ c5078e00
    long = zeros(params.months, n)
    for i in 1:n
        long[:, i] = scenario(RESULTS.rng,start_curve,params)[:, LONG]
    end

    # ╔═╡ 076facc0: average and CTE70 and CTE98 of 20 year rates, and the histograms' counts
    stats = zeros(3, n)
    for i in 1:n
        s = long[:, i]
        stats[1, i] = mean(s)
        stats[2, i] = CTE(s,.7,rev=true)
        stats[3, i] = CTE(s,.98,rev=true)
    end
    counts = zeros(Int, length(BINS) - 1, 3)
    for i in 1:n, k in 1:3
        x = stats[k, i]
        # as the notebook's `histogram(...; bins)`: a bin has its lower edge, and the last one its upper edge too
        first(BINS) <= x <= last(BINS) || continue
        counts[min(searchsortedlast(BINS, x), length(BINS) - 1), k] += 1
    end

    # ╔═╡ c684fec1: the mean rate by month, and (new) the quantiles
    means = zeros(params.months)
    bands = zeros(params.months, length(QUANTILES))
    for month in 1:params.months
        rates = sort!(long[month, :])
        means[month] = sum(rates) / n
        for (j, q) in enumerate(QUANTILES)
            bands[month, j] = quantile(rates, q; sorted=true)
        end
    end

    RESULTS.long, RESULTS.stats, RESULTS.counts, RESULTS.mean, RESULTS.bands = long, stats, counts, means, bands
    return n
end

"The 20-year rate of scenario `i` in `month`."
long_rate(i::Int32, month::Int32)::Float64 = RESULTS.long[month, i]
"Statistic `k` (1 the mean, 2 the CTE70, 3 the CTE98) of scenario `i`, and the scenarios in bin `bin` of its histogram."
statistic(k::Int32, i::Int32)::Float64 = RESULTS.stats[k, i]
bin_count(k::Int32, bin::Int32)::Int32 = RESULTS.counts[bin, k]
"By month: the mean of the scenarios' 20-year rates, and quantile `j` of QUANTILES."
mean_rate(month::Int32)::Float64 = RESULTS.mean[month]
band(j::Int32, month::Int32)::Float64 = RESULTS.bands[month, j]

const ENTRIES = [(simulate, (Int32, Float64, Float64, Int64)), (long_rate, (Int32, Int32)), (statistic, (Int32, Int32)),
                 (bin_count, (Int32, Int32)), (mean_rate, (Int32,)), (band, (Int32, Int32))]
