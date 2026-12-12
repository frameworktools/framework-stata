* Regression cases from the 0.3.18 audit. Only disposable local files.
t_tmpdir
local root `"`r(dir)'"'
quietly cd `"`root'"'
mkdir inputs
mkdir site
t_write settings.yml "directories:" "  inputs: inputs" "  root: subfolder" ///
    "data:" "  cars:" "    path: inputs/cars.dta" ///
    "  survey:" "    path: inputs/survey.csv" "    locked: true" ///
    "publish:" "  default: lab" "  destinations:" "    lab:" "      driver: folder" "      path: site"

t_begin audit: reserved folder keys cannot overwrite or clear the root
capture noisily {
    fw_project, quietly
    t_eq `"`r(root)'"' `"`root'"'
    t_tmpdir
    local other `"`r(dir)'"'
    t_write "`other'/settings.yml" "project_name: Other"
    fw_project, root("`other'") quietly
    t_eq `"$fw_root"' `"`other'"'
    fw_project, quietly
    t_eq `"$fw_root"' `"`root'"'
}
t_end `=_rc'

t_begin audit: partial reads and export options never truncate locked files
capture noisily {
    t_write inputs/survey.csv "x,y" "1,2" "3,4" "5,6"
    mata: original = fw_readfile("inputs/survey.csv")
    fw_use survey, clear options(rowrange(1:2))
    assert _N == 1
    fw_save survey, replace
    mata: assert(fw_readfile("inputs/survey.csv") == original)
    fw_use survey, clear
    assert _N == 3
    capture fw_save survey, replace options(novar)
    assert _rc == 608
    mata: assert(fw_readfile("inputs/survey.csv") == original)
    fw_save inputs/survey.csv, replace unlock lock
    fw_use survey, clear options(rowrange(1:2))
    capture fw_save survey, replace
    assert _rc == 608
    fw_use survey, clear
    assert _N == 3
}
t_end `=_rc'

t_begin audit: explicit locks survive a path-only catalog entry and unlock by alias
capture noisily {
    sysuse auto, clear
    fw_save cars, lock
    replace mpg = 123
    capture fw_save cars, replace
    assert _rc == 608
    capture fw_save inputs/cars.dta, replace
    assert _rc == 608
    fw_save inputs/cars.dta, replace unlock
    fw_use cars, clear
    assert r(locked) == 0
    assert mpg == 123
}
t_end `=_rc'

t_begin audit: external changes invalidate the same-data exception
capture noisily {
    sysuse auto, clear
    fw_save inputs.dot, lock
    preserve
    replace mpg = 3
    save inputs/dot.dta, replace
    restore
    capture fw_save inputs.dot, replace
    assert _rc == 608
    use inputs/dot.dta, clear
    assert mpg == 3
}
t_end `=_rc'

t_begin audit: refuse unmanaged destinations and preserve unrelated files on update
capture noisily {
    mkdir site/report
    t_write site/report/notes.txt "keep"
    t_write report.txt "first"
    capture fw_publish report.txt
    assert _rc == 602
    confirm file site/report/notes.txt
    t_write site/index.html "existing site"
    capture fw_publish report.txt, slug(unused)
    assert _rc == 602
    mata: assert(fw_clean(fw_readfile("site/index.html")) == "existing site")
    erase site/index.html
    mkdir papers
    t_write papers/old.txt "old"
    fw_publish papers
    t_write site/papers/notes.txt "keep"
    erase papers/old.txt
    t_write papers/new.txt "new"
    fw_publish papers
    confirm file site/papers/notes.txt
    confirm file site/papers/new.txt
    confirm file site/papers/v/1/old.txt
    capture confirm file site/papers/old.txt
    assert _rc != 0
    t_write papers/notes.txt "collision"
    capture fw_publish papers
    assert _rc == 602
    mata: assert(fw_clean(fw_readfile("site/papers/notes.txt")) == "keep")
}
t_end `=_rc'

t_begin audit: secrets are refused before any backend or private override
capture noisily {
    mkdir public
    t_write public/.env "dummy"
    capture fw_publish public, includeprivate
    assert _rc == 198
    capture fw_publish public/.env
    assert _rc == 198
    erase public/.env
    mkdir public/.git
    t_write public/.git/config "dummy"
    capture fw_publish public
    assert _rc == 198
    erase public/.git/config
    rmdir public/.git
}
t_end `=_rc'

if c(os) != "Windows" {
    t_begin audit: linked destinations, publish sources, save ancestors and tree roots
    capture noisily {
        t_write "`other'/keep.txt" "keep"
        shell ln -s "`other'" public/link
        shell ln -s "`other'" site/papers/link
        capture fw_publish papers
        local pub = _rc
        capture fw_publish public, includeprivate
        local src = _rc
        capture fw_save public/link/escape.dta
        local save = _rc
        capture fw_structure public/link, saving(link.json)
        local tree = _rc
        shell unlink public/link
        shell unlink site/papers/link
        assert `pub' == 198 & `src' == 198 & `save' == 198 & `tree' == 198
        confirm file "`other'/keep.txt"
        capture confirm file "`other'/escape.dta"
        assert _rc != 0
    }
    t_end `=_rc'
}

t_begin audit: stored and disk estimates require source confirmation
capture noisily {
    sysuse auto, clear
    fw_save private/cars.dta
    quietly regress price mpg
    estimates store auditmodel
    estimates save auditmodel
    sysuse auto, clear
    estimates restore auditmodel
    capture fw_publish, estimates
    assert _rc == 198
    fw_publish, estimates includeprivate saving(restored.json)
    mata: assert(fw_get(fw_json_read("restored.json"), "variables.#") == "")
    estimates drop auditmodel
    estimates use auditmodel
    capture fw_publish, estimates
    assert _rc == 198
}
t_end `=_rc'

t_begin audit: variable summaries identify current values
capture noisily {
    sysuse auto, clear
    quietly regress price mpg
    replace mpg = 999
    mata: assert(strpos(fw_model_json(95), "Current data in memory"))
}
t_end `=_rc'

t_begin audit: CSV rejects ambiguous missing markers before replacing a table
capture noisily {
    fw_table sample price mpg
    mata: before = fw_readfile("outputs/tables/sample.csv")
    capture fw_table sample price mpg, na("N,A")
    assert _rc == 198
    mata: assert(before == fw_readfile("outputs/tables/sample.csv"))
}
t_end `=_rc'
quietly cd `"$FW_TEST_REPO"'
