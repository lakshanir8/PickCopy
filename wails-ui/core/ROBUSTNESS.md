# PickCopy robustness and security review (core engine)

Scope: `wails-ui/core` (core.go, commit_*.go, review.go) and the file-writing paths in `pickcopyservice.go`, read from `lakshanir8/PickCopy` main (f0fb68b lineage). Not reviewed: the qualification branch's newer patches (decodeText, CheckOutputInside, FreeSpace, copy-loop error codes), which this reviewer could not read. Those rows are marked "owned by integration, verify".

Status key: SOLID = already correct, test exists or reasoning given. FIXED = changed in this branch, test added. FLAG = not changed, reason given. OWNED = push agent's patch, verify only.

## 1. Findings table

| # | Category / sub-category | Failure mode | Fallback the code should have | Status |
|---|---|---|---|---|
| 1.1 | Source FS / reads | Source file locked by another process (sharing violation 32/33) | Retry, then fail that file only, continue | FIXED: 2 retries (250 ms, 1 s), then per-file failure with "(tried 3 times)" |
| 1.2 | Source FS / reads | Source deleted or card pulled between Preview and Preview-build (os.Stat error) | Drop the hit, report name as not found | FIXED: BuildPlan used to abort the whole Preview on one Stat error |
| 1.3 | Source FS / reads | Source changed after Preview (grew, shrank, replaced) | Refuse that file; Preview must equal Copy | FIXED: size compared to plan before copy and byte count after copy, even with Verify off. Test: TestSourceChangedAfterPreviewIsRefused |
| 1.4 | Source FS / reads | Unreadable sub-folder during scan | Skip folder, never abort scan | SOLID (BuildIndex returns SkipDir / nil) |
| 1.5 | Source FS / reads | Symlink, junction, other reparse point | Never follow | SOLID for symlink/junction (IsRegular). FLAG: OneDrive/Files-On-Demand placeholders are reparse points and may be reported irregular by Go, so would be silently skipped. Needs a check on a Windows runner with a placeholder file; if confirmed, count skipped irregular files and show "N items skipped (cloud placeholders or links)" in Preview |
| 1.6 | Source FS / reads | Source on flaky network share (64 netname deleted, 121 timeout) | Bounded retry | FIXED via same retry class |
| 2.1 | Destination FS | Disk full (112/39, ENOSPC) | Stop at first occurrence, keep finished files, report not-attempted count | FIXED: Result.Aborted + NotAttempted. Before this every remaining file failed one by one. Pre-copy space check is OWNED (FreeSpace) |
| 2.2 | Destination FS | Drive unplugged / share dropped (21, 53, 64, 67, 1167, 1231) | Stop after 3 consecutive | FIXED: DestGoneAfter = 3 |
| 2.3 | Destination FS | Permission denied / read-only / Controlled Folder Access | Per-file failure with OS message | SOLID (error text goes to log row) |
| 2.4 | Destination FS | File over 4 GiB onto FAT32 | Per-file failure with clear text | SOLID as failure; FLAG: a Preview warning when destination is FAT32 and any item >4 GiB would be friendlier (needs GetVolumeInformation, a service-layer call) |
| 2.5 | Destination FS | Name or path too long (255 per component, 260 total) | Clear per-file error | FLAG: Go prefixes `\\?\` for absolute paths over 247 chars so deep paths work, but the `.pickcopy-part` suffix (14 chars) means names of 242+ chars fail at create. Rare; error text is the OS one |
| 2.6 | Destination FS | Existing user file at destination | Never overwrite; rename `(2)` or fail | SOLID: ledger.blocked, Lstat check, atomic commitNoReplace (MoveFileEx without REPLACE). Tests: NoSilentOverwrite, RaceNoOverwrite, SameSizeSameTimeForeignFile |
| 2.7 | Destination FS | Case-only name clash (`IMG_1.jpg` vs `img_1.JPG`) on NTFS | Treat as same | SOLID (`used` and ledger keys lower-cased) |
| 2.8 | Destination FS | Output folder inside originals / equal to originals | Refuse, never re-index own output | SOLID: samePath + skipDirs; CheckOutputInside is OWNED. FLAG for the owner: compare after filepath.EvalSymlinks so a junction pointing into originals is caught (samePath is lexical only) |
| 3.1 | Interruption | User presses Stop mid-file | Remove .part, keep finished files | SOLID (TestCancelLeavesNoPart; hashFile also cancellable) |
| 3.2 | Interruption | Crash / kill / power cut mid-file | Never a finished-looking partial; resume later | SOLID for crash (.part + rename). FIXED for power cut: data was never fsynced, so the rename could survive while data did not; now `Sync()` before close |
| 3.3 | Interruption | Stale `.part` from earlier crash | Discard ours, never follow a link | FIXED: Lstat; remove regular file only; create with O_EXCL. Before: os.Create followed a symlink squatting on that name and truncated its target. Tests: StaleRegularPartIsReplaced, PartSymlinkNotFollowed |
| 3.4 | Interruption | Resume after interruption | Skip only what we wrote | SOLID: ledger needs src path, size, src mtime, dst size, dst mtime within 2 s |
| 3.5 | Interruption | Ledger write interrupted | Atomic replace; corrupt ledger harmless | SOLID (tmp + rename; bad JSON means nothing is trusted, so files get renamed, never replaced). FIXED: ledger over 64 MiB is ignored |
| 3.6 | Interruption | Ledger save cost grows quadratically | Save interval scales with size | FIXED, see maths 2.4 |
| 4.1 | Integrity | Short write / truncation | Size check | SOLID (Verify; also now always checks byte count read == planned size) |
| 4.2 | Integrity | Silent corruption in copy path | Optional SHA-256 | SOLID (Checksum option; mismatch now retried once as transient, then fails). Caveat: the re-read can come from the OS cache, see maths 2.2 |
| 4.3 | Integrity | Mid-copy mtime preservation failure | Ignore, non-fatal | SOLID |
| 5.1 | Names / selection | Empty stem (`.jpg`, blank, `""`) matching dot-files | Ignore | FIXED (StemsFromText, StemsFromFolder). Test: TestEmptyStemsIgnored |
| 5.2 | Names / selection | NUL / control chars in pasted list | Ignore NUL | FIXED for NUL |
| 5.3 | Names / selection | Encoding of list files (UTF-8 BOM, UTF-16) | Decode | OWNED (decodeText). UTF-8 BOM handled in StemsFromFile; verify UTF-16 and ANSI fallback |
| 5.4 | Names / selection | Very long single line | Not dropped | SOLID (Split, not Scanner; test exists) |
| 5.5 | Names / selection | Unicode normalization (NFC vs NFD, e.g. accented or Tamil names made on macOS) | Compare normalized | FLAG: needs `golang.org/x/text/unicode/norm` (free, BSD) which edits go.mod/go.sum; not done here. Low frequency, high confusion ("not found" for a file that exists) |
| 5.6 | Names / selection | Duplicate names in list | Once | SOLID |
| 5.7 | Names / selection | Same stem in many folders | All copied, `(2)` on clash, or mirrored | SOLID |
| 5.8 | Names / selection | Review "found" lookup uses ToLower even when match is case-sensitive | Match the mode | FLAG: minor display bug in review.go BuildReview (two case-different names show the wrong Found flag when ignore-case is off) |
| 6.1 | Scale | 500k-file archive | Memory and time bounded, cancellable | SOLID: ~200 B per indexed file, so about 100 MB at 500k; scan is cancellable. Lists capped by maxListRows (counts exact) |
| 6.2 | Concurrency | Two copy jobs at once | Refuse | SOLID (service begin() busy guard; Preview consumed by StartCopy) |
| 7.1 | Security | Path traversal via pasted names (`..\..\x`) | Names are lookup keys only | SOLID: filepath.Base then Stem; destination is always Join(out, Base(src)) or Rel of an indexed path, so no `..` can reach Join |
| 7.2 | Security | Symlink or junction tricks in originals/selection | Not followed | SOLID (see 1.5) |
| 7.3 | Security | Symlink at `.part` path | Not followed | FIXED (3.3) |
| 7.4 | Security | Crafted ledger file in output folder | Cannot cause overwrite or escape | SOLID: ledger only ever causes a skip; keys are compared, never opened. Size cap added |
| 7.5 | Security | Overwrite guarantee | Atomic no-replace commit | SOLID on Windows (MoveFileEx flags 0). On non-Windows the no-hard-link fallback is Lstat then Rename, a small race; not a shipped target |
| 7.6 | Security | Writes outside scope | Only output folder, logs, settings | SOLID: output folder (files, `.pickcopy-ledger.json`, `.part`), Documents\PickCopy\Logs (or temp fallback), %APPDATA%\PickCopy\settings.json (tmp + rename), missing-list at the path the user picks. No registry, no network |
| 7.7 | Security | Originals modified | Read-only | SOLID: only os.Open / Stat on sources; parity tests hash before/after |

## 2. The maths

**2.1 Buffer size (1 MiB).** A 25 MB RAW takes 25 reads and 25 writes. At roughly 10 microseconds per call that is 0.5 ms against about 250 ms of transfer at 100 MB/s: under 0.2% overhead. A 4 MiB buffer saves under 0.1% more but makes Stop slower, because cancel is checked once per chunk: 1 MiB is 50 ms at USB 2 speed (20 MB/s), 4 MiB is 200 ms. Keep 1 MiB. Below 64 KiB the overhead passes 5%.

**2.2 Checksum cost versus benefit.** The source hash is computed inline during the copy read, so it adds no I/O. The cost is the re-read of the destination: time goes from S/v to about 2S/v when the cache is cold, so on a 100 MB/s USB HDD a 100 GB delivery goes from about 17 min to about 34 min. SHA-256 in Go runs at 0.4 GB/s without SHA-NI and 1.5 GB/s with it, faster than any disk here, so the CPU is not the limit. Benefit: consumer media spec UBER is 1e-15 per bit, and 100 GB is 8e11 bits, so the worst-case chance of one flipped bit is 8e11 x 1e-15 = 8e-4 (0.08%) per delivery; real devices are much better. That is why it stays optional and default off. Caveat: on a file smaller than free RAM the re-read may come from the OS cache and prove less; size check plus fsync covers truncation and lost writes either way.

**2.3 Hash collision.** For n files, chance of any accidental SHA-256 collision is about n^2 / 2^257. At n = 10^6: 10^12 / 2.3e77 = 4e-66. The code compares source and copy pairwise for equality, not by lookup, so collisions are not a design concern. Malicious collisions are outside the threat model (local, single user).

**2.4 Ledger saves.** One save writes about 150 bytes x entries. Saving every 20 files gives n/20 saves, total about 150 x n^2 / 40 = 3.75 n^2 bytes: 10k files 375 MB, 100k files 37.5 GB (too much, and it stalls the copy). New rule: interval = max(20, entries/50), plus the 5 s time cap. Each save costs 150k bytes and happens every k/50 entries, so total bytes = integral of 150k / (k/50) dk = 7500 x n, about 0.75 GB at 100k files (10k files: 75 MB), versus 37.5 GB before; a crash loses at most 2% of entries or 5 s, and lost entries only mean those files get renamed `(2)` instead of skipped on resume, never overwritten. The 2 s mtime tolerance matches FAT's 2 s timestamp granularity (NTFS is 100 ns, exFAT 10 ms), so it is the smallest tolerance that avoids false "foreign file" results on FAT drives.

**2.5 Retry budget.** Two retries at 250 ms and 1 s cost 1.25 s per file that keeps failing. If a transient clears with probability 0.5 per attempt, three attempts succeed 1 - 0.5^3 = 87.5% of the time. A batch of 100 permanently locked files adds about 2 min, never an unbounded wait. Stop interrupts the wait (TestSleepCtxStopsOnCancel).

**2.6 Destination-gone threshold.** Stopping after 3 consecutive destination-class errors: if a flaky share produced such an error on 1% of files independently, three in a row is 1e-6 per triple, so a false abort in a 10k-file run is about 1%; the counter resets on any success, and the run can be resumed from the ledger. Disk-full stops at the first error since the condition does not clear by itself.

**2.7 Memory.** About 200 B per indexed file (path, map slot, slice header) and 300 B per plan item: 500k files is about 100 MB plus 150 MB for a plan that large. Acceptable for a desktop app.

## 3. What changed vs what was already solid

Changed: `core.go` (plan tolerance, source-changed refusal, O_EXCL .part, fsync, retries, disk-full and destination-gone abort, ledger interval and size cap, empty stems), new `robust.go`, `robust_windows.go`, `robust_other.go`, tests `robust_test.go`, `errno_windows_test.go`, `errno_other_test.go`. New exported fields: `Result.Aborted`, `Result.NotAttempted` (additive). Existing tests pass with -race; `GOOS=windows go vet` clean.

Already solid: atomic no-overwrite commit, ledger resume identity, originals read-only, symlink skipping, cancel cleanliness, traversal immunity, long-line lists, duplicate handling.

Not touched on request: decodeText, CheckOutputInside, FreeSpace, service-layer logging, installer, Help/docs, versioning. Integration should surface `Result.Aborted` and `NotAttempted` in the service logging (a one-line check after CopyWith returns). No installer, docs or version change is forced by these edits.
