*! Local result tables. Use the names on the selected result, never a generic matrix dump.
version 14
mata:
mata set matastrict off

// Local review does not require an active project. Check the destination's
// own lock records without changing the project loaded in the session.
void fw_result_guard(string scalar path)
{
    fw_check_paths(path, 0)
    if (!fileexists(path)) return
    root = fw_find_root(fw_dirname(path))
    if (root == "") return
    S = fw_settings_read(root)
    if (fw_catalog_locked_at(S,path) != "" | fw_integrity_locked_at(S,path,"") != "") {
        fw_error("fw_result does not replace locked data. Choose another file.",608)
    }
}

string colvector fw_result_names(string matrix stripe)
{
    names = stripe[.,2]
    for (i=1; i<=rows(names); i++) {
        if (stripe[i,1]!="") names[i] = stripe[i,1] + ":" + names[i]
    }
    return(names)
}

string scalar fw_result_csv(string scalar header, real matrix X, | string colvector names)
{
    named = args()==3
    if (!rows(X) | cols(tokens(header))!=cols(X)+named | (named & rows(names)!=rows(X))) fw_error("Unexpected result dimensions.",198)
    lines = J(rows(X)+1,1,"")
    lines[1] = invtokens(tokens(header),",")
    for (i=1; i<=rows(X); i++) {
        if (named) lines[i+1] = fw_csv_quote(names[i],",") + ","
        for (j=1; j<=cols(X); j++) lines[i+1] = lines[i+1] + (j>1 ? "," : "") + fw_csv_num(X[i,j],0,"")
    }
    return(invtokens(lines',fw_nl()) + fw_nl())
}

real scalar fw_result_r(string scalar name)
{
    x = st_numscalar("r(" + name + ")")
    return(rows(x) ? x : .)
}

void fw_result_need(string scalar kind, string scalar example)
{
    fw_error("Cannot prepare " + kind + ". Run " + example + " immediately before fw_result.",198)
}

string scalar fw_result_summary(string scalar kind, string scalar pair, real scalar level)
{
    n = fw_result_r("N")
    se = fw_result_r("se")
    df = fw_result_r("df")
    p = fw_result_r("p")
    if (kind=="compare") {
        X = st_matrix("r(S)")
        if (!rows(X) | cols(X)!=6) fw_result_need(kind,"estimates stats")
        if (any(st_matrixcolstripe("r(S)")[.,2]' :!= tokens("N ll0 ll df AIC BIC"))) fw_result_need(kind,"estimates stats")
        return(fw_result_csv("model n ll_null ll df aic bic", X,fw_result_names(st_matrixrowstripe("r(S)"))))
    }
    if (kind=="margins") {
        if (st_global("r(cmd)")!="margins" | st_global("r(derivatives)")!="dy/dx" |
            fw_result_r("k_at")!=0 | fw_result_r("k_by")!=1 | fw_result_r("k_margins")!=0 |
            fw_result_r("k_predict")!=1 | n<=0 | n>=.) fw_result_need(kind,"margins, dydx(...) without at() or subgroups")
        X = st_matrix("r(table)")
        if (rows(X)<6 | !cols(X)) fw_result_need(kind,"margins, dydx(...)")
        names = st_matrixrowstripe("r(table)")[.,2]'
        if (any(names[(1,2,4,5,6)] :!= tokens("b se pvalue ll ul"))) fw_result_need(kind,"margins, dydx(...)")
        return(fw_result_csv("effect estimate se statistic p ci_low ci_high", X[1..6,.]',fw_result_names(st_matrixcolstripe("r(table)"))))
    }
    if (kind=="test") {
        f = fw_result_r("F")
        chi = fw_result_r("chi2")
        dfr = fw_result_r("df_r")
        if (df<=0 | df>=. | (f>=. & chi>=.)) fw_result_need(kind,"test, lrtest, sts test or estat phtest")
        if (f<. & dfr>0 & dfr<.) return(fw_result_csv("F df df_resid p",(f,df,dfr,(p<. ? p : Ftail(df,dfr,f)))))
        if (chi>=.) fw_result_need(kind,"test")
        return(fw_result_csv("chi2 df p",(chi,df,(p<. ? p : chi2tail(df,chi)))))
    }
    if (kind=="lincom") {
        b = fw_result_r("estimate")
        if (b>=. | se<=0 | se>=.) fw_result_need(kind,"lincom")
        t = b/se
        use_t = df>0 & df<.
        crit = use_t ? invttail(df,(1-level/100)/2) : invnormal((1+level/100)/2)
        prob = use_t ? 2*ttail(df,abs(t)) : 2*normal(-abs(t))
        return(fw_result_csv("estimate se statistic df p level ci_low ci_high",(b,se,t,df,prob,level,b-crit*se,b+crit*se)))
    }
    if (kind=="portmanteau") {
        q = fw_result_r("stat")
        if (q<0 | q>=. | df<=0 | df>=. | p<0 | p>1) fw_result_need(kind,"wntestq")
        return(fw_result_csv("Q df p",(q,df,p)))
    }
    if (kind=="ttest") {
        t = fw_result_r("t")
        d = fw_result_r("df_t")
        if (t>=. | d>=. | p>=. | se>=.) fw_result_need(kind,"ttest")
        return(fw_result_csv("t df se p",(t,d,se,p)))
    }
    if (kind=="roc") {
        a = fw_result_r("area")
        if (a<0 | a>1 | n>=. | n<2 | se>=.) fw_result_need(kind,"roctab")
        return(fw_result_csv("n auc se ci_low ci_high",(n,a,se,fw_result_r("lb"),fw_result_r("ub"))))
    }
    if (kind=="classification") {
        a = fw_result_r("P_corr")
        if (a<0 | a>100 | fw_result_r("P_p1")>=. | fw_result_r("P_n0")>=.) fw_result_need(kind,"estat classification")
        return(fw_result_csv("accuracy_pct sensitivity_pct specificity_pct ppv_pct npv_pct",
            (a,fw_result_r("P_p1"),fw_result_r("P_n0"),fw_result_r("P_1p"),fw_result_r("P_0n"))))
    }
    if (kind=="errors") {
        if (pair=="") fw_error("Give pair(observed predicted) to summarize complete pairs.",198)
        X = st_data(.,tokens(pair))
        X = select(X,(X[.,1]:<.) :& (X[.,2]:<.))
        if (!rows(X)) fw_error("No complete pairs.",198)
        delta = X[.,2]-X[.,1]
        return(fw_result_csv("n mae rmse",(rows(X),mean(abs(delta)),sqrt(mean(delta:^2)))))
    }
    if (kind=="pca") {
        X = st_matrix("e(Ev)")
        tr = fw_e("trace")
        if (fw_es("cmd")!="pca" | rows(X)!=1 | !cols(X) | tr<=0 | tr>=.) fw_result_need(kind,"pca")
        return(fw_result_csv("component eigenvalue proportion cumulative",(X',X'/tr,runningsum(X')/tr),st_matrixcolstripe("e(Ev)")[.,2]))
    }
    fw_error("Unsupported result. See help fw_result for supported summaries. Use fw_table explicitly for reviewed data or matrices.",198)
    return("")
}

// Input is sorted by stratum and time. Walk the risk set once per stratum.
// Keep the native S(t) for each distinct exit time unless a grid was supplied.
string scalar fw_result_km(string scalar group, string scalar by, string scalar surv, real rowvector grid)
{
    G = st_data(.,group)
    T = st_data(.,"_t")
    S = st_data(.,surv)
    bounds = panelsetup(G,1)
    label = ""
    if (by!="") {
        if (st_isnumvar(by)) label = st_varvaluelabel(by)
    }
    header = "time,at_risk,survival"
    if (by!="") header = "stratum," + (label!="" ? "stratum_label," : "") + header
    lines = J(1+(cols(grid) ? rows(bounds)*cols(grid) : rows(T)),1,"")
    lines[1] = header
    k = 1
    for (g=1; g<=rows(bounds); g++) {
        first = bounds[g,1]
        last = bounds[g,2]
        prefix = ""
        if (by!="") {
            if (st_isstrvar(by)) prefix = fw_csv_quote(st_sdata(first,by),",") + ","
            else {
                code = st_data(first,by)
                prefix = fw_csv_num(code,0,"") + ","
                if (label!="") prefix = prefix + fw_csv_quote(st_vlmap(label,code),",") + ","
            }
        }
        times = (cols(grid) ? grid' : uniqrows(T[|first \ last|]))
        i = first
        for (j=1; j<=rows(times); j++) {
            t = times[j]
            while (i<=last) {
                if (T[i]>=t) break
                i++
            }
            at = last-i+1
            while (i<=last) {
                if (T[i]>t) break
                i++
            }
            value = (at==0 ? . : (i==first ? 1 : S[i-1]))
            lines[++k] = prefix + fw_csv_num(t,0,"") + "," + fw_csv_num(at,0,"") + "," + fw_csv_num(value,0,"")
        }
    }
    return(invtokens(lines[|1 \ k|]',fw_nl()) + fw_nl())
}
end
