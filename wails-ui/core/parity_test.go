package core

import (
	"context"
	"os"
	"path/filepath"
	"sort"
	"testing"
)

// Regression cases from the behaviours seen in the original Studio Helper bytecode
// (Claude's analysis, not a run of the original). Each case names the original behaviour.
func mk(t *testing.T, root string, files ...string) {
	for _, f := range files {
		p := filepath.Join(root, f)
		os.MkdirAll(filepath.Dir(p), 0o755)
		if err := os.WriteFile(p, []byte(f), 0o644); err != nil {
			t.Fatal(err)
		}
	}
}
func names(dir string) []string {
	var r []string
	filepath.Walk(dir, func(p string, i os.FileInfo, e error) error {
		if e == nil && !i.IsDir() && filepath.Base(p) != LedgerName {
			rel, _ := filepath.Rel(dir, p)
			r = append(r, filepath.ToSlash(rel))
		}
		return nil
	})
	sort.Strings(r)
	return r
}
func run(t *testing.T, o, out string, stems []string, ci bool, f ExtFilter, pol Policy) (*Plan, Result) {
	ix, err := BuildIndex(context.Background(), o, ci)
	if err != nil {
		t.Fatal(err)
	}
	p, err := BuildPlan(ix, o, out, stems, f, pol)
	if err != nil {
		t.Fatal(err)
	}
	res, err := CopyWith(context.Background(), p, Options{}, "", func(Progress) {})
	if err != nil {
		t.Fatal(err)
	}
	return p, res
}
func eq(t *testing.T, got, want []string) {
	t.Helper()
	if len(got) != len(want) {
		t.Fatalf("got %v want %v", got, want)
	}
	for i := range got {
		if got[i] != want[i] {
			t.Fatalf("got %v want %v", got, want)
		}
	}
}

// Original: base name (extension stripped) equals selected base name, any extension.
func TestParityBaseNameAnyExtension(t *testing.T) {
	o, out := t.TempDir(), filepath.Join(t.TempDir(), "o")
	mk(t, o, "IMG_1.CR2", "IMG_2.jpg", "IMG_3.jpg")
	_, r := run(t, o, out, []string{"IMG_1", "IMG_2"}, false, AllTypes, RenameOnClash)
	eq(t, names(out), []string{"IMG_1.CR2", "IMG_2.jpg"})
	if r.Copied != 2 {
		t.Fatal(r)
	}
}

// Original: case-sensitive String.equals. PickCopy: exact by default, case-insensitive only when asked.
func TestParityCaseSensitivity(t *testing.T) {
	o := t.TempDir()
	mk(t, o, "img_001.CR2")
	out1 := filepath.Join(t.TempDir(), "o")
	p, _ := run(t, o, out1, []string{"IMG_001"}, false, AllTypes, RenameOnClash)
	if len(p.Items) != 0 || len(p.Missing) != 1 {
		t.Fatalf("case-sensitive should not match: %+v", p)
	}
	out2 := filepath.Join(t.TempDir(), "o")
	p, _ = run(t, o, out2, []string{"IMG_001"}, true, AllTypes, RenameOnClash)
	if len(p.Items) != 1 {
		t.Fatalf("ignore-case should match: %+v", p)
	}
}

// Original: RAW+JPG with same base both copied; PickCopy keeps that for AllTypes and adds filters.
func TestParityRawJpegPair(t *testing.T) {
	o := t.TempDir()
	mk(t, o, "A.CR2", "A.jpg")
	for _, c := range []struct {
		f    ExtFilter
		want []string
	}{{AllTypes, []string{"A.CR2", "A.jpg"}}, {RawOnly, []string{"A.CR2"}}, {JpegOnly, []string{"A.jpg"}}} {
		out := filepath.Join(t.TempDir(), "o")
		run(t, o, out, []string{"A"}, false, c.f, RenameOnClash)
		eq(t, names(out), c.want)
	}
}

// Original: recursive scan, flat copy, same-named files from sub-folders overwrite each other.
// PickCopy: flat copy keeps both, second becomes "(2)"; nothing overwritten.
func TestParityFlattenClashNoOverwrite(t *testing.T) {
	o, out := t.TempDir(), filepath.Join(t.TempDir(), "o")
	mk(t, o, "d1/IMG_1.jpg", "d2/IMG_1.jpg")
	_, r := run(t, o, out, []string{"IMG_1"}, false, AllTypes, RenameOnClash)
	got := names(out)
	if len(got) != 2 || r.Copied != 2 {
		t.Fatalf("both must survive: %v %+v", got, r)
	}
	// optional: mirror sub-folders
	out2 := filepath.Join(t.TempDir(), "o")
	run(t, o, out2, []string{"IMG_1"}, false, AllTypes, KeepSubfolders)
	eq(t, names(out2), []string{"d1/IMG_1.jpg", "d2/IMG_1.jpg"})
}

// Original: no existence check on target (overwrite). PickCopy: existing different file is never replaced.
func TestParityNeverOverwriteExisting(t *testing.T) {
	o, out := t.TempDir(), t.TempDir()
	mk(t, o, "IMG_1.jpg")
	os.WriteFile(filepath.Join(out, "IMG_1.jpg"), []byte("OLD-DIFFERENT-CONTENT"), 0o644)
	run(t, o, out, []string{"IMG_1"}, false, AllTypes, RenameOnClash)
	b, _ := os.ReadFile(filepath.Join(out, "IMG_1.jpg"))
	if string(b) != "OLD-DIFFERENT-CONTENT" {
		t.Fatal("existing file was overwritten")
	}
	if len(names(out)) != 2 {
		t.Fatalf("expected renamed copy: %v", names(out))
	}
}

// Original: "Match Files :- N" and "No File To Copy". PickCopy: matched/missing counts, nothing copied is not an error.
func TestParityCountsAndNothingToCopy(t *testing.T) {
	o, out := t.TempDir(), filepath.Join(t.TempDir(), "o")
	mk(t, o, "A.jpg")
	p, r := run(t, o, out, []string{"A", "Z"}, false, AllTypes, RenameOnClash)
	if len(p.Matched) != 1 || len(p.Missing) != 1 || r.Copied != 1 {
		t.Fatalf("%+v %+v", p, r)
	}
	out2 := filepath.Join(t.TempDir(), "o")
	p, r = run(t, o, out2, []string{"Q"}, false, AllTypes, RenameOnClash)
	if len(p.Items) != 0 || r.Copied != 0 || r.Failed != 0 {
		t.Fatalf("%+v %+v", p, r)
	}
}

// Original: originals never modified; PickCopy: source bytes unchanged and same-folder output refused.
func TestParityOriginalsUntouchedAndSameFolderRefused(t *testing.T) {
	o := t.TempDir()
	mk(t, o, "A.jpg")
	if err := CheckFolders(o, o); err == nil {
		t.Fatal("same folder must be refused")
	}
	out := filepath.Join(t.TempDir(), "o")
	run(t, o, out, []string{"A"}, false, AllTypes, RenameOnClash)
	b, _ := os.ReadFile(filepath.Join(o, "A.jpg"))
	if string(b) != "A.jpg" {
		t.Fatal("original changed")
	}
	if CheckFolders("", out) == nil {
		t.Fatal("empty folder must be refused (original: 'Please Select Any Folder')")
	}
}

// Original input was the selected-photos folder; PickCopy also takes pasted text.
func TestParityStemSources(t *testing.T) {
	sel := t.TempDir()
	mk(t, sel, "IMG_1.jpg", "IMG_2.jpg")
	s, err := StemsFromFolder(context.Background(), sel)
	if err != nil {
		t.Fatal(err)
	}
	sort.Strings(s)
	eq(t, s, []string{"IMG_1", "IMG_2"})
	tx := StemsFromText("IMG_1.jpg, IMG_2\nIMG_3")
	sort.Strings(tx)
	eq(t, tx, []string{"IMG_1", "IMG_2", "IMG_3"})
}
