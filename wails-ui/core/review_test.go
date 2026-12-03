package core

import (
	"context"
	"path/filepath"
	"testing"
)

func review(t *testing.T, o, out string, stems []string, max int) (*Plan, Review) {
	ix, err := BuildIndex(context.Background(), o, true)
	if err != nil {
		t.Fatal(err)
	}
	p, err := BuildPlan(ix, o, out, stems, AllTypes, KeepSubfolders)
	if err != nil {
		t.Fatal(err)
	}
	return p, BuildReview(ix, stems, p, o, out, max)
}

func TestReviewListsAndCounts(t *testing.T) {
	o, out := t.TempDir(), filepath.Join(t.TempDir(), "o")
	mk(t, o, "A.NEF", "A.JPG", "B.NEF", "sub/C.NEF", "D.NEF")
	_, r := review(t, o, out, []string{"A", "C", "Z"}, 100)
	if r.Scanned != 5 || len(r.All) != 5 {
		t.Fatalf("scanned=%d all=%d", r.Scanned, len(r.All))
	}
	picked := 0
	for _, f := range r.All {
		if f.Picked {
			picked++
		}
	}
	if picked != 3 || len(r.Pairs) != 3 { // A.NEF A.JPG sub/C.NEF
		t.Fatalf("picked=%d pairs=%d %+v", picked, len(r.Pairs), r.All)
	}
	if len(r.Names) != 3 || !r.Names[0].Found || !r.Names[1].Found || r.Names[2].Found {
		t.Fatalf("names %+v", r.Names)
	}
	if r.Truncated {
		t.Fatal("not truncated")
	}
	for _, p := range r.Pairs {
		if filepath.IsAbs(p.From) || filepath.IsAbs(p.To) {
			t.Fatalf("paths must be relative: %+v", p)
		}
	}
}

func TestReviewTruncationKeepsExactCounts(t *testing.T) {
	o, out := t.TempDir(), filepath.Join(t.TempDir(), "o")
	var st []string
	for i := 0; i < 30; i++ {
		n := string(rune('a'+i%26)) + string(rune('a'+i/26))
		mk(t, o, n+".NEF")
		st = append(st, n)
	}
	p, r := review(t, o, out, st, 10)
	if !r.Truncated || len(r.Names) != 10 || len(r.Pairs) != 10 || len(r.All) != 10 {
		t.Fatalf("%v %d %d %d", r.Truncated, len(r.Names), len(r.Pairs), len(r.All))
	}
	if r.Scanned != 30 || len(p.Items) != 30 {
		t.Fatalf("exact counts lost: scanned=%d items=%d", r.Scanned, len(p.Items))
	}
}

func TestReviewDoesNotListOutputFolder(t *testing.T) {
	o := t.TempDir()
	mk(t, o, "A.NEF")
	out := filepath.Join(o, "out") // output inside originals, skipped like the service does
	mk(t, o, "out/A.NEF")
	ix, _ := BuildIndex(context.Background(), o, true, out)
	if ix.Files != 1 || len(ix.AllFiles()) != 1 {
		t.Fatalf("output folder must not be scanned: %d", ix.Files)
	}
}

func TestPlanStateResetPreventsStaleReuse(t *testing.T) {
	var s PlanState
	p := &Plan{Missing: []string{"X"}}
	s.Set(p, "k1", "D")
	if _, _, ok := s.Match("k1"); !ok {
		t.Fatal("same key must match")
	}
	if _, _, ok := s.Match("k2"); ok {
		t.Fatal("other inputs must not match")
	}
	s.Clear() // Reset
	if _, _, ok := s.Match("k1"); ok {
		t.Fatal("stale plan reused after Reset")
	}
	if len(s.Missing()) != 0 {
		t.Fatal("missing list must clear on Reset")
	}
	if _, _, ok := s.Match(""); ok {
		t.Fatal("empty key must never match")
	}
	s.Set(p, "k1", "D")
	s.Consume() // copy started
	if _, _, ok := s.Match("k1"); ok {
		t.Fatal("one Preview allows one copy")
	}
	if len(s.Missing()) != 1 {
		t.Fatal("missing list kept after copy for Save missing")
	}
}
