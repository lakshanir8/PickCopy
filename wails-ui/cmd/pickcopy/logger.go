package main

/* Local-only log manager for PickCopy.
   Industry shape: leveled entries, universal error codes, daily files with retention,
   panic capture, and a user-driven export. Hard rule: nothing ever leaves the machine -
   no telemetry, no network. The user exports a zip and emails it when asked.

   Error code catalog (universal, searchable, stable - never reuse a number):
     PC-1001 originals folder cannot be opened
     PC-1002 source file vanished or became unreadable during a copy
     PC-1003 source and destination are the same file
     PC-2001 destination is not writable
     PC-2002 not enough free space at the destination
     PC-2003 a file not copied by PickCopy is in the way (left untouched)
     PC-2099 a file failed to copy for another reason (see note)
     PC-3001 the names list could not be read
     PC-4001 settings could not be saved
     PC-4002 unexpected internal error (panic recovered)
*/

import (
	"archive/zip"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"runtime/debug"
	"sort"
	"strings"
	"sync"
	"time"
)

const (
	logRetentionDays = 14 // a job cycle is days; 14 covers "it worked last week" at <15 MB worst case
	logDirName       = "PickCopy"
)

type logger struct {
	mu   sync.Mutex
	dir  string
	file *os.File
	day  string
	path string
}

func newLogger(dir string) *logger {
	l := &logger{dir: dir}
	l.rotate()
	l.prune()
	return l
}

// rotate opens (or reopens) today's file. Called on startup and lazily on date change.
func (l *logger) rotate() {
	if err := os.MkdirAll(l.dir, 0o755); err != nil {
		l.dir = filepath.Join(os.TempDir(), logDirName, "Logs")
		_ = os.MkdirAll(l.dir, 0o755)
	}
	day := time.Now().Format("2006-01-02")
	if l.file != nil && l.day == day {
		return
	}
	if l.file != nil {
		l.file.Close()
	}
	l.day = day
	l.path = filepath.Join(l.dir, "PickCopy-"+day+".log")
	f, err := os.OpenFile(l.path, os.O_CREATE|os.O_WRONLY|os.O_APPEND, 0o644)
	if err != nil {
		l.file = nil
		return
	}
	l.file = f
}

// prune deletes log files older than the retention window. Best-effort, never fatal.
func (l *logger) prune() {
	ents, err := os.ReadDir(l.dir)
	if err != nil {
		return
	}
	cut := time.Now().AddDate(0, 0, -logRetentionDays)
	for _, e := range ents {
		n := e.Name()
		if !strings.HasPrefix(n, "PickCopy-") || !strings.HasSuffix(n, ".log") {
			continue
		}
		if t, err := time.Parse("2006-01-02", strings.TrimSuffix(strings.TrimPrefix(n, "PickCopy-"), ".log")); err == nil && t.Before(cut) {
			os.Remove(filepath.Join(l.dir, n))
		}
	}
}

func (l *logger) write(level, code, msg string) {
	l.mu.Lock()
	defer l.mu.Unlock()
	l.rotate()
	if l.file == nil {
		return
	}
	ts := time.Now().Format("2006-01-02 15:04:05.000")
	if code != "" {
		fmt.Fprintf(l.file, "%s [%-5s] [%s] %s\n", ts, level, code, msg)
	} else {
		fmt.Fprintf(l.file, "%s [%-5s] %s\n", ts, level, msg)
	}
}

func (l *logger) Infof(format string, a ...any) { l.write("INFO", "", fmt.Sprintf(format, a...)) }
func (l *logger) Warnf(code, format string, a ...any) {
	l.write("WARN", code, fmt.Sprintf(format, a...))
}
func (l *logger) Errorf(code, format string, a ...any) {
	l.write("ERROR", code, fmt.Sprintf(format, a...))
}

// Panic recovers a panicking goroutine, logs the stack, and re-reports via fn.
func (l *logger) Panic(context string, fn func(string)) {
	if r := recover(); r != nil {
		msg := fmt.Sprintf("%s: %v\n%s", context, r, debug.Stack())
		l.Errorf("PC-4002", "%s", msg)
		if fn != nil {
			fn(fmt.Sprintf("%v", r))
		}
	}
}

func (l *logger) Path() string {
	l.mu.Lock()
	defer l.mu.Unlock()
	return l.path
}

func (l *logger) Close(reason string) {
	l.write("INFO", "", "log closed: "+reason)
	l.mu.Lock()
	defer l.mu.Unlock()
	if l.file != nil {
		l.file.Close()
		l.file = nil
	}
}

// ExportZip writes every retained log into one zip the user can email. Local only.
func (l *logger) ExportZip(dest string) (int, error) {
	l.mu.Lock()
	dir := l.dir
	l.mu.Unlock()
	ents, err := os.ReadDir(dir)
	if err != nil {
		return 0, err
	}
	var names []string
	for _, e := range ents {
		if strings.HasPrefix(e.Name(), "PickCopy-") && strings.HasSuffix(e.Name(), ".log") {
			names = append(names, e.Name())
		}
	}
	if len(names) == 0 {
		return 0, fmt.Errorf("there are no logs to export yet")
	}
	sort.Strings(names)
	out, err := os.Create(dest)
	if err != nil {
		return 0, err
	}
	defer out.Close()
	zw := zip.NewWriter(out)
	for _, n := range names {
		f, err := os.Open(filepath.Join(dir, n))
		if err != nil {
			continue
		}
		w, err := zw.Create(n)
		if err == nil {
			io.Copy(w, f)
		}
		f.Close()
	}
	if err := zw.Close(); err != nil {
		return 0, err
	}
	return len(names), nil
}
