*! fw_estimates.mata: Stata estimation results as framework.artifact/v1 models
*! Loaded by _fw_init. Do not run directly.
*
* The output matches the model.json that R and Python publish: a
* coefficient table with term, estimate, std_error, statistic, p_value,
* conf_low, and conf_high, plus fit metrics under the same names.
* Estimates stay on the model scale; model.exponentiate tells readers to
* offer a ratio view.

version 14

mata:
mata set matastrict off

real scalar fw_e(string scalar name)
{
    x = st_numscalar("e(" + name + ")")
    return(rows(x) ? x : .)
}

string scalar fw_es(string scalar name) return(st_global("e(" + name + ")"))

// A metric as a JSON object.
string scalar fw__metric(string scalar name, string scalar value, | string scalar label)
{
    s = "{" + fw_json_str("name") + ":" + fw_json_str(name) + "," + fw_json_str("value") + ":" + value
    if (args() > 2 & label != "") s = s + "," + fw_json_str("label") + ":" + fw_json_str(label)
    return(s + "}")
}

void fw__addnum(string rowvector M, string scalar name, real scalar x)
{
    if (missing(x)) return
    M = M, fw__metric(name, fw_json_num(x))
}

void fw__addstr(string rowvector M, string scalar name, string scalar s, | string scalar label)
{
    if (s == "") return
    M = M, fw__metric(name, fw_json_str(s), args() > 3 ? label : "")
}

string scalar fw__columns(string rowvector names, string rowvector types)
{
    s = "["
    for (i = 1; i <= cols(names); i++) {
        s = s + (i > 1 ? "," : "") + "{" + fw_json_str("name") + ":" + fw_json_str(names[i]) + "," +
            fw_json_str("type") + ":" + fw_json_str(types[i]) + "}"
    }
    return(s + "]")
}

string scalar fw__table(string scalar title, string scalar role, string scalar columns,
    string rowvector rows)
{
    s = "{" + fw_json_str("title") + ":" + fw_json_str(title) + ","
    if (role != "") s = s + fw_json_str("role") + ":" + fw_json_str(role) + ","
    s = s + fw_json_str("columns") + ":" + columns + "," + fw_json_str("rows") + ":["
    s = s + invtokens(rows, ",") + "]," + fw_json_str("row_count") + ":" + strofreal(cols(rows)) + "}"
    return(s)
}

// Value of a named parameter in e(b), for both the eq:_cons and /name stripes.
real scalar fw__param(real rowvector b, string matrix cs, string scalar p)
{
    for (j = 1; j <= cols(b); j++) {
        if (cs[j, 1] == p | (cs[j, 1] == "/" & cs[j, 2] == p)) return(b[j])
    }
    return(.)
}

real scalar fw__param_prefix(real rowvector b, string matrix cs, string scalar p)
{
    for (j = 1; j <= cols(b); j++) {
        name = (cs[j, 1] == "/" ? cs[j, 2] : cs[j, 1])
        if (fw_startswith(name, p)) return(b[j])
    }
    return(.)
}

real scalar fw__is_re_param(string scalar eq, string scalar nm)
{
    p = (eq == "/" ? nm : eq)
    return(regexm(p, "^lns[0-9]+_[0-9]+_[0-9]+$") | regexm(p, "^atr[0-9]+_[0-9_]+$") | p == "lnsig_e")
}

string scalar fw__family(string scalar f_in)
{
    f = strlower(f_in)
    if (f == "gaussian") return("gaussian")
    if (f == "bernoulli" | f == "binomial") return("binomial")
    if (f == "poisson") return("poisson")
    if (strpos(f, "neg") & strpos(f, "binomial")) return("negative binomial")
    if (f == "gamma") return("gamma")
    if (f == "inverse gaussian") return("inverse gaussian")
    return("")
}

string scalar fw__link(string scalar l_in)
{
    l = strlower(l_in)
    if (l == "identity") return("identity")
    if (l == "logit") return("logit")
    if (l == "probit") return("probit")
    if (l == "log") return("log")
    if (l == "complementary log-log" | l == "cloglog") return("cloglog")
    if (l == "log-log" | l == "loglog") return("loglog")
    if (l == "power(-1)" | l == "reciprocal") return("inverse")
    if (l == "power(-2)") return("1/mu^2")
    if (l == "odds power") return("odds power")
    return("")
}

string scalar fw__exponentiate(string scalar family, string scalar link)
{
    if (link == "logit") return("Odds ratio")
    if (link == "log" & anyof(("poisson", "quasipoisson", "negative binomial", "generalized poisson"), family)) return("Rate ratio")
    return("")
}

// The model document for the current estimation results.
string scalar fw_model_json(real scalar level)
{
    cmd = fw_es("cmd")
    if (cmd == "") fw_error("No estimation results found. Run an estimation command, such as regress, first.", 301)
    // An arbitrary e(b) can be a vector of predictions or subject effects.
    // Never fall back to serializing a matrix from an unknown estimator.
    cmd2 = fw_es("cmd2")
    parametric = (cmd2 == "streg" & anyof(tokens("weibull ereg exponential gompertz lnormal llogistic gamma lognormal loglogistic"),cmd))
    if (!parametric & !anyof(tokens("regress logit logistic probit poisson nbreg glm mixed cox stcox ivregress tobit qreg rreg ologit oprobit mlogit stcrreg xtreg xtgee arima var meglm melogit meprobit mepoisson bayesmh"),cmd)) {
        fw_error("Unsupported estimation results. Use fw_result with a supported summary or prepare a reviewed aggregate table.", 198)
    }
    if (!anyof(("", "bayes", "svy", "bootstrap", "jackknife"),fw_es("prefix"))) fw_error("Unsupported estimation prefix. Prepare an aggregate table.",198)
    if (fw__is_bayes()) return(fw__bayes_json(level))
    multilevel = anyof(("meglm","melogit","meprobit","mepoisson"), cmd)
    if (multilevel & !anyof(("bernoulli","binomial","poisson","gaussian"),strlower(fw_es("family")))) {
        fw_error("Unsupported mixed-model family. Prepare a reviewed aggregate table.",198)
    }
    b = st_matrix("e(b)")
    V = st_matrix("e(V)")
    if (cols(b) == 0 | rows(V) == 0) fw_error(cmd + " left no coefficient vector e(b) and variance matrix e(V) to publish.", 301)
    cs = st_matrixcolstripe("e(b)")
    k = cols(b)
    if (rows(V) != k | cols(V) != k) fw_error("Coefficient and covariance dimensions disagree.",498)
    se = sqrt(diagonal(V))'
    df_r = fw_e("df_r")
    tdist = (df_r < . & df_r > 0)
    alpha = 1 - level / 100
    crit = tdist ? invttail(df_r, alpha / 2) : invnormal(1 - alpha / 2)
    depvar = tokens(fw_es("depvar"))
    response = cols(depvar) ? depvar[1] : ""

    // The main equation is the first that is not a free parameter.
    main = ""
    for (j = 1; j <= k; j++) {
        if (cs[j, 1] != "/" & !fw__is_re_param(cs[j, 1], cs[j, 2])) {
            main = cs[j, 1]
            break
        }
    }

    type = "other"
    family = ""
    link = ""
    M = J(1, 0, "")
    tables = J(1, 0, "")
    title = "Coefficients"

    if (cmd == "mlogit") main = ""
    if (cmd == "regress") {
        type = "linear"; family = "gaussian"; link = "identity"
    }
    else if (cmd == "logit" | cmd == "logistic") {
        type = "glm"; family = "binomial"; link = "logit"
    }
    else if (cmd == "probit") {
        type = "glm"; family = "binomial"; link = "probit"
    }
    else if (cmd == "poisson") {
        type = "glm"; family = "poisson"; link = "log"
    }
    else if (cmd == "nbreg") {
        type = "glm"; family = "negative binomial"; link = "log"
    }
    else if (cmd == "glm") {
        type = "glm"
        family = fw__family(fw_es("varfunct") != "" ? fw_es("varfunct") : fw_es("varfuncf"))
        link = fw__link(fw_es("linkt") != "" ? fw_es("linkt") : fw_es("linkf"))
    }
    else if (cmd == "mixed") {
        type = "mixed"; family = "gaussian"; link = "identity"
        title = "Fixed effects"
    }
    else if (cmd == "cox" | cmd == "stcox") {
        type = "survival"
        response = "_t"
    }
    else if (cmd == "ivregress") {
        type = "linear"; family = "gaussian"; link = "identity"
    }
    else if (parametric | cmd == "stcrreg") {
        type = "survival"; response = "_t"
        if (parametric) {
            fw__addstr(M, "distribution", cmd == "ereg" ? "exponential" : (cmd == "gamma" ? "ggamma" : cmd))
            if (!anyof(("hazard","time"),fw_es("frm2"))) fw_error("Unknown streg scale. Check the parameterization.",198)
            fw__addstr(M, "scale", fw_es("frm2"))
        }
        fw__addnum(M, "n_events", fw_e("N_fail"))
        fw__addnum(M, "n_subjects", fw_e("N_sub"))
        fw__addnum(M, "competing_events", fw_e("N_compete"))
    }
    else if (multilevel | cmd == "xtgee") {
        type = multilevel ? "mixed" : "glm"
        family = fw__family(fw_es("family"))
        link = fw__link(fw_es("link"))
        if (multilevel) {
            title = "Fixed effects"
            ng = st_matrix("e(N_g)")
            groups = tokens(fw_es("ivars"))
            if (cols(ng)!=cols(groups)) fw_error("Cannot match group counts to the mixed-model levels.",198)
            for (i=1; i<=cols(ng); i++) fw__addnum(M, "n_groups." + groups[i], ng[i])
        }
        else {
            fw__addnum(M,"n_groups",fw_e("N_g"))
            corr = fw_es("corr")
            if (anyof(tokens("independent exchangeable stationary nonstationary unstructured ar"),corr)) fw__addstr(M,"working_correlation",corr)
        }
    }
    else if (cmd == "xtreg") {
        type = "linear"; family = "gaussian"; link = "identity"
        method = fw_es("model")
        if (!anyof(tokens("fe re be mle pa"),method)) fw_error("Unsupported xtreg estimator. Prepare an aggregate table.",198)
        fw__addstr(M,"estimator",method)
        fw__addnum(M,"n_groups",fw_e("N_g"))
        fw__addnum(M,"within_r2",fw_e("r2_w"))
        fw__addnum(M,"between_r2",fw_e("r2_b"))
        fw__addnum(M,"overall_r2",fw_e("r2_o"))
        fw__addnum(M,"rho",fw_e("rho"))
    }
    else if (cmd == "qreg") fw__addnum(M,"quantile",fw_e("q"))
    else if (cmd == "rreg") {
        type = "linear"; family = "gaussian"; link = "identity"
    }
    else if (cmd == "ologit" | cmd == "oprobit") {
        type = "ordinal"; link = (cmd == "ologit" ? "logit" : "probit")
    }
    else if (cmd == "mlogit") type = "multinomial"
    else if (cmd == "var") {
        // VAR reports per-observation information criteria. Keep those scales.
        response = ""
        main = ""
        fw__addnum(M,"max_lag",fw_e("mlag"))
        fw__addnum(M,"aic",fw_e("aic"))
        fw__addnum(M,"bic",fw_e("sbic"))
        fw__addnum(M,"hqic",fw_e("hqic"))
    }
    else if (cmd == "arima") {
        fw__addnum(M,"max_ar_lag",fw_e("ar_max"))
        fw__addnum(M,"max_ma_lag",fw_e("ma_max"))
        fw__addnum(M,"gaps",fw_e("N_gaps"))
        fw__addnum(M,"sigma",fw_e("sigma"))
    }

    // Coefficient rows. Ancillary parameters, such as tobit's variance or
    // ologit's cutpoints, go in their own table. nbreg's lnalpha and lndelta
    // become the alpha and delta metrics, as R and Python report theta.
    rowsj = J(1, 0, "")
    ancj = J(1, 0, "")
    termj = J(1, 0, .)
    for (j = 1; j <= k; j++) {
        eq = cs[j, 1]
        nm = cs[j, 2]
        if (b[j] == 0 & (se[j] == 0 | missing(se[j]))) continue
        if (fw__is_re_param(eq, nm)) continue
        if (cmd == "nbreg" & anyof(("lnalpha", "lndelta"), eq == "/" ? nm : eq)) continue
        if (cmd == "mixed" & eq != main) continue
        if (multilevel & eq != main) {
            key = (eq == "/" ? nm : eq)
            if (!regexm(key, "^(var|cov)[(]")) fw_error("Unsupported mixed-model parameter structure.",198)
            ancj = ancj, fw__anc_row("/" + key,b[j],se[j],crit)
            continue
        }
        if (cmd == "arima" & (eq == "sigma" | (eq == "/" & nm == "sigma"))) continue
        // Free parameters: the "/" equation, an equation such as var(e.y)
        // with only _cons (tobit in Stata 15 and newer), and tobit's sigma
        // equation in Stata 14.
        freeq = (nm == "_cons" & (regexm(eq, "^(var|cov|sd|corr)[(]") | (cmd == "tobit" & eq == "sigma") | regexm(eq,"^cut[0-9]+$") | (parametric & eq != main)))
        if (eq == "/" | freeq) {
            ancj = ancj, fw__anc_row(eq == "/" ? "/" + nm : "/" + eq, b[j], se[j], crit)
            continue
        }
        term = (nm == "_cons" ? "(Intercept)" : nm)
        if (eq == "/") term = "/" + nm
        else if (eq != "" & eq != main) term = eq + ": " + term
        est = b[j]
        s = se[j]
        if (missing(s) | s <= 0) {
            stat = .; p = .; lo = .; hi = .
            if (s <= 0) s = .
        }
        else {
            stat = est / s
            p = tdist ? 2 * ttail(df_r, abs(stat)) : 2 * normal(-abs(stat))
            lo = est - crit * s
            hi = est + crit * s
        }
        rowsj = rowsj, "[" + fw_json_str(term) + "," + fw_json_num(est) + "," + fw_json_num(s) + "," +
            fw_json_num(stat) + "," + fw_json_num(p) + "," + fw_json_num(lo) + "," + fw_json_num(hi) + "]"
        if (nm != "_cons") termj = termj, j
    }
    coefcols = fw__columns(("term", "estimate", "std_error", "statistic", "p_value", "conf_low", "conf_high"),
        ("string", "number", "number", "number", "number", "number", "number"))
    tables = tables, fw__table(title, "coefficients", coefcols, rowsj)
    if (cols(ancj)) tables = tables, fw__table("Ancillary parameters", "parameters", coefcols, ancj)

    // Fit metrics, under the names R and Python use.
    N = fw_e("N")
    fw__addnum(M, "nobs", N)
    if (cmd == "regress") {
        fw__addnum(M, "df_model", fw_e("df_m"))
        fw__addnum(M, "df_resid", fw_e("df_r"))
        fw__addnum(M, "r.squared", fw_e("r2"))
        fw__addnum(M, "adj.r.squared", fw_e("r2_a"))
        fw__addnum(M, "sigma", fw_e("rmse"))
    }
    else if (anyof(("logit", "logistic", "probit", "poisson", "nbreg"), cmd)) {
        fw__addnum(M, "df_model", fw_e("df_m"))
        fw__addnum(M, "pseudo_rsquared", fw_e("r2_p"))
        fw__addnum(M, "llnull", fw_e("ll_0"))
        if (cmd == "nbreg") {
            fw__addnum(M, "alpha", fw_e("alpha"))
            x = fw__param(b, cs, "lndelta")
            fw__addnum(M, "delta", fw_e("delta") < . ? fw_e("delta") : exp(x))
        }
    }
    else if (cmd == "glm") {
        fw__addnum(M, "df_resid", fw_e("df"))
        fw__addnum(M, "deviance", fw_e("deviance"))
        fw__addnum(M, "dispersion", fw_e("dispers_p"))
    }
    else if (cmd == "mixed") {
        fw__mixed(b, cs, M, tables)
    }
    else if (cmd == "cox" | cmd == "stcox") {
        fw__addnum(M, "n_events", fw_e("N_fail"))
        fw__addnum(M, "df_model", fw_e("df_m"))
    }
    else if (cmd == "tobit") {
        // Stata 15 and newer estimate var(e.y); older releases estimate sigma.
        x = fw__param(b, cs, "var(e." + response + ")")
        fw__addnum(M, "sigma", x < . & x >= 0 ? sqrt(x) : fw__param(b, cs, "sigma"))
    }
    else if (cmd == "ivregress") {
        fw__addnum(M, "df_model", fw_e("df_m"))
        fw__addnum(M, "df_resid", fw_e("df_r"))
        fw__addnum(M, "r.squared", fw_e("r2"))
        fw__addnum(M, "adj.r.squared", fw_e("r2_a"))
        fw__addnum(M, "sigma", fw_e("rmse"))
        fw__addstr(M, "estimator", fw_es("estimator"), "Estimator")
        fw__addstr(M, "instrumented", fw_es("instd"), "Instrumented")
        fw__addstr(M, "instruments", fw_es("insts"), "Instruments")
    }
    ll = fw_e("ll")
    rank = fw_e("rank")
    if (cmd != "var" & ll < . & rank < . & N < . & N > 0) {
        fw__addnum(M, "aic", -2 * ll + 2 * rank)
        fw__addnum(M, "bic", -2 * ll + ln(N) * rank)
    }
    fw__addnum(M, "log_likelihood", ll)
    if (fw_e("converged") < .) M = M, fw__metric("converged", fw_json_bool(fw_e("converged")))
    vt = fw_es("vcetype")
    if (vt == "") vt = fw_es("vce")
    fw__addstr(M, "vcov_type", vt)
    fw__addnum(M, "confidence_level", level / 100)
    M = M, fw__metric("interval_method", fw_json_str(tdist ? "wald-t" : "wald-normal"))
    // The model block.
    mb = "{" + fw_json_str("type") + ":" + fw_json_str(type)
    if (family != "") mb = mb + "," + fw_json_str("family") + ":" + fw_json_str(family)
    if (link != "") mb = mb + "," + fw_json_str("link") + ":" + fw_json_str(link)
    if (response != "" & st_isname(response)) mb = mb + "," + fw_json_str("response") + ":" + fw_json_str(response)
    ex = (type == "survival" ? "Hazard ratio" : fw__exponentiate(family, link))
    if (cmd == "stcrreg") ex = "Subhazard ratio"
    if (parametric & fw_es("frm2") == "time") ex = "Time ratio"
    if (ex != "") mb = mb + "," + fw_json_str("exponentiate") + ":" + fw_json_str(ex)
    mb = mb + "}"

    classes = fw_json_str(cmd)
    if (anyof(tokens("streg stcox logistic melogit meprobit mepoisson"),cmd2) & cmd2 != cmd) classes = fw_json_str(fw_es("cmd2")) + "," + classes
    if (fw_es("prefix") != "") classes = fw_json_str(fw_es("prefix")) + "," + classes

    vars = fw__model_variables(cmd, b, cs, main, termj)
    if (vars != "") fw__addstr(M, "summary_source", "Current data in memory, restricted to the estimation sample", "Variable summaries")
    s = "{" + fw_json_str("schema") + ":" + fw_json_str("framework.artifact/v1") + "," +
        fw_json_str("kind") + ":" + fw_json_str("model") + "," +
        fw_json_str("source") + ":{" + fw_json_str("language") + ":" + fw_json_str("stata") + "," +
        fw_json_str("class") + ":[" + classes + "]}," +
        fw_json_str("model") + ":" + mb + "," +
        fw_json_str("tables") + ":[" + invtokens(tables, ",") + "]," +
        fw_json_str("metrics") + ":[" + invtokens(M, ",") + "]" +
        vars + "}"
    return(s)
}

// Stage the same allowlisted document for the existing delivery backends.
// Derive file and title defaults only after validating the model.
void fw_stage_model(string scalar scratch, real scalar level)
{
    doc = fw_model_json(level)
    A = fw_json_parse(doc)
    dep = fw_get(A, "model.response")
    cmd = fw_es("cmd")
    if (fw_es("cmd2") == "stcox") cmd = "stcox"
    if (fw_es("cmd2") == "streg") cmd = "streg"
    if (fw_es("prefix") == "bayes") cmd = "bayes-" + cmd
    file = scratch + "/" + cmd + (dep == "" ? "" : "-" + dep) + ".json"
    fw_writefile(file, doc)
    st_local("file", file)
    st_local("cmd", cmd)
    st_local("dep", dep)
}

// ---------------------------------------------------------------------------
// Model variables: the variables behind the model and its coefficient terms,
// summarized over the estimation sample e(sample). Never raw rows.
// ---------------------------------------------------------------------------

// One factor of a coefficient name, such as mpg, c.mpg, 1.foreign, 0b.foreign,
// or L.gdp. Sets vname, level ("" for a continuous part), base (a b marker),
// and omitted (an o marker). Returns 0 for a part it cannot read.
real scalar fw__term_part(string scalar part, string scalar vname, string scalar level,
    real scalar base, real scalar omitted)
{
    vname = ""; level = ""; base = 0; omitted = 0
    t = tokens(part, ".")
    if (cols(t) == 0) return(0)
    vname = t[cols(t)]
    if (vname == "." | !st_isname(vname)) return(0)
    for (i = 1; i < cols(t); i++) {
        op = t[i]
        if (op == ".") continue
        if (regexm(op, "^([0-9]+)([bno]*)$")) {
            if (level != "") return(0)
            level = regexs(1)
            flags = regexs(2)
            base = (strpos(flags, "b") & !strpos(flags, "n"))
            if (strpos(flags, "o")) omitted = 1
        }
        else if (op == "c" | op == "co") {
            if (op == "co") omitted = 1
        }
        else if (op == "o") omitted = 1
        // Time-series operators map to the variable they act on.
        else if (!regexm(op, "^([LFDS][0-9]*)+$")) return(0)
    }
    return(1)
}

// Add a variable once, keeping its first role. fac marks a factor variable.
void fw__var_add(string rowvector names, string rowvector roles, real rowvector facs,
    string scalar vname, string scalar role, real scalar fac)
{
    for (i = 1; i <= cols(names); i++) {
        if (names[i] == vname) {
            facs[i] = facs[i] | fac
            return
        }
    }
    names = names, vname
    roles = roles, role
    facs = facs, fac
}

// A value as text: its value label when it has one, else the number.
string scalar fw__level_text(string scalar vname, real scalar x)
{
    lab = st_varvaluelabel(vname)
    if (lab != "") {
        if (st_vlexists(lab)) {
            s = st_vlmap(lab, x)
            if (s != "") return(s)
        }
    }
    return(fw_json_num(x))
}

// Aggregate counts only. Group membership is not a model parameter.
string scalar fw__var_counts(string scalar vname, string scalar touse)
{
    x = st_data(., vname, touse)
    good = select(x, x :< .)
    return("{" + fw_json_str("count") + ":" + fw_json_num(rows(x)) + "," +
        fw_json_str("missing") + ":" + fw_json_num(rows(x)-rows(good)) + "," +
        fw_json_str("distinct") + ":" + fw_json_num(rows(uniqrows(good))) + "}")
}

// The "variables" and "terms" fields, with a leading comma, or "" when the
// estimation sample is unavailable, such as after estimates use.
string scalar fw__model_variables(string scalar cmd, real rowvector b, string matrix cs,
    string scalar main, real rowvector termj)
{
    if (st_nobs() == 0 | fw_es("_estimates_name") != "") return("")
    names = J(1, 0, ""); roles = J(1, 0, ""); facs = J(1, 0, .)
    vname = ""; level = ""; base = 0; omitted = 0
    // Responses first; D.y maps to y. bayesmh names them e(depvars).
    dv = tokens(fw_es("depvar") != "" ? fw_es("depvar") : fw_es("depvars"))
    for (i = 1; i <= cols(dv); i++) {
        if (!fw__term_part(dv[i], vname, level, base, omitted) | level != "") continue
        fw__var_add(names, roles, facs, vname, "response", 0)
    }

    bases = J(1, 0, ""); basevars = J(1, 0, "")
    // Base levels, from the b markers on any coefficient, main effects first.
    for (pass = 1; pass <= 2; pass++) {
        for (j = 1; j <= cols(b); j++) {
            eq = cs[j, 1]
            if (eq == "/" | fw__is_re_param(eq, cs[j, 2])) continue
            pr = tokens(cs[j, 2], "#")
            pr = select(pr, pr :!= "#")
            if ((pass == 1) != (cols(pr) == 1)) continue
            for (q = 1; q <= cols(pr); q++) {
                if (!fw__term_part(pr[q], vname, level, base, omitted)) continue
                if (!base | anyof(basevars, vname)) continue
                basevars = basevars, vname
                bases = bases, level
            }
        }
    }

    // Predictors and terms, from the coefficient table's own rows.
    // Each term's parts as "variable:level" words; level is digits or empty.
    tterm = J(1, 0, ""); tparts = J(1, 0, "")
    for (t = 1; t <= cols(termj); t++) {
        j = termj[t]
        eq = cs[j, 1]
        nm = cs[j, 2]
        term = ((eq != "" & eq != main) ? eq + ": " + nm : nm)
        pr = tokens(nm, "#")
        pr = select(pr, pr :!= "#")
        if (cols(pr) == 0 | cols(pr) > 10) continue
        pv = J(1, cols(pr), ""); pl = J(1, cols(pr), "")
        ok = 1
        for (q = 1; q <= cols(pr); q++) {
            if (!fw__term_part(pr[q], vname, level, base, omitted)) {
                ok = 0
                break
            }
            pv[q] = vname
            pl[q] = vname + ":" + level
        }
        if (!ok) continue
        for (q = 1; q <= cols(pr); q++) {
            fw__var_add(names, roles, facs, pv[q], "predictor", !fw_endswith(pl[q], ":"))
        }
        tterm = tterm, term
        tparts = tparts, invtokens(pl, " ")
    }

    // Grouping factors of multilevel models, then weights and offsets.
    if (cmd == "mixed" | fw_startswith(cmd, "me")) {
        iv = tokens(fw_es("ivars"))
        for (i = 1; i <= cols(iv); i++) {
            if (iv[i] != "_all" & st_isname(iv[i])) fw__var_add(names, roles, facs, iv[i], "group", 1)
        }
    }
    w = strtrim(subinstr(fw_es("wexp"), "=", "", 1))
    if (st_isname(w)) fw__var_add(names, roles, facs, w, "weight", 0)
    off = strtrim(fw_es("offset"))
    if (regexm(off, "^ln[(](.+)[)]$")) off = strtrim(regexs(1))
    if (off != "" & st_isname(off)) fw__var_add(names, roles, facs, off, "offset", 0)

    if (cols(names) == 0) return("")
    touse = st_tempname()
    if (_stata("quietly generate byte " + touse + " = e(sample)", 1)) return("")
    nsample = sum(st_data(., touse))
    if (nsample == 0) {
        st_dropvar(touse)
        return("")
    }

    V = J(1, 0, "")
    kept = J(1, 0, "")
    for (i = 1; i <= cols(names); i++) {
        vname = names[i]
        if (_st_varindex(vname) >= .) continue
        if (!st_isnumvar(vname)) continue
        role = roles[i]
        // A response is categorical when value-labeled or modeled as categories.
        cat = facs[i] | role == "group" | (role == "response" & (st_varvaluelabel(vname) != "" |
            anyof(("mlogit", "ologit", "oprobit", "mprobit"), cmd)))
        summ = fw__var_counts(vname, touse)
        s = "{" + fw_json_str("name") + ":" + fw_json_str(vname) + "," + fw_json_str("role") + ":" + fw_json_str(role) +
            "," + fw_json_str("type") + ":" + fw_json_str(cat ? "categorical" : "number")
        lab = st_varlabel(vname)
        if (lab != "") s = s + "," + fw_json_str("label") + ":" + fw_json_str(lab)
        if (cat & role != "group") {
            x = st_data(., vname, touse)
            vals = uniqrows(select(x, x :< .))
            lv = J(1, rows(vals), "")
            for (l=1; l<=rows(vals); l++) lv[l] = fw_json_str(fw__level_text(vname, vals[l]))
            if (rows(vals)) s = s + "," + fw_json_str("levels") + ":[" + invtokens(lv, ",") + "]"
        }
        if (cat & role == "predictor") {
            for (l = 1; l <= cols(basevars); l++) {
                if (basevars[l] == vname) {
                    s = s + "," + fw_json_str("reference") + ":" + fw_json_str(fw__level_text(vname, strtoreal(bases[l])))
                    break
                }
            }
        }
        V = V, s + "," + fw_json_str("summary") + ":" + summ + "}"
        kept = kept, vname
    }
    st_dropvar(touse)
    if (cols(V) == 0) return("")

    // Terms whose variables are all listed.
    T = J(1, 0, "")
    for (t = 1; t <= cols(tterm); t++) {
        pw = tokens(tparts[t])
        P = J(1, 0, "")
        for (q = 1; q <= cols(pw); q++) {
            c = strpos(pw[q], ":")
            vname = substr(pw[q], 1, c - 1)
            level = substr(pw[q], c + 1, .)
            if (!anyof(kept, vname)) break
            p = "{" + fw_json_str("variable") + ":" + fw_json_str(vname)
            if (level != "") p = p + "," + fw_json_str("level") + ":" + fw_json_str(fw__level_text(vname, strtoreal(level)))
            P = P, p + "}"
        }
        if (cols(P) < cols(pw)) continue
        T = T, "{" + fw_json_str("term") + ":" + fw_json_str(tterm[t]) + "," + fw_json_str("parts") + ":[" + invtokens(P, ",") + "]}"
    }
    // Stata retains a sample mask, not a snapshot of fitted values.
    if (c("changed")) printf("{txt}Note: variable summaries use current data in memory. Values may have changed since estimation.\n")
    s = "," + fw_json_str("variables") + ":[" + invtokens(V, ",") + "]"
    if (cols(T)) s = s + "," + fw_json_str("terms") + ":[" + invtokens(T, ",") + "]"
    return(s)
}

// A row of the ancillary table. Stata reports no test for variances,
// covariances, correlations, cutpoints, and sigma, and gives variances, standard
// deviations, and correlations a transformed interval, as here.
string scalar fw__anc_row(string scalar term, real scalar est, real scalar s_in, real scalar crit)
{
    s = s_in
    stat = .; p = .; lo = .; hi = .
    nm = substr(term, 2, .)
    notest = (regexm(nm, "^(var|cov|sd|corr)[(]") | regexm(nm, "^cut[0-9]+$") | nm == "sigma")
    if (missing(s) | s <= 0) {
        if (s <= 0) s = .
    }
    else if ((fw_startswith(nm, "var(") | fw_startswith(nm, "sd(")) & est > 0) {
        lo = exp(ln(est) - crit * s / est)
        hi = exp(ln(est) + crit * s / est)
    }
    else if (fw_startswith(nm, "corr(") & abs(est) < 1) {
        lo = tanh(atanh(est) - crit * s / (1 - est^2))
        hi = tanh(atanh(est) + crit * s / (1 - est^2))
    }
    else {
        lo = est - crit * s
        hi = est + crit * s
    }
    if (!notest & s < .) {
        stat = est / s
        df_r = fw_e("df_r")
        p = (df_r < . & df_r > 0) ? 2 * ttail(df_r, abs(stat)) : 2 * normal(-abs(stat))
    }
    return("[" + fw_json_str(term) + "," + fw_json_num(est) + "," + fw_json_num(s) + "," +
        fw_json_num(stat) + "," + fw_json_num(p) + "," + fw_json_num(lo) + "," + fw_json_num(hi) + "]")
}

// Random effects for mixed: rebuilt from the log standard deviations and
// hyperbolic-arctangent correlations Stata estimates.
void fw__mixed(real rowvector b, string matrix cs, string rowvector M, string rowvector tables)
{
    ivars = tokens(fw_es("ivars"))
    revars = tokens(fw_es("revars"))
    vartypes = tokens(fw_es("vartypes"))
    // e(redim) is a macro in current Stata; older releases stored a matrix.
    redim = strtoreal(tokens(fw_es("redim")))
    if (cols(redim) == 0) redim = st_matrix("e(redim)")
    Ng = st_matrix("e(N_g)")
    L = cols(ivars)
    rows_re = J(1, 0, "")
    any_corr = 0
    ok = 1
    rs = fw_es("rstructure")
    if (rs != "" & strlower(rs) != "independent") ok = 0
    offset = 0
    // e(ivars) has one entry per random-effects equation, and a level with
    // several equations (|| school: x, nocons || school: z, nocons) repeats
    // its name. Stata numbers parameters by level and equation within the
    // level (lns<level>_<equation>_<component>), and e(N_g) has one entry
    // per level.
    lev = 0
    eq = 0
    for (l = 1; l <= L; l++) {
        dim = (cols(redim) >= l ? redim[l] : 1)
        vt = strlower(cols(vartypes) >= l ? vartypes[l] : "independent")
        comps = (offset + dim <= cols(revars) ? revars[|offset + 1 \ offset + dim|] : J(1, dim, "_cons"))
        offset = offset + dim
        g = ivars[l]
        if (l == 1 | g != ivars[max((l - 1, 1))]) {
            lev++
            eq = 1
            if (cols(Ng) >= lev) fw__addnum(M, "n_groups." + g, Ng[lev])
        }
        else eq++
        pre = strofreal(lev) + "_" + strofreal(eq) + "_"
        if (!anyof(("independent", "identity", "exchangeable", "unstructured"), vt)) {
            ok = 0
            continue
        }
        sds = J(1, dim, .)
        for (c = 1; c <= dim; c++) {
            // Stata names these lns<level>_<equation>_<component>.
            name = "lns" + pre + strofreal(vt == "identity" | vt == "exchangeable" ? 1 : c)
            x = fw__param(b, cs, name)
            sds[c] = exp(x)
            term = (comps[c] == "_cons" ? "(Intercept)" : comps[c])
            rows_re = rows_re, "[" + fw_json_str(g) + "," + fw_json_str(term) + "," +
                fw_json_num(exp(2 * x)) + "," + fw_json_num(exp(x)) + ",null]"
        }
        if (vt == "exchangeable" | vt == "unstructured") {
            for (c = 1; c <= dim; c++) {
                for (e = c + 1; e <= dim; e++) {
                    // atr<level>_<equation>_<c>_<d>; exchangeable has one shared parameter.
                    if (vt == "exchangeable") x = fw__param_prefix(b, cs, "atr" + pre)
                    else x = fw__param(b, cs, "atr" + pre + strofreal(c) + "_" + strofreal(e))
                    if (missing(x)) continue
                    t1 = (comps[c] == "_cons" ? "(Intercept)" : comps[c])
                    t2 = (comps[e] == "_cons" ? "(Intercept)" : comps[e])
                    rows_re = rows_re, "[" + fw_json_str(g) + "," + fw_json_str(t1 + ", " + t2) + ",null,null," +
                        fw_json_num(tanh(x)) + "]"
                    any_corr = 1
                }
            }
        }
    }
    x = fw__param(b, cs, "lnsig_e")
    if (!missing(x)) {
        rows_re = rows_re, "[" + fw_json_str("Residual") + "," + fw_json_str("") + "," +
            fw_json_num(exp(2 * x)) + "," + fw_json_num(exp(x)) + ",null]"
        fw__addnum(M, "sigma", exp(x))
    }
    M = M, fw__metric("reml", fw_json_bool(strupper(fw_es("method")) == "REML"))
    if (!ok) {
        fw_error("Unsupported mixed-model covariance or residual structure. Prepare a summary table explicitly.",198)
    }
    if (!any_corr) {
        // Drop the all-null correlation column, as R and Python do.
        for (i = 1; i <= cols(rows_re); i++) rows_re[i] = substr(rows_re[i], 1, strlen(rows_re[i]) - 6) + "]"
        cols_re = fw__columns(("group", "term", "variance", "std_dev"), ("string", "string", "number", "number"))
    }
    else {
        cols_re = fw__columns(("group", "term", "variance", "std_dev", "correlation"),
            ("string", "string", "number", "number", "number"))
    }
    tables = tables, fw__table("Random effects", "random_effects", cols_re, rows_re)
}


// ---------------------------------------------------------------------------
// Bayesian models: bayesmh, and the bayes prefix (Stata 15 and newer).
// Columns summarize the posterior draws: mean, SD, and credible interval.
// Ratios summarize the exponentiated draws, through bayesstats summary.
// ---------------------------------------------------------------------------

real scalar fw__is_bayes() return(fw_es("cmd") == "bayesmh" | fw_es("prefix") == "bayes")

// Type, family, and link from the command under bayes:, or bayesmh's likelihood.
void fw__bayes_kind(string scalar cmd, string scalar lik, string scalar type,
    string scalar family, string scalar link)
{
    type = "other"; family = ""; link = ""
    c = (cmd == "bayesmh" ? "" : cmd)
    l = strlower(lik)
    if (c == "regress" | (c == "" & regexm(l, "^normal"))) {
        type = "linear"; family = "gaussian"; link = "identity"
    }
    else if (anyof(("logit", "logistic"), c) | (c == "" & regexm(l, "^(logit|logistic|binlogit)"))) {
        type = "glm"; family = "binomial"; link = "logit"
    }
    else if (c == "probit" | (c == "" & regexm(l, "^(probit|binprobit)"))) {
        type = "glm"; family = "binomial"; link = "probit"
    }
    else if (c == "cloglog" | (c == "" & regexm(l, "^(cloglog|bincloglog)"))) {
        type = "glm"; family = "binomial"; link = "cloglog"
    }
    else if (c == "poisson" | (c == "" & regexm(l, "^poisson"))) {
        type = "glm"; family = "poisson"; link = "log"
    }
    else if (c == "nbreg") {
        type = "glm"; family = "negative binomial"; link = "log"
    }
    else if (c == "glm") {
        type = "glm"
        family = fw__family(fw_es("varfunct") != "" ? fw_es("varfunct") : fw_es("varfuncf"))
        link = fw__link(fw_es("linkt") != "" ? fw_es("linkt") : fw_es("linkf"))
        if (family == "") type = "other"
    }
    else if (c == "ologit" | (c == "" & regexm(l, "^ologit"))) {
        type = "ordinal"; link = "logit"
    }
    else if (c == "oprobit" | (c == "" & regexm(l, "^oprobit"))) {
        type = "ordinal"; link = "probit"
    }
    else if (c == "mlogit") type = "multinomial"
    else if (c == "mixed") {
        type = "mixed"; family = "gaussian"; link = "identity"
    }
    else if (c == "melogit") {
        type = "mixed"; family = "binomial"; link = "logit"
    }
    else if (c == "meprobit") {
        type = "mixed"; family = "binomial"; link = "probit"
    }
    else if (c == "mepoisson") {
        type = "mixed"; family = "poisson"; link = "log"
    }
    else if (c == "streg") type = "survival"
}

// A parameter as bayesstats names it: {eq:name}, or {name} for a scalar.
string scalar fw__bayes_ref(string scalar eq, string scalar nm)
{
    return("{" + (eq == "" | eq == "/" ? "" : eq + ":") + nm + "}")
}

// Posterior summaries of parameters or of their exponents, one row per
// reference: mean, SD, MCSE, median, lower, upper. No rows when bayesstats
// cannot compute them, such as after the simulation file is gone.
real matrix fw__bayes_summary(string rowvector refs, real scalar level, real scalar hpd,
    real scalar expo)
{
    if (cols(refs) == 0) return(J(0, 6, .))
    s = ""
    for (i = 1; i <= cols(refs); i++) {
        s = s + " (fw" + strofreal(i) + ": " + (expo ? "exp(" + refs[i] + ")" : refs[i]) + ")"
    }
    s = "quietly bayesstats summary" + s + ", clevel(" + strofreal(level) + ")" + (hpd ? " hpd" : "")
    if (_stata(s, 1)) return(J(0, 6, .))
    R = st_matrix("r(summary)")
    if (rows(R) != cols(refs) | cols(R) < 6) return(J(0, 6, .))
    return(R)
}

// One value per parameter, matched by eq:name against a stripe of the same
// parameters; by position when the stripe does not name them.
real rowvector fw__bayes_match(real matrix X, string matrix xs, string matrix cs)
{
    k = rows(cs)
    out = J(1, k, .)
    x = vec(X)'
    if (cols(x) == 0) return(out)
    for (j = 1; j <= k; j++) {
        for (i = 1; i <= rows(xs); i++) {
            if (xs[i, 2] == cs[j, 2] & (xs[i, 1] == cs[j, 1] |
                (anyof(("", "_", "/"), xs[i, 1]) & anyof(("", "_", "/"), cs[j, 1])))) {
                out[j] = x[i]
                break
            }
        }
    }
    if (allof(out, .) & cols(x) == k) out = x
    return(out)
}

// R-hat for each parameter from bayesstats grubin, which needs two or more
// chains (Stata 16 and newer). Missing otherwise.
real rowvector fw__bayes_rhat(string matrix cs, real scalar nchains)
{
    out = J(1, rows(cs), .)
    if (nchains < 2 | c("stata_version") < 16) return(out)
    // The package runs under version 14, which hides multi-chain results; this only runs on 16+
    if (_stata("version 16: quietly bayesstats grubin", 1)) return(out)
    R = st_matrix("r(Rc)")
    if (rows(R) == 0) return(out)
    xs = (rows(R) == 1 ? st_matrixcolstripe("r(Rc)") : st_matrixrowstripe("r(Rc)"))
    return(fw__bayes_match(R, xs, cs))
}

string scalar fw__bayes_json(real scalar level_in)
{
    prefix = (fw_es("prefix") == "bayes")
    cmd = fw_es("cmd")
    lik = fw_es("likelihood")
    mean = st_matrix("e(mean)")
    if (cols(mean) == 0) fw_error(cmd + " left no posterior means e(mean) to publish.", 301)
    k = cols(mean)
    sd = st_matrix("e(sd)")
    // Stata 14 leaves the equation off e(mean)'s stripe for a single
    // equation; e(sd) keeps it.
    cs = (cols(sd) == k ? st_matrixcolstripe("e(sd)") : st_matrixcolstripe("e(mean)"))
    cri = st_matrix("e(cri)")
    ess = st_matrix("e(ess)")
    clevel = fw_e("clevel")
    if (missing(clevel)) clevel = 95
    hpd = (fw_e("hpd") == 1)
    // The credible level the model was fit with, unless level() asks for another.
    level = (level_in == c("level") ? clevel : level_in)
    nch = fw_e("nchains")
    if (missing(nch) | nch < 1) nch = 1
    dv = tokens(fw_es("depvar") != "" ? fw_es("depvar") : fw_es("depvars"))
    response = (cols(dv) ? dv[1] : "")
    type = ""; family = ""; link = ""
    fw__bayes_kind(cmd, lik, type, family, link)
    ex = fw__exponentiate(family, link)
    if (type == "ordinal") ex = (link == "logit" ? "Odds ratio" : "")
    if (type == "multinomial") ex = "Odds ratio"
    if (type == "other" | type == "survival") fw_error("Unsupported Bayesian likelihood. Prepare a reviewed posterior summary.",198)

    if (any(strpos(cs,"[") :> 0) | any(strpos(cs,"]") :> 0)) {
        fw_error("Indexed posterior parameters are unsupported. Prepare an aggregate summary without subject effects.",198)
    }
    // R-hat first: the bayesstats calls below replace r().
    rhat = fw__bayes_rhat(cs, nch)

    refs = J(1, k, "")
    for (j = 1; j <= k; j++) refs[j] = fw__bayes_ref(cs[j, 1], cs[j, 2])
    lo = J(1, k, .); hi = J(1, k, .)
    if (level == clevel & cols(cri) == k & rows(cri) == 2 & cols(sd) == k) {
        lo = cri[1, .]; hi = cri[2, .]
    }
    else {
        S = fw__bayes_summary(refs, level, hpd, 0)
        if (rows(S) == 0) fw_error("bayesstats summary could not compute " + strofreal(level) +
            "% credible intervals. The simulation results may be gone; refit the model, or publish at level(" +
            strofreal(clevel) + ").", 498)
        mean = S[., 1]'; sd = S[., 2]'; lo = S[., 5]'; hi = S[., 6]'
    }
    if (cols(sd) != k) sd = J(1, k, .)
    essv = (cols(ess) == k ? ess[1, .] : J(1, k, .))

    // The main equation is the first with a name; scalar parameters such as
    // {var} or {sigma2} go in their own table. Random effects such as
    // {U0[id]} are left out, as Stata's own table leaves them out.
    main = ""
    for (j = 1; j <= k; j++) {
        if (!anyof(("", "_", "/"), cs[j, 1])) {
            main = cs[j, 1]
            break
        }
    }
    if (type == "multinomial") main = ""
    coefj = J(1, 0, .); ancj = J(1, 0, .); termj = J(1, 0, .); ratioj = J(1, 0, .)
    terms = J(1, k, "")
    for (j = 1; j <= k; j++) {
        eq = cs[j, 1]
        nm = cs[j, 2]
        if (strpos(eq, "[") | strpos(nm, "[")) continue
        if (anyof(("", "_", "/"), eq)) {
            terms[j] = nm
            ancj = ancj, j
            continue
        }
        terms[j] = (nm == "_cons" ? "(Intercept)" : nm)
        if (eq != main) terms[j] = eq + ": " + terms[j]
        coefj = coefj, j
        // Cutpoints, such as ologit's {y:_cut1}, are thresholds, not effects.
        cut = regexm(nm, "^_?cut[0-9]+$")
        if (nm != "_cons" & !cut) termj = termj, j
        if (ex != "" & nm != "_cons" & !cut & (eq == main | type == "multinomial")) ratioj = ratioj, j
    }

    // Ratios from the exponentiated draws, never the exponent of the summaries.
    ratio = J(k, 4, .)
    hasratio = 0
    if (cols(ratioj)) {
        R = fw__bayes_summary(refs[ratioj], level, hpd, 1)
        if (rows(R)) {
            hasratio = 1
            for (i = 1; i <= cols(ratioj); i++) ratio[ratioj[i], .] = (R[i, 1], R[i, 2], R[i, 5], R[i, 6])
        }
        else printf("{txt}Note: bayesstats could not summarize the exponentiated draws. The model publishes on the model scale only.\n")
    }

    names = ("term", "estimate", "std_error", "conf_low", "conf_high")
    hasrhat = !allof(rhat, .)
    hasess = !allof(essv, .)
    if (hasrhat) names = names, "rhat"
    if (hasess) names = names, "ess_bulk"
    ancnames = names
    if (hasratio) names = names, ("ratio_estimate", "ratio_std_error", "ratio_conf_low", "ratio_conf_high")
    tables = J(1, 0, "")
    for (pass = 1; pass <= 2; pass++) {
        idx = (pass == 1 ? coefj : ancj)
        // A model with only scalar parameters, such as bayesmh y = ({mu}),
        // has no coefficients table.
        if (cols(idx) == 0) continue
        rr = J(1, 0, "")
        for (i = 1; i <= cols(idx); i++) {
            j = idx[i]
            r = "[" + fw_json_str(terms[j]) + "," + fw_json_num(mean[j]) + "," + fw_json_num(sd[j]) + "," +
                fw_json_num(lo[j]) + "," + fw_json_num(hi[j])
            if (hasrhat) r = r + "," + fw_json_num(rhat[j])
            if (hasess) r = r + "," + fw_json_num(essv[j])
            if (pass == 1 & hasratio) {
                for (q = 1; q <= 4; q++) r = r + "," + fw_json_num(ratio[j, q])
            }
            rr = rr, r + "]"
        }
        nn = (pass == 1 ? names : ancnames)
        tt = J(1, cols(nn), "number")
        tt[1] = "string"
        if (pass == 1) tables = tables, fw__table(type == "mixed" ? "Fixed effects" : "Coefficients", "coefficients", fw__columns(nn, tt), rr)
        else tables = tables, fw__table("Parameters", "parameters", fw__columns(nn, tt), rr)
    }
    // Metrics. Stata's e(mcmcsize) already counts every chain; e(burnin) is per chain.
    M = J(1, 0, "")
    fw__addnum(M, "nobs", fw_e("N"))
    fw__addnum(M, "confidence_level", level / 100)
    M = M, fw__metric("interval_method", fw_json_str(hpd ? "HDI" : "Equal-tailed"))
    fw__addnum(M, "chains", nch)
    mcmc = fw_e("mcmcsize")
    if (mcmc < .) fw__addnum(M, "draws", mcmc)
    fw__addnum(M, "warmup", fw_e("burnin"))
    th = fw_e("thinning")
    if (th < . & th > 1) M = M, fw__metric("thinning", fw_json_num(th), "Thinning interval")
    sampler = fw_es("method")
    if (regexm(sampler, "^(.*[^ ]) +sampling$")) sampler = regexs(1)
    if (anyof(("Metropolis-Hastings","Gibbs","Adaptive Metropolis-Hastings","Random-walk Metropolis-Hastings"), sampler)) fw__addstr(M, "sampler", sampler, "Sampler")
    x = fw_e("arate")
    if (x < .) M = M, fw__metric("acceptance_rate", fw_json_num(x), nch > 1 ? "Average acceptance rate" : "Acceptance rate")
    x = fw_e("eff_min")
    if (x < .) M = M, fw__metric("efficiency_min", fw_json_num(x), "Efficiency: minimum")
    x = fw_e("eff_avg")
    if (x < .) M = M, fw__metric("efficiency_avg", fw_json_num(x), "Efficiency: average")
    x = fw_e("eff_max")
    if (x < .) M = M, fw__metric("efficiency_max", fw_json_num(x), "Efficiency: maximum")
    x = fw_e("Rc_max")
    if (x < .) M = M, fw__metric("rhat_max", fw_json_num(x), "Maximum Gelman–Rubin Rc")
    x = fw_e("dic")
    if (x < .) M = M, fw__metric("dic", fw_json_num(x), "DIC")
    x = fw_e("lml_lm")
    if (x < .) M = M, fw__metric("log_marginal_likelihood", fw_json_num(x), "Log marginal likelihood")
    mb = "{" + fw_json_str("type") + ":" + fw_json_str(type)
    if (family != "") mb = mb + "," + fw_json_str("family") + ":" + fw_json_str(family)
    if (link != "") mb = mb + "," + fw_json_str("link") + ":" + fw_json_str(link)
    if (response != "" & st_isname(response)) mb = mb + "," + fw_json_str("response") + ":" + fw_json_str(response)
    if (ex != "") mb = mb + "," + fw_json_str("exponentiate") + ":" + fw_json_str(ex)
    mb = mb + "," + fw_json_str("inference") + ":" + fw_json_str("bayesian") + "}"

    classes = fw_json_str(cmd)
    if (prefix) classes = fw_json_str("bayes") + "," + classes

    // Variables and terms. Base levels are in e(parnames), not e(mean).
    csv = cs
    pn = tokens(fw_es("parnames"))
    for (i = 1; i <= cols(pn); i++) {
        c = strpos(pn[i], ":")
        if (!c) continue
        if (!regexm(substr(pn[i], c + 1, .), "(^|#)[0-9]+b[.]")) continue
        csv = csv \ (substr(pn[i], 1, c - 1), substr(pn[i], c + 1, .))
    }
    vcmd = (prefix ? cmd : (type == "ordinal" ? "ologit" : "bayesmh"))
    vars = fw__model_variables(vcmd, J(1, rows(csv), 0), csv, main, termj)
    if (vars != "") fw__addstr(M, "summary_source", "Current data in memory, restricted to the estimation sample", "Variable summaries")

    s = "{" + fw_json_str("schema") + ":" + fw_json_str("framework.artifact/v1") + "," +
        fw_json_str("kind") + ":" + fw_json_str("model") + "," +
        fw_json_str("source") + ":{" + fw_json_str("language") + ":" + fw_json_str("stata") + "," +
        fw_json_str("class") + ":[" + classes + "]}," +
        fw_json_str("model") + ":" + mb + "," +
        fw_json_str("tables") + ":[" + invtokens(tables, ",") + "]," +
        fw_json_str("metrics") + ":[" + invtokens(M, ",") + "]" + vars + "}"
    return(s)
}

end
