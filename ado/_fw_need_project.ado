*! _fw_need_project: load the project when none is loaded, or when the
*! working directory has moved into another project
*! Part of the framework package. Not for direct use.
program define _fw_need_project
    version 14
    _fw_init
    capture mata: fw_S()
    if _rc {
        fw_project, quietly
        exit
    }
    mata: st_local("moved", strofreal(fw_project_moved()))
    if `moved' {
        fw_project, quietly
        display as text "Project: " as result `"$fw_project_name"' as text " (" `"$fw_root"' ")"
    }
end
