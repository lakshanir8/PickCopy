// Package core holds the selection-matching and copy engine. No GUI, no OS-specific code.
package core

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/csv"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"io/fs"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"syscall"
	"time"
	"unicode/utf16"
)

type ExtFilter int

const (
	AllTypes ExtFilter = iota
	RawOnly
	JpegOnly
)

var rawExt = map[string]bool{".cr2": true, ".cr3": true, ".nef": true, ".nrw": true, ".arw": true, ".dng": true, ".raf": true, ".orf": true, ".rw2": true, ".pef": true, ".srw": true, ".raw": true, ".3fr": true, ".iiq": true}
var jpegExt = map[string]bool{".jpg": true, ".jpeg": true, ".jpe": true}

func (f ExtFilter) allows(ext string) bool {
	e := strings.ToLower(ext)
	switch f {
	case RawOnly:
		return rawExt[e]
	case JpegOnly:
		return jpegExt[e]
	}
	return true
}

// Stem returns the file name without its final extension.
// LedgerName is a small record in the output folder of what PickCopy itself copied.
// Resume trusts only entries in this record: same source path, size and modified time, and the
// destination still has the size and time we wrote. Any other existing file is treated as the
// user's own and is never overwritten or skipped as "done". (Identity is not a content hash.)
const LedgerName = ".pickcopy-ledger.json"

type entry struct {
	Src      string `json:"src"`
	Size     int64  `json:"size"`
	SrcMTime int64  `json:"src_mtime"`
	DstMTime int64  `json:"dst_mtime"`
}

type ledger struct {
	path string
	M    map[string]entry `json:"files"`
}

func loadLedger(out string) *ledger {
	l := &ledger{path: filepath.Join(out, LedgerName), M: map[string]entry{}}
	// A ledger is ~150 bytes per file; anything over 64 MiB (~400k files) is not ours or is damaged.
	// Ignoring it is the safe fallback: existing files are then treated as the user's own (renamed, never replaced).
	if st, err := os.Stat(l.path); err != nil || st.Size() > 64<<20 {
		return l
	}
	if b, err := os.ReadFile(l.path); err == nil {
		json.Unmarshal(b, l)
		if l.M == nil {
			l.M = map[string]entry{}
		}
	}
	return l
}

func (l *ledger) save() {
	if len(l.M) == 0 {
		return
	}
	b, _ := json.Marshal(l)
	tmp := l.path + ".tmp"
	if os.WriteFile(tmp, b, 0o644) == nil {
		os.Rename(tmp, l.path)
	}
}

func lk(dst string) string { return strings.ToLower(filepath.Clean(dst)) }

// done reports whether dst is a finished copy PickCopy made earlier from this exact source.
// blocked: something is at dst that is not our own finished copy of src.
func (l *ledger) blocked(dst, src string, sst os.FileInfo) bool {
	if _, err := os.Lstat(dst); err != nil {
		return false
	}
	return !l.done(dst, src, sst)
}

func (l *ledger) done(dst, src string, sst os.FileInfo) bool {
	e, ok := l.M[lk(dst)]
	if !ok || e.Src != src || e.Size != sst.Size() || e.SrcMTime != sst.ModTime().UnixNano() {
		return false
	}
	dstt, err := os.Stat(dst)
	if err != nil || dstt.Size() != e.Size {
		return false
	}
	d := time.Duration(dstt.ModTime().UnixNano() - e.DstMTime)
	if d < 0 {
		d = -d
	}
	return d <= 2*time.Second
}

const TmpSuffix = ".pickcopy-part"

func samePath(a, b string) bool {
	aa, e1 := filepath.Abs(a)
	bb, e2 := filepath.Abs(b)
	if e1 != nil || e2 != nil {
		return false
	}
	return strings.EqualFold(filepath.Clean(aa), filepath.Clean(bb))
}

// CheckFolders refuses setups that could damage or loop: empty paths, output equal to the
// originals folder, or output inside the originals when sub-folders are mirrored.
func CheckFolders(orig, out string) error {
	if orig == "" || out == "" {
		return errors.New("choose the originals folder and the output folder")
	}
	if samePath(orig, out) {
		return errors.New("the output folder must be different from the originals folder")
	}
	if st, err := os.Stat(orig); err != nil || !st.IsDir() {
		return errors.New("the originals folder cannot be opened")
	}
	return nil
}

func Stem(name string) string { return strings.TrimSuffix(name, filepath.Ext(name)) }

func key(stem string, ci bool) string {
	if ci {
		return strings.ToLower(stem)
	}
	return stem
}

// Index is a one-pass map of original files by name stem.
type Index struct {
	CaseInsensitive bool
	byStem          map[string][]string
	Files           int
}

func BuildIndex(ctx context.Context, root string, ci bool, skipDirs ...string) (*Index, error) {
	ix := &Index{CaseInsensitive: ci, byStem: map[string][]string{}}
	err := filepath.WalkDir(root, func(p string, d fs.DirEntry, err error) error {
		if ctx.Err() != nil {
			return ctx.Err()
		}
		if err != nil {
			if d != nil && d.IsDir() {
				return fs.SkipDir
			}
			return nil // unreadable file: skip, never abort the whole scan
		}
		if d.IsDir() {
			for _, sd := range skipDirs {
				if sd != "" && samePath(p, sd) {
					return fs.SkipDir // never index our own output folder
				}
			}
			return nil
		}
		// Symlinks, junctions and other reparse points are not regular files: skipped, never followed.
		if !d.Type().IsRegular() || strings.HasSuffix(d.Name(), TmpSuffix) {
			return nil
		}
		k := key(Stem(d.Name()), ci)
		ix.byStem[k] = append(ix.byStem[k], p)
		ix.Files++
		return nil
	})
	for _, v := range ix.byStem {
		sort.Strings(v)
	}
	return ix, err
}

// StemsFromFolder reads the selection: file name stems found under dir (recursive).
func StemsFromFolder(ctx context.Context, dir string) ([]string, error) {
	seen := map[string]bool{}
	var out []string
	err := filepath.WalkDir(dir, func(p string, d fs.DirEntry, err error) error {
		if ctx.Err() != nil {
			return ctx.Err()
		}
		if err != nil || d.IsDir() || !d.Type().IsRegular() {
			return nil
		}
		s := Stem(d.Name())
		if s == "" {
			return nil
		}
		if !seen[s] {
			seen[s] = true
			out = append(out, s)
		}
		return nil
	})
	sort.Strings(out)
	return out, err
}

// StemsFromText parses a pasted list: one name per line or separated by commas/semicolons/tabs.
// Extensions are removed, blank lines and duplicates ignored.
func StemsFromText(text string) []string {
	seen := map[string]bool{}
	var out []string
	// Split by hand: bufio.Scanner silently drops lines over 64 KB.
	for _, line := range strings.Split(text, "\n") {
		for _, f := range strings.FieldsFunc(line, func(r rune) bool { return r == ',' || r == ';' || r == '\t' || r == '\r' }) {
			f = strings.Trim(strings.TrimSpace(f), `"'`)
			if f == "" {
				continue
			}
			s := Stem(filepath.Base(f))
			if s == "" || strings.ContainsRune(s, 0) {
				continue // ".jpg" alone or a NUL byte is not a name
			}
			if !seen[s] {
				seen[s] = true
				out = append(out, s)
			}
		}
	}
	return out
}

type Policy int

const (
	RenameOnClash  Policy = iota // IMG_1.jpg, IMG_1 (2).jpg ...
	KeepSubfolders               // mirror the original sub-folder layout, no clashes possible
)

type Item struct {
	Src, Dst string
	Size     int64
	Renamed  bool
}

type Plan struct {
	Items   []Item
	Matched []string // stems with at least one original
	Missing []string // stems with no original (after the type filter)
	Renamed int
	Bytes   int64
	led     *ledger
}

// BuildPlan is a dry run. It touches nothing on disk except reading sizes.
func BuildPlan(ix *Index, origRoot, outDir string, stems []string, f ExtFilter, pol Policy) (*Plan, error) {
	p := &Plan{led: loadLedger(outDir)}
	used := map[string]bool{}
	seenStem := map[string]bool{}
	for _, s := range stems {
		if k := key(s, ix.CaseInsensitive); seenStem[k] {
			continue
		} else {
			seenStem[k] = true
		}
		var hits []string
		for _, src := range ix.byStem[key(s, ix.CaseInsensitive)] {
			if f.allows(filepath.Ext(src)) {
				hits = append(hits, src)
			}
		}
		if len(hits) == 0 {
			p.Missing = append(p.Missing, s)
			continue
		}
		// A file that vanished or became unreadable between the scan and now is not a reason to throw the
		// whole Preview away: drop that hit; if nothing is left the name is reported as not found.
		type hit struct {
			src string
			st  os.FileInfo
		}
		var live []hit
		for _, src := range hits {
			if st, err := os.Stat(src); err == nil {
				live = append(live, hit{src, st})
			}
		}
		if len(live) == 0 {
			p.Missing = append(p.Missing, s)
			continue
		}
		p.Matched = append(p.Matched, s)
		for _, h := range live {
			src, st := h.src, h.st
			var dst string
			if pol == KeepSubfolders {
				rel, err := filepath.Rel(origRoot, src)
				if err != nil {
					rel = filepath.Base(src)
				}
				dst = filepath.Join(outDir, rel)
			} else {
				dst = filepath.Join(outDir, filepath.Base(src))
			}
			renamed := false
			if pol == RenameOnClash {
				base := dst
				for n := 2; used[strings.ToLower(dst)] || p.led.blocked(dst, src, st); n++ {
					ext := filepath.Ext(base)
					dst = fmt.Sprintf("%s (%d)%s", strings.TrimSuffix(base, ext), n, ext)
					renamed = true
				}
			}
			used[strings.ToLower(dst)] = true
			if renamed {
				p.Renamed++
			}
			p.Items = append(p.Items, Item{Src: src, Dst: dst, Size: st.Size(), Renamed: renamed})
			p.Bytes += st.Size()
		}
	}
	return p, nil
}

// LedgerEvery is how many finished files pass between ledger saves (a crash or power loss then
// loses at most this many entries). Tests lower it.
var LedgerEvery = 20

type Progress struct {
	Done, Total int
	BytesDone   int64
	TotalBytes  int64
	Current     string
}

// Options for CopyWith.
type Options struct {
	Verify   bool // compare sizes after copy
	Checksum bool // also compare SHA-256 of source (as read) with the finished copy (re-read from disk)
}

// StemsFromFile reads a names list from a text/CSV file (one or more names per line).
func StemsFromFile(path string) ([]string, error) {
	b, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	return StemsFromText(decodeText(b)), nil
}

// decodeText normalizes a names-list file to a string. UTF-8 (with or without BOM)
// passes through; UTF-16 LE/BE with a BOM (Windows Notepad "Unicode" saves) is decoded.
func decodeText(b []byte) string {
	if len(b) >= 3 && b[0] == 0xEF && b[1] == 0xBB && b[2] == 0xBF {
		return string(b[3:])
	}
	if len(b) >= 2 && b[0] == 0xFF && b[1] == 0xFE {
		u := make([]uint16, 0, len(b)/2)
		for i := 2; i+1 < len(b); i += 2 {
			u = append(u, uint16(b[i])|uint16(b[i+1])<<8)
		}
		return string(utf16.Decode(u))
	}
	if len(b) >= 2 && b[0] == 0xFE && b[1] == 0xFF {
		u := make([]uint16, 0, len(b)/2)
		for i := 2; i+1 < len(b); i += 2 {
			u = append(u, uint16(b[i])<<8|uint16(b[i+1]))
		}
		return string(utf16.Decode(u))
	}
	return string(b)
}

// CheckOutputInside refuses an output folder inside the originals when the sub-folder
// layout is mirrored: copies would land in the scanned tree and pollute the next preview.
// Flat copies are allowed (the indexer always skips the destination folder).
func CheckOutputInside(orig, out string, mirror bool) error {
	if !mirror {
		return nil
	}
	oa, e1 := filepath.Abs(orig)
	wa, e2 := filepath.Abs(out)
	if e1 != nil || e2 != nil {
		return nil
	}
	rel, err := filepath.Rel(oa, wa)
	if err == nil && rel != "." && !strings.HasPrefix(rel, "..") {
		return errors.New("with Keep sub-folders, the Copy To folder cannot be inside the Originals folder")
	}
	return nil
}

// DatedFolder returns out/"PickCopy 2006-01-02" for the given time.
func DatedFolder(out string, t time.Time) string {
	return filepath.Join(out, "PickCopy "+t.Format("2006-01-02"))
}

// FormatETA gives a rough remaining-time text, or "" while there is too little data.
func FormatETA(elapsed time.Duration, done, total int64) string {
	if done <= 0 || total <= done || elapsed < 3*time.Second {
		return ""
	}
	rem := time.Duration(float64(elapsed) * float64(total-done) / float64(done))
	switch {
	case rem < 90*time.Second:
		return fmt.Sprintf("about %d sec left", int(rem.Seconds()+0.5))
	case rem < 90*time.Minute:
		return fmt.Sprintf("about %d min left", int(rem.Minutes()+0.5))
	}
	return fmt.Sprintf("about %.1f h left", rem.Hours())
}

type Result struct {
	Copied, Skipped, Failed int
	Canceled                bool
	// Aborted is non-empty when the run stopped early because continuing could not succeed
	// (destination full or gone). NotAttempted counts the files never tried.
	Aborted      string
	NotAttempted int
}

// Copy runs the plan one file at a time. Originals are only ever read.
// A file already in place with the same size is skipped (resume). Each file is
// written to a .part name and renamed only when complete, so a cancel never
// leaves a half-written photo that looks finished. logPath (optional) gets a CSV.
func Copy(ctx context.Context, p *Plan, verify bool, logPath string, report func(Progress)) (Result, error) {
	return CopyWith(ctx, p, Options{Verify: verify}, logPath, report)
}

func CopyWith(ctx context.Context, p *Plan, opt Options, logPath string, report func(Progress)) (Result, error) {
	var res Result
	var lw *csv.Writer
	if logPath != "" {
		if err := os.MkdirAll(filepath.Dir(logPath), 0o755); err == nil {
			if lf, err := os.Create(logPath); err == nil {
				defer lf.Close()
				lw = csv.NewWriter(lf)
				defer lw.Flush()
				lw.Write([]string{"status", "source", "destination", "bytes", "note"})
			}
		}
	}
	logRow := func(st string, it Item, note string) {
		if lw != nil {
			lw.Write([]string{st, it.Src, it.Dst, fmt.Sprint(it.Size), note})
		}
	}
	var bytesDone int64
	defer p.led.save()
	sinceSave := 0
	lastSave := time.Now()
	checkpoint := func() {
		sinceSave++
		// Every save rewrites the whole ledger (about 150 bytes per entry), so a fixed interval is
		// quadratic: 100k files would write about 37 GB. Scaling the interval with the ledger size (at
		// most ~50 saves per doubling) keeps the total under ~1 GB while a crash still loses <=2% of
		// entries, and the 5 s cap bounds the loss in time.
		every := LedgerEvery
		if n := len(p.led.M) / 50; n > every {
			every = n
		}
		if sinceSave >= every || time.Since(lastSave) > 5*time.Second {
			p.led.save()
			sinceSave, lastSave = 0, time.Now()
		}
	}
	buf := make([]byte, 1<<20)
	destFails := 0
	for i, it := range p.Items {
		if ctx.Err() != nil {
			res.Canceled = true
			break
		}
		if report != nil {
			report(Progress{Done: i, Total: len(p.Items), BytesDone: bytesDone, TotalBytes: p.Bytes, Current: filepath.Base(it.Dst)})
		}
		if samePath(it.Src, it.Dst) {
			res.Failed++
			logRow("failed", it, "[PC-1003] source and destination are the same file")
			continue
		}
		sst, serr := os.Stat(it.Src)
		if serr != nil {
			res.Failed++
			logRow("failed", it, "[PC-1002] source cannot be read: "+serr.Error())
			continue
		}
		if sst.Size() != it.Size {
			res.Failed++
			logRow("failed", it, errSourceChanged.Error())
			continue
		}
		if p.led.done(it.Dst, it.Src, sst) {
			res.Skipped++
			bytesDone += it.Size
			logRow("skipped", it, "already copied earlier")
			continue
		}
		if _, err := os.Lstat(it.Dst); err == nil {
			res.Failed++
			logRow("failed", it, "[PC-2003] a file you did not copy with PickCopy is already here; left untouched. Run Preview again")
			continue
		}
		var err error
		for attempt := 0; ; attempt++ {
			err = copyOne(ctx, it, opt, buf)
			if err == nil || errors.Is(err, context.Canceled) || classify(err) != failTransient || attempt >= len(retryDelays) {
				break
			}
			if !sleepCtx(ctx, retryDelays[attempt]) {
				err = context.Canceled
				break
			}
		}
		if err != nil {
			if errors.Is(err, context.Canceled) {
				res.Canceled = true
				break
			}
			res.Failed++
			cls := classify(err)
			note := "[" + FailCode(err) + "] " + err.Error()
			if cls == failTransient {
				note += " (tried 3 times)"
			}
			logRow("failed", it, note)
			if cls == failDestGone {
				destFails++
			} else {
				destFails = 0
			}
			if cls == failDiskFull {
				res.Aborted = "the Copy To drive is full"
			} else if destFails >= DestGoneAfter {
				res.Aborted = "the Copy To folder became unavailable (drive unplugged or network share lost)"
			}
			if res.Aborted != "" {
				res.NotAttempted = len(p.Items) - i - 1
				logRow("aborted", it, res.Aborted)
				break
			}
			continue
		}
		destFails = 0
		res.Copied++
		if dst, err := os.Stat(it.Dst); err == nil {
			p.led.M[lk(it.Dst)] = entry{Src: it.Src, Size: it.Size, SrcMTime: sst.ModTime().UnixNano(), DstMTime: dst.ModTime().UnixNano()}
		}
		bytesDone += it.Size
		logRow("copied", it, "")
		checkpoint()
	}
	if report != nil {
		report(Progress{Done: res.Copied + res.Skipped + res.Failed, Total: len(p.Items), BytesDone: bytesDone, TotalBytes: p.Bytes})
	}
	return res, nil
}

// FailCode maps a copy error to a universal, searchable PC-xxxx code.
func FailCode(err error) string {
	switch {
	case errors.Is(err, syscall.ENOSPC):
		return "PC-2002" // disk full
	case errors.Is(err, os.ErrPermission):
		return "PC-2001" // not writable / access denied
	case errors.Is(err, os.ErrNotExist):
		return "PC-1002" // source vanished mid-job
	default:
		return "PC-2099" // other copy failure; the note says more
	}
}

func copyOne(ctx context.Context, it Item, opt Options, buf []byte) error {
	verify := opt.Verify
	if err := os.MkdirAll(filepath.Dir(it.Dst), 0o755); err != nil {
		return err
	}
	in, err := os.Open(it.Src)
	if err != nil {
		return err
	}
	defer in.Close()
	tmp := it.Dst + TmpSuffix
	// A leftover .part from a crash is ours to discard; a symlink or directory squatting on that name
	// must never be followed, so remove only a regular file and then create with O_EXCL.
	if st, lerr := os.Lstat(tmp); lerr == nil {
		if !st.Mode().IsRegular() {
			return errors.New("an unexpected item is using the temporary file name; left untouched")
		}
		if rerr := os.Remove(tmp); rerr != nil {
			return rerr
		}
	}
	out, err := os.OpenFile(tmp, os.O_WRONLY|os.O_CREATE|os.O_EXCL, 0o644)
	if err != nil {
		return err
	}
	var n int64
	hs := sha256.New()
	for {
		if ctx.Err() != nil {
			out.Close()
			os.Remove(tmp)
			return context.Canceled
		}
		r, rerr := in.Read(buf)
		if r > 0 {
			if _, werr := out.Write(buf[:r]); werr != nil {
				out.Close()
				os.Remove(tmp)
				return werr
			}
			n += int64(r)
			if opt.Checksum {
				hs.Write(buf[:r])
			}
		}
		if rerr == io.EOF {
			break
		}
		if rerr != nil {
			out.Close()
			os.Remove(tmp)
			return rerr
		}
	}
	// Flush to the device before the rename makes the file look finished: without this a power cut
	// right after the commit can leave a zero-length file under the final name.
	if err := out.Sync(); err != nil {
		out.Close()
		os.Remove(tmp)
		return err
	}
	if err := out.Close(); err != nil {
		os.Remove(tmp)
		return err
	}
	if n != it.Size {
		os.Remove(tmp)
		return errSizeCheck // source grew or shrank while it was being read, even with Verify off
	}
	if verify {
		if st, err := os.Stat(tmp); err != nil || st.Size() != it.Size || n != it.Size {
			os.Remove(tmp)
			return errSizeCheck
		}
	}
	if opt.Checksum {
		hd, err := hashFile(ctx, tmp, buf)
		if err != nil {
			os.Remove(tmp)
			return err
		}
		if !bytes.Equal(hd, hs.Sum(nil)) {
			os.Remove(tmp)
			return errChecksumCheck
		}
	}
	if sst, err := os.Stat(it.Src); err == nil {
		os.Chtimes(tmp, time.Now(), sst.ModTime())
	}
	// Atomic no-overwrite commit: fails if dst exists, even if it appeared a moment ago.
	if err := commitNoReplace(tmp, it.Dst); err != nil {
		os.Remove(tmp)
		return err
	}
	return nil
}

// WriteList saves a text file with one name per line (used for the missing-photo list).
func WriteList(path string, names []string) error {
	return os.WriteFile(path, []byte(strings.Join(names, "\r\n")+"\r\n"), 0o644)
}

// hashFile returns the SHA-256 of a file, reading in chunks and stopping early if ctx is cancelled,
// so Stop works during the checksum re-read of a large file.
func hashFile(ctx context.Context, path string, buf []byte) ([]byte, error) {
	f, err := os.Open(path)
	if err != nil {
		return nil, err
	}
	defer f.Close()
	h := sha256.New()
	for {
		if ctx.Err() != nil {
			return nil, context.Canceled
		}
		n, rerr := f.Read(buf)
		if n > 0 {
			h.Write(buf[:n])
		}
		if rerr == io.EOF {
			return h.Sum(nil), nil
		}
		if rerr != nil {
			return nil, rerr
		}
	}
}
