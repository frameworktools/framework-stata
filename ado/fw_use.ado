*! fw_use: load a named dataset and check its integrity
*! Part of the framework package
program define fw_use, rclass
    version 14
    syntax anything(name=name id="dataset name") [, CLEAR CHECK(string) OPTions(string asis) ///
        ASFLoat NA(string asis)]
    _fw_need_project
    gettoken name rest : name
    if `"`rest'"' != "" {
        display as error "fw_use loads one dataset at a time."
        exit 198
    }
    if "`check'" == "" local check strict
    if !inlist("`check'", "strict", "warn", "off", "accept") {
        display as error "check() must be strict, warn, off, or accept."
        exit 198
    }
    if c(changed) & "`clear'" == "" {
        error 4
    }
    mata: fw_data_resolve(st_local("name"), 0)
    if "`check'" == "accept" & "`fw_record'" == "" {
        display as error "check(accept) needs a catalog or dot name, such as inputs.raw.survey. Plain file paths are not recorded."
        exit 198
    }
    capture confirm file `"`fw_path'"'
    if _rc {
        display as error `"The file for `name' was not found: `fw_path'"'
        exit 601
    }
    mata: fw_integrity_check_file(st_local("fw_root"), st_local("fw_record"), st_local("fw_path"), `fw_locked', st_local("check"))

    * CSV and TSV: decimals as double and R's missing-value rule, unless the
    * options() say otherwise.
    local precision
    if inlist("`fw_type'", "csv", "tsv") {
        local lower = lower(`"`options'"')
        local inopts = strpos(`"`lower'"', "asfl") | strpos(`"`lower'"', "asdouble")
        if strpos(`"`lower'"', "asfl") local asfloat asfloat
        if !`inopts' local precision = cond("`asfloat'" != "", "asfloat", "asdouble")
    }
    else if "`asfloat'" != "" | `"`na'"' != "" {
        display as error "asfloat and na() apply to CSV and TSV files."
        exit 198
    }
    mata: fw__na = fw_na_list(st_local("na"))

    if "`fw_type'" == "dta" {
        use `"`fw_path'"', clear `options'
    }
    else if "`fw_type'" == "csv" {
        import delimited using `"`fw_path'"', clear `precision' `options'
    }
    else if "`fw_type'" == "tsv" {
        import delimited using `"`fw_path'"', delimiters(tab) clear `precision' `options'
    }
    else {
        import excel using `"`fw_path'"', firstrow clear `options'
    }
    local fw_renamed 0
    local fw_na_cols 0
    if "`fw_type'" != "dta" {
        * Catalog aliases, then R's missing values, then a list of the
        * columns Stata renamed on import.
        if "`fw_record'" != "" & `fw_cataloged' {
            mata: fw_stata_names(st_local("fw_record"))
        }
        if inlist("`fw_type'", "csv", "tsv") {
            mata: fw_import_na(fw__na, "`asfloat'" != "", st_local("options"))
        }
        mata: fw_import_renames(st_local("fw_path"))
    }
    capture mata: mata drop fw__na

    quietly datasignature
    local sig `"`r(datasignature)'"'
    capture noisily mata: fw_integrity_check_sig(st_local("fw_root"), st_local("fw_record"), st_local("sig"), `fw_locked', st_local("check"))
    if _rc {
        local rc = _rc
        clear
        exit `rc'
    }
    local fw_accepted 0
    if "`check'" == "accept" {
        * Record the file as it is now. The file itself is not rewritten.
        mata: fw_integrity_accept(st_local("fw_root"), st_local("fw_record"), st_local("fw_path"), st_local("fw_sha"), st_local("sig"), `fw_locked')
        local short = substr("`fw_sha'", 1, 12)
        local what = cond("`short'" == "", "datasignature", "SHA-256 `short'…")
        if `fw_accepted' == 0 {
            display as text `"{res}`name'{txt} matches its record. Nothing to accept."'
        }
        else {
            if `fw_accepted' == 1 display as text `"Accepted {res}`name'{txt} as it is now. Recorded the new `what'."'
            else display as text `"Recorded {res}`name'{txt} as it is now (`what')."'
            mata: st_local("live", strofreal(fw_ledger_live()))
            if `live' {
                capture noisily mata: fw_ledger_push(st_local("fw_root"), st_local("fw_record"), st_local("fw_sha"), st_local("fw_path"))
            }
        }
    }
    * Record the first read, and later reads of unlocked data, as R and Python do.
    else if "`fw_record'" != "" & "`check'" != "off" & !(`fw_locked' & ("`fw_changed'" == "1" | "`fw_sigchanged'" == "1")) {
        mata: fw_integrity_record(st_local("fw_root"), st_local("fw_record"), st_local("fw_path"), st_local("fw_sha"), st_local("sig"), `fw_locked')
    }
    * The file the data in memory came from, for fw_publish, estimates.
    * c(filename) tells whether a plain use or save has replaced it since.
    global fw__data_source `"`fw_path'"'
    global fw__data_filename `"`c(filename)'"'
    mata: st_local("rel", fw_relpath(st_local("fw_path"), st_local("fw_root")))
    display as text `"Loaded {res}`name'{txt} from `rel' ("' as result c(N) as text " observations)"
    return local name `"`name'"'
    return local path `"`fw_path'"'
    return local type `"`fw_type'"'
    return local sha256 `"`fw_sha'"'
    return local datasignature `"`sig'"'
    return scalar locked = `fw_locked'
    return scalar accepted = (`fw_accepted' > 0)
    return scalar renamed = `fw_renamed'
    return scalar na_columns = `fw_na_cols'
end
