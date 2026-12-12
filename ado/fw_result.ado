*! fw_result: prepare a reviewed local summary, without a project or transport
program define fw_result, rclass
    version 14
    syntax name(name=kind) , SAVing(string) [REPLACE Level(cilevel) ///
        TIMES(numlist ascending >=0) BY(varname) ///
        GRAPHS(namelist) COLS(integer 0) PAIR(varlist numeric min=2 max=2)]
    * Loading Mata files uses findfile, which replaces the caller's r().
    tempname prior
    _return hold `prior'
    capture noisily _fw_init
    local initrc = _rc
    _return restore `prior'
    if `initrc' exit `initrc'
    if ("`times'`by'" != "" & "`kind'" != "km") | ("`pair'" != "" & "`kind'" != "errors") | ///
        (("`graphs'" != "" | `cols' != 0) & "`kind'" != "graph") {
        display as error "times() and by() require km, pair() requires errors, and graphs() and cols() require graph."
        exit 198
    }
    mata: st_local("path",fw_abs(st_local("saving")))
    mata: st_local("ext",fw_ext(st_local("path")))
    if ("`kind'" == "model" & "`ext'" != ".json") | ///
        ("`kind'" == "graph" & !inlist("`ext'", ".svg", ".png", ".pdf")) | ///
        (!inlist("`kind'", "model", "graph") & "`ext'" != ".csv") {
        display as error "Use .json for model, .svg, .png or .pdf for graph, and .csv for numeric summaries."
        exit 198
    }
    if "`replace'" == "" confirm new file `"`path'"'
    if "`kind'" == "graph" {
        if "`graphs'" == "" | `cols' < 0 {
            display as error "Give in-memory graph names in graphs() and a positive column count if using cols()."
            exit 198
        }
        mata: fw_result_guard(st_local("path"))
        local n : word count `graphs'
        tempname panel
        if `n' == 1 {
            if `cols' != 0 error 198
            graph copy `graphs' `panel'
            graph display `panel'
        }
        else {
            if `cols' local layout cols(`cols')
            graph combine `graphs', `layout' name(`panel', replace)
        }
        capture noisily graph export `"`path'"', `replace'
        local rc = _rc
        capture graph drop `panel'
        if `rc' & "`ext'" == ".png" display as error "If raster export is unavailable in batch mode, use .svg or .pdf."
        if `rc' exit `rc'
    }
    else {
        tempname payload
        if "`kind'" == "model" {
            mata: `payload' = fw_model_json(`level')
        }
        else if "`kind'" == "km" {
            st_is 2 analysis
            local wt : char _dta[st_w]
            local id : char _dta[st_id]
            if "`wt'" != "" | "`id'" != "" {
                display as error "Use unweighted, single-record stset data without id()."
                exit 198
            }
            preserve
            quietly keep if _st == 1
            capture assert _t0 == 0 & _t > 0 & _t < .
            if _rc | !_N {
                display as error "Use single-record survival data with entry at zero and positive, finite follow-up."
                exit 198
            }
            tempvar surv group
            if "`by'" != "" {
                quietly egen long `group' = group(`by')
                capture assert !missing(`group')
                if _rc {
                    display as error "Choose a stratum variable without missing values."
                    exit 198
                }
            }
            else quietly generate byte `group' = 1
            quietly sts generate `surv' = s, by(`group')
            sort `group' _t
            mata: `payload' = fw_result_km(st_local("group"),st_local("by"),st_local("surv"),strtoreal(tokens(st_local("times"))))
            restore
        }
        else {
            mata: `payload' = fw_result_summary(st_local("kind"),st_local("pair"),`level')
        }
        capture noisily {
            mata: fw_result_guard(st_local("path"))
            mata: fw_writefile(st_local("path"),`payload')
        }
        local rc = _rc
        capture mata: mata drop `payload'
        if `rc' exit `rc'
    }
    display as text "Saved local `kind' result to " as result `"`path'"'
    return local path `"`path'"'
    return local kind "`kind'"
end
