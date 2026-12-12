*! fw_data.mata: named datasets, checksums, and the integrity record
*! Loaded by _fw_init. Do not run directly.

version 14

mata:
mata set matastrict off

// ---------------------------------------------------------------------------
// Dataset names
// ---------------------------------------------------------------------------

// Resolve a dataset name or path. Sets locals in the caller:
//   fw_path (absolute), fw_type (dta, csv, tsv, xlsx, xls), fw_record (name
//   used in the integrity record, "" for plain paths), fw_locked (0/1),
//   fw_cataloged (0/1).
void fw_data_resolve(string scalar name_in, real scalar saving)
{
    S = fw_S()
    root = asarray(S, "__root")
    name = strtrim(name_in)
    if (name == "") fw_error("Give a dataset name, such as inputs.raw.survey, or a file path.")
    has_slash = strpos(name, "/") | strpos(name, char(92))
    ext = fw_ext(name)
    known = (ext == ".dta" | ext == ".csv" | ext == ".tsv" | ext == ".xlsx" | ext == ".xls")
    record = ""
    cataloged = 0
    locked = 0
    type = ""

    if (has_slash | known) {
        if (ext == "") {
            name = name + ".dta"
            ext = ".dta"
        }
        // A relative path is tried from the current folder, then from the
        // project root. Reading uses the current folder when the file is
        // there. Saving uses it when the file or its folder is there, so
        // fw_save never builds a new folder tree under a subfolder.
        path = fw_abs(name, pwd())
        if (!fw_isabs(name)) {
            here = (saving ? (fileexists(path) | direxists(fw_dirname(path))) : fileexists(path))
            if (!here) {
                alt = fw_abs(name, root)
                if (saving | fileexists(alt)) path = alt
            }
        }
    }
    else if (asarray_contains(S, "data." + name + ".path")) {
        cataloged = 1
        record = name
        path = fw_abs(fw_setting(S, "data." + name + ".path"), root)
        type = strlower(fw_setting(S, "data." + name + ".type"))
        locked = anyof(("true", "yes", "on", "1"), strlower(fw_setting(S, "data." + name + ".locked")))
        ext = fw_ext(path)
    }
    else {
        parts = tokens(name, ".")
        parts = select(parts, parts :!= ".")
        if (cols(parts) == 1) {
            fw_error("The dataset " + name + " is not in the data catalog and names no folder." + fw_nl() +
                "Use dot notation, such as inputs.raw." + name + ", or a file path such as inputs/raw/" + name + ".dta.", 601)
        }
        d = fw_directories(S)
        folder = ""
        for (e = cols(parts) - 1; e >= 1; e--) {
            key = invtokens(parts[|1 \ e|], "_")
            for (i = 1; i <= rows(d); i++) {
                if (d[i, 1] == key) {
                    folder = d[i, 2]
                    break
                }
            }
            if (folder != "") break
        }
        if (folder == "") {
            avail = (rows(d) ? invtokens(subinstr(d[., 1]', "_", "."), ", ") : "none")
            fw_error("No project folder matches " + name + "." + fw_nl() +
                "Available folders: " + avail, 601)
        }
        record = name
        path = folder + "/" + invtokens(parts[|e + 1 \ cols(parts)|], "_") + ".dta"
        ext = ".dta"
    }
    if (type == "") type = substr(ext, 2, .)
    if (type == "") type = "dta"
    if (!anyof(("dta", "csv", "tsv", "xlsx", "xls"), type)) {
        fw_error("Framework for Stata reads and writes .dta, .csv, .tsv, .xlsx, and .xls files." + fw_nl() +
            "The dataset " + name + " is type " + type + ".", 198)
    }
    // Records written by Stata keep their own lock flag.
    if (record != "") {
        R = fw_integrity_get(root, record)
        if (R[5] == "1" & !fw_catalog_unlocked(S, record)) locked = 1
        if (!locked & fileexists(path)) locked = (fw_catalog_locked_at(S,path) != "" | fw_integrity_locked_at(S,path,"") != "")
    }
    st_local("fw_path", path)
    st_local("fw_type", type)
    st_local("fw_record", record)
    st_local("fw_locked", strofreal(locked))
    st_local("fw_cataloged", strofreal(cataloged))
    st_local("fw_root", root)
}

// Paths compare without case where the file system ignores it.
real scalar fw_samepath(string scalar a, string scalar b)
{
    if (fw_windows() | fw_macos()) return(ustrlower(fw_norm(a)) == ustrlower(fw_norm(b)))
    return(fw_norm(a) == fw_norm(b))
}

real scalar fw_in_root(string scalar path, string scalar root)
{
    p = fw_norm(path)
    r = fw_norm(root)
    if (fw_samepath(p, r)) return(1)
    if (strlen(p) <= strlen(r)) return(0)
    return(fw_samepath(substr(p, 1, strlen(r) + 1), r + "/"))
}

// The catalog name whose entry has locked: true and whose file is path, or "".
string scalar fw_catalog_locked_at(transmorphic S, string scalar path)
{
    root = asarray(S, "__root")
    keys = asarray_keys(S)
    for (i = 1; i <= rows(keys); i++) {
        k = keys[i]
        if (!fw_startswith(k, "data.") | !fw_endswith(k, ".path")) continue
        name = substr(k, 6, strlen(k) - 10)
        if (name == "") continue
        if (!anyof(("true", "yes", "on", "1"), strlower(fw_setting(S, "data." + name + ".locked")))) continue
        v = fw_setting(S, k)
        if (v == "") continue
        if (fw_samepath(fw_abs(v, root), path)) return(name)
    }
    return("")
}

real scalar fw_catalog_unlocked(transmorphic S, string scalar name)
{
    return(anyof(("false","no","off","0"), strlower(fw_setting(S, "data." + name + ".locked"))))
}

// The name of a locked integrity record for the file at path whose
// datasignature is not sig (any record when sig is ""), or "". Records of
// explicitly unlocked catalog entries are skipped.
string scalar fw_integrity_locked_at(transmorphic S, string scalar path, string scalar sig)
{
    root = asarray(S, "__root")
    file = fw_integrity_file(root)
    if (!fileexists(file)) return("")
    lines = fw_readlines(file)
    for (i = 2; i <= rows(lines); i++) {
        f = fw__tsv(lines[i])
        if (cols(f) < 7) continue
        if (f[5] != "1" | f[2] == "") continue
        if (!fw_samepath(fw_abs(f[2], root), path) | fw_catalog_unlocked(S,f[1])) continue
        if (sig != "" & fw__same_as_record(root, f[1], path, sig)) continue
        return(f[1])
    }
    return("")
}

// fw_save's write rules, as R's and Python's data_save(). Saves are unlocked
// unless the lock option is given. Locked data stays unchanged unless the
// unlock option is given: fw_use stops when a locked file changed. Locked
// data is a catalog entry with locked: true, by name or by path, or a
// dataset fw_save recorded locked whose datasignature differs
// from the data in memory. The same data passes and the lock stays (see
// fw__same_as_record). A catalog entry's flag wins over the record, so
// locked: false in the settings unlocks it. Only an existing file counts.
// A file outside the project root, such as one in a folder that a
// settings.do global puts above the root, needs the outside option.
void fw_save_guard(string scalar path, real scalar outside, real scalar unlock,
    string scalar sig)
{
    S = fw_S()
    root = asarray(S, "__root")
    fw_check_paths((path \ root + "/.framework"), 0)
    held = ""
    where = ""
    if (fileexists(path)) {
        held = fw_catalog_locked_at(S, path)
        if (held != "") {
            where = "locked: true in the data catalog"
            if (fw__same_as_record(root, held, path, sig)) held = ""
        }
        else {
            held = fw_integrity_locked_at(S, path, sig)
            if (held != "") where = "saved locked"
        }
    }
    if (held != "" & !unlock) {
        fw_error("fw_save does not overwrite locked data." + fw_nl() +
            "  dataset: " + held + " (" + where + ")" + fw_nl() +
            "  file:    " + fw_path_record(path, root) + fw_nl() +
            "Save the data under another name, or add the unlock option to replace it." + fw_nl() +
            "The new file is then unlocked. Add the lock option to keep it locked.", 608)
    }
    if (held != "") printf("{txt}Replacing locked data %s (unlock option).\n", held)
    if (!outside & !fw_in_root(path, root)) {
        fw_error("fw_save writes inside the project unless you add the outside option." + fw_nl() +
            "  file:    " + path + fw_nl() +
            "  project: " + root + fw_nl() +
            "Check the name or path. To write there on purpose, add the outside option.", 198)
    }
}

// fw_table's rule: a table never replaces locked data, as R's save_table().
void fw_output_guard(string scalar caller, string scalar path)
{
    fw_check_paths(path, 0)
    if (!fileexists(path)) return
    S = fw_S()
    held = fw_catalog_locked_at(S, path)
    where = "locked: true in the data catalog"
    if (held == "") {
        held = fw_integrity_locked_at(S, path, "")
        where = "saved locked"
    }
    if (held == "") return
    fw_error(caller + " does not overwrite locked data." + fw_nl() +
        "  dataset: " + held + " (" + where + ")" + fw_nl() +
        "  file:    " + fw_path_record(path, asarray(S, "__root")) + fw_nl() +
        "Save under another name.", 608)
}

// Whether the data in memory (datasignature sig) is the data in the file at
// path, by the integrity record for name. R and Python compare the new file's
// bytes with the old file's, but a .dta embeds its save time, so the same
// data never writes the same bytes. Instead: the file's SHA-256 must match
// the record's, so the record describes the file as it is, and the record's
// datasignature must match sig. No record, or no SHA-256 tool, is not a
// match, so the save is refused as before.
real scalar fw__same_as_record(string scalar root, string scalar name,
    string scalar path, string scalar sig)
{
    R = fw_integrity_get(root, name)
    if (R[1] == "" | R[3] == "" | R[4] == "" | sig == "") return(0)
    if (R[4] != sig) return(0)
    d = fw_scratch()
    sha = fw_sha256(path, d)[1]
    fw_scratch_done(d)
    return(sha != "" & sha == R[3])
}

// Whether the existing file at path is locked now: locked (the lock
// fw_data_resolve found by name), a catalog entry with locked: true for the
// file, or a locked integrity record for it. fw_save keeps this lock when it
// saves the same data without the lock or unlock option.
real scalar fw_save_locked_now(string scalar path, real scalar locked)
{
    if (!fileexists(path)) return(0)
    if (locked) return(1)
    S = fw_S()
    return(fw_catalog_locked_at(S, path) != "" | fw_integrity_locked_at(S, path, "") != "")
}

// ---------------------------------------------------------------------------
// SHA-256 through the tools that ship with each operating system
// ---------------------------------------------------------------------------

// Lowercase hex digests for each file, in order. Returns "" entries when no
// tool is available.
string colvector fw_sha256(string colvector files, string scalar dir)
{
    n = rows(files)
    out = J(n, 1, "")
    if (n == 0) return(out)
    if (fw_windows()) {
        ps = char(36) + "ErrorActionPreference = 'Stop'" + char(13) + char(10)
        for (i = 1; i <= n; i++) {
            p = subinstr(subinstr(files[i], "/", char(92)), fw_sq(), fw_sq() + fw_sq())
            ps = ps + "(Get-FileHash -Algorithm SHA256 -LiteralPath " + fw_sq() + p + fw_sq() + ").Hash.ToLower()" + char(13) + char(10)
        }
        script = subinstr(dir + "/hash.ps1", "/", char(92))
        fw_writefile(script, ps)
        rc = fw_run("powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File " + fw_dq() + script + fw_dq(), dir)
    }
    else {
        list = ""
        for (i = 1; i <= n; i++) list = list + " " + fw_shq(files[i])
        rc = fw_run("if command -v sha256sum >/dev/null 2>&1; then sha256sum --" + list +
            "; else shasum -a 256 --" + list + "; fi", dir)
    }
    if (rc) return(out)
    lines = tokens(subinstr(fw_run_out(dir), char(13), ""), char(10))
    lines = select(lines, lines :!= char(10))
    k = 0
    for (j = 1; j <= cols(lines); j++) {
        l = strtrim(lines[j])
        if (fw_startswith(l, char(92))) l = substr(l, 2, .)
        if (!regexm(l, "^[0-9a-fA-F]+")) continue
        h = strlower(regexs(0))
        if (strlen(h) != 64) continue
        k++
        if (k <= n) out[k] = h
    }
    return(out)
}

string scalar fw_sha256_file(string scalar file)
{
    d = fw_scratch()
    h = fw_sha256(file, d)[1]
    fw_scratch_done(d)
    return(h)
}

// SHA-256 of a string, through a temporary file.
string scalar fw_sha256_string(string scalar s, string scalar dir)
{
    f = dir + "/string.bin"
    fw_writefile(f, s)
    return(fw_sha256(f, dir)[1])
}

// ---------------------------------------------------------------------------
// The integrity record: .framework/stata-integrity.tsv
// Columns: name, path, sha256, datasignature, locked, bytes, recorded_at
// ---------------------------------------------------------------------------

string scalar fw_integrity_file(string scalar root) return(root + "/.framework/stata-integrity.tsv")

string rowvector fw_integrity_get(string scalar root, string scalar name)
{
    file = fw_integrity_file(root)
    empty = J(1, 7, "")
    if (!fileexists(file)) return(empty)
    lines = fw_readlines(file)
    for (i = 2; i <= rows(lines); i++) {
        f = fw__tsv(lines[i])
        if (cols(f) >= 7 & f[1] == name) return(f[|1 \ 7|])
    }
    return(empty)
}

string rowvector fw__tsv(string scalar line)
{
    out = J(1, 0, "")
    while (1) {
        k = strpos(line, char(9))
        if (k == 0) {
            out = out, line
            break
        }
        out = out, substr(line, 1, k - 1)
        line = substr(line, k + 1, .)
    }
    return(out)
}

void fw_integrity_put(string scalar root, string rowvector rec, | real scalar sync)
{
    file = fw_integrity_file(root)
    fw_mkdirp(root + "/.framework")
    header = "name" + char(9) + "path" + char(9) + "sha256" + char(9) + "datasignature" + char(9) +
        "locked" + char(9) + "bytes" + char(9) + "recorded_at"
    out = header + fw_nl()
    found = 0
    if (fileexists(file)) {
        lines = fw_readlines(file)
        for (i = 2; i <= rows(lines); i++) {
            if (strtrim(lines[i]) == "") continue
            f = fw__tsv(lines[i])
            if (f[1] == rec[1]) {
                out = out + invtokens(rec, char(9)) + fw_nl()
                found = 1
            }
            else if (sync == 1 & cols(f) >= 7) {
                // Only a successful save authorizes updating other names.
                if (fw_samepath(fw_abs(f[2],root), fw_abs(rec[2],root))) {
                    alias = rec
                    alias[1] = f[1]
                    out = out + invtokens(alias, char(9)) + fw_nl()
                }
                else out = out + lines[i] + fw_nl()
            }
            else out = out + lines[i] + fw_nl()
        }
    }
    if (!found) out = out + invtokens(rec, char(9)) + fw_nl()
    fw_writefile(file, out)
}

string scalar fw_local_time()
{
    d = date(c("current_date"), "DMY")
    return(strofreal(d, "%tdCCYY-NN-DD") + "T" + c("current_time"))
}

// The record name for a plain file path: its path from the project root with
// forward slashes, as R's data_save() names it, or the full path outside it.
string scalar fw_path_record(string scalar path, string scalar root)
{
    if (fw_in_root(path, root)) return(fw_relpath(path, root))
    return(fw_norm(path))
}

// Check a dataset against its record. mode: strict, warn, off, or accept.
// accept notes a change without a message; fw_integrity_accept records it.
// Sets locals fw_sha (current digest or "") and fw_changed (0/1).
// Stops with error 459 when a locked dataset changed and mode is strict.
void fw_integrity_check_file(string scalar root, string scalar record, string scalar path,
    real scalar locked, string scalar mode)
{
    st_local("fw_sha", "")
    st_local("fw_changed", "0")
    st_local("fw_recorded", "0")
    if (mode == "off" | record == "") return
    d = fw_scratch()
    sha = fw_sha256(path, d)[1]
    fw_scratch_done(d)
    st_local("fw_sha", sha)
    R = fw_integrity_get(root, record)
    if (R[1] != "") st_local("fw_recorded", "1")
    if (R[1] == "" | R[3] == "" | sha == "") return
    if (R[3] == sha) return
    st_local("fw_changed", "1")
    if (mode == "accept") return
    msg = "The file for " + record + " changed since Framework recorded it." + fw_nl() +
        "  file:     " + path + fw_nl() +
        "  recorded: " + R[3] + " (" + R[7] + ")" + fw_nl() +
        "  current:  " + sha
    if (locked & mode == "strict") {
        fw_error(msg + fw_nl() + fw__locked_advice(record), 459)
    }
    printf("{txt}Warning: %s\n", msg)
}

// The datasignature check runs after loading. Same rules as the file check.
void fw_integrity_check_sig(string scalar root, string scalar record, string scalar sig,
    real scalar locked, string scalar mode)
{
    st_local("fw_sigchanged", "0")
    if (mode == "off" | record == "") return
    R = fw_integrity_get(root, record)
    if (R[1] == "" | R[4] == "" | R[4] == sig) return
    // A matching file digest outranks the data signature: a different
    // import option, not a different file, changes the signature.
    if (R[3] != "" & R[3] == st_local("fw_sha")) return
    st_local("fw_sigchanged", "1")
    if (mode == "accept") return
    msg = "The data in " + record + " changed since Framework recorded it." + fw_nl() +
        "  recorded datasignature: " + R[4] + " (" + R[7] + ")" + fw_nl() +
        "  current datasignature:  " + sig
    if (locked & mode == "strict") {
        fw_error(msg + fw_nl() + fw__locked_advice(record), 459)
    }
    printf("{txt}Warning: %s\n", msg)
}

// check(accept) records the file as it is now, without rewriting it.
string scalar fw__locked_advice(string scalar record)
{
    return("The dataset is locked. Check the change. To accept the file as it is now, run" + fw_nl() +
        "  fw_use " + record + ", clear check(accept)")
}

void fw_integrity_record(string scalar root, string scalar record, string scalar path,
    string scalar sha, string scalar sig, real scalar locked, | real scalar sync)
{
    if (record == "") return
    if (sha == "") {
        d = fw_scratch()
        sha = fw_sha256(path, d)[1]
        fw_scratch_done(d)
    }
    rec = (record, fw_relpath(path, root), sha, sig, strofreal(locked), strofreal(fw_filesize(path)), fw_local_time())
    fw_integrity_put(root, rec, sync)
    st_local("fw_sha", sha)
}

// check(accept): record the dataset as it is now. Keeps the record's lock
// flag. Sets local fw_accepted: 0 unchanged, 1 change recorded, 2 first record.
void fw_integrity_accept(string scalar root, string scalar record, string scalar path,
    string scalar sha, string scalar sig, real scalar locked)
{
    st_local("fw_accepted", "0")
    R = fw_integrity_get(root, record)
    if (R[1] != "" & st_local("fw_changed") != "1" & st_local("fw_sigchanged") != "1") return
    lk = (R[1] != "" ? (R[5] == "1") : locked)
    fw_integrity_record(root, record, path, sha, sig, lk)
    st_local("fw_accepted", (R[1] == "" ? "2" : "1"))
}

// ---------------------------------------------------------------------------
// Importing CSV, TSV, and Excel files
// ---------------------------------------------------------------------------

// The words of an option such as na("NA" "-99" NULL), without their quotes.
// Double quotes and compound double quotes group words.
string rowvector fw_words(string scalar s)
{
    out = J(1, 0, "")
    i = 1
    n = strlen(s)
    while (i <= n) {
        c = substr(s, i, 1)
        if (c == " " | c == char(9)) {
            i++
            continue
        }
        if (substr(s, i, 2) == char(96) + fw_dq()) {
            k = strpos(substr(s, i + 2, .), fw_dq() + char(39))
            if (k == 0) k = n - i - 1
            out = out, substr(s, i + 2, k - 1)
            i = i + k + 3
            continue
        }
        if (c == fw_dq()) {
            k = strpos(substr(s, i + 1, .), fw_dq())
            if (k == 0) k = n - i + 1
            out = out, substr(s, i + 1, k - 1)
            i = i + k + 1
            continue
        }
        k = i
        while (k <= n & substr(s, k, 1) != " " & substr(s, k, 1) != char(9)) k++
        out = out, substr(s, i, k - i)
        i = k
    }
    return(out)
}

// The text values fw_use reads as missing in CSV and TSV files. The default
// is R's rule: "NA" (empty cells are always missing). Empty words drop out,
// so na("") keeps "NA" as text.
string rowvector fw_na_list(string scalar s)
{
    if (strtrim(s) == "") return("NA")
    w = fw_words(s)
    out = J(1, 0, "")
    for (i = 1; i <= cols(w); i++) if (strtrim(w[i]) != "") out = out, w[i]
    return(out)
}

// 1 for each cell written as a plain decimal number, as readr reads one:
// an optional sign, digits with an optional point, and an optional
// exponent. Multi-digit integer parts may not start with 0, so codes such
// as 02138 stay text. Stata's 1d2 and .a are not numbers here.
real colvector fw__plain_number(string colvector t)
{
    ok = J(rows(t), 1, 0)
    for (i = 1; i <= rows(t); i++) {
        ok[i] = regexm(t[i], "^[+-]?(0|[1-9][0-9]*)?([.][0-9]*)?([eE][+-]?[0-9]+)?$") &
            regexm(t[i], "^[+-]?[.]?[0-9]")
    }
    return(ok)
}

// The column numbers an import delimited stringcols() option names, or
// J(1, 0, .) without one. _all gives every column.
real rowvector fw__stringcols(string scalar opts)
{
    if (!regexm(opts, "(^|[ ,])stringc[a-z]*[(]([^)]*)[)]")) return(J(1, 0, .))
    spec = strtrim(regexs(2))
    if (spec == "_all") return(1..max((st_nvar(), 1)))
    if (_stata("quietly numlist " + fw_dq() + spec + fw_dq() + ", integer range(>=1)", 1)) return(J(1, 0, .))
    return(strtoreal(tokens(st_global("r(numlist)"))))
}

// After import: blank the NA text in string columns and turn a column that
// is then all numbers into a numeric one, as R's readr does. destring makes
// doubles, or floats with asfloat. Columns named in a stringcols() import
// option stay text. Sets local fw_na_cols (columns changed).
void fw_import_na(string rowvector na, real scalar asfloat, | string scalar opts)
{
    changed = 0
    conv = J(1, 0, "")
    if (cols(na) == 0) {
        st_local("fw_na_cols", "0")
        return
    }
    keep = fw__stringcols(opts)
    // Numbers in the list, such as -99, also apply to numeric columns.
    nums = J(1, 0, .)
    for (k = 1; k <= cols(na); k++) {
        v = strtoreal(strtrim(na[k]))
        if (v < .) nums = nums, v
    }
    for (j = 1; j <= st_nvar(); j++) {
        if (!st_isstrvar(j)) {
            hit = 0
            for (k = 1; k <= cols(nums); k++) {
                x = (st_vartype(j) == "float" ? "float(" + strofreal(nums[k], "%21.17g") + ")" : strofreal(nums[k], "%21.17g"))
                stata("quietly count if " + st_varname(j) + " == " + x)
                if (st_numscalar("r(N)") == 0) continue
                stata("quietly replace " + st_varname(j) + " = . if " + st_varname(j) + " == " + x)
                hit = 1
            }
            changed = changed + hit
            continue
        }
        t = strtrim(st_sdata(., j))
        isna = J(rows(t), 1, 0)
        for (k = 1; k <= cols(na); k++) isna = isna :| (t :== strtrim(na[k]))
        if (!any(isna)) continue
        changed++
        idx = selectindex(isna)
        t[idx] = J(rows(idx), 1, "")
        rest = select(t, t :!= "")
        if (!anyof(keep, j) & (rows(rest) == 0 | all(fw__plain_number(rest)))) {
            st_sstore(., j, t)
            conv = conv, st_varname(j)
        }
        else st_sstore(idx, j, J(rows(idx), 1, ""))
    }
    if (cols(conv)) {
        rc = _stata("quietly destring " + invtokens(conv) + ", replace" + (asfloat ? " float" : ""), 1)
        if (rc) fw_error("Could not convert " + invtokens(conv, ", ") + " to numbers after reading NA as missing.", rc)
    }
    st_local("fw_na_cols", strofreal(changed))
}

// Catalog aliases: stata_names maps a column name in the file to the
// variable name Stata uses. The column name stays as the variable label.
// Sets local fw_aliased.
void fw_stata_names(string scalar record)
{
    S = fw_S()
    base = "data." + record + ".stata_names"
    keys = fw_children(S, base)
    st_local("fw_aliased", "")
    if (cols(keys) == 0) return
    done = J(1, 0, "")
    for (j = 1; j <= st_nvar(); j++) {
        name = st_varname(j)
        lab = st_varlabel(j)
        orig = (lab != "" ? lab : name)
        if (!anyof(keys, orig)) continue
        alias = fw_setting(S, base + "." + orig)
        if (alias == "" | alias == name) {
            if (alias == name) done = done, alias
            continue
        }
        if (!st_isname(alias) | ustrlen(alias) > 32) {
            fw_error("stata_names for " + record + " maps " + orig + " to " + alias + ", which is not a valid Stata name." + fw_nl() +
                "Use letters, digits, and underscores, at most 32 characters, not starting with a digit.", 198)
        }
        if (_st_varindex(alias, 0) < .) {
            fw_error("stata_names for " + record + " maps " + orig + " to " + alias + ", but the file already has a column named " + alias + ".", 110)
        }
        st_varrename(j, alias)
        st_varlabel(j, orig)
        done = done, alias
    }
    st_local("fw_aliased", invtokens(done))
}

string scalar fw_smcl_escape(string scalar s)
    return(subinstr(subinstr(subinstr(s, "{", char(1)), "}", "{c )-}"), char(1), "{c -(}"))

// List the columns that import renamed: names over 32 characters, names
// that are not valid Stata names, and repeated names. import delimited and
// import excel keep the column name as the variable label. Lowercasing alone
// is not listed. Sets local fw_renamed.
void fw_import_renames(string scalar path)
{
    aliased = tokens(st_local("fw_aliased"))
    old = J(0, 1, "")
    renamed = J(0, 1, "")
    for (j = 1; j <= st_nvar(); j++) {
        name = st_varname(j)
        lab = st_varlabel(j)
        if (lab == "" | lab == name | ustrlower(lab) == ustrlower(name)) continue
        if (cols(aliased)) {
            if (anyof(aliased, name)) continue
        }
        old = old \ lab
        renamed = renamed \ name
    }
    st_local("fw_renamed", strofreal(rows(old)))
    if (rows(old) == 0) return
    printf("{txt}Warning: Stata renamed %s column%s of %s on import:\n", strofreal(rows(old)), rows(old) == 1 ? "" : "s", fw_smcl_escape(fw_basename(path)))
    w = max(udstrlen(old))
    if (w > 40) w = 40
    for (i = 1; i <= rows(old); i++) {
        why = (ustrlen(old[i]) > 32 ? "  (longer than 32 characters)" : "")
        printf("{txt}  %s%s -> {res}%s{txt}%s\n", fw_smcl_escape(old[i]), " " * max((0, w - udstrlen(old[i]))), renamed[i], why)
    }
    printf("{txt}Each variable keeps its column name as its label. To name the variables yourself, add stata_names to the catalog entry (see {help fw_use}).\n")
}

// fw_save to CSV or TSV under a catalog name with stata_names: write the
// file's own column names in the header, so R and Python read the names
// they expect.
void fw_csv_restore_names(string scalar record, string scalar path, string scalar delim)
{
    S = fw_S()
    base = "data." + record + ".stata_names"
    keys = fw_children(S, base)
    if (cols(keys) == 0) return
    fh = fopen(path, "r")
    header = fget(fh)
    if (header == J(0, 0, "")) {
        fclose(fh)
        return
    }
    eol = ""
    if (fw_endswith(header, char(13))) {
        header = substr(header, 1, strlen(header) - 1)
        eol = char(13)
    }
    names = fw__split_unquoted(header, delim)
    changed = 0
    for (i = 1; i <= cols(names); i++) {
        for (k = 1; k <= cols(keys); k++) {
            if (fw_setting(S, base + "." + keys[k]) != names[i]) continue
            orig = keys[k]
            if (strpos(orig, delim) | strpos(orig, fw_dq()) | strpos(orig, char(10))) {
                orig = fw_dq() + subinstr(orig, fw_dq(), fw_dq() + fw_dq()) + fw_dq()
            }
            names[i] = orig
            changed = 1
            break
        }
    }
    if (!changed) {
        fclose(fh)
        return
    }
    tmp = path + ".fwtmp"
    fw_rm(tmp)
    out = fopen(tmp, "w")
    fwrite(out, invtokens(names, delim) + eol + char(10))
    while ((chunk = fread(fh, 1048576)) != J(0, 0, "")) fwrite(out, chunk)
    fclose(fh)
    fclose(out)
    fw_copy(tmp, path)
    fw_rm(tmp)
}

// Whether the integrity ledger is live for this project.
real scalar fw_ledger_live()
{
    mode = strlower(fw_env("FW_LEDGER"))
    if (mode == "") {
        p = findexternal("fw_settings")
        if (p != NULL) mode = strlower(fw_setting(*p, "options.cloud_ledger"))
    }
    return(anyof(("live", "on", "true"), mode))
}

end
