* Local object sharing. No destination, Cloud config, or publishing calls.
local here `"`c(pwd)'"'
t_tmpdir
quietly cd `"`r(dir)'"'

t_begin results: ROC works even on first call and outputs just five statistics
capture noisily {
    sysuse auto, clear
    quietly roctab foreign mpg
    local area = r(area)
    fw_result roc, saving(auc.csv)
    mata: assert(rows(fw_readlines("auc.csv"))==2)
    mata: assert(reldif(strtoreal(tokens(fw_readlines("auc.csv")[2],",")[3]),strtoreal(st_local("area")))<1e-12)
}
t_end `=_rc'

t_begin results: unweighted KM grid, original strata, log-rank and PH tests
capture noisily {
    sysuse cancer, clear
    generate double duration = studytime + .1234567
    generate long group = drug + 8937000
    label variable group "Treatment"
    label define arm 8937001 "Drug A" 8937002 "Drug B" 8937003 "Drug C"
    label values group arm
    stset duration, failure(died)
    quietly datasignature
    local before `"`r(datasignature)'"'
    fw_result km, times(0 6 12 18) by(group) saving(curve.csv)
    quietly datasignature
    assert "`before'" == "`r(datasignature)'"
    mata: lines = fw_readlines("curve.csv")
    mata: assert(rows(lines)==13 & lines[2]=="8937001,Drug A,0,20,1")
    mata: assert(!strpos(fw_readfile("curve.csv"),".1234567"))
    quietly sts generate expected = s, by(group)
    quietly summarize expected if drug==1 & _t<=12, meanonly
    mata: assert(strtoreal(tokens(lines[4],",")[9])==st_numscalar("r(min)"))
    quietly sts test group
    local chi = r(chi2)
    fw_result test, saving(logrank.csv)
    mata: assert(reldif(strtoreal(tokens(fw_readlines("logrank.csv")[2],",")[1]),strtoreal(st_local("chi")))<1e-12)
    quietly stcox age i.drug
    quietly estat phtest
    fw_result test, saving(ph.csv)
    fw_result model, saving(cox.json)
    mata: fw_stage_model(pwd(),95)
    mata: assert(fw_readfile("cox.json")==fw_readfile("stcox-_t.json"))
    mata: assert(!strpos(fw_readfile("cox.json"),"1234567"))
    gen long subject = _n
    quietly stset duration, failure(died) id(subject)
    capture fw_result km, times(5 10) saving(unsafe.csv)
    assert _rc==198
    capture confirm file unsafe.csv
    assert _rc!=0
}
t_end `=_rc'

t_begin results: exact KM steps include ties, censoring, singleton strata and full precision
capture noisily {
    clear
    input double time byte fail int arm
    0.00000001234029384756123 1 91
    2.375 0 91
    2.375 1 91
    4 1 91
    1.25 1 107
    end
    quietly stset time, failure(fail)
    quietly sts generate expected=s, by(arm)
    fw_result km, by(arm) saving(steps.csv)
    mata: L=fw_readlines("steps.csv")
    mata: assert(rows(L)==5 & L[5]=="107,1.25,1,0")
    mata: assert(strtoreal(tokens(L[2],",")[3])==st_data(1,"time"))
    mata: assert(strtoreal(tokens(L[3],",")[7])==st_data(2,"expected"))
    mata: assert(tokens(L[3],",")[5]=="3")
    gen str12 cohort = cond(arm==91,"A, trial","B")
    fw_result km, by(cohort) saving(strings.csv)
    mata: assert(strpos(fw_readlines("strings.csv")[2],fw_dq()+"A, trial"+fw_dq()+",")==1)
    fw_result km, times(0(1)25) saving(grid.csv)
    mata: assert(rows(fw_readlines("grid.csv"))==27)
    gen double actual = cond(arm==107,1,.)
    fw_result errors, pair(actual time) saving(single.csv)
    mata: assert(fw_readlines("single.csv")[2]=="1,0.25,0.25")
}
t_end `=_rc'

t_begin results: parametric survival distinguishes time and hazard, competing events counted
capture noisily {
    sysuse cancer, clear
    generate event = cond(died==1 & drug==2,2,died)
    quietly stset studytime, failure(event==1)
    quietly streg age, distribution(weibull)
    fw_result model, saving(weibull.json)
    mata: A = fw_json_read("weibull.json")
    mata: assert(fw_get(A,"model.exponentiate")=="Hazard ratio" & fw_get(A,"tables.1.role")=="parameters")
    mata: assert(reldif(strtoreal(fw_get(A,"tables.0.rows.0.1")),st_matrix("e(b)")[1,1])<1e-12)
    quietly streg age, distribution(lognormal)
    fw_result model, saving(aft.json)
    mata: assert(fw_get(fw_json_read("aft.json"),"model.exponentiate")=="Time ratio")
    foreach dist in exponential gompertz llogistic ggamma {
        quietly streg age, distribution(`dist')
        fw_result model, saving(`dist'.json)
        mata: assert(fw_get(fw_json_read(st_local("dist")+".json"),"model.type")=="survival")
    }
    quietly stcrreg age, compete(event==2)
    fw_result model, saving(cr.json)
    mata: A = fw_json_read("cr.json")
    mata: assert(fw_get(A,"model.exponentiate")=="Subhazard ratio")
    mata: assert(strpos(fw_readfile("cr.json"),"competing_events"))
}
t_end `=_rc'

t_begin results: comparison preserves model names, Wald and contrast estimates agree
capture noisily {
    sysuse auto, clear
    quietly regress price mpg
    estimates store DO_NOT_EXPORT1
    quietly regress price mpg weight, vce(robust)
    estimates store DO_NOT_EXPORT2
    quietly estimates stats DO_NOT_EXPORT1 DO_NOT_EXPORT2
    matrix wanted = r(S)
    fw_result compare, saving(compare.csv)
    mata: assert(tokens(fw_readlines("compare.csv")[2],",")[1]=="DO_NOT_EXPORT1" & tokens(fw_readlines("compare.csv")[3],",")[1]=="DO_NOT_EXPORT2")
    mata: assert(strtoreal(tokens(fw_readlines("compare.csv")[3],",")[11])==st_matrix("wanted")[2,5])
    quietly test mpg
    local f = r(F)
    fw_result test, saving(wald.csv)
    mata: assert(reldif(strtoreal(tokens(fw_readlines("wald.csv")[2],",")[1]),strtoreal(st_local("f")))<1e-12)
    quietly lincom mpg + weight
    local b = r(estimate)
    fw_result lincom, level(90) saving(contrast.csv)
    mata: assert(reldif(strtoreal(tokens(fw_readlines("contrast.csv")[2],",")[1]),strtoreal(st_local("b")))<1e-12)
    quietly regress price mpg weight
    quietly lrtest DO_NOT_EXPORT1 .
    fw_result test, saving(lr.csv)
    estimates drop DO_NOT_EXPORT1 DO_NOT_EXPORT2
    quietly ttest mpg, by(foreign)
    fw_result ttest, saving(ttest.csv)
}
t_end `=_rc'

t_begin results: mixed, generalized mixed, panel and GEE keep identifiers local
capture noisily {
    clear
    set seed 1719
    set obs 240
    gen long subject = 8937000 + ceil(_n/8)
    label variable subject "Study group"
    label define patient 8937001 "SENSITIVE_LEVEL"
    label values subject patient
    gen x = rnormal()
    gen double y = x + sin(subject)*2 + rnormal()
    gen byte outcome = y>0
    gen str20 note = "DO_NOT_EXPORT"
    quietly mixed y x if note=="DO_NOT_EXPORT" || subject:
    fw_result model, saving(mixed.json)
    mata: A = fw_json_read("mixed.json")
    mata: assert(fw_get(A,"variables.2.summary.distinct")=="30" & fw_get(A,"tables.1.role")=="random_effects")
    mata: assert(fw_get(A,"variables.2.label")=="Study group")
    quietly melogit outcome x || subject:, intpoints(5)
    fw_result model, saving(me.json)
    mata: A = fw_json_read("me.json")
    mata: assert(fw_get(A,"model.type")=="mixed" & fw_get(A,"tables.0.row_count")=="2")
    mata: assert(reldif(strtoreal(fw_get(A,"tables.1.rows.0.1")),st_matrix("e(b)")[1,3])<1e-12)
    mata: assert(fw_get(A,"tables.1.rows.0.0")=="/"+st_matrixcolstripe("e(b)")[3,1])
    mata: assert(strpos(fw_readfile("me.json"),"n_groups.subject"))
    quietly meprobit outcome x || subject:, intpoints(5)
    fw_result model, saving(probit.json)
    quietly mepoisson outcome x || subject:, intpoints(5)
    fw_result model, saving(poisson.json)
    quietly xtset subject
    quietly xtreg y x, fe
    fw_result model, saving(panel.json)
    quietly xtgee y x, corr(exchangeable)
    fw_result model, saving(gee.json)
    mata: assert(strpos(fw_readfile("gee.json"),"exchangeable"))
    foreach f in mixed me probit poisson panel gee {
        mata: doc = fw_readfile(st_local("f")+".json")
        mata: assert(!strpos(doc,"893700") & !strpos(doc,"DO_NOT_EXPORT") & !strpos(doc,"SENSITIVE_LEVEL"))
        mata: assert(!strpos(doc,"cmdline") & !strpos(doc,fw_json_str("command")) & !strpos(doc,".dta"))
    }
}
t_end `=_rc'

t_begin results: average derivatives, classification, prediction errors and PCA omit individual scores
capture noisily {
    sysuse auto, clear
    quietly logit foreign mpg weight
    quietly estat classification
    local acc = r(P_corr)
    fw_result classification, saving(class.csv)
    mata: assert(reldif(strtoreal(tokens(fw_readlines("class.csv")[2],",")[1]),strtoreal(st_local("acc")))<1e-12)
    quietly margins, dydx(mpg weight)
    matrix mt = r(table)
    fw_result margins, saving(effects.csv)
    mata: assert(strtoreal(tokens(fw_readlines("effects.csv")[2],",")[3])==st_matrix("mt")[1,1])
    mata: assert(tokens(fw_readlines("effects.csv")[2],",")[1]=="mpg" & tokens(fw_readlines("effects.csv")[3],",")[1]=="weight")
    quietly margins, at(mpg=15)
    capture fw_result margins, saving(unsafe.csv)
    assert _rc==198
    predict double score, pr
    generate double err2 = (score-foreign)^2
    quietly summarize err2
    local rmse = sqrt(r(mean))
    fw_result errors, pair(foreign score) saving(errors.csv)
    mata: assert(rows(fw_readlines("errors.csv"))==2 & !strpos(fw_readfile("errors.csv"),"score"))
    mata: assert(reldif(strtoreal(tokens(fw_readlines("errors.csv")[2],",")[5]),strtoreal(st_local("rmse")))<1e-12)
    quietly pca price mpg weight
    fw_result pca, saving(pca.csv)
    mata: assert(rows(fw_readlines("pca.csv"))==4 & !strpos(fw_readfile("pca.csv"),"price"))
}
t_end `=_rc'

t_begin results: robust and ordinal regressions, keep labels without paths or individual values
capture noisily {
    sysuse auto, clear
    label variable mpg "Fuel economy"
    label define category 1 "SENSITIVE_LEVEL" 2 "SENSITIVE_LEVEL_2"
    label values rep78 category
    save "DO_NOT_EXPORT.dta"
    quietly rreg price mpg
    fw_result model, saving(robust.json)
    quietly oprobit rep78 mpg
    fw_result model, saving(oprobit.json)
    quietly ologit rep78 mpg
    fw_result model, saving(ordinal.json)
    mata: assert(fw_get(fw_json_read("ordinal.json"),"tables.1.row_count")=="4")
    quietly mlogit rep78 mpg
    fw_result model, saving(multi.json)
    mata: A = fw_json_read("multi.json")
    mata: assert(fw_get(A,"tables.0.rows.0.0")==st_matrixcolstripe("e(b)")[1,1]+": mpg")
    mata: assert(fw_get(A,"variables.0.levels.0")=="SENSITIVE_LEVEL")
    quietly regress price mpg if make!="DO_NOT_EXPORT", vce(robust)
    predict double fitted
    predict double residual, resid
    fw_result model, saving(ols.json)
    mata: A = fw_json_read("ols.json")
    mata: assert(reldif(strtoreal(fw_get(A,"tables.0.rows.0.2")),sqrt(st_matrix("e(V)")[1,1]))<1e-12)
    foreach f in robust oprobit ordinal multi ols {
        mata: doc = fw_readfile(st_local("f")+".json")
        mata: assert(!strpos(doc,"DO_NOT_EXPORT") & strpos(doc,"Fuel economy") & !strpos(doc,pwd()))
        mata: assert(!strpos(doc,fw_json_str("fitted")) & !strpos(doc,fw_json_str("residual")) & !strpos(doc,"cmdline"))
    }
}
t_end `=_rc'

t_begin results: ARIMA and VAR coefficients, portmanteau statistic, no dates
capture noisily {
    sysuse auto, clear
    generate long when = 8937000 + _n
    tsset when
    * Stata 14 arima drops T_* globals, including the test counters.
    foreach key in NAME PASS FAIL SKIP FAILED TMPDIRS LOG RASTER {
        local saved_`key' : copy global T_`key'
    }
    capture noisily arima price, arima(1,0,0)
    local fitrc = _rc
    foreach key in NAME PASS FAIL SKIP FAILED TMPDIRS LOG RASTER {
        global T_`key' : copy local saved_`key'
    }
    if `fitrc' exit `fitrc'
    fw_result model, saving(arima.json)
    mata: assert(!strpos(fw_readfile("arima.json"),"893700") & strpos(fw_readfile("arima.json"),"max_ar_lag"))
    quietly var price mpg, lags(1/2)
    fw_result model, saving(var.json)
    mata: assert(fw_get(fw_json_read("var.json"),"tables.0.row_count")=="10")
    quietly wntestq price, lags(4)
    fw_result portmanteau, saving(q.csv)
}
t_end `=_rc'

t_begin results: composed graphs render visible panels without graph files
capture noisily {
    sysuse auto, clear
    gen str20 hidden = "DO_NOT_EXPORT"
    scatter price mpg if hidden=="DO_NOT_EXPORT", title("PanelOne") name(firstplot, replace)
    histogram weight, title("PanelTwo") name(secondplot, replace)
    fw_result graph, graphs(firstplot secondplot) cols(2) saving(both.svg)
    fw_result graph, graphs(firstplot) saving(one.svg)
    mata: svg = fw_readfile("both.svg")
    mata: assert(strpos(svg,"PanelOne") & strpos(svg,"PanelTwo") & !strpos(svg,"DO_NOT_EXPORT"))
    mata: assert(!strpos(svg,pwd()) & !strpos(svg,".gph") & !strpos(svg,"scatter price"))
    graph drop firstplot secondplot
}
t_end `=_rc'

t_begin results: refuse unsupported estimation, matrices and unmatched returns without overwriting
capture noisily {
    sysuse auto, clear
    quietly mean mpg
    capture fw_result model, saving(cox.json) replace
    assert _rc==198
    mata: assert(fw_get(fw_json_read("cox.json"),"model.type")=="survival")
    capture fw_result matrix, saving(unsafe.csv)
    assert _rc==198
    t_write settings.yml "data:" "  locked:" "    path: auc.csv" "    locked: true"
    quietly roctab foreign price
    capture fw_result roc, saving(auc.csv) replace
    assert _rc==608
    quietly summarize price
    capture fw_result roc, saving(unsafe.csv)
    assert _rc==198
    capture confirm file unsafe.csv
    assert _rc!=0
}
t_end `=_rc'
quietly cd `"`here'"'
