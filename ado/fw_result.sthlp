{smcl}
{title:fw_result — Prepare a local result for review}

{p 8 16 2}
{cmd:fw_result} {it:kind}{cmd:, saving(}{it:filename}{cmd:)}
[{opt replace} {opt level(#)} {opt times(numlist)} {opt by(varname)}
{opt pair(varlist)} {opt graphs(namelist)} {opt cols(#)}]

{pstd}
No project, login, or destination is required. The command writes only the
named file and returns {cmd:r(path)} and {cmd:r(kind)}. Choose a private
location. {opt replace} permits overwriting that file. Use
{helpb fw_table} for explicit dataset or matrix exports and {helpb fw_graph}
for tracked figures.

{title:Result kinds}

{pstd}
Use {cmd:model} with a .json filename after a supported fit. This prepares
the same {bf:framework.artifact/v1} model as {helpb fw_publish} without
delivering it. {opt level()} applies to model intervals and {cmd:lincom}.
Supported fits include regress, logit, logistic, probit, poisson, nbreg,
glm, ivregress, tobit, rreg, qreg, ologit, oprobit, mlogit, mixed,
selected meglm families, xtreg, xtgee, stcox, streg, stcrreg, arima, var,
and selected Bayesian models. Unsupported results stop locally. Only summary
statistics are written.

{pstd}
The following kinds write .csv files. For returned results run
{cmd:fw_result} immediately after the indicated command. Stata replaces
{cmd:r()} frequently. Verify the source command succeeded and the returned
statistics match the intended analysis. Stata does not identify the
origin of every returned scalar.

{synoptset 19}{...}
{synopt:{cmd:test}}F or chi-squared statistic, degrees of freedom, and p after test, lrtest, sts test, or global estat phtest{p_end}
{synopt:{cmd:lincom}}estimate, SE, Wald test, and interval after plain lincom on the coefficient scale{p_end}
{synopt:{cmd:ttest}}t, degrees of freedom, SE, and two-sided p after ttest{p_end}
{synopt:{cmd:margins}}named average dy/dx effects with SE, test, and interval after margins, dydx() without subgroups or at(){p_end}
{synopt:{cmd:compare}}named models in estimates stats order, with N, null and fitted log likelihood, df, AIC, and BIC{p_end}
{synopt:{cmd:roc}}N, area, SE, and confidence limits after roctab{p_end}
{synopt:{cmd:classification}}accuracy, sensitivity, specificity, and predictive values in percent after estat classification{p_end}
{synopt:{cmd:errors}}give pair(observed predicted) for count, MAE, and RMSE over all complete pairs{p_end}
{synopt:{cmd:pca}}component eigenvalues, explained fractions, and cumulative fractions after pca{p_end}
{synopt:{cmd:portmanteau}}Q, df, and p after wntestq{p_end}
{synopt:{cmd:km}}Kaplan–Meier survival and risk counts after stset, with optional times() and by(){p_end}

{pstd}
For {cmd:km}, use unweighted single-record data without id(), with
entry at zero. By default each distinct observed exit time has one row
per stratum, including censoring times. {opt times()} selects ascending
nonnegative reporting times instead. {opt by()} retains numeric codes and
their value labels or the original strings. Singleton strata are included.
The risk set includes everyone still under observation immediately before
each reporting time. The survival estimate accounts for failures at that time.
Beyond follow-up the count is zero and survival is blank.

{pstd}
Use {cmd:graph} with {opt graphs()} naming one or more graphs in memory.
For multiple graphs, {opt cols()} sets the number of columns. Choose
.svg, .pdf, or .png according to the available graph translators. Stata 14
batch mode may need SVG or PDF. The output includes visible points and text.

{title:Examples}

{phang2}{cmd:. sysuse cancer, clear}{p_end}
{phang2}{cmd:. stset studytime, failure(died)}{p_end}
{phang2}{cmd:. fw_result km, times(0 6 12 18) by(drug) saving(curve.csv)}{p_end}
{phang2}{cmd:. stcox age i.drug}{p_end}
{phang2}{cmd:. fw_result model, saving(cox.json)}{p_end}
{phang2}{cmd:. estat phtest}{p_end}
{phang2}{cmd:. fw_result test, saving(ph.csv)}{p_end}

{title:Privacy}

{pstd}
Review the file before sharing. Coefficient and variable names, fixed
factor codes, sparse counts, and parameter estimates may identify people.
Graphs can reveal exact values, event times, censor marks, and labels.
A local JSON or CSV file does not carry the original dataset's path
protections. No automatic redaction applies to separately chosen files,
datasets, matrices, code snippets, or drawn content.
