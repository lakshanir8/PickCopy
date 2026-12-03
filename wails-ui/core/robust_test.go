package core

import (
	"context"
	"errors"
	"os"
	"path/filepath"
	"runtime"
	"testing"
	"time"
)

func planFor(t *testing.T, orig, out string, stems []string) (*Plan, *Index) {
	t.Helper()
	ix, err := BuildIndex(context.Background(), orig, true)
	if err != nil {
		t.Fatal(err)
	}
	p, err := BuildPlan(ix, orig, out, stems, AllTypes, RenameOnClash)
	if err != nil {
		t.Fatal(err)
	}
	return p, ix
}

func TestEmptyStemsIgnored(t *testing.T) {
	got := StemsFromText(".jpg\nIMG_1.jpg\n \"\"\n")
	if len(got) != 1 || got[0] != "IMG_1" {
		t.Fatalf("%v", got)
	}
}

func TestPlanSurvivesVanishedOriginal(t *testing.T) {
	d := t.TempDir()
	orig, out := filepath.Join(d, "o"), filepath.Join(d, "out")
	w(t, filepath.Join(orig, "A.jpg"), "a")
	w(t, filepath.Join(orig, "B.jpg"), "b")
	ix, _ := BuildIndex(context.Background(), orig, true)
	os.Remove(filepath.Join(orig, "A.jpg")) // card pulled / file deleted after the scan
	p, err := BuildPlan(ix, orig, out, []string{"A", "B"}, AllTypes, RenameOnClash)
	if err != nil {
		t.Fatalf("plan aborted: %v", err)
	}
	if len(p.Items) != 1 || len(p.Missing) != 1 || p.Missing[0] != "A" {
		t.Fatalf("items=%d missing=%v", len(p.Items), p.Missing)
	}
}

func TestSourceChangedAfterPreviewIsRefused(t *testing.T) {
	d := t.TempDir()
	orig, out := filepath.Join(d, "o"), filepath.Join(d, "out")
	w(t, filepath.Join(orig, "A.jpg"), "short")
	p, _ := planFor(t, orig, out, []string{"A"})
	w(t, filepath.Join(orig, "A.jpg"), "now much longer")
	res, _ := Copy(context.Background(), p, false, "", nil)
	if res.Failed != 1 || res.Copied != 0 {
		t.Fatalf("%+v", res)
	}
	if _, err := os.Stat(filepath.Join(out, "A.jpg")); err == nil {
		t.Fatal("a file the Preview did not describe was copied")
	}
}

func TestStaleRegularPartIsReplaced(t *testing.T) {
	d := t.TempDir()
	orig, out := filepath.Join(d, "o"), filepath.Join(d, "out")
	w(t, filepath.Join(orig, "A.jpg"), "payload")
	w(t, filepath.Join(out, "A.jpg"+TmpSuffix), "left over from a crash, longer than payload")
	p, _ := planFor(t, orig, out, []string{"A"})
	res, _ := Copy(context.Background(), p, true, "", nil)
	if res.Copied != 1 {
		t.Fatalf("%+v", res)
	}
	b, _ := os.ReadFile(filepath.Join(out, "A.jpg"))
	if string(b) != "payload" {
		t.Fatalf("got %q", b)
	}
}

func TestPartSymlinkNotFollowed(t *testing.T) {
	if runtime.GOOS == "windows" {
		t.Skip("symlink creation needs privileges on Windows")
	}
	d := t.TempDir()
	orig, out, victim := filepath.Join(d, "o"), filepath.Join(d, "out"), filepath.Join(d, "victim.txt")
	w(t, filepath.Join(orig, "A.jpg"), "payload")
	w(t, victim, "precious")
	os.MkdirAll(out, 0o755)
	if err := os.Symlink(victim, filepath.Join(out, "A.jpg"+TmpSuffix)); err != nil {
		t.Skip(err)
	}
	p, _ := planFor(t, orig, out, []string{"A"})
	Copy(context.Background(), p, false, "", nil)
	if b, _ := os.ReadFile(victim); string(b) != "precious" {
		t.Fatalf("file outside the output folder was written: %q", b)
	}
}

func TestClassify(t *testing.T) {
	if classify(errChecksumCheck) != failTransient || classify(errSizeCheck) != failTransient {
		t.Fatal("verify failures should get one more read")
	}
	if classify(errors.New("plain")) != failFile {
		t.Fatal("unknown errors must be per-file")
	}
	if classify(&os.PathError{Op: "write", Path: "x", Err: errNoSpace()}) != failDiskFull {
		t.Fatal("disk full must stop the run")
	}
}

func TestSleepCtxStopsOnCancel(t *testing.T) {
	ctx, cancel := context.WithCancel(context.Background())
	cancel()
	st := time.Now()
	if sleepCtx(ctx, 5*time.Second) || time.Since(st) > time.Second {
		t.Fatal("Stop must interrupt the retry wait")
	}
}
