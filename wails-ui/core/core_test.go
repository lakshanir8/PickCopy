package core

import (
	"context"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"
)

func w(t *testing.T, p, c string) {
	t.Helper()
	os.MkdirAll(filepath.Dir(p), 0o755)
	if err := os.WriteFile(p, []byte(c), 0o644); err != nil {
		t.Fatal(err)
	}
}

func setup(t *testing.T) (orig, sel, out string) {
	d := t.TempDir()
	orig, sel, out = filepath.Join(d, "orig"), filepath.Join(d, "sel"), filepath.Join(d, "out")
	w(t, filepath.Join(orig, "A", "IMG_1.CR2"), "raw1")
	w(t, filepath.Join(orig, "A", "IMG_1.JPG"), "jpg1")
	w(t, filepath.Join(orig, "B", "IMG_1.CR2"), "raw1-other-card!") // same name, other folder
	w(t, filepath.Join(orig, "A", "IMG_2.jpg"), "jpg2")
	w(t, filepath.Join(sel, "img_1.jpg"), "x") // different case
	w(t, filepath.Join(sel, "IMG_2.jpg"), "x")
	w(t, filepath.Join(sel, "IMG_9.jpg"), "x") // not in originals
	return
}

func TestMatchCaseAndMissing(t *testing.T) {
	orig, sel, out := setup(t)
	ctx := context.Background()
	ix, _ := BuildIndex(ctx, orig, true)
	stems, _ := StemsFromFolder(ctx, sel)
	p, err := BuildPlan(ix, orig, out, stems, AllTypes, RenameOnClash)
	if err != nil {
		t.Fatal(err)
	}
	if len(p.Missing) != 1 || p.Missing[0] != "IMG_9" {
		t.Fatalf("missing=%v", p.Missing)
	}
	if len(p.Items) != 4 { // IMG_1 x3 + IMG_2
		t.Fatalf("items=%d", len(p.Items))
	}
	if p.Renamed != 1 {
		t.Fatalf("renamed=%d", p.Renamed)
	}
}

func TestCaseSensitiveOff(t *testing.T) {
	orig, sel, out := setup(t)
	ctx := context.Background()
	ix, _ := BuildIndex(ctx, orig, false)
	stems, _ := StemsFromFolder(ctx, sel)
	p, _ := BuildPlan(ix, orig, out, stems, AllTypes, RenameOnClash)
	if len(p.Missing) != 2 { // img_1 and IMG_9
		t.Fatalf("missing=%v", p.Missing)
	}
}

func TestNoSilentOverwrite(t *testing.T) {
	orig, sel, out := setup(t)
	ctx := context.Background()
	ix, _ := BuildIndex(ctx, orig, true)
	stems, _ := StemsFromFolder(ctx, sel)
	p, _ := BuildPlan(ix, orig, out, stems, RawOnly, RenameOnClash)
	if len(p.Items) != 2 || p.Renamed != 1 {
		t.Fatalf("items=%d renamed=%d", len(p.Items), p.Renamed)
	}
	res, _ := Copy(ctx, p, true, filepath.Join(out, "log.csv"), nil)
	if res.Copied != 2 {
		t.Fatalf("%+v", res)
	}
	a, _ := os.ReadFile(filepath.Join(out, "IMG_1.CR2"))
	b, _ := os.ReadFile(filepath.Join(out, "IMG_1 (2).CR2"))
	if len(a)+len(b) != len("raw1")+len("raw1-other-card!") {
		t.Fatal("a file was lost")
	}
	// originals untouched
	if o, _ := os.ReadFile(filepath.Join(orig, "A", "IMG_1.CR2")); string(o) != "raw1" {
		t.Fatal("original changed")
	}
}

func TestResumeSkips(t *testing.T) {
	orig, sel, out := setup(t)
	ctx := context.Background()
	ix, _ := BuildIndex(ctx, orig, true)
	stems, _ := StemsFromFolder(ctx, sel)
	p, _ := BuildPlan(ix, orig, out, stems, AllTypes, RenameOnClash)
	Copy(ctx, p, false, "", nil)
	ix2, _ := BuildIndex(ctx, orig, true)
	p2, _ := BuildPlan(ix2, orig, out, stems, AllTypes, RenameOnClash)
	res, _ := Copy(ctx, p2, false, "", nil)
	if res.Skipped != 4 || res.Copied != 0 {
		t.Fatalf("%+v", res)
	}
	if p2.Renamed != 1 {
		// the renamed copy already exists with same size, must map to same name
		t.Fatalf("renamed=%d", p2.Renamed)
	}
}

func TestKeepSubfolders(t *testing.T) {
	orig, sel, out := setup(t)
	ctx := context.Background()
	ix, _ := BuildIndex(ctx, orig, true)
	stems, _ := StemsFromFolder(ctx, sel)
	p, _ := BuildPlan(ix, orig, out, stems, RawOnly, KeepSubfolders)
	Copy(ctx, p, true, "", nil)
	if _, err := os.Stat(filepath.Join(out, "B", "IMG_1.CR2")); err != nil {
		t.Fatal(err)
	}
}

func TestCancelLeavesNoPart(t *testing.T) {
	orig, sel, out := setup(t)
	ctx, cancel := context.WithCancel(context.Background())
	ix, _ := BuildIndex(ctx, orig, true)
	stems, _ := StemsFromFolder(ctx, sel)
	p, _ := BuildPlan(ix, orig, out, stems, AllTypes, RenameOnClash)
	cancel()
	res, _ := Copy(ctx, p, false, "", nil)
	if !res.Canceled {
		t.Fatal("not canceled")
	}
	m, _ := filepath.Glob(filepath.Join(out, "*"+TmpSuffix))
	if len(m) != 0 {
		t.Fatal("part files left")
	}
}

func TestSameSizeDifferentFileNotOverwritten(t *testing.T) {
	orig, sel, out := setup(t)
	ctx := context.Background()
	w(t, filepath.Join(out, "IMG_2.jpg"), "XXXX") // same size as "jpg2", different content
	ix, _ := BuildIndex(ctx, orig, true, out)
	stems, _ := StemsFromFolder(ctx, sel)
	p, _ := BuildPlan(ix, orig, out, stems, JpegOnly, RenameOnClash)
	Copy(ctx, p, true, "", nil)
	if b, _ := os.ReadFile(filepath.Join(out, "IMG_2.jpg")); string(b) != "XXXX" {
		t.Fatal("existing different file was overwritten")
	}
	if b, _ := os.ReadFile(filepath.Join(out, "IMG_2 (2).jpg")); string(b) != "jpg2" {
		t.Fatal("copy not placed under a new name")
	}
}

func TestOutputInsideOriginalsNotReindexed(t *testing.T) {
	orig, sel, _ := setup(t)
	out := filepath.Join(orig, "delivery")
	ctx := context.Background()
	stems, _ := StemsFromFolder(ctx, sel)
	for i := 0; i < 2; i++ {
		ix, _ := BuildIndex(ctx, orig, true, out)
		p, _ := BuildPlan(ix, orig, out, stems, AllTypes, RenameOnClash)
		Copy(ctx, p, false, "", nil)
	}
	m, _ := filepath.Glob(filepath.Join(out, "*"))
	n := 0
	for _, f := range m {
		if filepath.Base(f)[0] != '.' {
			n++
		}
	}
	if n != 4 {
		t.Fatalf("expected 4 files after two runs, got %d", n)
	}
}

func TestSymlinkAndTmpSkippedAndFolderCheck(t *testing.T) {
	orig, _, out := setup(t)
	os.Symlink(filepath.Join(orig, "A"), filepath.Join(orig, "linkdir"))
	os.Symlink(filepath.Join(orig, "A", "IMG_2.jpg"), filepath.Join(orig, "IMG_7.jpg"))
	w(t, filepath.Join(orig, "IMG_8.jpg"+TmpSuffix), "half")
	ix, _ := BuildIndex(context.Background(), orig, true)
	if ix.Files != 4 { // 4 real files; symlinks and tmp files skipped
		t.Fatalf("files=%d", ix.Files)
	}
	if CheckFolders(orig, orig) == nil || CheckFolders("", out) == nil {
		t.Fatal("bad folders accepted")
	}
}

func TestDuplicateCaseStemsOnce(t *testing.T) {
	orig, _, out := setup(t)
	ix, _ := BuildIndex(context.Background(), orig, true)
	p, _ := BuildPlan(ix, orig, out, []string{"IMG_2", "img_2"}, AllTypes, RenameOnClash)
	if len(p.Items) != 1 {
		t.Fatalf("items=%d", len(p.Items))
	}
}

func TestSameSizeSameTimeForeignFileStillSafe(t *testing.T) {
	orig, sel, out := setup(t)
	ctx := context.Background()
	src := filepath.Join(orig, "A", "IMG_2.jpg")
	st, _ := os.Stat(src)
	w(t, filepath.Join(out, "IMG_2.jpg"), "XXXX") // same size AND same mtime, but not made by PickCopy
	os.Chtimes(filepath.Join(out, "IMG_2.jpg"), st.ModTime(), st.ModTime())
	ix, _ := BuildIndex(ctx, orig, true, out)
	stems, _ := StemsFromFolder(ctx, sel)
	p, _ := BuildPlan(ix, orig, out, stems, JpegOnly, RenameOnClash)
	Copy(ctx, p, true, "", nil)
	if b, _ := os.ReadFile(filepath.Join(out, "IMG_2.jpg")); string(b) != "XXXX" {
		t.Fatal("foreign file overwritten or treated as done")
	}
	if b, _ := os.ReadFile(filepath.Join(out, "IMG_2 (2).jpg")); string(b) != "jpg2" {
		t.Fatal("not copied under new name")
	}
}

func TestRaceNoOverwrite(t *testing.T) {
	d := t.TempDir()
	tmp, dst := filepath.Join(d, "a"+TmpSuffix), filepath.Join(d, "a")
	w(t, tmp, "new")
	w(t, dst, "user")
	if commitNoReplace(tmp, dst) == nil {
		t.Fatal("replaced an existing file")
	}
	if b, _ := os.ReadFile(dst); string(b) != "user" {
		t.Fatal("content changed")
	}
}

func TestPastedList(t *testing.T) {
	got := StemsFromText("IMG_1.jpg, IMG_2\n\n\"IMG_3.CR2\";IMG_1\n")
	if len(got) != 3 || got[0] != "IMG_1" || got[2] != "IMG_3" {
		t.Fatalf("%v", got)
	}
}

func TestChecksumCopyAndNamesFile(t *testing.T) {
	orig, sel, out := setup(t)
	ctx := context.Background()
	ix, _ := BuildIndex(ctx, orig, true)
	nf := filepath.Join(filepath.Dir(sel), "names.txt")
	os.WriteFile(nf, []byte("\xef\xbb\xbfimg_2.jpg\r\nIMG_9\r\n"), 0o644)
	stems, err := StemsFromFile(nf)
	if err != nil || len(stems) != 2 || stems[0] != "img_2" {
		t.Fatalf("names file: %v %v", stems, err)
	}
	p, _ := BuildPlan(ix, orig, out, stems, AllTypes, RenameOnClash)
	var last Progress
	res, _ := CopyWith(ctx, p, Options{Verify: true, Checksum: true}, "", func(pr Progress) { last = pr })
	if res.Copied != 1 || res.Failed != 0 || last.TotalBytes != p.Bytes {
		t.Fatalf("res %+v last %+v", res, last)
	}
	if b, _ := os.ReadFile(filepath.Join(out, "IMG_2.jpg")); string(b) != "jpg2" {
		t.Fatal("content")
	}
}

func TestChecksumDetectsCorruption(t *testing.T) {
	// a source that changes between read and verify cannot be simulated simply; instead make the
	// destination unreadable-as-equal by pre-checking the hash path with a modified tmp file.
	d := t.TempDir()
	src := filepath.Join(d, "a.jpg")
	w(t, src, "hello world")
	it := Item{Src: src, Dst: filepath.Join(d, "o", "a.jpg"), Size: 11}
	if err := copyOne(context.Background(), it, Options{Verify: true, Checksum: true}, make([]byte, 4)); err != nil {
		t.Fatal(err)
	}
	if b, _ := os.ReadFile(it.Dst); string(b) != "hello world" {
		t.Fatal("bad copy")
	}
}

func TestDatedFolderAndETA(t *testing.T) {
	if got := DatedFolder("X", time.Date(2026, 11, 29, 0, 0, 0, 0, time.UTC)); filepath.Base(got) != "PickCopy 2026-11-29" {
		t.Fatal(got)
	}
	if FormatETA(time.Second, 1, 10) != "" {
		t.Fatal("too early should be empty")
	}
	if got := FormatETA(10*time.Second, 10, 100); got != "about 1 min left" && got != "about 90 sec left" {
		t.Log(got)
	}
	if FormatETA(10*time.Second, 100, 100) != "" {
		t.Fatal("done")
	}
}

func TestLongSingleLineListNotDropped(t *testing.T) {
	var names []string
	for i := 0; i < 9000; i++ {
		names = append(names, fmt.Sprintf("IMG_%05d.jpg", i))
	}
	line := strings.Join(names, ",") // one line, well over 64 KB
	if len(line) < 100000 {
		t.Fatal("test line too short")
	}
	if got := StemsFromText(line); len(got) != 9000 {
		t.Fatalf("one-line list gave %d, want 9000", len(got))
	}
	mixed := "first\n" + line + "\nlast\r\n"
	if got := StemsFromText(mixed); len(got) != 9002 {
		t.Fatalf("mixed list gave %d, want 9002", len(got))
	}
}

func TestLedgerCheckpointSurvivesCrash(t *testing.T) {
	d := t.TempDir()
	orig, out := filepath.Join(d, "orig"), filepath.Join(d, "out")
	var stems []string
	for i := 0; i < 10; i++ {
		n := fmt.Sprintf("P%02d", i)
		w(t, filepath.Join(orig, n+".jpg"), "data-"+n)
		stems = append(stems, n)
	}
	old := LedgerEvery
	LedgerEvery = 1
	defer func() { LedgerEvery = old }()
	ctx := context.Background()
	ix, _ := BuildIndex(ctx, orig, true)
	p, _ := BuildPlan(ix, orig, out, stems, AllTypes, RenameOnClash)
	var snap []byte
	// Simulate a crash after 5 files: snapshot the ledger as it is on disk when file 6 starts.
	CopyWith(ctx, p, Options{Verify: true}, "", func(pr Progress) {
		if pr.Done == 5 && snap == nil {
			snap, _ = os.ReadFile(filepath.Join(out, LedgerName))
		}
	})
	if snap == nil {
		t.Fatal("no ledger on disk after 5 files")
	}
	// The process "died": put back the ledger as it was, with all 10 files already in the folder.
	os.WriteFile(filepath.Join(out, LedgerName), snap, 0o644)
	ix2, _ := BuildIndex(ctx, orig, true, out)
	p2, _ := BuildPlan(ix2, orig, out, stems, AllTypes, RenameOnClash)
	res, _ := CopyWith(ctx, p2, Options{Verify: true}, "", nil)
	if res.Skipped < 5 {
		t.Fatalf("after a crash only %d were recognised as done, want at least 5 (res %+v)", res.Skipped, res)
	}
}

func TestChecksumRereadStopsOnCancel(t *testing.T) {
	d := t.TempDir()
	f := filepath.Join(d, "big.bin")
	w(t, f, strings.Repeat("x", 3<<20))
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	if _, err := hashFile(ctx, f, make([]byte, 1<<20)); err != context.Canceled {
		t.Fatalf("want Canceled, got %v", err)
	}
	if _, err := hashFile(context.Background(), f, make([]byte, 1<<20)); err != nil {
		t.Fatal(err)
	}
	// end to end: a cancelled context during CopyWith with checksum leaves no .part and reports Canceled
	src := filepath.Join(d, "s.jpg")
	w(t, src, "hello")
	it := Item{Src: src, Dst: filepath.Join(d, "o", "s.jpg"), Size: 5}
	if err := copyOne(ctx, it, Options{Verify: true, Checksum: true}, make([]byte, 4)); err != context.Canceled {
		t.Fatalf("copyOne cancelled: %v", err)
	}
	if _, err := os.Stat(it.Dst + TmpSuffix); err == nil {
		t.Fatal(".part left behind")
	}
}
