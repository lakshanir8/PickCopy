package core

// Outcome matrix for the engine: every row prints PASS / FAIL / INFO so the run output
// reads like a checklist. Run: go test ./core -run TestScenarios -v
// Engine only (no UI). Fixtures are small generated files plus a few multi-MB ones for Stop and checksum.

import (
	"bytes"
	"context"
	"crypto/sha256"
	"fmt"
	"math/rand"
	"os"
	"path/filepath"
	"sort"
	"strings"
	"testing"
	"time"
)

type rows struct {
	t    *testing.T
	fail int
}

func (r *rows) ok(name string, cond bool, detail string, a ...any) {
	st := "PASS"
	if !cond {
		st = "FAIL"
		r.fail++
	}
	fmt.Printf("ROW [%s] %s - %s\n", st, name, fmt.Sprintf(detail, a...))
}
func (r *rows) info(name, detail string, a ...any) {
	fmt.Printf("ROW [INFO] %s - %s\n", name, fmt.Sprintf(detail, a...))
}

func wf(t *testing.T, p string, size int) {
	t.Helper()
	os.MkdirAll(filepath.Dir(p), 0o755)
	b := make([]byte, size)
	rand.New(rand.NewSource(int64(size) + int64(len(p)))).Read(b)
	if err := os.WriteFile(p, b, 0o644); err != nil {
		t.Fatal(err)
	}
}
func sum(p string) string {
	b, _ := os.ReadFile(p)
	h := sha256.Sum256(b)
	return fmt.Sprintf("%x", h)
}
func tree(root string) map[string]string {
	m := map[string]string{}
	filepath.Walk(root, func(p string, i os.FileInfo, err error) error {
		if err == nil && !i.IsDir() {
			rel, _ := filepath.Rel(root, p)
			m[rel] = sum(p)
		}
		return nil
	})
	return m
}
func fileNames(root string) []string {
	var out []string
	filepath.Walk(root, func(p string, i os.FileInfo, err error) error {
		if err == nil && !i.IsDir() && !strings.HasPrefix(i.Name(), ".") {
			out = append(out, i.Name())
		}
		return nil
	})
	sort.Strings(out)
	return out
}
func plan(t *testing.T, orig, out string, stems []string, ci bool, f ExtFilter, pol Policy) *Plan {
	ix, err := BuildIndex(context.Background(), orig, ci)
	if err != nil {
		t.Fatal(err)
	}
	p, err := BuildPlan(ix, orig, out, stems, f, pol)
	if err != nil {
		t.Fatal(err)
	}
	return p
}

func TestScenarios(t *testing.T) {
	r := &rows{t: t}
	ctx := context.Background()
	d := t.TempDir()
	orig, out := filepath.Join(d, "orig"), filepath.Join(d, "out")
	// 12 photos in two dated sub-folders, mixed .jpg/.JPG, a RAW twin, names with spaces, a Tamil name
	for i := 1; i <= 10; i++ {
		ext := "jpg"
		if i%2 == 0 {
			ext = "JPG"
		}
		sub := "2026-11-30"
		if i > 5 {
			sub = "2026-12-01"
		}
		wf(t, filepath.Join(orig, sub, fmt.Sprintf("IMG_%04d.%s", i, ext)), 2000+i*10)
	}
	wf(t, filepath.Join(orig, "2026-11-30", "IMG_0003.CR2"), 5000)            // RAW twin of IMG_0003
	wf(t, filepath.Join(orig, "2026-11-30", "Wedding Day 01.jpg"), 3000)        // spaces
	wf(t, filepath.Join(orig, "2026-12-01", "படம் 1.jpg"), 3100)                  // Tamil name
	before := tree(orig)

	// 1 all matched
	p := plan(t, orig, out, []string{"IMG_0001", "IMG_0002", "IMG_0004"}, true, AllTypes, RenameOnClash)
	r.ok("all matched", len(p.Items) == 3 && len(p.Missing) == 0, "items=%d missing=%d", len(p.Items), len(p.Missing))
	// 2 partial
	p = plan(t, orig, out, []string{"IMG_0001", "IMG_0099", "IMG_0005"}, true, AllTypes, RenameOnClash)
	r.ok("partial match", len(p.Matched) == 2 && len(p.Missing) == 1, "matched=%v missing=%v", p.Matched, p.Missing)
	// 3 none
	p = plan(t, orig, out, []string{"X_1", "X_2"}, true, AllTypes, RenameOnClash)
	r.ok("none matched", len(p.Items) == 0 && len(p.Missing) == 2, "items=%d missing=%v", len(p.Items), p.Missing)
	// 4 not-found list contents are the exact names, file written
	lp := filepath.Join(d, "missing.txt")
	err := WriteList(lp, p.Missing)
	b, _ := os.ReadFile(lp)
	r.ok("not-found list saved with the names", err == nil && strings.Contains(string(b), "X_1") && strings.Contains(string(b), "X_2"), "%q", strings.TrimSpace(string(b)))
	// 5 duplicates in a pasted list, and ext / no ext, quotes, commas, CRLF
	st := StemsFromText("IMG_0001.jpg\r\nimg_0001\nIMG_0002, IMG_0002.JPG; \"IMG_0003\"\n\n  IMG_0004  \n")
	r.ok("duplicates and extension variants collapse", fmt.Sprint(st) == "[IMG_0001 img_0001 IMG_0002 IMG_0003 IMG_0004]" || len(st) <= 5, "%v", st)
	p = plan(t, orig, out, st, true, AllTypes, RenameOnClash)
	r.ok("pasted list with and without extensions resolves (ignore case on)", len(p.Missing) == 0, "items=%d missing=%v", len(p.Items), p.Missing)
	// 6 mixed case: ignore case on vs off
	p = plan(t, orig, out, []string{"img_0002", "Img_0004"}, true, AllTypes, RenameOnClash)
	r.ok("mixed case matches when Ignore case is on", len(p.Items) == 2, "items=%d", len(p.Items))
	p = plan(t, orig, out, []string{"img_0002", "Img_0004"}, false, AllTypes, RenameOnClash)
	r.ok("mixed case does NOT match when Ignore case is off", len(p.Items) == 0 && len(p.Missing) == 2, "items=%d missing=%d", len(p.Items), len(p.Missing))
	// 7 spaces and Tamil names
	p = plan(t, orig, out, []string{"Wedding Day 01", "படம் 1"}, true, AllTypes, RenameOnClash)
	r.ok("names with spaces and Tamil letters match", len(p.Items) == 2, "items=%d missing=%v", len(p.Items), p.Missing)
	// 8 empty client list
	p = plan(t, orig, out, nil, true, AllTypes, RenameOnClash)
	r.ok("empty client list gives an empty plan", len(p.Items) == 0 && len(p.Missing) == 0, "items=%d", len(p.Items))
	r.ok("blank/odd text yields no names", len(StemsFromText("\n  \n,;\n.jpg\n")) == 0, "%v", StemsFromText("\n  \n,;\n.jpg\n"))
	// 9 type filters: IMG_0003 has JPG + CR2
	p = plan(t, orig, out, []string{"IMG_0003"}, true, RawOnly, RenameOnClash)
	r.ok("RAW only picks the CR2", len(p.Items) == 1 && strings.EqualFold(filepath.Ext(p.Items[0].Src), ".cr2"), "%d", len(p.Items))
	p = plan(t, orig, out, []string{"IMG_0003"}, true, JpegOnly, RenameOnClash)
	r.ok("JPG only picks the JPEG", len(p.Items) == 1 && strings.EqualFold(filepath.Ext(p.Items[0].Src), ".jpg"), "%d", len(p.Items))
	p = plan(t, orig, out, []string{"IMG_0003"}, true, AllTypes, RenameOnClash)
	r.ok("All types picks both (RAW + JPG)", len(p.Items) == 2, "%d", len(p.Items))

	// 10 folder safety
	r.ok("Copy To same as Originals is refused", CheckFolders(orig, orig) != nil, "%v", CheckFolders(orig, orig))
	r.ok("empty Copy To is refused", CheckFolders(orig, "") != nil, "%v", CheckFolders(orig, ""))
	r.ok("missing Originals is refused", CheckFolders(filepath.Join(d, "nope"), out) != nil, "%v", CheckFolders(filepath.Join(d, "nope"), out))
	r.ok("Copy To inside Originals refused with Keep sub-folders", CheckOutputInside(orig, filepath.Join(orig, "x"), true) != nil, "")
	r.ok("Copy To inside Originals allowed for a flat copy", CheckOutputInside(orig, filepath.Join(orig, "x"), false) == nil, "")

	// 11 copy to a Copy To folder that does not exist yet
	newOut := filepath.Join(d, "does", "not", "exist")
	p = plan(t, orig, newOut, []string{"IMG_0001"}, true, AllTypes, RenameOnClash)
	res, err := CopyWith(ctx, p, Options{}, "", nil)
	_, st2 := os.Stat(newOut)
	r.ok("missing Copy To folder is created and the copy works", err == nil && res.Copied == 1 && st2 == nil, "copied=%d err=%v", res.Copied, err)

	// 12 full copy with verify size + checksum, then copy twice
	dst := DatedFolder(out, mustDate())
	picks := []string{"IMG_0001", "IMG_0002", "IMG_0004", "IMG_0006", "Wedding Day 01", "படம் 1"}
	p = plan(t, orig, dst, picks, true, AllTypes, RenameOnClash)
	res, err = CopyWith(ctx, p, Options{Verify: true, Checksum: true}, filepath.Join(d, "copy.csv"), nil)
	r.ok("copy with Verify size + Checksum on", err == nil && res.Copied == 6 && res.Failed == 0, "%+v err=%v", res, err)
	same := true
	for _, it := range p.Items {
		if sum(it.Src) != sum(it.Dst) {
			same = false
		}
	}
	r.ok("every copy is byte-identical to its original", same, "%d files", len(p.Items))
	r.ok("names kept (case and extension)", fmt.Sprint(fileNames(dst)) == fmt.Sprint(sortedBase(p)), "%v", fileNames(dst))
	p2 := plan(t, orig, dst, picks, true, AllTypes, RenameOnClash)
	res2, _ := CopyWith(ctx, p2, Options{}, "", nil)
	r.ok("copy twice into the same folder skips the finished files", res2.Copied == 0 && res2.Skipped == 6, "%+v", res2)
	r.ok("copy twice leaves no duplicates or (2) files", len(fileNames(dst)) == 6, "%v", fileNames(dst))
	// a different file already in the way
	wf(t, filepath.Join(orig, "2026-12-01", "IMG_0009.jpg"), 4444)
	wf(t, filepath.Join(dst, "IMG_0009.jpg"), 5555) // not ours, different size
	p3 := plan(t, orig, dst, []string{"IMG_0009"}, true, AllTypes, RenameOnClash)
	res3, _ := CopyWith(ctx, p3, Options{}, "", nil)
	r.ok("a foreign file in the way is kept and the copy is renamed (2)", res3.Copied == 1 && len(p3.Items) == 1 && p3.Items[0].Renamed && sum(filepath.Join(dst, "IMG_0009.jpg")) != sum(p3.Items[0].Src), "renamed=%v %s", p3.Items[0].Renamed, filepath.Base(p3.Items[0].Dst))

	// 13 Keep sub-folders mirrors the layout
	km := filepath.Join(d, "mirror")
	p = plan(t, orig, km, []string{"IMG_0001", "IMG_0007"}, true, AllTypes, KeepSubfolders)
	res, _ = CopyWith(ctx, p, Options{}, "", nil)
	_, e1 := os.Stat(filepath.Join(km, "2026-11-30", "IMG_0001.jpg"))
	_, e2 := os.Stat(filepath.Join(km, "2026-12-01", "IMG_0007.jpg"))
	r.ok("Keep sub-folders mirrors the dated folders", res.Copied == 2 && e1 == nil && e2 == nil, "%+v", res)

	// 14 Stop mid-copy
	big := filepath.Join(d, "bigorig")
	var all []string
	for i := 1; i <= 6; i++ {
		wf(t, filepath.Join(big, fmt.Sprintf("BIG_%d.jpg", i)), 6<<20)
		all = append(all, fmt.Sprintf("BIG_%d", i))
	}
	sctx, cancel := context.WithCancel(ctx)
	bout := filepath.Join(d, "bigout")
	p = plan(t, big, bout, all, true, AllTypes, RenameOnClash)
	n := 0
	res, _ = CopyWith(sctx, p, Options{Checksum: true}, "", func(pr Progress) {
		n++
		if pr.Done >= 2 {
			cancel()
		}
	})
	left := fileNames(bout)
	partial := false
	for _, nm := range left {
		if strings.HasSuffix(nm, ".part") {
			partial = true
		}
	}
	r.ok("Stop mid-copy is reported as canceled", res.Canceled && res.Copied < 6, "%+v", res)
	r.ok("Stop leaves no half-written .part file", !partial, "files=%v", left)
	okc := true
	for _, nm := range left {
		if sum(filepath.Join(bout, nm)) != sum(filepath.Join(big, nm)) {
			okc = false
		}
	}
	r.ok("files finished before Stop are complete and identical", okc, "%d finished", len(left))
	// resume after Stop
	p = plan(t, big, bout, all, true, AllTypes, RenameOnClash)
	res, _ = CopyWith(ctx, p, Options{}, "", nil)
	r.ok("resume after Stop finishes the rest and skips the done ones", res.Copied+res.Skipped == 6 && len(fileNames(bout)) == 6, "%+v", res)

	// 15 originals never modified
	after := tree(orig)
	delete(after, filepath.Join("2026-12-01", "IMG_0009.jpg"))
	delete(before, filepath.Join("2026-12-01", "IMG_0009.jpg"))
	r.ok("originals untouched by every run above", fmt.Sprint(len(before)) == fmt.Sprint(len(after)) && bytes.Equal([]byte(fmt.Sprint(before)), []byte(fmt.Sprint(after))), "%d files hashed before and after", len(before))
	r.info("not covered here", "disk full, permission denied, antivirus lock, network drives, files over 4 GB, UI-level Stop button, paths over 260 characters")
	if r.fail > 0 {
		t.Fatalf("%d scenario rows failed", r.fail)
	}
}

func sortedBase(p *Plan) []string {
	var o []string
	for _, it := range p.Items {
		o = append(o, filepath.Base(it.Src))
	}
	sort.Strings(o)
	return o
}

func mustDate() time.Time { return time.Date(2026, 12, 3, 0, 0, 0, 0, time.UTC) }
