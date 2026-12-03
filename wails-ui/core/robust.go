package core

import (
	"context"
	"errors"
	"time"
)

// Failure classes used by the copy loop. See docs/ROBUSTNESS.md for the reasoning.
type failClass int

const (
	failFile      failClass = iota // this file only: skip it and carry on
	failTransient                  // may clear within a second or two: retry a bounded number of times
	failDiskFull                   // destination has no room: every later file fails too, so stop
	failDestGone                   // destination disappeared (unplugged drive, dropped share)
)

var (
	errSizeCheck     = errors.New("size check failed after copy")
	errChecksumCheck = errors.New("checksum check failed after copy")
	errSourceChanged = errors.New("source changed since Preview; run Preview again")
)

// Retry budget per file: 2 extra attempts after 250 ms and 1 s. Worst case adds 1.25 s per file that
// keeps failing; a 100-file batch of permanently locked files costs about two minutes, never a hang.
var retryDelays = []time.Duration{250 * time.Millisecond, time.Second}

// DestGoneAfter is how many consecutive destination-side failures end the run.
const DestGoneAfter = 3

func classify(err error) failClass {
	switch {
	case err == nil:
		return failFile
	case errors.Is(err, errSizeCheck), errors.Is(err, errChecksumCheck):
		return failTransient // a re-read often fixes a flaky USB/network read; a second failure is final
	}
	return platformClass(err)
}

func sleepCtx(ctx context.Context, d time.Duration) bool {
	t := time.NewTimer(d)
	defer t.Stop()
	select {
	case <-ctx.Done():
		return false
	case <-t.C:
		return true
	}
}
