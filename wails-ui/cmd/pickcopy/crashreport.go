package main

// Closed provision for GlitchTip (Sentry-protocol) crash reporting.
//
// DISABLED by default: until a DSN is configured AND the user has switched
// reporting on in Settings, this reporter is inert and makes ZERO network
// calls. Local file logging (logger.go) stays the always-on primary system;
// this is an optional add-on, never a replacement.
//
// Later wiring is config-only, no code change: set the DSN in Settings
// (persisted in settings.json as crashReportDSN) or via the
// PICKCOPY_GLITCHTIP_DSN environment variable, with the user's Settings
// toggle switched on.

import (
	"bytes"
	"crypto/rand"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"net/http"
	"net/url"
	"os"
	"runtime"
	"strings"
	"sync"
	"time"
)

type crashReporter struct {
	mu      sync.Mutex
	enabled bool
	scheme  string
	host    string
	project string
	key     string
	ok      bool
	client  *http.Client
}

func newCrashReporter() *crashReporter {
	return &crashReporter{client: &http.Client{Timeout: 5 * time.Second}}
}

// Configure (re)arms the reporter. An empty DSN, an unparseable DSN, or
// enabled=false leaves it fully inert. The environment variable
// PICKCOPY_GLITCHTIP_DSN supplies the DSN when the settings field is empty.
func (c *crashReporter) Configure(dsn string, enabled bool) {
	if strings.TrimSpace(dsn) == "" {
		dsn = strings.TrimSpace(os.Getenv("PICKCOPY_GLITCHTIP_DSN"))
	}
	c.mu.Lock()
	defer c.mu.Unlock()
	c.enabled, c.ok = enabled, false
	if !enabled || dsn == "" {
		return
	}
	u, err := url.Parse(dsn)
	if err != nil || u.Scheme == "" || u.Host == "" || u.User == nil {
		return
	}
	key := u.User.Username()
	project := strings.Trim(strings.TrimSuffix(u.Path, "/"), "/")
	if key == "" || project == "" {
		return
	}
	c.scheme, c.host, c.project, c.key = u.Scheme, u.Host, project, key
	c.ok = true
}

// Active reports whether events will actually be sent.
func (c *crashReporter) Active() bool {
	c.mu.Lock()
	defer c.mu.Unlock()
	return c.enabled && c.ok
}

// Capture queues one error event. It returns immediately; the send happens in
// a background goroutine and any failure is reported through logf (local log
// only). When the reporter is inert, Capture is a no-op and nothing touches
// the network.
func (c *crashReporter) Capture(code, message string, logf func(string)) {
	c.mu.Lock()
	armed := c.enabled && c.ok
	scheme, host, project, key := c.scheme, c.host, c.project, c.key
	c.mu.Unlock()
	if !armed {
		return
	}
	go func() {
		if err := sendSentryEvent(c.client, scheme, host, project, key, code, message); err != nil && logf != nil {
			logf(fmt.Sprintf("[PC-4003] crash report not sent: %v", err))
		}
	}()
}

func sendSentryEvent(client *http.Client, scheme, host, project, key, code, message string) error {
	id := make([]byte, 16)
	if _, err := rand.Read(id); err != nil {
		return err
	}
	eventID := hex.EncodeToString(id)
	now := time.Now().UTC().Format(time.RFC3339)
	event := map[string]any{
		"event_id":  eventID,
		"timestamp": now,
		"platform":  "other",
		"level":     "error",
		"logger":    "pickcopy",
		"release":   "pickcopy@" + appVersion,
		"message":   message,
		"tags":      map[string]string{"code": code},
		"contexts": map[string]any{
			"os":   map[string]string{"name": runtime.GOOS},
			"arch": map[string]string{"goarch": runtime.GOARCH},
		},
	}
	ev, err := json.Marshal(event)
	if err != nil {
		return err
	}
	head, _ := json.Marshal(map[string]string{"event_id": eventID, "sent_at": now})
	typ, _ := json.Marshal(map[string]string{"type": "event"})
	body := bytes.Join([][]byte{head, typ, ev}, []byte("\n"))

	endpoint := fmt.Sprintf("%s://%s/api/%s/envelope/", scheme, host, project)
	req, err := http.NewRequest(http.MethodPost, endpoint, bytes.NewReader(body))
	if err != nil {
		return err
	}
	req.Header.Set("Content-Type", "application/x-sentry-envelope")
	req.Header.Set("X-Sentry-Auth", fmt.Sprintf("Sentry sentry_version=7, sentry_client=pickcopy/%s, sentry_key=%s", appVersion, key))
	resp, err := client.Do(req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()
	if resp.StatusCode >= 300 {
		return fmt.Errorf("server answered %s", resp.Status)
	}
	return nil
}
