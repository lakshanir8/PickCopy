package main

import (
	"crypto"
	"crypto/rand"
	"crypto/rsa"
	"crypto/sha256"
	"crypto/x509"
	"encoding/base64"
	"encoding/json"
	"encoding/pem"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"
)

// mockLG signs whatever challenge arrives with the test private key, and can
// be set to answer any result string.
type mockLG struct {
	key    *rsa.PrivateKey
	result string
	valid  bool
	tamper bool // sign a DIFFERENT challenge than the one sent
}

func (m *mockLG) handler(t *testing.T) http.HandlerFunc {
	return func(w http.ResponseWriter, r *http.Request) {
		ch := r.URL.Query().Get("challenge")
		signThis := ch
		if m.tamper {
			signThis = ch + "x"
		}
		h := sha256.Sum256([]byte(signThis))
		sig, err := rsa.SignPKCS1v15(rand.Reader, m.key, crypto.SHA256, h[:])
		if err != nil {
			t.Errorf("mock sign: %v", err)
		}
		w.Header().Set("Content-Type", "application/json")
		_ = json.NewEncoder(w).Encode(map[string]any{
			"valid":           m.valid,
			"result":          m.result,
			"signedChallenge": base64.StdEncoding.EncodeToString(sig),
		})
	}
}

func startMock(t *testing.T, m *mockLG) string {
	t.Helper()
	k, err := rsa.GenerateKey(rand.Reader, 2048)
	if err != nil {
		t.Fatal(err)
	}
	m.key = k
	pubDER, err := x509.MarshalPKIXPublicKey(&k.PublicKey)
	if err != nil {
		t.Fatal(err)
	}
	old := licensePinnedPEM
	licensePinnedPEM = string(pem.EncodeToMemory(&pem.Block{Type: "PUBLIC KEY", Bytes: pubDER}))
	t.Cleanup(func() { licensePinnedPEM = old })
	srv := httptest.NewServer(m.handler(t))
	t.Cleanup(srv.Close)
	return srv.URL
}

func TestVerifyOnlineValid(t *testing.T) {
	u := startMock(t, &mockLG{result: "VALID", valid: true})
	if on := verifyOnline(u, "KEY-1"); on != OnValid {
		t.Fatalf("want OnValid, got %v", on)
	}
}

func TestVerifyOnlineTamperedSignature(t *testing.T) {
	u := startMock(t, &mockLG{result: "VALID", valid: true, tamper: true})
	if on := verifyOnline(u, "KEY-1"); on != OnChallengeFailed {
		t.Fatalf("want OnChallengeFailed, got %v", on)
	}
}

func TestVerifyOnlineNegatives(t *testing.T) {
	cases := map[string]Online{
		"NOT_FOUND":              OnNotFound,
		"NOT_ACTIVE":             OnNotActive,
		"EXPIRED":                OnExpired,
		"LICENSE_SCOPE_FAILED":   OnScopeFailed,
		"IP_LIMIT_EXCEEDED":      OnIPLimit,
		"RATE_LIMIT_EXCEEDED":    OnRateLimit,
		"SOMETHING_UNRECOGNIZED": OnUnreachable,
	}
	for result, want := range cases {
		u := startMock(t, &mockLG{result: result, valid: false})
		if on := verifyOnline(u, "KEY-1"); on != want {
			t.Errorf("result %s: want %v, got %v", result, want, on)
		}
	}
}

func TestVerifyOnlineUnreachable(t *testing.T) {
	if on := verifyOnline("http://127.0.0.1:1", "KEY-1"); on != OnUnreachable {
		t.Fatalf("want OnUnreachable, got %v", on)
	}
}

func TestDecideGrace(t *testing.T) {
	now := time.Now().Unix()
	// no key -> NEED_KEY
	if st := decide(gateState{}, OnUnreachable, now); !st.Locked || st.Reason != "NEED_KEY" {
		t.Errorf("no key: %+v", st)
	}
	// valid -> unlocked
	if st := decide(gateState{Key: "k"}, OnValid, now); st.Locked || st.Reason != "VALID" {
		t.Errorf("valid: %+v", st)
	}
	// unreachable, validated 1h ago -> offline grace
	st := decide(gateState{Key: "k", LastValidUnix: now - 3600}, OnUnreachable, now)
	if st.Locked || !st.Offline || st.Reason != "OFFLINE_GRACE" {
		t.Errorf("grace: %+v", st)
	}
	// unreachable, validated 73h ago -> expired
	st = decide(gateState{Key: "k", LastValidUnix: now - 73*3600}, OnUnreachable, now)
	if !st.Locked || st.Reason != "OFFLINE_EXPIRED" {
		t.Errorf("expired grace: %+v", st)
	}
	// explicit negative inside grace window -> still locked, no grace
	st = decide(gateState{Key: "k", LastValidUnix: now - 60}, OnExpired, now)
	if !st.Locked || st.Reason != "EXPIRED" || st.Offline {
		t.Errorf("explicit negative must never get grace: %+v", st)
	}
}

func TestNormalizeServerURL(t *testing.T) {
	if u, err := normalizeServerURL(""); err != nil || u != licenseDefaultHost {
		t.Errorf("empty: %q %v", u, err)
	}
	if u, err := normalizeServerURL("https://lg.example.com/"); err != nil || u != "https://lg.example.com" {
		t.Errorf("https: %q %v", u, err)
	}
	if _, err := normalizeServerURL("http://lg.example.com"); err == nil {
		t.Error("http non-loopback must be rejected")
	}
	if _, err := normalizeServerURL("http://localhost:8080"); err != nil {
		t.Errorf("http loopback must be allowed: %v", err)
	}
	if _, err := normalizeServerURL("::not a url::"); err == nil {
		t.Error("garbage must be rejected")
	}
}

// the mock honors the scope query param so a scope regression would surface
func TestScopeIsSent(t *testing.T) {
	m := &mockLG{result: "VALID", valid: true}
	k, _ := rsa.GenerateKey(rand.Reader, 2048)
	m.key = k
	pubDER, _ := x509.MarshalPKIXPublicKey(&k.PublicKey)
	old := licensePinnedPEM
	licensePinnedPEM = string(pem.EncodeToMemory(&pem.Block{Type: "PUBLIC KEY", Bytes: pubDER}))
	defer func() { licensePinnedPEM = old }()
	gotScope := ""
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		gotScope = r.URL.Query().Get("scope")
		m.handler(t)(w, r)
	}))
	defer srv.Close()
	if on := verifyOnline(srv.URL, "KEY-1"); on != OnValid {
		t.Fatalf("want OnValid, got %v", on)
	}
	if gotScope != licenseScope {
		t.Errorf("scope %q, want %q", gotScope, licenseScope)
	}
}
