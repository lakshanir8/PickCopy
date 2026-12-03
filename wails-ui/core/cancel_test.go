package core

import (
	"context"
	"os"
	"path/filepath"
	"sync/atomic"
	"testing"
	"time"
)

func TestCancelRemovesTmp(t *testing.T) {
	o := t.TempDir()
	out := filepath.Join(t.TempDir(), "out")
	b := make([]byte, 300<<20)
	os.WriteFile(filepath.Join(o, "A.jpg"), b, 0o644)
	ix, err := BuildIndex(context.Background(), o, false)
	if err != nil {
		t.Fatal(err)
	}
	p, err := BuildPlan(ix, o, out, []string{"A"}, AllTypes, RenameOnClash)
	if err != nil {
		t.Fatal(err)
	}
	ctx, c := context.WithCancel(context.Background())
	go func() { time.Sleep(30 * time.Millisecond); c() }()
	res, _ := CopyWith(ctx, p, Options{}, "", func(Progress) {})
	fs, _ := filepath.Glob(filepath.Join(out, "*"))
	t.Logf("canceled=%v leftovers=%v", res.Canceled, fs)
	if len(fs) != 0 {
		t.Fatal("leftover")
	}
}

func TestSecondPreviewAfterCancel(t *testing.T) {
	o := t.TempDir()
	out := filepath.Join(t.TempDir(), "out")
	os.WriteFile(filepath.Join(o, "A.jpg"), make([]byte, 300<<20), 0o644)
	os.WriteFile(filepath.Join(o, "B.jpg"), []byte("b"), 0o644)
	st := []string{"A", "B"}
	ix, _ := BuildIndex(context.Background(), o, false)
	p, _ := BuildPlan(ix, o, out, st, AllTypes, RenameOnClash)
	ctx, c := context.WithCancel(context.Background())
	go func() { time.Sleep(30 * time.Millisecond); c() }()
	CopyWith(ctx, p, Options{}, "", func(Progress) {})
	p2, _ := BuildPlan(ix, o, out, st, AllTypes, RenameOnClash)
	t.Logf("after cancel: items=%d renamed=%d", len(p2.Items), p2.Renamed)
	if p2.Renamed != 0 {
		t.Fatal("renamed after cancel")
	}
	// full run then re-preview: finished files must not be silently duplicated
	res, _ := CopyWith(context.Background(), p2, Options{}, "", func(Progress) {})
	p3, _ := BuildPlan(ix, o, out, st, AllTypes, RenameOnClash)
	t.Logf("full copied=%d skipped=%d; third preview items=%d renamed=%d", res.Copied, res.Skipped, len(p3.Items), p3.Renamed)
}
func TestReportSingleGoroutine(t *testing.T) {
	o := t.TempDir()
	out := filepath.Join(t.TempDir(), "out")
	for i := 0; i < 40; i++ {
		os.WriteFile(filepath.Join(o, string(rune('a'+i%26))+string(rune('a'+i/26))+".jpg"), make([]byte, 1<<20), 0o644)
	}
	ix, _ := BuildIndex(context.Background(), o, false)
	var st []string
	for i := 0; i < 40; i++ {
		st = append(st, string(rune('a'+i%26))+string(rune('a'+i/26)))
	}
	p, _ := BuildPlan(ix, o, out, st, AllTypes, RenameOnClash)
	var in int32
	CopyWith(context.Background(), p, Options{Verify: true, Checksum: true}, "", func(Progress) {
		if atomic.AddInt32(&in, 1) != 1 {
			t.Error("concurrent report")
		}
		time.Sleep(time.Millisecond)
		atomic.AddInt32(&in, -1)
	})
}
