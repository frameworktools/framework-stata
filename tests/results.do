* Local preparation only. From the checkout root: stata -b do tests/results.do
version 14
clear all
set more off
set linesize 200
global FW_TEST_REPO `"`c(pwd)'"'
local install : environment FW_TEST_NETINSTALL
if "`install'" == "1" {
    tempfile plus
    local plus = subinstr("`plus'", "\", "/", .) + "_results"
    mkdir "`plus'"
    sysdir set PLUS "`plus'"
    net install framework, from(`"$FW_TEST_REPO"') replace
    which fw_result
}
else adopath ++ `"$FW_TEST_REPO/ado"'

global T_PASS 0
global T_FAIL 0
global T_SKIP 0
global T_FAILED ""
global T_TMPDIRS ""
do tests/harness.do
* Exercise r() preservation on the first call before loading Mata.
do tests/core/test_14_results.do
do tests/core/test_03_estimates.do
if "`install'" == "1" t_cleanup "`plus'"
else t_cleanup
display "Local results passed $T_PASS, failed $T_FAIL, skipped $T_SKIP"
if $T_FAIL exit 9
