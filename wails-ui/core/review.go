package core

import (
	"path/filepath"
	"sort"
	"strings"
)

// Review lists for the Preview dialog (the original Studio Helper showed a Selected and an All files list).

type NameRow struct {
	Name  string `json:"name"`
	Found bool   `json:"found"`
}

type PairRow struct {
	From    string `json:"from"` // relative to the Originals folder
	To      string `json:"to"`   // relative to the destination folder
	Renamed bool   `json:"renamed"`
}

type ScanRow struct {
	Path   string `json:"path"`   // relative to the Originals folder
	Picked bool   `json:"picked"` // a file that Copy would write
}

type Review struct {
	Scanned   int       `json:"scanned"` // exact count of files indexed
	Names     []NameRow `json:"names"`
	Pairs     []PairRow `json:"pairs"`
	All       []ScanRow `json:"all"`
	Truncated bool      `json:"truncated"` // any list was cut at max rows; counts stay exact
}

// AllFiles returns every indexed file path, sorted.
func (ix *Index) AllFiles() []string {
	var out []string
	for _, v := range ix.byStem {
		out = append(out, v...)
	}
	sort.Strings(out)
	return out
}

func rel(base, p string) string {
	if r, err := filepath.Rel(base, p); err == nil {
		return filepath.ToSlash(r)
	}
	return filepath.ToSlash(p)
}

// BuildReview prepares the three lists. Each list holds at most max rows.
func BuildReview(ix *Index, stems []string, p *Plan, origRoot, dest string, max int) Review {
	r := Review{Scanned: ix.Files}
	miss := map[string]bool{}
	for _, m := range p.Missing {
		miss[strings.ToLower(m)] = true
	}
	for _, n := range stems {
		if len(r.Names) >= max {
			r.Truncated = true
			break
		}
		r.Names = append(r.Names, NameRow{Name: n, Found: !miss[strings.ToLower(n)]})
	}
	picked := map[string]bool{}
	for _, it := range p.Items {
		picked[it.Src] = true
		if len(r.Pairs) >= max {
			r.Truncated = true
			continue
		}
		r.Pairs = append(r.Pairs, PairRow{From: rel(origRoot, it.Src), To: rel(dest, it.Dst), Renamed: it.Renamed})
	}
	for _, f := range ix.AllFiles() {
		if len(r.All) >= max {
			r.Truncated = true
			break
		}
		r.All = append(r.All, ScanRow{Path: rel(origRoot, f), Picked: picked[f]})
	}
	return r
}

// PlanState is the one previewed plan. Copy may use it only with the same inputs, and only once.
// Callers guard it with their own lock.
type PlanState struct {
	plan    *Plan
	key     string
	dest    string
	missing []string
}

// Set stores a fresh Preview.
func (s *PlanState) Set(p *Plan, key, dest string) {
	s.plan, s.key, s.dest = p, key, dest
	s.missing = append([]string(nil), p.Missing...)
}

// Match returns the plan only when it was previewed for exactly this key.
func (s *PlanState) Match(key string) (*Plan, string, bool) {
	if s.plan == nil || s.key == "" || s.key != key {
		return nil, "", false
	}
	return s.plan, s.dest, true
}

// Consume ends the plan after a copy starts. The missing list stays for Save missing.
func (s *PlanState) Consume() { s.plan, s.key, s.dest = nil, "", "" }

// Clear forgets everything: a new Preview start, or Reset.
func (s *PlanState) Clear() { s.plan, s.key, s.dest, s.missing = nil, "", "", nil }

func (s *PlanState) Missing() []string { return append([]string(nil), s.missing...) }
