---
id: estimates
title: Estimation results
description: Structured model artifacts from regress, logit, mixed, stcox, and other estimators
section: features
position: 4
---

## Local result files

`fw_result` needs no project. Choose a private directory and inspect the resulting file. Run the requested export immediately after a successful analysis. Stata reuses `r()`, so the field checks cannot prove which command produced every scalar. Use `replace` only to overwrite an intended result. The returned `r(path)` is the local filename.

```stata
sysuse cancer, clear
stset studytime, failure(died)
fw_result km, times(0 6 12 18) by(drug) saving(curve.csv)
sts test drug
fw_result test, saving(logrank.csv)
stcox i.drug age
fw_result model, saving(cox.json)
estat phtest
fw_result test, saving(ph.csv)
```

Omit `times()` to keep each distinct observed exit time within each stratum, including censoring times. Tied times share a row. An explicit `times()` selects the requested points instead. The risk set includes everyone still under observation immediately before each reporting time. The survival estimate accounts for failures at that time. Beyond follow-up the count is zero and survival is blank. `by()` keeps the original string or numeric code with its value label where available. Singletons and small cells remain in the file. This adapter requires unweighted single-record data, entry at zero, and no `id()`.

| After | `fw_result` kind | Local CSV content |
|---|---|---|
| `test`, `lrtest`, `sts test`, global `estat phtest` | `test` | F or chi-squared, degrees of freedom, and p |
| `ttest` | `ttest` | t, df, SE, and two-sided p |
| Plain `lincom` | `lincom` | Estimate, SE, Wald statistic, p, and interval on the coefficient scale |
| `margins, dydx(...)` | `margins` | Named average effects in output order, with SE, statistic, p, and confidence limits. Excludes subgroups and at(). |
| `estimates stats fit1 fit2` | `compare` | Model names, N, null and fitted log likelihood, df, AIC, and BIC |
| `roctab` | `roc` | N, area, SE, and confidence limits |
| `estat classification` | `classification` | Accuracy, sensitivity, specificity, and predictive values as percentages |
| Two numeric columns | `errors` with `pair(observed predicted)` | N, MAE, and RMSE over all complete pairs. Select the evaluation set first. |
| `pca` | `pca` | Eigenvalues and variance shares, without loadings or scores |
| `wntestq` | `portmanteau` | Q, df, and p |

CSV exports preserve the names of models, effects, and principal components from Stata's results. Comparisons require compatible samples and likelihoods.

```stata
sysuse auto, clear
regress price mpg
estimates store baseline
regress price mpg weight
estimates store adjusted
estimates stats baseline adjusted
fw_result compare, saving(compare.csv)
scatter price mpg, name(a)
histogram weight, name(b)
fw_result graph, graphs(a b) cols(2) saving(panel.svg)
```

One or more named graphs render as a single SVG, PDF, or PNG where the installed translators support it. In Stata 14 batch mode use SVG or PDF. Points, titles, labels, censor marks, and axis values are visible. No editable graph archive is included. Explicit `fw_table` data and matrix exports share the selected cells. A prepared file does not inherit the source path's privacy check.

### Boundaries

Generalized mixed models support Bernoulli, binomial, Poisson, and Gaussian families. Variance and covariance terms keep their Stata names. Parametric survival supports exponential, Weibull, Gompertz, lognormal, loglogistic, and generalized gamma fits on the scale Stata reports. VAR uses Stata's per-observation information criteria. Bayesian exports require a recognized likelihood and nonindexed parameters. Arbitrary learner objects, individual forecasts, subject effects, draw arrays, preprocessing pipelines, and custom result matrices have no automatic adapter. Review names, factor codes, rare groups, and coefficient values before sharing any result. These reductions do not guarantee anonymity.

## Model serialization

`fw_publish, estimates` serializes Stata's active estimation results into the shared `model.json` representation used by R and Python. Framework Cloud and the offline reader display coefficients, forest plots, and fit statistics identically across languages.

```stata
sysuse auto, clear
regress price mpg weight i.foreign
fw_publish, estimates title("Price model") slug(price-model)
```

Model extraction runs natively in Mata without Python. Each artifact includes point estimates, standard errors, test statistics, p-values, confidence intervals, and model-level fit statistics.

Stata retains the sample mask but does not freeze the data at estimation time. Variable summaries use current values in `e(sample)`. Publish immediately after fitting to keep the summaries aligned with the coefficients. For named stored estimates or results without a usable sample, Framework omits summaries and requires `includeprivate` after you review the original data source.

## Supported estimators

| Command | Model type | Ratio scale | Additional fit statistics |
|---|---|---|---|
| `regress` | linear | | R², adjusted R², residual SD |
| `logit`, `logistic` | glm, binomial, logit | odds ratio | pseudo R², null log likelihood |
| `probit` | glm, binomial, probit | | pseudo R² |
| `poisson` | glm, poisson, log | rate ratio | pseudo R² |
| `nbreg` | glm, negative binomial, log | rate ratio | alpha |
| `glm` | glm, family and link from Stata | by link | deviance, dispersion |
| `mixed` | mixed | | random effects, group counts, REML |
| `stcox` | survival | hazard ratio | event count |
| `ivregress` | linear | | estimator and instruments |
| `streg`, `stcrreg` | survival | hazard, time, or subhazard ratio | event counts, distribution, and scale where available |
| `xtreg`, `xtgee` | panel linear or GLM | by link | groups, panel R², or working correlation |
| `meglm` and wrappers | mixed | by link | fixed effects, group counts, named variance components |
| `qreg`, `rreg`, `tobit` | quantile, robust, or censored regression | | quantile or scale where available |
| `ologit`, `oprobit`, `mlogit` | ordinal or multinomial | | thresholds or equation-specific effects |
| `arima`, `var` | time series | | lag order and fit statistics |

Every model records the observation count (`e(N)`) alongside AIC and BIC whenever Stata reports a log likelihood.

Unsupported estimators stop locally. The exporter uses an explicit list of native estimators. It never treats an arbitrary `e(b)` as a model. Fixed-effect terms retain variable names and numeric factor codes. Profiles include variable labels, category labels, reference levels where available, and aggregate counts. Random-effect groups retain names and counts. Subject records, prior expressions, command lines, paths, individual effects, predictions, residual vectors, training rows, and simulation draws are omitted. For stored estimates or unavailable samples, variable profiles are omitted and delivery requires `includeprivate`.

## Coefficient table rules

- Estimates are stored on the linear predictor scale (for example, `logistic` stores log odds while the reader provides an odds-ratio toggle).
- `_cons` is normalized to `(Intercept)`.
- Base and omitted factor levels are excluded.
- VAR terms include the equation. Multinomial terms retain the equation names Stata stores on the coefficient vector.
- Estimators with residual degrees of freedom compute *t* statistics; others compute *z* statistics.

## Ancillary parameters and confidence levels

Non-regression parameters are separated from main coefficients:

- `nbreg` records `alpha` (or `delta` under `dispersion(constant)`) as a fit statistic, matching `theta` in R and Python.
- Auxiliary free parameters, such as `tobit` variance `var(e.y)` and `ologit` cutpoints, appear in an **Ancillary parameters** table without hypothesis tests where Stata omits them. Variance and standard deviation intervals use Stata's log transformation, and correlation intervals use the inverse hyperbolic tangent transformation.
- `tobit` also records residual `sigma` in fit statistics.

Pass `level()` to set the confidence level. It defaults to `c(level)` (95 unless changed via `set level`). Because Stata does not store the display level passed to the estimation command, pass `level(90)` explicitly on `fw_publish` after `regress ..., level(90)`:

```stata
logit foreign price mpg
fw_publish, estimates level(90)
```

## Mixed-effects models

`mixed` adds a random-effects summary containing component standard deviations, correlations, residual standard deviation, per-level group counts, and whether estimation used REML or ML. Supported covariance structures are `independent`, `identity`, `exchangeable`, and `unstructured`.

```stata
webuse pig, clear
mixed weight week || id: week, covariance(unstructured)
fw_publish, estimates title("Growth model")
```

## Local JSON copy

Pass `saving()` to write a local copy of `model.json` alongside publishing:

```stata
fw_publish, estimates saving("$fw_outputs/price-model.json", replace)
```

Destinations, version numbering, private-path checks on the underlying dataset, and `r()` return values follow the same rules as file publishing. See [Publishing](guide:publishing).
