---
id: publishing
title: Publishing
description: Destinations, folder bundles, Framework Cloud uploads, and private-path checks
section: features
position: 3
---

## File publishing

[fw_publish](ref:fw_publish) publishes a single file or directory as a versioned artifact: figures, tables, rendered HTML documents, or arbitrary data and archive files. Each publish appends a new version while preserving prior versions.

```stata
graph export "$fw_outputs_figures/price.png", replace
fw_publish "$fw_outputs_figures/price.png", title("Price and mileage")
```

For figures, export an SVG with [fw_graph](ref:fw_graph) and `transparent`. The SVG has no background, so Framework Cloud shows it on the page's color in light and dark mode. The scheme and the graph in memory are unchanged.

```stata
scatter mpg price
fw_graph price-mpg.svg, transparent
fw_publish "`r(path)'", title("Price and mileage")
```

Artifact kind is inferred from the file extension: `.png`, `.jpg`, `.svg`, `.gif`, and `.webp` map to `image`; `.html` maps to `html` and bundles any companion `<name>_files` directory; other extensions map to `file`. Override detection with `kind()`.

| Option | Effect |
|---|---|
| `slug()` | URL identifier for the artifact (defaults to the file stem) |
| `title()` | Display title shown to readers |
| `description()` | Short summary |
| `to()` | Destination name or driver |
| `visibility()` | `public`, `unlisted`, or `private` |
| `private` | Shorthand for `visibility(private)` |
| `includeprivate` | Confirms publishing from paths containing `private` |
| `kind()` | Explicit artifact kind override |

For model publishing with `fw_publish, estimates`, see [Estimation results](guide:estimates). For commands and their printed output, see [Code snippets](guide:snippets).

## Directory and wildcard bundles

Passing a directory path publishes every file inside that directory and its subdirectories as a single artifact, matching `publish_dir()` in R and Python. Passing a wildcard pattern such as `"$fw_outputs_figures/*.png"` bundles matching files in that directory without recursing into subdirectories.

```stata
fw_publish "$fw_outputs_figures/meeting", title("Meeting figures")
fw_publish "$fw_outputs_figures/*.png", slug(all-figures)
```

Relative paths within the directory are preserved, `slug()` and `title()` default to the directory name, and the artifact kind defaults to `html`. If the directory has no `index.html`, Stata generates a directory listing page matching `framework-py`. On Framework Cloud, multi-file bundles open at `index.html` or the first top-level HTML page. Every bundled file is checked against the [private-path rule](#private-paths), and `r(files)` reports the file count.

## Destinations

When `to()` is omitted, `fw_publish` uses `publish.default` from `settings.yml`, falling back to Framework Cloud. Named destinations live under `publish.destinations`:

```yaml
default:
  publish:
    default: lab
    destinations:
      lab:
        driver: folder
        path: /Volumes/lab/published
        visibility: private
```

```stata
fw_publish "$fw_outputs_figures/price.png", to(lab)
```

`to()` accepts a configured destination name or a driver name (`cloud`, `folder`, `github`, or `s3`). Because folder destinations require a target path, bare `to(folder)` stops with an error; define a named destination in `settings.yml` instead.

| Driver | Handler |
|---|---|
| `folder` | Stata |
| `cloud` | Stata (`curl`) |
| `github` | `fw` or `framework-py` |
| `s3` | `fw` or `framework-py` |

GitHub Pages and S3 require a configured backend. See [Backends](guide:backends).

## Folder destinations

Folder destinations write the standard `framework.bundle/v1` structure to local disks or mounted network shares:

- Artifact files with SHA-256 checksums
- `artifact.json` and `representation.json`
- `index.html`, a self-contained offline reader
- Versioned subdirectories (`v/1`, `v/2`, and subsequent versions)

Top-level `index.html` and `index.json` files catalog every published artifact in the destination directory. If the destination specifies `visibility`, `visibility()` must match it; destinations without `visibility` reject per-call `visibility()` overrides.

When `.env` includes `FW_PROJECT_TOKEN`, folder publishes also register artifact metadata and checksums with Framework Cloud while leaving all files on the local or mounted folder.

## Framework Cloud

Cloud uploads transfer files over HTTPS via `curl`, authenticating with `FW_PROJECT_TOKEN` in the project's `.env` file:

```sh
FW_PROJECT_TOKEN=paste-the-project-token-here
```

Issue project tokens from the project's **Computers & tokens** page in Framework Cloud, and keep `.env` excluded from Git. Stata resolves the server URL from `FW_CLOUD_URL` in `.env`, then the process environment, then the saved login server. When `.env` has `FW_PROJECT_TOKEN` but no `FW_CLOUD_URL`, publishing stops instead of using the saved login. Add `FW_CLOUD_URL` to `.env`. With no server set, publishing stops rather than use `https://framework.pub`.

HTML files with a companion `<name>_files` directory upload as a single ZIP bundle.

After a Cloud publish, `fw_publish`, `fw_dag`, and `fw_snippet end` print the version and two links:

```text
Published version 3.
Share:  https://framework.pub/go/az7h
Manage: https://framework.pub/artifacts/123
```

Share is the link to paste into a blog or site that takes Framework embeds: a public artifact's short link, or an unlisted artifact's own link. Private and password-protected artifacts have none. Manage is the owner's page for the artifact on Framework Cloud. `r(embed_link)` and `r(artifact_url)` hold them. An older server, or fw before 0.8.6, reports neither, and the first line names the published link instead.

New Cloud artifacts default to `unlisted` visibility (accessible to anyone with the link and omitted from public indexes). Subsequent publishes without `visibility()` preserve the artifact's existing visibility. Setting `slug()` assigns the readable identifier without altering visibility.

## Version flattening

```stata
fw_flatten price-mileage, confirm
```

`fw_flatten` makes an artifact's newest version its version 1. Framework Cloud deletes every older version and its files for good. Trash keeps no copy. Links and embeds of old versions open the latest one, and collections and reports that pinned an old version show version 1. The next publish continues after the highest old version number.

```text
Flattened price-mileage to version 1; removed 4 older versions.
Manage: https://framework.pub/artifacts/123
```

Interactive sessions ask before flattening. Batch mode stops with error 198 unless `confirm` is given. `fw_flatten` uses the project token, as `fw_publish` does, or the account token from `fw_login` outside a project. A project token reaches only its own project's artifacts. With the account token, `project()` names the project when several projects share the slug. Artifacts published to GitHub Pages, S3, or a folder have no versions on Framework Cloud, and Cloud refuses them. `r(artifact_url)`, `r(version)`, and `r(removed)` hold the result.

## Project structure

```stata
fw_structure, notes(scripts "Analysis do-files" README.md "Start here") publish
```

`fw_structure` prints the project's folder tree and uploads nothing. With `publish`, it publishes a `tree` artifact that a tutorial or course page embeds to explain the project's layout. Ignored paths show the `.gitignore` rule that hides them. The tree holds names only.

Ignored and private paths never publish their names. An ignored folder publishes as a stub with its rule and a file count. Ignored files publish as one group per rule and folder, with a count. A folder named `private` or ending in `_private`, or a settings folder marked private, publishes as a stub with a file count. `.git` is always left out. Symbolic links show as files and are never followed. The local tree lists ignored files by name, at most 20 per folder and rule.

```text
my-project/
├── data/
│   ├── private/   private · 1 file
│   └── raw/       ignored by data/raw/ (.gitignore:1) · 2 files
├── outputs/
│   ├── table.csv
│   └── *.rds      ignored by *.rds (.gitignore:2) · 2 files
└── README.md      Start here
```

Git decides what is ignored when the project is in a git work tree. Without git, `fw_structure` reads the root `.gitignore`. Folders such as `fw_structure scripts outputs` publish as one tree. `depth()` limits the levels listed, `exclude()` leaves paths out with no stub, `ignored(hide)` leaves ignored paths out, and `open()` and `highlight()` mark paths for embeds. The slug defaults to `structure`, or `structure-<folder>` for one subfolder.

## Display settings

`display()` sets what embeds of an artifact show on other sites, such as blog posts. It takes `key=on` or `key=off`, separated by spaces:

```stata
fw_dag "age -> smoking -> cancer" "age -> cancer", exposure(smoking) outcome(cancer) display(analysis=on dagitty=on)
fw_publish, estimates display(details=off)
```

| Key | Applies to | Off means |
|---|---|---|
| `title`, `description`, `author` | all | The embed leaves it out. |
| `credit` | all | No link back to the artifact on Framework Cloud. |
| `details` | models and tests | No details section. |
| `variable_tips` | models | No tips on terms. |
| `column_summaries` | tables | No column summaries in tips. |
| `output` | code snippets | The output starts hidden. |
| `links` | code snippets | No notebook and model links. |
| `legend`, `analysis`, `dagitty`, `code` | DAGs | No role legend, analysis, DAGitty code, or source code. |
| `interactive` | Vega-Lite charts | The static image shows instead. |
| `notes` | folder trees | No notes beside paths. |
| `ignored` | folder trees | No ignored stubs or groups. Private stubs stay. |

Settings are on by default, except that a DAG embeds as its drawing alone: its `description`, `analysis`, `dagitty`, and `code` start off. Framework Cloud keeps an artifact's settings across versions. A publish changes only the keys it names, and a publish without `display()` changes nothing. The reader page always shows everything. An unknown key or a value other than `on` or `off` stops with error 198 before anything is published.

`fw_publish`, `fw_dag`, `fw_structure`, and `fw_snippet end` take `display()`. The core backend and framework-py send it to Framework Cloud. The `fw` backend needs fw 0.8.3 or newer. Folder destinations ignore it.

## Private paths

Publish from a clean folder. Framework rejects symbolic links, junctions, repository metadata such as `.git`, and common credential paths such as `.env`, even with `includeprivate`. A folder destination needs a dedicated site index. Updates preserve unrelated files and stop if the artifact would overwrite an unmanaged file.

Any file whose full path contains `private` (case-insensitive) requires explicit confirmation before publishing. Interactive Stata prompts for confirmation. Batch mode stops with error 198 unless `includeprivate` is passed. Note that `private` sets `visibility(private)` and does not bypass the path check.

```stata
fw_publish "$fw_outputs_private/table.csv", to(lab) includeprivate
```

R, Python, and `fw` enforce the same check. Framework never uploads files without an explicit publish call.

## Stored results

| Macro / scalar | Description |
|---|---|
| `r(url)` | Published reader URL when supported by the destination |
| `r(location)` | Output directory path for `folder` destinations |
| `r(version)` | Published version number |
| `r(version_url)` | Version-specific URL |
| `r(embed_link)` | Share link, to paste into a site that takes Framework embeds, when Cloud gives one |
| `r(artifact_url)` | Manage link, the owner's page for the artifact on Cloud |
| `r(unchanged)` | `1` when Cloud kept the latest version of an unchanged code snippet |
| `r(destination)` | Destination name |
| `r(driver)` | `cloud`, `folder`, `github`, or `s3` |
| `r(backend)` | `core`, `cli`, or `python` |
| `r(slug)` | Stored artifact slug (trailing `.html` is stripped on Cloud) |
| `r(file)` | Published path, or the `saving()` path for `estimates` |
| `r(files)` | Number of files published |

All backends populate this return set. Fields unsupported by a given driver or backend (such as `r(location)` on Cloud, or `r(version)` via `framework-py` on Cloud, GitHub Pages, and S3) return empty.
