# Framework for Stata 0.3.18 audit

Reviewed commit `dfa2c90` on December 12, 2026. All 13 findings below were reproduced on macOS with Stata/MP 14.2. The examples describe disposable projects. **Do not run the overwrite cases on working data.** The proposed fixes describe regression test expectations. The findings describe the original audit. The follow-up fixes and regression tests are in this working tree.

## Critical

### 1. Folder publishing deletes unrelated files and can delete through links

[Folder delivery](ado/fw_publish.mata#L351) creates a version from the incoming bundle, removes every existing file and every directory except `v`, then repopulates the target. [Recursive removal](ado/fw_core.mata#L171) follows directory links.

With a folder destination at `site`, I put an unrelated `notes.txt` in `site/report`. The first `fw_publish report.txt` removed the note. Version 1 contained only the new artifact. In a second test, a link inside the destination pointed to a disposable directory outside the project. Publishing deleted the marker in that external directory. Both commands reported success.

Refuse an existing nonempty target unless it belongs to the specified artifact. Check the entire destination path for links before writing. Replace only files the previous manifest owns, preserve unmanaged files, and never recurse through a link during cleanup. Test first publication, slug collisions, and updates separately.

### 2. A partial import can truncate locked data

[Signature check](ado/fw_data.mata#L422) accepts alternate imports when the file digest matches. [Read bookkeeping](ado/fw_use.ado#L101) then replaces the locked record's signature with the imported subset's signature. The [save guard](ado/fw_data.mata#L179) treats the subset as the complete dataset.

I configured `lockedcsv` with `locked: true` and a CSV containing a header and three data rows. These commands succeeded without `unlock`.

```stata
fw_use lockedcsv, clear
fw_use lockedcsv, clear options(rowrange(1:2))
fw_save lockedcsv, replace
```

Only one row remained. Keep import-specific signatures separate from evidence that an overwrite preserves the complete file. For delimited files, stage and compare the proposed output before replacing a locked file. Cover partial **first** reads too. A separate test with `options(novar)` removed a locked CSV header with unchanged in-memory data.

## High

### 3. A catalog entry can silently defeat an explicit save lock

[Lock lookup](ado/fw_data.mata#L152) skips every record whose name has a catalog path, including entries that never specified a lock policy. With a path-only catalog entry, `fw_save catalog, lock`, a change to `mpg`, and `fw_save catalog, replace` succeeded. The changed data replaced the locked file. The same lookup serves the table guard.

Distinguish a missing setting from an explicit `locked: false`. Use one lock decision for reads, saves, and tables. Test all three catalog states and require error 608 for changed data under an effective lock.

### 4. A stale in-memory copy can overwrite external edits

[Record matching](ado/fw_data.mata#L151) skips a noncatalog lock as soon as the memory signature matches. It never verifies the file digest as [the catalog branch does](ado/fw_data.mata#L227).

I locked `inputs.dot`, used `preserve`, edited the data and wrote the underlying DTA with ordinary Stata `save, replace`, then ran `restore`. Running `fw_save inputs.dot, replace` discarded the on-disk edits with return code 0. Require both checks for the same-data exception and preserve the file when either check fails or cannot be made.

### 5. Folder publishing can include private files and project credentials

[Selection](ado/fw_publish.mata#L93) uses a [recursive walk](ado/fw_core.mata#L144) that includes dotfiles and follows links. [Private checking](ado/fw_publish.mata#L72) sees only the spelled paths.

I placed a dummy `.env` and a link named `link` pointing to a private directory in `public`. Batch `fw_publish public` copied both the dummy file and the private file into the current artifact and version 1 without confirmation. The test used a local destination. Cloud staging uses the same selection. No real credentials were used.

Reject or explicitly review links and exclude credential files and repository internals by default. Preview the exact selection before delivery. Apply the same policy to wildcards, HTML assets, and every backend.

### 6. Save containment checks miss linked directories

[The root check](ado/fw_data.mata#L194) compares normalized text. With a project directory link pointing to a sibling folder, `fw_save link/escape.dta` wrote into that sibling without `outside`. Resolve existing ancestors and the final target before checking the project boundary and matching locks. Include nonexistent leaf files in the tests.

### 7. Selecting a link as the tree root exposes private filenames

[Tree selection](ado/fw_structure.mata#L545) accepts a link as the starting directory. [Link discovery](ado/fw_structure.mata#L320) changes into that directory before searching, so it misses the link itself. With the link from finding 5, `fw_structure public/link, saving(tree.json)` included both private filenames in the saved tree. Validate every selected path component from the project root before descending. Test links both as the selected folder and as an ancestor.

### 8. Restored estimates lose their private source

[Estimate publishing](ado/fw_publish.ado#L104) decides privacy from the current dataset. I fit and stored a model from `private/cars.dta`. Batch publishing correctly stopped with error 198. After `sysuse auto, clear` and `estimates restore cars`, the same model published to the local site without confirmation.

Associate provenance with the fit when possible. Require explicit confirmation for restored estimates when the original source cannot be verified. Test both stored and disk-loaded estimates.

### 9. Model summaries can describe different data from the fitted coefficients

[Variable summaries](ado/fw_estimates.mata#L536) apply the estimation sample mask to current values. After `sysuse auto`, `regress price mpg`, and `replace mpg = 999`, the model JSON retained the fitted slope of about −238.89 while reporting one distinct predictor value and a mean of 999.

Check fit-time data identity before generating summaries. If identity cannot be established, omit the summaries with a clear notice or label them as current-data summaries. Test changes that preserve row count and sample membership.

## Medium

### 10. Unlocking by path leaves the original name locked against an obsolete digest

[Plain-path recording](ado/fw_save.ado#L49) uses a different key from a dot name. [Record updates](ado/fw_data.mata#L345) match only the key. I saved `inputs.another, lock`, edited the data, and ran `fw_save inputs/another.dta, replace unlock`. The save succeeded, but `fw_use inputs.another, clear` immediately failed with error 459. Reconcile aliases by file identity on an authorized replacement, respecting explicit catalog policy.

### 11. A directory named root corrupts project state across project switches

[Project loading](ado/fw_core.mata#L1024) sets the root global before clearing old directory globals and assigning new ones. With `directories.root` set to `subfolder`, the printed project root was correct but `r(root)` pointed to the subfolder. Loading another project without that key cleared the new root entirely. Reserve internal global names, clear old folder globals first, and verify that returned, global, and internal roots agree across switches.

### 12. The local test script returns success when tests fail

[The wrapper](scripts/local-test.sh#L18) ends with a summary filter. In an isolated copy I enabled net installation and added one test containing `assert 0`. Stata logged error 9 and one failure. The shell returned 0. Require the exact final success marker and zero failures, and fail on missing or incomplete logs. Apply the same check to the [remote wrapper](scripts/jhpce-test.sh#L12), which also ends with a filter.

### 13. Custom missing markers can break CSV rows

[CSV numeric output](ado/fw_outputs.mata#L197) inserts a user-supplied missing marker verbatim. With two columns and one missing numeric value, `fw_table sample, na("N,A")` emitted `N,A,A` under `x,y`. Reject markers containing CSV delimiters, quotes, or line breaks, or encode them consistently. Test by parsing the output and checking every row width.

## Verification and limits

- The unchanged local suite passed 199 tests with zero failures and six skips. It exercised the CLI and a mock Cloud server. The six skips covered two newer Bayesian features, two raster-dependent cases, online SSC installation, and Stata's Python integration.
- A second run from an isolated package installation passed the same 199 tests and failed only the deliberately added assertion from finding 12.
- The Stata 14 compatibility checker passed. The documentation build produced 16 reference entries and 11 guides. Full schema validation was skipped because the external schema was unavailable.
- No production Cloud publishing, Windows or Linux runtime tests, newer Stata runs, or live GitHub or S3 deliveries were performed. The deletion and disclosure tests used temporary local destinations and synthetic files.
