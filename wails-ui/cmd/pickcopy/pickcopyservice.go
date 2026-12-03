package main

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"

	"github.com/wailsapp/wails/v3/pkg/application"

	"pickcopy/core"
)

const appVersion = "1.0.0"

// ---- data sent to / received from the front end (JSON names = binding field names) ----

type Settings struct {
	LogDir       string `json:"logDir"` // empty = default Documents\PickCopy\Logs
	OriginalsDir string `json:"originalsDir"`
	ClientDir    string `json:"clientDir"`
	CopyToDir    string `json:"copyToDir"`
	FirstRunDone bool   `json:"firstRunDone"`

	// Language is the UI language code ("en" or "ta"); empty means English.
	Language string `json:"language"`
	// TourSeen records that the guided tour ran so it is not re-prompted.
	TourSeen bool `json:"tourSeen"`
}

type AppState struct {
	Version string `json:"version"`

	Settings      Settings `json:"settings"`
	DefaultLogDir string   `json:"defaultLogDir"`
	SessionLog    string   `json:"sessionLog"`
	FirstRun      bool     `json:"firstRun"`
}

type ClientSource struct {
	Kind string `json:"kind"` // "folder" | "file" | "text"
	Path string `json:"path"`
	Text string `json:"text"`
}

type JobRequest struct {
	Originals      string       `json:"originals"`
	CopyTo         string       `json:"copyTo"`
	Client         ClientSource `json:"client"`
	FileType       string       `json:"fileType"` // "all" | "raw" | "jpg"
	IgnoreCase     bool         `json:"ignoreCase"`
	KeepSubfolders bool         `json:"keepSubfolders"`
	Dated          bool         `json:"dated"`
	Verify         bool         `json:"verify"`
	Checksum       bool         `json:"checksum"`
}

type PreviewResult struct {
	Matched   int    `json:"matched"` // names that matched
	NotFound  int    `json:"notFound"`
	Renamed   int    `json:"renamed"`
	Files     int    `json:"files"` // files that will be copied
	Bytes     int64  `json:"bytes"`
	BytesText string `json:"bytesText"`
	Dest      string `json:"dest"`

	Missing []string `json:"missing"`

	// Review lists (original Studio Helper showed Selected and All files lists).
	Scanned   int            `json:"scanned"` // files found in the Originals folder
	Names     []core.NameRow `json:"names"`   // every selected name, with whether an original was found
	Pairs     []core.PairRow `json:"pairs"`   // every file that Copy would write
	All       []core.ScanRow `json:"all"`     // every scanned file, marking the ones that will be copied
	Truncated bool           `json:"truncated"`
}

// maxListRows caps the review lists sent to the window; counts above are always exact.
const maxListRows = 5000

type ProgressEvent struct {
	Done       int    `json:"done"`
	Total      int    `json:"total"`
	Percent    int    `json:"percent"`
	Current    string `json:"current"`
	ETA        string `json:"eta"`
	BytesDone  int64  `json:"bytesDone"`
	TotalBytes int64  `json:"totalBytes"`
}

type DoneEvent struct {
	Copied   int    `json:"copied"`
	Skipped  int    `json:"skipped"`
	Failed   int    `json:"failed"`
	Canceled bool   `json:"canceled"`
	Error    string `json:"error"`
	Record   string `json:"record"`
	Seconds  int    `json:"seconds"`
}

type DropResult struct {
	Accepted bool   `json:"accepted"`
	Field    string `json:"field"` // "originals" | "client"  (never "copyto")
	Kind     string `json:"kind"`  // "folder" | "file"
	Path     string `json:"path"`
	Message  string `json:"message"`
}

type ExitResult struct {
	CopyRunning bool `json:"copyRunning"`
	Exiting     bool `json:"exiting"`
}

// ---- service ----

type PickCopyService struct {
	mu       sync.Mutex
	settings Settings
	firstRun bool
	busy     string // "", "preview", "copy"
	cancel   context.CancelFunc
	done     chan struct{}
	ps       core.PlanState
	quitting bool

	logMu   sync.Mutex
	logFile *os.File
	logPath string
}

func NewPickCopyService() *PickCopyService { return &PickCopyService{} }

// UNVERIFIED: exact ServiceStartup / ServiceShutdown signatures.
func (s *PickCopyService) ServiceStartup(ctx context.Context, _ application.ServiceOptions) error {
	s.loadSettings()
	s.openLog()
	return nil
}

func (s *PickCopyService) ServiceShutdown() error {
	s.closeLog("shutdown")
	return nil
}

// ---------- settings and log ----------

func settingsPath() string {
	dir, err := os.UserConfigDir()
	if err != nil {
		dir = os.TempDir()
	}
	return filepath.Join(dir, "PickCopy", "settings.json")
}

// Default is %USERPROFILE%\Documents\PickCopy\Logs.
// A redirected Documents folder (OneDrive) would need the Known Folder API instead.
func defaultLogDir() string {
	home, err := os.UserHomeDir()
	if err != nil {
		return filepath.Join(os.TempDir(), "PickCopy", "Logs")
	}
	return filepath.Join(home, "Documents", "PickCopy", "Logs")
}

func (s *PickCopyService) loadSettings() {
	b, err := os.ReadFile(settingsPath())
	if err != nil {
		s.firstRun = true
		return
	}

	if json.Unmarshal(b, &s.settings) != nil || !s.settings.FirstRunDone {
		s.firstRun = true
	}
}

func (s *PickCopyService) logDir() string {
	if s.settings.LogDir != "" {
		return s.settings.LogDir
	}
	return defaultLogDir()
}

func (s *PickCopyService) openLog() {
	dir := s.logDir()
	if err := os.MkdirAll(dir, 0o755); err != nil {
		dir = filepath.Join(os.TempDir(), "PickCopy", "Logs")
		_ = os.MkdirAll(dir, 0o755)
	}
	path := filepath.Join(dir, "PickCopy-"+time.Now().Format("2006-01-02_150405")+".log")
	f, err := os.OpenFile(path, os.O_CREATE|os.O_WRONLY|os.O_APPEND, 0o644)
	if err != nil {
		return
	}
	s.logMu.Lock()
	s.logFile, s.logPath = f, path
	s.logMu.Unlock()
	s.logf("Session started, PickCopy %s", appVersion)
}

// logf writes one line to the session log (flushed to disk at once) and sends it to the UI.
// Never call it while holding s.mu.
func (s *PickCopyService) logf(format string, a ...any) {

	line := time.Now().Format("15:04:05") + "  " + fmt.Sprintf(format, a...)
	s.logMu.Lock()
	if s.logFile != nil {
		fmt.Fprintln(s.logFile, line)
		_ = s.logFile.Sync()
	}
	s.logMu.Unlock()
	s.emit("pickcopy:log", line)
}

func (s *PickCopyService) closeLog(reason string) {
	s.logMu.Lock()
	open := s.logFile != nil
	s.logMu.Unlock()
	if !open {
		return
	}
	s.logf("Session ended (%s)", reason)
	s.logMu.Lock()
	defer s.logMu.Unlock()
	if s.logFile != nil {
		_ = s.logFile.Sync()
		_ = s.logFile.Close()
		s.logFile = nil
	}
}

// UNVERIFIED: app.Event.Emit (older alphas: app.EmitEvent).
func (s *PickCopyService) emit(name string, data any) {
	if app := application.Get(); app != nil {
		app.Event.Emit(name, data)
	}

}

// ---------- methods called from the front end ----------

func (s *PickCopyService) GetState() AppState {
	s.mu.Lock()
	st, fr := s.settings, s.firstRun
	s.mu.Unlock()
	s.logMu.Lock()
	lp := s.logPath
	s.logMu.Unlock()
	return AppState{Version: appVersion, Settings: st, DefaultLogDir: defaultLogDir(), SessionLog: lp, FirstRun: fr}
}

// SaveSettings is also what "Skip for now" calls (all empty, FirstRunDone true).
func (s *PickCopyService) SaveSettings(st Settings) error {
	if st.LogDir != "" {
		if err := os.MkdirAll(st.LogDir, 0o755); err != nil {
			return fmt.Errorf("cannot use that log folder: %w", err)
		}
	}
	b, err := json.MarshalIndent(st, "", "  ")
	if err != nil {
		return err
	}
	p := settingsPath()
	if err := os.MkdirAll(filepath.Dir(p), 0o755); err != nil {
		return err
	}
	tmp := p + ".tmp"
	if err := os.WriteFile(tmp, b, 0o644); err != nil {
		return err

	}
	if err := os.Rename(tmp, p); err != nil {
		return err
	}
	s.mu.Lock()
	s.settings, s.firstRun = st, false
	s.mu.Unlock()
	s.logf("Settings saved (a new log folder applies from the next start)")
	return nil
}

// UNVERIFIED: dialog builder method names. A cancelled dialog returns "" with no error.
func (s *PickCopyService) BrowseFolder(title string) (string, error) {
	app := application.Get()
	p, err := app.Dialog.OpenFile().
		SetTitle(title).
		CanChooseDirectories(true).
		CanChooseFiles(false).
		PromptForSingleSelection()
	if err != nil || p == "" {
		return "", nil
	}
	return p, nil
}

func (s *PickCopyService) PickListFile() (string, error) {
	app := application.Get()
	p, err := app.Dialog.OpenFile().
		SetTitle("Load a list of names").
		CanChooseFiles(true).
		CanChooseDirectories(false).
		AddFilter("Lists (*.txt, *.csv)", "*.txt;*.csv").
		PromptForSingleSelection()
	if err != nil || p == "" {
		return "", nil
	}
	return p, nil
}

func (s *PickCopyService) CountNames(src ClientSource) (int, error) {
	stems, err := s.stems(context.Background(), src)
	if err != nil {
		return 0, err
	}
	return len(stems), nil
}

func (s *PickCopyService) stems(ctx context.Context, src ClientSource) ([]string, error) {
	var (
		out []string
		err error
	)
	switch src.Kind {
	case "folder":
		out, err = core.StemsFromFolder(ctx, src.Path)
	case "file":
		out, err = core.StemsFromFile(src.Path)
	case "text":
		out = core.StemsFromText(src.Text)
	default:
		return nil, errors.New("choose the Client selection first")
	}
	if err != nil {
		return nil, err

	}
	if len(out) == 0 {
		return nil, errors.New("no names were found in the Client selection")
	}
	return out, nil
}

// Preview reads only. It builds the plan and keeps it; Copy is allowed only for this exact input.
func (s *PickCopyService) Preview(req JobRequest) (*PreviewResult, error) {
	ctx, finish, err := s.begin("preview")
	if err != nil {
		return nil, err
	}
	defer finish()
	s.mu.Lock()
	s.ps.Clear()
	s.mu.Unlock()

	if strings.TrimSpace(req.Originals) == "" || strings.TrimSpace(req.CopyTo) == "" {
		return nil, errors.New("choose the Originals folder and the Copy To folder first")
	}
	if err := core.CheckFolders(req.Originals, req.CopyTo); err != nil {
		return nil, err
	}
	stems, err := s.stems(ctx, req.Client)
	if err != nil {
		return nil, stopped(err)
	}
	dest := req.CopyTo
	if req.Dated {
		dest = core.DatedFolder(req.CopyTo, time.Now())
	}
	s.logf("Preview started: %d names, Originals %s", len(stems), req.Originals)

	ix, err := core.BuildIndex(ctx, req.Originals, req.IgnoreCase, dest) // skip the output folder
	if err != nil {
		return nil, stopped(err)
	}
	plan, err := core.BuildPlan(ix, req.Originals, dest, stems, filterOf(req.FileType), policyOf(req))
	if err != nil {
		return nil, stopped(err)
	}
	s.mu.Lock()
	s.ps.Set(plan, fingerprint(req), dest)
	s.mu.Unlock()

	res := &PreviewResult{
		Matched: len(plan.Matched), NotFound: len(plan.Missing), Renamed: plan.Renamed,
		Files: len(plan.Items), Bytes: plan.Bytes, BytesText: humanBytes(plan.Bytes),
		Dest: dest, Missing: plan.Missing,
	}
	rv := core.BuildReview(ix, stems, plan, req.Originals, dest, maxListRows)
	res.Scanned, res.Names, res.Pairs, res.All, res.Truncated = rv.Scanned, rv.Names, rv.Pairs, rv.All, rv.Truncated
	s.logf("Preview: %d names matched, %d not found, %d will be renamed, %d files (%s)",
		res.Matched, res.NotFound, res.Renamed, res.Files, res.BytesText)
	if len(plan.Missing) > 0 {
		s.logf("Not found: %s", joinFirst(plan.Missing, 20))
	}
	var rn []string
	for _, it := range plan.Items {
		if it.Renamed {
			rn = append(rn, filepath.Base(it.Dst))
		}
	}
	if len(rn) > 0 {
		s.logf("Will be renamed (name exists): %s", joinFirst(rn, 10))
	}
	return res, nil
}

// Reset forgets the previewed plan and the missing list. It never touches files or saved settings.
func (s *PickCopyService) Reset() error {
	s.mu.Lock()
	if s.busy != "" {
		s.mu.Unlock()
		return errors.New("wait for the current job to finish or select Stop first")
	}
	s.ps.Clear()
	s.mu.Unlock()
	s.logf("Reset: folders, selection and preview cleared")
	return nil
}

// StartCopy refuses unless the same inputs were previewed. One Preview allows one copy.
func (s *PickCopyService) StartCopy(req JobRequest) error {
	s.mu.Lock()
	plan, dest, ok := s.ps.Match(fingerprint(req))
	s.mu.Unlock()
	if !ok {
		return errors.New("run Preview first: nothing was previewed for these settings")
	}
	if len(plan.Items) == 0 {
		return errors.New("there is nothing to copy")
	}
	ctx, finish, err := s.begin("copy")
	if err != nil {
		return err
	}
	s.mu.Lock()
	s.ps.Consume() // consumed: copy again only after a new Preview
	s.mu.Unlock()

	s.logMu.Lock()
	lp := s.logPath
	s.logMu.Unlock()
	recDir := filepath.Dir(lp)
	if lp == "" {
		recDir = os.TempDir()
	}
	record := filepath.Join(recDir, "PickCopy-copy-"+time.Now().Format("2006-01-02_150405")+".log")

	s.logf("Copy started: %d files (%s) to %s", len(plan.Items), humanBytes(plan.Bytes), dest)

	go func() {
		defer finish()
		start := time.Now()
		var rmu sync.Mutex

		var last time.Time
		report := func(p core.Progress) {
			rmu.Lock()
			now := time.Now()
			if p.Done < p.Total && now.Sub(last) < 100*time.Millisecond {
				rmu.Unlock()
				return
			}
			last = now
			rmu.Unlock()
			pct := 0
			if p.TotalBytes > 0 {
				pct = int(p.BytesDone * 100 / p.TotalBytes)
			}
			s.emit("pickcopy:progress", ProgressEvent{
				Done: p.Done, Total: p.Total, Percent: pct, Current: p.Current,
				ETA:       core.FormatETA(now.Sub(start), p.BytesDone, p.TotalBytes),
				BytesDone: p.BytesDone, TotalBytes: p.TotalBytes,
			})
		}
		res, err := core.CopyWith(ctx, plan, core.Options{Verify: req.Verify, Checksum: req.Checksum}, record, report)
		ev := DoneEvent{
			Copied: res.Copied, Skipped: res.Skipped, Failed: res.Failed, Canceled: res.Canceled,
			Record: record, Seconds: int(time.Since(start).Seconds()),
		}
		if err != nil && !errors.Is(err, context.Canceled) {
			ev.Error = err.Error()
		}
		switch {
		case ev.Canceled:
			s.logf("Copy stopped: %d copied, %d skipped, %d failed. Nothing was overwritten.", ev.Copied, ev.Skipped, ev.Failed)
		case ev.Error != "":

			s.logf("Copy error: %s", ev.Error)
		default:
			s.logf("Copy finished: %d copied, %d skipped, %d failed in %d s", ev.Copied, ev.Skipped, ev.Failed, ev.Seconds)
		}
		s.logf("Copy record: %s", record)
		s.emit("pickcopy:done", ev)
	}()
	return nil
}

// Stop cancels the running preview or copy through its context.
func (s *PickCopyService) Stop() {
	s.mu.Lock()
	c := s.cancel
	s.mu.Unlock()
	if c != nil {
		s.logf("Stop requested")
		c()
	}
}

func (s *PickCopyService) SaveMissing() (string, error) {
	s.mu.Lock()
	names := s.ps.Missing()
	s.mu.Unlock()
	if len(names) == 0 {
		return "", errors.New("there are no missing names to save")
	}
	app := application.Get()
	p, err := app.Dialog.SaveFile().
		SetFilename("missing-"+time.Now().Format("2006-01-02")+".txt").
		AddFilter("Text file (*.txt)", "*.txt").
		PromptForSingleSelection()
	if err != nil || p == "" {
		return "", nil
	}
	if err := core.WriteList(p, names); err != nil {
		return "", err
	}
	s.logf("Saved missing list (%d names): %s", len(names), p)
	return p, nil
}

// Exit: File > Exit, sidebar Exit and the window X all end up here (the X via onWindowClosing).
// force=false asks the UI to confirm if a copy is running.
func (s *PickCopyService) Exit(force bool) ExitResult {
	s.mu.Lock()
	busy, cancel, done := s.busy, s.cancel, s.done
	s.mu.Unlock()
	if busy == "copy" && !force {
		return ExitResult{CopyRunning: true}
	}
	if busy != "" && cancel != nil {
		s.logf("Stopping %s before exit", busy)
		cancel()
		select {
		case <-done:
		case <-time.After(15 * time.Second):
			s.logf("The %s did not stop within 15 s", busy)
		}
	}
	s.mu.Lock()
	s.quitting = true
	s.mu.Unlock()

	s.closeLog("exit")
	go application.Get().Quit()
	return ExitResult{Exiting: true}
}

func (s *PickCopyService) onWindowClosing(e *application.WindowEvent) {
	s.mu.Lock()
	busy, quitting := s.busy, s.quitting
	s.mu.Unlock()
	if busy == "copy" && !quitting {
		e.Cancel()
		s.emit("pickcopy:confirm-exit", nil)
		return
	}
	if busy == "preview" {
		s.Stop()
	}
	s.closeLog("window closed")
}

// HandleDrop applies the drop rules. A drop can never set Copy To.
func (s *PickCopyService) HandleDrop(paths []string, target string) DropResult {
	s.mu.Lock()
	busy := s.busy
	s.mu.Unlock()
	if busy != "" {
		return DropResult{Message: "Wait until the current job has finished."}
	}
	if len(paths) == 0 {
		return DropResult{Message: "Nothing was dropped."}
	}
	p := paths[0]

	fi, err := os.Stat(p)
	if err != nil {
		return DropResult{Message: "The dropped item could not be read."}
	}
	extra := ""
	if len(paths) > 1 {
		extra = " Only the first item was used."
	}
	if fi.IsDir() {
		switch target {
		case "originals":
			return DropResult{true, "originals", "folder", p, "Originals folder set by drop." + extra}
		case "client":
			return DropResult{true, "client", "folder", p, "Client selection folder set by drop." + extra}
		case "copyto":
			return DropResult{Message: "A drop never sets the Copy To folder. Use Browse."}
		}
		return DropResult{Message: "Drop a folder onto the Originals or Client Selection box."}
	}
	switch strings.ToLower(filepath.Ext(p)) {
	case ".txt", ".csv":
		return DropResult{true, "client", "file", p, "List loaded by drop." + extra}
	}
	return DropResult{Message: "Only folders and .txt or .csv lists can be dropped."}
}

func (s *PickCopyService) handleDropEvent(paths []string, elementID string) {
	s.emit("pickcopy:drop", s.HandleDrop(paths, strings.TrimPrefix(elementID, "drop-")))
}

// ---------- helpers ----------

func (s *PickCopyService) begin(op string) (context.Context, func(), error) {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.busy != "" {
		return nil, nil, errors.New("another job is still running")
	}
	ctx, cancel := context.WithCancel(context.Background())
	done := make(chan struct{})
	s.busy, s.cancel, s.done = op, cancel, done
	return ctx, func() {
		s.mu.Lock()
		s.busy, s.cancel = "", nil
		s.mu.Unlock()
		cancel()
		close(done)
	}, nil
}

func stopped(err error) error {
	if errors.Is(err, context.Canceled) {
		return errors.New("stopped")
	}
	return err
}

func fingerprint(r JobRequest) string {
	return strings.Join([]string{
		r.Originals, r.CopyTo, r.Client.Kind, r.Client.Path, r.Client.Text, r.FileType,
		fmt.Sprint(r.IgnoreCase, r.KeepSubfolders, r.Dated),
	}, "\x00")
}

func filterOf(t string) core.ExtFilter {
	switch t {
	case "raw":
		return core.RawOnly
	case "jpg":
		return core.JpegOnly
	}
	return core.AllTypes
}

// Policy values are iota constants, not bit flags: choose one explicitly.
func policyOf(r JobRequest) core.Policy {
	if r.KeepSubfolders {
		return core.KeepSubfolders
	}
	return core.RenameOnClash // nothing is ever overwritten
}

func joinFirst(names []string, n int) string {
	if len(names) <= n {

		return strings.Join(names, ", ")
	}
	return strings.Join(names[:n], ", ") + fmt.Sprintf(" (+%d more)", len(names)-n)
}

func humanBytes(n int64) string {
	const u = 1024
	if n < u {
		return fmt.Sprintf("%d B", n)
	}
	div, exp := int64(u), 0
	for m := n / u; m >= u; m /= u {
		div *= u
		exp++
	}
	return fmt.Sprintf("%.1f %cB", float64(n)/float64(div), "KMGTPE"[exp])
}
