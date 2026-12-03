package main

import (
	"io"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync/atomic"
	"testing"
	"time"
)

func TestCrashReporterInertByDefault(t *testing.T) {
	var calls int32
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		atomic.AddInt32(&calls, 1)
	}))
	defer srv.Close()

	cr := newCrashReporter()
	// never configured: no-op
	cr.Capture("PC-TEST", "x", nil)
	// configured but disabled: no-op
	cr.Configure(srv.URL+"/1", false)
	cr.Capture("PC-TEST", "x", nil)
	if cr.Active() {
		t.Fatal("reporter must not be Active while disabled")
	}
	// enabled but empty DSN: no-op
	cr.Configure("", true)
	cr.Capture("PC-TEST", "x", nil)
	if cr.Active() {
		t.Fatal("reporter must not be Active without a DSN")
	}
	// bad DSN: no-op
	cr.Configure("not a dsn", true)
	if cr.Active() {
		t.Fatal("reporter must not be Active with an unparseable DSN")
	}
	time.Sleep(200 * time.Millisecond)
	if got := atomic.LoadInt32(&calls); got != 0 {
		t.Fatalf("inert reporter made %d network calls, want 0", got)
	}
}

func TestCrashReporterSendsEnvelope(t *testing.T) {
	type hit struct {
		auth string
		body string
	}
	ch := make(chan hit, 1)
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		b, _ := io.ReadAll(r.Body)
		ch <- hit{auth: r.Header.Get("X-Sentry-Auth"), body: string(b)}
	}))
	defer srv.Close()

	// DSN as Sentry/GlitchTip issues it: <scheme>://<key>@<host>/<project>
	u := strings.Replace(srv.URL, "http://", "http://abc123publickey@", 1) + "/42"
	cr := newCrashReporter()
	cr.Configure(u, true)
	if !cr.Active() {
		t.Fatal("reporter should be Active with a valid DSN and consent on")
	}
	done := make(chan string, 1)
	cr.Capture("PC-2002", "test failure message", func(m string) { done <- m })
	select {
	case h := <-ch:
		if !strings.Contains(h.auth, "sentry_key=abc123publickey") {
			t.Errorf("missing key in auth header: %q", h.auth)
		}
		if !strings.Contains(h.body, "test failure message") || !strings.Contains(h.body, `"type":"event"`) {
			t.Errorf("envelope missing event payload: %q", h.body)
		}
	case m := <-done:
		t.Fatalf("send reported failure: %s", m)
	case <-time.After(3 * time.Second):
		t.Fatal("no envelope received")
	}
}

func TestCrashReporterEnvDSN(t *testing.T) {
	t.Setenv("PICKCOPY_GLITCHTIP_DSN", "https://envkey@example.com/9")
	cr := newCrashReporter()
	cr.Configure("", true) // empty settings DSN falls back to the env var
	if !cr.Active() {
		t.Fatal("env-provided DSN should arm the reporter when consent is on")
	}
	cr.Configure("", false) // consent off wins over everything
	if cr.Active() {
		t.Fatal("consent off must always inert the reporter")
	}
}
