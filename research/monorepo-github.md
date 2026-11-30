# Monorepo on GitHub: importing a repo with history, and tags, Releases and CI per folder

Research for [Monorepo on GitHub: importing a repo with history, and tags, Releases and CI per folder](https://github.com/jensdenbraber/ProjectLars/issues/133), on the map [One repo and a Pi image for Lars's software](https://github.com/jensdenbraber/ProjectLars/issues/129). It maps options for [Tags and Releases per folder](https://github.com/jensdenbraber/ProjectLars/issues/135), [Secrets, and Wi-Fi at build time or flash time](https://github.com/jensdenbraber/ProjectLars/issues/137) and [CI per folder](https://github.com/jensdenbraber/ProjectLars/issues/141). It designs nothing and picks no winner.

**Checked:** 2026-11-30. Versions, dates and line numbers are as of that day. Source links point at fixed tags or commits where the source has them. GitHub Docs pages have no versions, so those links are to the live page.

**Method:**

- Read ProjectLars at `dev` [`a25ac63`](https://github.com/jensdenbraber/ProjectLars/tree/a25ac6385fd13015dfb6cafdeb6d1d2ab498ab86) and `ProjectLars.Devices` at [`412dfdb`](https://github.com/jensdenbraber/ProjectLars.Devices/tree/412dfdb3df96e52582926908de964211192081ce), including their full Git history. Read both repos' settings, branch protection, Releases and issues through the GitHub API (read only).
- Read the docs at fixed versions: Git [`v2.55.0`](https://github.com/git/git/tree/v2.55.0), git-filter-repo [`v2.47.0`](https://github.com/newren/git-filter-repo/tree/v2.47.0), GitHub CLI [`v2.106.0`](https://github.com/cli/cli/tree/v2.106.0) (source), release-please [`v17.11.2`](https://github.com/googleapis/release-please/tree/v17.11.2), release-please-action [`v5.0.0`](https://github.com/googleapis/release-please-action/tree/v5.0.0), Changesets 3.1.0 ([changesets.dev](https://changesets.dev)) and npm CLI [`v11.21.3`](https://github.com/npm/cli/tree/v11.21.3). Read the GitHub Docs pages linked below.
- **Experiments in throwaway clones**, fresh from GitHub, with Git 2.55.0.windows.3 and git-filter-repo 2.47.0: five ways to bring the firmware into `firmware/` (see [How the import experiment was run](#how-the-import-experiment-was-run)). Also `npm version` inside a subfolder, with npm 10.9.4. **Nothing was pushed, tagged or released.**
- Looked at how public repos with several released parts tag and release: kustomize (`kustomize/v5.8.3`), Bun (`bun-v1.4.5`), Biome (`@biomejs/biome@2.6.9`) and npm CLI (`libnpmpack-v8.0.6`). Used the Releases API and `curl -I` on their Release, download and archive URLs.
- **`authorization.h` was only scanned with its values masked.** Each string literal in every version of the file was classified as "placeholder" (`"<ssid>"` or `"<password>"`) or "other", with its length, and never printed.
- Anything not confirmed by a source or an experiment is marked _inference_ or _not verified_, and collected under [Open gaps](#open-gaps).

## The question

- **Importing with history:** `git filter-repo --to-subdirectory-filter` plus a merge with `--allow-unrelated-histories`, `git subtree add`, and others. How `git log --follow`, blame and GitHub's file history behave afterwards. Removing one file from history while importing, and whether that still helps once the source repo has been public.
- **Tags per folder:** naming conventions (`dashboard/v1.2.0`, `dashboard-v1.2.0`, `dashboard@1.2.0`), what GitHub Releases does with each, and how the repo-wide "Latest" Release affects `/releases/latest/download/<asset>` URLs when several folders release.
- **Workflows per folder:** `paths` filters and how they behave on tag pushes, required status checks when a path filter skips a workflow, reusable workflows. Release tools that understand monorepos (release-please, Changesets) and whether they're worth it for a one-person repo.
- **Dependabot** for several directories and ecosystems in one repo.
- **Archiving:** moving open issues out of a repo before archiving it (`gh issue transfer`), and what an archived repo still shows and allows.

## Answer in brief

- **Correction to the map: the Wi-Fi password is not in `ProjectLars.Devices`.** Every version of its three `authorization.h` files holds only the placeholders `"<ssid>"` and `"<password>"`, locally and on GitHub. **Non-placeholder values are in ProjectLars's own history** instead: one commit on 2021-09-22 put a 7-character and a 16-character string into `EmbeddedDevices/old/WaterTankLevels/authorization.h`, and a commit the same day put the placeholders back. _Inference:_ these are Lars's Wi-Fi SSID and password. That commit is reachable from `dev` and from 24 of the 25 branches on GitHub. So stripping a file while importing `ProjectLars.Devices` removes nothing that matters.
- **The firmware's history is mostly in ProjectLars already.** ProjectLars held the Fresh water sensor's sketch from 2021-08-15 until 2021-11-01, when it was removed. `ProjectLars.Devices` got a byte-identical copy that day and never changed it. Its 6 commits add only a README, a `.gitignore`, the copy itself and two edits to its workflow.
- **Five ways to bring it in, all tried:**
  - **filter-repo then merge** rewrites the 6 commits so their paths start with `firmware/`. Plain `git log -- firmware/…` and blame then work with no flags. It changes every SHA and drops the GitHub signatures on two commits.
  - **`git subtree add`** keeps the original SHAs. But `git log -- firmware/…` shows only the merge commit, and `--follow` shows nothing unless you add `-m`.
  - **`git mv` into `firmware/` first, then merge** keeps the SHAs. `--follow` then reaches back to 2021-08-15 through both repos' histories.
  - **Restoring from ProjectLars's own history** (no import at all) gives the same `--follow` reach, without `ProjectLars.Devices`' 6 commits.
  - **`git subtree add --squash`** imports no history.
  - **Blame never reaches the 2021-08 commits**, because `ProjectLars.Devices` started from a copy, not from that history.
  - **A pull request must be merged with a merge commit.** Squash or rebase would flatten or rewrite the imported commits.
- **Tags:** Git accepts all three styles. GitHub's Release pages, asset downloads and source archives worked for each in the repos checked. Tag filters in workflows match `dashboard/v*` because `*` stops at `/`. **`npm version` makes no tag at all when `package.json` is in a subfolder.**
- **"Latest" is one Release per repo.** `/releases/latest/download/<asset>` redirects to whatever Release is marked Latest, and gives 404 if that Release lacks the asset. npm CLI shows it: its Latest is `libnpmpack-v8.0.6`. A Release can opt out with `make_latest: false` (`gh release create --latest=false`). Drafts and prereleases can never be Latest. Today ProjectLars's Latest is the old `testversion`.
- **Workflows:** all workflow files must sit in `.github/workflows` at the repo root. **Path filters are not evaluated for tag pushes.** A workflow that a path filter skips leaves its required check "Pending", which blocks merging. A job skipped by an `if:` counts as "Success". `dev` has no required checks today.
- **Release tools:** release-please (Release PRs from Conventional Commits, `<component>-v<version>` tags) and Changesets (one change file per change, `pkg@version` tags, a `package.json` in every released folder) both handle several folders. Tags they create with the default `GITHUB_TOKEN` start no other workflow. The plain alternative is a hand-made tag and a workflow that builds and releases, which is what [Toolchain and repo layout for the fresh Dashboard](https://github.com/jensdenbraber/ProjectLars/issues/85) decided for `v*`.
- **Dependabot:** one file, one entry per ecosystem, each with a list of `directories` (globs allowed). It supports npm, GitHub Actions, pip, uv and Docker. **It has no Arduino or Debian/apt ecosystem**, so the firmware's libraries and the Pi's packages get no update pull requests.
- **Archiving:** transfer issues first, because an archived repo's issues are read-only. A transfer keeps comments and assignees, keeps labels that exist by name in the target, and redirects the old URL. An archived repo stays fully viewable and can be forked, starred and unarchived.

## Correction: where the Wi-Fi password is

The map says Lars's Wi-Fi SSID and password are committed in plain text in `ProjectLars.Devices` commit `bb8ddf8`. The history says otherwise.

| Fact | Source |
|---|---|
| `ProjectLars.Devices` has three `authorization.h` files. All were added in [`bb8ddf8`](https://github.com/jensdenbraber/ProjectLars.Devices/commit/bb8ddf83db5f9d18fa450e30644ace6b68e93721) and never changed. Every string literal in them is `"<ssid>"` or `"<password>"` | Masked scan of every commit in a fresh clone; the same scan via the GitHub contents API at `bb8ddf8` and `main` |
| This matches the earlier finding that "Git holds only the placeholders" | [Updating Lars's software without a laptop](https://github.com/jensdenbraber/ProjectLars/issues/115), research file [`software-updates-in-place.md`](https://github.com/jensdenbraber/ProjectLars/blob/research/software-updates-in-place/research/software-updates-in-place.md) |
| GitHub records no rewrites of `ProjectLars.Devices`: `main` is at `412dfdb`, last pushed 2021-11-01, no forks | GitHub API `repos/jensdenbraber/ProjectLars.Devices`, `…/activity`, `…/forks` |
| **ProjectLars's own history** has five versions of `authorization.h` under `EmbeddedDevices/`. Four are placeholders. **One, added in a commit on 2021-09-22 to `EmbeddedDevices/old/WaterTankLevels/authorization.h`, holds two other strings, 7 and 16 characters long.** A second commit the same day put the placeholders back | Masked scan of every commit on `dev`. The commit's SHA is left out of this public file on purpose |
| That commit is reachable from `dev` and from 24 of the 25 branches on GitHub. 112 of `dev`'s 150 commits come after it. ProjectLars has no forks and 30 pull requests | `git branch --contains` and `git rev-list --count` in a fresh bare clone; GitHub API |
| _Inference:_ the two strings are Lars's Wi-Fi SSID and password, public since 2021-09-22. Whether they are still in use was not checked | Lengths only; values deliberately not read |

What this means for the import:

- Stripping `authorization.h` while importing `ProjectLars.Devices` removes placeholders only.
- Taking the values out of public history would mean rewriting ProjectLars's own history from 2021-09-22 onwards, on every branch. GitHub's guide lists the side effects: clones from before can push the data back, closed pull requests lose their diffs, signatures are lost, and "clueful users with an existing clone" can use the divergence to find the data ([Side effects of rewriting history](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/removing-sensitive-data-from-a-repository#side-effects-of-rewriting-history)).
- Both GitHub and git-filter-repo say to **revoke or rotate a leaked secret first**, which "may be sufficient" on its own ([GitHub](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/removing-sensitive-data-from-a-repository), [filter-repo manual L796–L801](https://github.com/newren/git-filter-repo/blob/v2.47.0/Documentation/git-filter-repo.txt#L796-L801)). For Wi-Fi, rotating means changing the password on Lars's access point (_inference_).

## Importing with history

### What there is to import

| Fact | Source |
|---|---|
| ProjectLars's `dev` already holds the Fresh water sensor's sketch history: 13 commits under `EmbeddedDevices/`, from [`2a8949b`](https://github.com/jensdenbraber/ProjectLars/commit/2a8949b62b90fb0340a57f97382410409cfdb11b) "Create WaterTankLevels.ino" (2021-08-15) to [`eede0d2`](https://github.com/jensdenbraber/ProjectLars/commit/eede0d27c0d2e13d38f10bdcc28353510756478f) "remove code related to devices" and [`7d0bf42`](https://github.com/jensdenbraber/ProjectLars/commit/7d0bf42afcd53be1a78c1138fdc02873294ac5aa) "Delete authorization.h" (both 2021-11-01). Its `embedded_devices.yml` workflow went in [`8f1c368`](https://github.com/jensdenbraber/ProjectLars/commit/8f1c36827cc26ee95af002adf3c914c5447a10f9) | `git log dev -- EmbeddedDevices .github` |
| **`ProjectLars.Devices`' `EmbeddedDevices/` is byte-identical to ProjectLars's just before `eede0d2`** (same tree hash `a441414`), at `bb8ddf8` and still at `412dfdb` | `git rev-parse eede0d2^:EmbeddedDevices`, `bb8ddf8:EmbeddedDevices` and `412dfdb:EmbeddedDevices` |
| `ProjectLars.Devices` has 6 commits: "Initial commit" (README, `.gitignore`), a `.gitignore` update, "Watertank sensor" (the copy), two workflow edits and a README edit. No tags. No commit message mentions an issue number. Two commits were made on GitHub's web editor and carry GitHub's signature ("Verified") | [Commit list](https://github.com/jensdenbraber/ProjectLars.Devices/commits/412dfdb3df96e52582926908de964211192081ce); `git cat-file` (`gpgsig` header); API `commits/412dfdb` → `verified: true` |
| Its workflow runs `on: push`, compiles `./EmbeddedDevices/WaterTankLevels/WaterTankLevels.ino` for `esp8266:esp8266:d1` and keeps no binary | [`embedded_devices.yml` L2, L36, L62](https://github.com/jensdenbraber/ProjectLars.Devices/blob/412dfdb3df96e52582926908de964211192081ce/.github/workflows/embedded_devices.yml#L62) |
| ProjectLars's `dev` requires a pull request (0 approvals). Admins are not held to it (`enforce_admins: false`). No required status checks. Linear history not required. Merge commits, squash and rebase are all allowed | API `branches/dev/protection` and `repos/jensdenbraber/ProjectLars` |

### The options, as tried

All five ran against fresh clones of both repos, on a branch from `dev`. "The sketch" is `WaterTankLevels.ino`, which only the "Watertank sensor" commit touched in `ProjectLars.Devices`.

| Option | Commands | Imported SHAs | `git log -- firmware/<sketch>` | `git log --follow` | `git blame` | Notes |
|---|---|---|---|---|---|---|
| **A. filter-repo, then merge** | In a fresh clone of `ProjectLars.Devices`: `git filter-repo --to-subdirectory-filter firmware`. In ProjectLars: fetch it, `git merge --allow-unrelated-histories` | **All 6 rewritten** | 1 commit (the rewritten "Watertank sensor"). `git log -- firmware/` lists all 6 | Same as without | The rewritten "Watertank sensor" | The two GitHub signatures are **dropped**. Old SHAs exist only in the archived repo |
| **A′. filter-repo with renames and stripping** | As A, but `--path-rename EmbeddedDevices/:firmware/` (plus renames for `.github/`, `README.md`, `.gitignore`) and `--invert-paths --path …/authorization.h` | All 6 rewritten | As A, at `firmware/WaterTankLevels/…` | As A | As A | `authorization.h` gone from the imported commits, but still in 6 of ProjectLars's own commits |
| **B. `git subtree add`** | `git subtree add --prefix=firmware <ProjectLars.Devices URL> main` | **Kept** | Only the merge commit | **Nothing** (0 commits). With `-m`: 13, mixing in ProjectLars's own `EmbeddedDevices/` history | Original `bb8ddf8` | Merge message gets `git-subtree-dir`, `git-subtree-mainline` and `git-subtree-split` lines |
| **B′. `git subtree add --squash`** | As B, with `--squash` | None imported | One squashed commit | 0 | The squashed commit | The original commits are not reachable from any branch. Only the message names `412dfdb` |
| **C. `git mv` first, then merge** | In a clone of `ProjectLars.Devices`: `git mv` everything into `firmware/`, commit. In ProjectLars: `git merge --allow-unrelated-histories` | **Kept**, plus 1 move commit | Only the move commit | **10 commits, back to 2021-08-15**: the move, then both repos' histories at the old path | Original `bb8ddf8` | One extra commit in the history |
| **D. Restore from ProjectLars's own history** | `git checkout eede0d2^ -- EmbeddedDevices`, commit; then `git mv EmbeddedDevices firmware`, commit | No import | Only the move commit | **10 commits, back to 2021-08-15** | The restore commit | `ProjectLars.Devices`' 6 commits stay only in the archived repo |

Notes on the results:

- **Why `--follow` reaches 2021 in C and D but not in A:** `--follow` follows a rename, then keeps following the old path name back through history. In C and D the old path `EmbeddedDevices/WaterTankLevels/WaterTankLevels.ino` also exists in ProjectLars's own history, so the walk continues into it. In A the files were born under `firmware/`, so there is no rename to follow (_inference_ from the outputs, and from `--follow` "Continue listing the history of a file beyond renames" in [`git-log.adoc` L30–L32](https://github.com/git/git/blob/v2.55.0/Documentation/git-log.adoc?plain=1#L30-L32)).
- **Blame follows whole-file renames automatically** ([`git-blame.adoc` L26–L28](https://github.com/git/git/blob/v2.55.0/Documentation/git-blame.adoc?plain=1#L26-L28)). It still stops at `ProjectLars.Devices`' "Watertank sensor" commit, or at the restore commit in D. `-C -C -C` (copy detection) changed nothing in C or D.
- **filter-repo refuses to run on a clone that isn't fresh** and removes the `origin` remote afterwards, so nobody pushes the rewritten history back by accident ([manual L73–L75](https://github.com/newren/git-filter-repo/blob/v2.47.0/Documentation/git-filter-repo.txt#L73-L75), [L741–L754](https://github.com/newren/git-filter-repo/blob/v2.47.0/Documentation/git-filter-repo.txt#L741-L754)). `--to-subdirectory-filter <dir>` is the same as `--path-rename :<dir>/` ([L161–L163](https://github.com/newren/git-filter-repo/blob/v2.47.0/Documentation/git-filter-repo.txt#L161-L163)). It drops signatures it can no longer vouch for ([GitHub](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/removing-sensitive-data-from-a-repository#side-effects-of-rewriting-history)), and that's what the experiment showed.
- **Importing from a fresh clone matters.** filter-repo and `git subtree add` only see committed objects. Copying files from a working copy instead would carry uncommitted local edits along, such as real values typed into `authorization.h` (_inference_).
- `--allow-unrelated-histories` is needed to merge "histories of two projects that started their lives independently" ([`merge-options.adoc` L204–L210](https://github.com/git/git/blob/v2.55.0/Documentation/merge-options.adoc?plain=1#L204-L210)). `git subtree add` does this for you, and with `--squash` imports "only a single commit" ([`git-subtree.adoc` L70–L77, L165–L168](https://github.com/git/git/blob/v2.55.0/contrib/subtree/git-subtree.adoc?plain=1#L70-L77)). GitHub documents the same subtree merge by hand: `git merge -s ours --no-commit --allow-unrelated-histories`, then `git read-tree --prefix=…` ([About Git subtree merges](https://docs.github.com/en/get-started/using-git/about-git-subtree-merges)).

**GitHub's file history:** since 2022 it shows when a file "was renamed, similar to `git log --follow`" ([changelog](https://github.blog/changelog/2022-06-06-view-commit-history-across-file-renames-and-moves/)). GitHub's blame view has a "View blame prior to this change" link and honours a `.git-blame-ignore-revs` file in the repo root ([Tracking changes in a file](https://docs.github.com/en/repositories/working-with-files/using-files/tracking-changes-in-a-file)). _Not verified_ for these imports, because nothing was pushed. _Inference:_ A shows the imported commits in GitHub's history for `firmware/…` directly. B, C and D depend on GitHub following a rename through a merge commit or a move commit.

**Merging the import through a pull request:**

- **Squash and merge** makes all the pull request's commits "into a single commit", so the imported history is lost ([About pull request merges](https://docs.github.com/en/pull-requests/reference/pull-request-merges#squash-and-merge-your-commits)).
- **Rebase and merge** "always updates the committer information and creates new commit SHAs" ([same page](https://docs.github.com/en/pull-requests/reference/pull-request-merges#rebase-and-merge-your-commits)). _Inference:_ for B and C it would also drop the merge commit and replay the imported commits at their old root paths.
- **Create a merge commit** keeps the imported commits as they are. So does a direct push by the owner, since `dev` doesn't hold admins to its rules (API above).

**What comes along with the import:**

- `.github/workflows/embedded_devices.yml` lands at `firmware/.github/workflows/`. Workflows only run from "the `.github/workflows` directory of your repository" ([Workflow syntax](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#about-yaml-syntax-for-workflows)), so it would stop running (_inference_). Its compile path also changes.
- `ProjectLars.Devices`' `.gitignore` lands in `firmware/` and keeps working there, because a `.gitignore`'s patterns "match relative to the location of the `.gitignore` file" ([`gitignore.adoc` L31–L33](https://github.com/git/git/blob/v2.55.0/Documentation/gitignore.adoc?plain=1#L31-L33)).
- Its README lands in `firmware/` (or wherever a rename puts it).

### Removing one file while importing

- filter-repo can drop a path (`--invert-paths --path <file>`, [L106](https://github.com/newren/git-filter-repo/blob/v2.47.0/Documentation/git-filter-repo.txt#L106)) or replace text in every version of every file (`--replace-text`, default replacement `***REMOVED***`, [L168–L173](https://github.com/newren/git-filter-repo/blob/v2.47.0/Documentation/git-filter-repo.txt#L168-L173)). Since 2.47 it has `--sensitive-data-removal`, which fetches all refs and reports the first changed commit for GitHub Support ([L318–L338](https://github.com/newren/git-filter-repo/blob/v2.47.0/Documentation/git-filter-repo.txt#L318-L338); [GitHub](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/removing-sensitive-data-from-a-repository#purging-a-file-from-your-local-repositorys-history-using-git-filter-repo)). The A′ experiment stripped `authorization.h` while importing in two filter-repo runs.
- **It doesn't help once the source is public.** After a rewrite, the data stays "in any clones or forks", "directly via their SHA-1 hashes in cached views on GitHub" and "through any pull requests that reference them" ([GitHub](https://docs.github.com/en/authentication/keeping-your-account-and-data-secure/removing-sensitive-data-from-a-repository)). An archived source repo keeps its commits viewable, read-only ([Archiving repositories](https://docs.github.com/en/repositories/archiving-a-github-repository/archiving-repositories#about-repository-archival)). Stripping during the import only keeps a second copy out of the new repo.
- **Here it would remove placeholders only**, as shown in [Correction: where the Wi-Fi password is](#correction-where-the-wi-fi-password-is).

## Tags per folder

### What Git and GitHub accept

- **Git:** a tag name may contain `/` "for hierarchical (directory) grouping". It can't contain `@{`, can't be just `@`, and can't contain `..`, `\`, or a component starting with `.` ([`git-check-ref-format.adoc` L30–L59](https://github.com/git/git/blob/v2.55.0/Documentation/git-check-ref-format.adoc?plain=1#L30-L59)). All three styles are valid.
- **Workflow tag filters:** `*` "matches zero or more characters, but does not match the `/` character", and `**` matches anything ([filter pattern cheat sheet](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#filter-pattern-cheat-sheet)). So `dashboard/v*` matches `dashboard/v1.2.0`, and `v*` matches none of the prefixed styles (_inference_ from the rule). kustomize triggers its release workflow on exactly such patterns: `kyaml/v*`, `api/v*`, `kustomize/v*` ([`release.yaml` L6–L12](https://github.com/kubernetes-sigs/kustomize/blob/046e4a1610746b2c8223985b1190463f56c9f2f7/.github/workflows/release.yaml#L6-L12)).
- **Release assets:** up to 1000 per Release, each under 2 GiB, no total or bandwidth limit ([About releases](https://docs.github.com/en/repositories/releasing-projects-on-github/about-releases#storage-and-bandwidth-quotas)). That bounds a Pi image as a Release asset.
- **Every Release also gets a zip and tarball of the whole repo** "at the point of the tag's creation", not of one folder ([About releases](https://docs.github.com/en/repositories/releasing-projects-on-github/about-releases)).

### The three styles, observed

| Style | Example | Release page | Asset download | Source zip name | Who uses it |
|---|---|---|---|---|---|
| **Slash** `dashboard/v1.2.0` | kustomize `kustomize/v5.8.3` | `/releases/tag/kustomize/v5.8.3` works | `/releases/download/kustomize/v5.8.3/<asset>` → 302 to the file. `%2F` instead of `/` works too | `kustomize-kustomize-v5.8.3.zip` | kustomize; GitHub's own docs use `codeql-cli/v2.12.0` as their tag example ([Source code archive URLs](https://docs.github.com/en/repositories/working-with-files/using-files/downloading-source-code-archives#source-code-archive-urls)) |
| **Hyphen** `dashboard-v1.2.0` | Bun `bun-v1.4.5`; npm CLI `libnpmpack-v8.0.6` | Works | Works | `bun-bun-v1.4.5.zip` | release-please's default (below) |
| **At-sign** `dashboard@1.2.0` | Biome `@biomejs/biome@2.6.9` | Works | Works; the API's URL encodes `@` as `%40` | `biome--biomejs-biome-2.6.9.zip` | Changesets' default (below) |

Observed with the Releases API and `curl -I` on 2026-11-30. _Inference:_ for ProjectLars, `dashboard/v1.2.0`'s source zip would be named `ProjectLars-dashboard-v1.2.0.zip`.

### Making the tag

- **`npm version` makes no tag in a subfolder.** In a throwaway repo with `dashboard/package.json`, `npm version patch` run inside `dashboard/` bumped the version to 1.0.1 but made **no commit and no tag**. At the repo root, `npm version patch --tag-version-prefix=dashboard/v` made the tag `dashboard/v1.0.2`. The reason is in npm's source: it does Git work only if `<cwd>/.git` exists ([`@npmcli/git` `is.js` L3–L4](https://github.com/npm/git/blob/v8.0.0/lib/is.js#L3-L4); [`libnpmversion` `version.js` L53–L59](https://github.com/npm/cli/blob/v11.21.3/workspaces/libnpmversion/lib/version.js#L53-L59)). Tested with npm 10.9.4. The npm 11 source has the same check.
- _Inference:_ that leaves a hand-made `git tag`, a tag made by CI, or a release tool.

### "Latest" when several folders release

| Fact | Source |
|---|---|
| The latest Release is "the most recent non-prerelease, non-draft release, sorted by the `created_at` attribute", which is "the date of the commit used for the release, and not the date when the release was drafted or published" | [REST: Get the latest release](https://docs.github.com/en/rest/releases/releases#get-the-latest-release) |
| `make_latest` on create or update: `true`, `false` or `legacy`. "Drafts and prereleases cannot be set as latest. Defaults to true for newly published releases." `legacy` means by "release creation date and higher semantic version" | [REST: Create a release](https://docs.github.com/en/rest/releases/releases#create-a-release) |
| In the web form, "Set as latest release" is optional. "If you do not select this option, the latest release label will automatically be assigned based on semantic versioning" | [Managing releases](https://docs.github.com/en/repositories/releasing-projects-on-github/managing-releases-in-a-repository#creating-a-release) |
| `gh release create --latest` / `--latest=false`. The help says the default is "automatic based on date and version". gh sends `make_latest` only when the flag is given | [`create.go` L221, L465–L467](https://github.com/cli/cli/blob/v2.106.0/pkg/cmd/release/create/create.go#L465-L467) |
| `/releases/latest/download/<asset>` is the documented fixed link to "your latest release asset that was manually uploaded" | [Linking to releases](https://docs.github.com/en/repositories/releasing-projects-on-github/linking-to-releases) |
| **Observed: it redirects blindly to the Latest Release's tag.** npm CLI's Latest is `libnpmpack-v8.0.6`, not its newest CLI release `v11.21.3`. `/npm/cli/releases/latest/download/some-asset.zip` → 302 to `/releases/download/libnpmpack-v8.0.6/some-asset.zip` → **404** | `curl -I -L`, 2026-11-30 |
| kustomize's Latest is `kustomize/v5.8.3`, although `kyaml/v0.21.3` was created alongside it and lists first. Its script creates drafts that are published by hand, so how Latest is chosen there isn't visible | API; [`create-release.sh` L109–L122](https://github.com/kubernetes-sigs/kustomize/blob/046e4a1610746b2c8223985b1190463f56c9f2f7/releasing/create-release.sh#L109-L122) |
| ProjectLars today: one tag and Release, `testversion` (2023-09-29), marked Latest, with one asset `25231.png` | API `releases`, `releases/latest`; `git ls-remote --tags` |

Ways to keep a fixed URL working per folder (options only):

- **One folder owns "Latest".** Its Releases use the default, and every other folder's Releases pass `--latest=false` (`make_latest: false`). Then `/releases/latest/download/<asset>` works for that one folder only.
- **Other folders publish prereleases**, which can never be Latest. That changes what "prerelease" means on the Releases page (_inference_).
- **Download by tag:** `/releases/download/<tag>/<asset>` always works, but the downloader must know the tag.
- **Ask the API:** list Releases and pick the newest whose tag starts with the folder's prefix. Unauthenticated calls are limited to 60 an hour per IP (from [Updating Lars's software without a laptop](https://github.com/jensdenbraber/ProjectLars/issues/115)).
- `GET /repos/{owner}/{repo}/releases/tags/{tag}` fetches one Release by its tag ([REST](https://docs.github.com/en/rest/releases/releases)).

**Release notes:** generated notes start from a previous tag: "Previous tag: auto" in the web form, `previous_tag_name` in the API, `--notes-start-tag` in gh ([Automatically generated release notes](https://docs.github.com/en/repositories/releasing-projects-on-github/automatically-generated-release-notes); [`create.go` L220](https://github.com/cli/cli/blob/v2.106.0/pkg/cmd/release/create/create.go#L220)). `.github/release.yml` can sort and exclude by labels and authors only, not by path ([configuration options](https://docs.github.com/en/repositories/releasing-projects-on-github/automatically-generated-release-notes#configuration-options)). _Inference:_ a folder's generated notes list every merged pull request in the tag range, whichever folder it touched. "auto" may pick another folder's tag as the start.

**Immutable releases** (an optional repo setting): once published, a Release's tag "cannot be changed, and cannot be deleted while the release exists", assets can't be changed, and a deleted Release's tag name can't be reused. Title, notes, prerelease and Latest can still change. Publishing as a draft first and attaching assets before publishing is the recommended order ([Immutable releases](https://docs.github.com/en/code-security/concepts/supply-chain-security/immutable-releases)).

## Workflows per folder

### Paths and tags

| Fact | Source |
|---|---|
| "You must store workflow files in the `.github/workflows` directory of your repository" | [Workflow syntax](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#about-yaml-syntax-for-workflows) |
| **"Path filters are not evaluated for pushes of tags."** | [`on.push.paths`](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#onpushpull_requestpull_request_targetpathspaths-ignore) |
| With both `branches` and `paths`, "the workflow will only run when both filters are satisfied" | Same |
| "If you define only `tags`/`tags-ignore` or only `branches`/`branches-ignore`, the workflow won't run for events affecting the undefined Git ref. If you define neither …, the workflow will run for events affecting either branches or tags" | [`on.push.<branches\|tags>`](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#onpushbranchestagsbranches-ignoretags-ignore) |
| Changed files are computed with two-dot diffs for pushes and three-dot diffs for pull requests. A push to a new branch is compared with "the parent of the ancestor of the deepest commit pushed". Over 1,000 commits always runs. Over 3,000 files may not run | [Git diff comparisons](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#git-diff-comparisons) |
| ProjectLars's `dashboard.yml` runs `on: [push, pull_request]` with no filters | [`dashboard.yml` L6](https://github.com/jensdenbraber/ProjectLars/blob/a25ac6385fd13015dfb6cafdeb6d1d2ab498ab86/.github/workflows/dashboard.yml#L6) |

What follows from those rules (_inference_, not run):

- A workflow with only `paths` (no `branches`, no `tags`) runs for **every** tag push in the repo, whatever folder the tag is for. It defines neither ref type, and paths aren't checked for tags.
- `branches: ['**']` + `paths: ['dashboard/**']` + `tags: ['dashboard/v*']` runs for branch pushes that touch `dashboard/`, and for `dashboard/v*` tags only.
- Today's `dashboard.yml` will run on every push and every tag, for any folder, until [Cut-over: replacing today's Dashboard with the fresh one](https://github.com/jensdenbraber/ProjectLars/issues/126) deletes it.
- `github.ref_name` holds the whole tag, such as `dashboard/v1.2.0`, so the version needs the prefix stripped.

### Required status checks

From [Handling skipped but required checks](https://docs.github.com/en/pull-requests/how-tos/merge-and-close-pull-requests/troubleshooting-required-status-checks#handling-skipped-but-required-checks):

| Situation | What happens | GitHub's advice |
|---|---|---|
| A **workflow** is skipped by path filtering, branch filtering or a commit message | Its checks "stay in a 'Pending' state and block merging" | "Avoid requiring workflows that can be skipped" |
| A **job** is skipped by a conditional (`if:`) | "The job reports 'Success'" | — |
| A job depends on a failed job | The dependent job is skipped "and may not block merging" | Use `always()` with `needs` for required checks |

- `dev` has no required checks today (`required_status_checks: contexts: []`, `enforcement_level: off`; API).
- _Inference:_ two patterns follow. Either require nothing from path-filtered workflows. Or run one workflow on every push, decide per job with `if:` which folders changed, and require one final job that uses `always()` and `needs`.

### Sharing workflow code between folders

- **Reusable workflows** (`on: workflow_call`) also live in `.github/workflows`. "Subdirectories of the `workflows` directory are not supported." Call them with `$/.github/workflows/<file>` (recommended) or `./.github/workflows/<file>`. Up to ten levels of nesting, and at most 50 unique reusable workflows per workflow file ([Reuse workflows](https://docs.github.com/en/actions/how-tos/reuse-automations/reuse-workflows#calling-a-reusable-workflow); [limitations](https://docs.github.com/en/actions/reference/workflows-and-actions/reusing-workflow-configurations#limitations-of-reusable-workflows)).
- **Actions in the same repo** can live in any folder. `$/path/to/action` resolves "at the running commit" without a checkout. `./path/to/action` needs a checkout first ([Workflow syntax](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#example-using-an-action-in-the-same-repository-as-the-workflow-at-the-running-commit-recommended)). So a composite action could sit in `firmware/` next to the sketches (_inference_).
- **Matrices:** `ProjectLars.Devices`' workflow already builds a matrix with one board ([`embedded_devices.yml` L13–L36](https://github.com/jensdenbraber/ProjectLars.Devices/blob/412dfdb3df96e52582926908de964211192081ce/.github/workflows/embedded_devices.yml#L13-L36)). _Inference:_ a matrix over sketch folders is one way another firmware sketch gets CI without a new workflow.

### Tags made by CI or by a release tool

- "Events triggered by the `GITHUB_TOKEN` will not create a new workflow run", except `workflow_dispatch`, `repository_dispatch` and some `pull_request` events. A GitHub App token or a personal access token does trigger workflows ([Triggering a workflow from a workflow](https://docs.github.com/en/actions/how-tos/write-workflows/choose-when-workflows-run/trigger-a-workflow#triggering-a-workflow-from-a-workflow)).
- _Inference:_ a tag pushed by a workflow using `GITHUB_TOKEN` won't start the tag-triggered build. The build then has to run in the same workflow, or the tag has to be pushed with another token.

### Release tools that understand several folders

| | **Plain tags** (what [Toolchain and repo layout for the fresh Dashboard](https://github.com/jensdenbraber/ProjectLars/issues/85) decided) | **release-please** v17.11.2 / action v5.0.0 | **Changesets** 3.1.0 |
|---|---|---|---|
| How a release starts | You push a tag. A workflow on that tag builds and runs `gh release create` | It reads Conventional Commit messages and keeps a "Release PR" open. Merging it tags and releases ([README L12–L13, L18–L27](https://github.com/googleapis/release-please/blob/v17.11.2/README.md?plain=1#L12-L27)) | Each change adds a changeset file. `changeset version` bumps versions, `changeset publish` or `git-tag` tags ([CLI](https://changesets.dev/guide/cli)) |
| Several folders | One workflow, or one tag pattern, per folder | A manifest config lists the folders, with one combined Release PR or `separate-pull-requests` per folder ([manifest-releaser L7–L10](https://github.com/googleapis/release-please/blob/v17.11.2/docs/manifest-releaser.md?plain=1#L7-L10); [schema L122–L125](https://github.com/googleapis/release-please/blob/v17.11.2/schemas/config.json#L122-L125)) | Every released folder must have a `package.json` with `name`, `private` and `version` ([Beyond npm](https://changesets.dev/guide/beyond-npm)) |
| Tag style | Your choice | `<component>-v<version>` by default. `include-component-in-tag`, `include-v-in-tag` and `tag-separator` change it ([manifest-releaser L360–L380](https://github.com/googleapis/release-please/blob/v17.11.2/docs/manifest-releaser.md?plain=1#L360-L380); [schema L85–L92, L130–L133](https://github.com/googleapis/release-please/blob/v17.11.2/schemas/config.json#L85-L133)). A `/` separator was _not tried_ | `pkg-name@X.X.X`, or `vX.X.X` in a single-package repo ([CLI](https://changesets.dev/guide/cli)) |
| Non-npm folders (firmware, Pi image) | Anything | `simple` release type: a `version.txt` and a `CHANGELOG.md` ([README L202](https://github.com/googleapis/release-please/blob/v17.11.2/README.md?plain=1#L202)). `node` for `dashboard/` ([L193](https://github.com/googleapis/release-please/blob/v17.11.2/README.md?plain=1#L193)) | A dummy `package.json`, and `privatePackages` with `version` and `tag` on. Both default to `false` ([Config](https://changesets.dev/guide/config)) |
| Commit discipline | None | Conventional Commits, and squash-merges "highly" recommended ([README L45, L55–L57](https://github.com/googleapis/release-please/blob/v17.11.2/README.md?plain=1#L45-L57)) | A changeset file per change |
| Tokens | Tag pushed by a person, so its workflow runs | Uses `GITHUB_TOKEN` by default, so its tags and Release PRs "will not trigger future GitHub actions workflows". Outputs such as `<path>--release_created` let the build run in the same workflow ([action README L106–L116, L198–L223](https://github.com/googleapis/release-please-action/blob/v5.0.0/README.md?plain=1#L106-L223)) | `changesets/action` (v2.1.2); token behaviour as for any workflow |
| Gives you | Nothing extra | Changelog and version bumps per folder | Changelog and version bumps per package |

**Worth it for a one-person repo?** That's the grilling's call. What can be said (_judgement_): release-please adds two config files, a commit-message rule and a standing Release PR per folder. Changesets adds a file per change and a `package.json` per folder. Both give a changelog per folder. Plain tags add nothing, and the version lives only in the tag and in `version.json`. npm CLI is one large repo that uses release-please this way (`release-please-config.json` at its root; tags like `libnpmpack-v8.0.6`).

## Dependabot across folders

| Fact | Source |
|---|---|
| One `.github/dependabot.yml`. Each `updates` entry names one `package-ecosystem` and a `directory` or a list of `directories`. Only `directories` supports globs and `*`. Two entries for the same ecosystem and branch must not overlap | [`directories`](https://docs.github.com/en/code-security/reference/supply-chain-security/dependabot-options-reference#directories-or-directory--) |
| For GitHub Actions, use `/`: Dependabot searches `/.github/workflows` and an `action.yml` in the root | Same |
| Ecosystems include `npm` (also pnpm and yarn), `github-actions`, `pip`, `uv`, `docker`, `docker-compose`, `gitsubmodule` and `devcontainers`. **There is no Arduino, PlatformIO or Debian/apt ecosystem** | [`package-ecosystem`](https://docs.github.com/en/code-security/reference/supply-chain-security/dependabot-options-reference#package-ecosystem-) |
| `groups` combines updates into fewer pull requests. `group-by: dependency-name` makes one pull request per dependency across all directories, for one ecosystem and version updates only | [`groups`](https://docs.github.com/en/code-security/reference/supply-chain-security/dependabot-options-reference#groups--), [`group-by`](https://docs.github.com/en/code-security/reference/supply-chain-security/dependabot-options-reference#group-by-groups) |
| `multi-ecosystem-groups` combines several ecosystems into one pull request | [`multi-ecosystem-groups`](https://docs.github.com/en/code-security/reference/supply-chain-security/dependabot-options-reference#multi-ecosystem-groups-) |
| At most five version-update pull requests open per entry by default. Security updates have their own fixed limit of 10 | [`open-pull-requests-limit`](https://docs.github.com/en/code-security/reference/supply-chain-security/dependabot-options-reference#open-pull-requests-limit-) |
| ProjectLars today: no `dependabot.yml`. Vulnerability alerts on. Dependabot security updates off. One Dependabot pull request ever ([Bump moment from 2.29.3 to 2.29.4](https://github.com/jensdenbraber/ProjectLars/pull/46), merged) | API `vulnerability-alerts` (204), `automated-security-fixes` (`enabled: false`), pull request list |

_Inference:_

- The firmware's pinned core and libraries, and whatever pi-gen installs, need updating by hand or by another tool.
- `npm` with `directories: ["/dashboard"]` covers the fresh Dashboard. `/` covers today's root app until cut-over.
- A Python pin service would use `pip` or `uv`.
- A composite action outside `.github/` needs its folder listed for `github-actions`.

## Archiving ProjectLars.Devices and ProjectLars.OS

**Their open issues:**

| Repo | Open issue | Labels, comments | Note |
|---|---|---|---|
| `ProjectLars.Devices` | #1 "Add OTA feature" (2021-11-02) | `enhancement`, no body, no comments | The same as ProjectLars's open [Create ota updates watertank](https://github.com/jensdenbraber/ProjectLars/issues/12) |
| `ProjectLars.OS` | #1 "Customize Splash Screen" (2024-02-19) | No labels, a link as body, no comments | — |

Both repos: public, not archived, no pull requests, no Actions runs. ProjectLars has an `enhancement` label (API).

**Transferring an issue:**

- It needs "at least moderate access" to both repos. Both must belong to the same account. A private repo's issue can't go to a public repo ([Transferring an issue](https://docs.github.com/en/issues/tracking-your-work-with-issues/administering-issues/transferring-an-issue-to-another-repository)).
- Comments and assignees are kept. Labels and milestones are kept "if they're present in the target repository", matched by name. The original URL redirects. People mentioned in the issue get a notification (same page).
- Command: `gh issue transfer ISSUE OWNER/REPO` (same page).

**Archiving a repo** ([Archiving repositories](https://docs.github.com/en/repositories/archiving-a-github-repository/archiving-repositories#about-repository-archival)):

- Its "issues, pull requests, code, labels, milestones, projects, wiki, releases, commits, tags, branches, reactions, code scanning alerts, comments and permissions become read-only".
- People can still fork and star it. Collaborators can't be added or removed. It can be unarchived.
- GitHub recommends closing all issues and pull requests, and updating the README and description, before archiving.
- _Inference:_ issues must be transferred before archiving, since they're read-only afterwards. Links to old commits keep working, because the commits stay viewable.

## How the import experiment was run

In a scratch folder, with fresh clones from GitHub (`https://github.com/jensdenbraber/ProjectLars.Devices` and a bare clone of ProjectLars), on a branch from `dev` at `a25ac63`. git-filter-repo 2.47.0 was run as the single script from its tag. For each option, the checks were:

```sh
git log --oneline -- <path of the sketch>             # path-limited history
git log --oneline --follow -- <path of the sketch>    # across renames
git log --oneline -- firmware/                         # whole folder
git blame --porcelain <path of the sketch>             # which commits own the lines
git cat-file -e bb8ddf83db5f9d18fa450e30644ace6b68e93721   # original SHA present?
```

Option A, for example:

```sh
git clone https://github.com/jensdenbraber/ProjectLars.Devices devices
(cd devices && git filter-repo --to-subdirectory-filter firmware)
git -C projectlars remote add devices ../devices
git -C projectlars fetch devices
git -C projectlars merge --allow-unrelated-histories devices/main
```

## Open gaps

- **GitHub's web history and blame for each import option** were not checked, because nothing was pushed. Only the 2022 changelog says history follows renames.
- **`paths` + `tags` + `branches` together** is read from the docs, not run.
- **Which Release becomes Latest when `gh release create` omits `--latest`.** The REST docs say `make_latest` defaults to `true` for new Releases. gh's help says "automatic based on date and version". The web form says "based on semantic versioning". Not tested, because no Releases were created.
- **release-please with `tag-separator: "/"`** (to get `dashboard/v1.2.0`) was not tried.
- **Whether the 2021 strings are Lars's current Wi-Fi SSID and password**, and whether anything else secret is in ProjectLars's history. The scan covered `authorization.h` only, and the values were deliberately not read.
- **`npm version` was tested with npm 10.9.4**, not with the npm that ships with Node 26. The source check is the same in npm 11.21.3.
