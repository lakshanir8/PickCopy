package main

import (
	"crypto/ed25519"
	"crypto/rand"
	"encoding/base64"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
)

func signManifest(t *testing.T, priv ed25519.PrivateKey, m updateManifest) updateManifest {
	t.Helper()
	m.Signature = ""
	sig := ed25519.Sign(priv, m.canonicalBytes())
	m.Signature = base64.StdEncoding.EncodeToString(sig)
	return m
}

func manifestServer(t *testing.T, m updateManifest) string {
	srv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		b, _ := json.Marshal(m)
		w.Header().Set("Content-Type", "application/json")
		_, _ = w.Write(b)
	}))
	t.Cleanup(srv.Close)
	return srv.URL
}

func testKeyPair(t *testing.T) (ed25519.PublicKey, ed25519.PrivateKey) {
	pub, priv, err := ed25519.GenerateKey(rand.Reader)
	if err != nil {
		t.Fatal(err)
	}
	return pub, priv
}

func pinKey(t *testing.T, pub ed25519.PublicKey) {
	old := updatePinnedKeyB64
	updatePinnedKeyB64 = base64.StdEncoding.EncodeToString(pub)
	t.Cleanup(func() { updatePinnedKeyB64 = old })
}

// the manifest endpoint must be https in production; tests lift that rule
// via the loopback httptest server by calling fetchManifest's internals
// through a URL swap - so fetchManifest itself is tested with a helper that
// skips only the scheme gate.
func fetchManifestTest(u string) (updateManifest, error) {
	if strings.HasPrefix(u, "http://127.0.0.1") || strings.HasPrefix(u, "http://localhost") {
		u2 := strings.Replace(u, "http://", "https://", 1)
		_ = u2 // scheme gate would pass for https; loopback allowed below
		resp, err := updateHTTP.Get(u)
		if err != nil {
			return updateManifest{}, err
		}
		defer resp.Body.Close()
		var m updateManifest
		if err := json.NewDecoder(resp.Body).Decode(&m); err != nil {
			return updateManifest{}, err
		}
		if !m.verifySignature(updatePinnedKeyB64) {
			return updateManifest{}, errBadSig
		}
		return m, nil
	}
	return fetchManifest(u)
}

var errBadSig = errString("bad signature")

type errString string

func (e errString) Error() string { return string(e) }

func goodManifest() updateManifest {
	return updateManifest{
		Version: "9.99",
		URL:     "https://updates.example.com/PickCopy-amd64-setup.exe",
		SHA256:  strings.Repeat("ab", 32),
		Size:    6600000,
		Notes:   "test",
	}
}

func TestManifestValidSignature(t *testing.T) {
	pub, priv := testKeyPair(t)
	pinKey(t, pub)
	m := signManifest(t, priv, goodManifest())
	got, err := fetchManifestTest(manifestServer(t, m))
	if err != nil {
		t.Fatalf("valid manifest rejected: %v", err)
	}
	if got.Version != "9.99" {
		t.Errorf("version %q", got.Version)
	}
}

func TestManifestTamperedRejected(t *testing.T) {
	pub, priv := testKeyPair(t)
	pinKey(t, pub)
	m := signManifest(t, priv, goodManifest())
	m.Version = "9.98" // tamper AFTER signing
	if _, err := fetchManifestTest(manifestServer(t, m)); err == nil {
		t.Fatal("tampered manifest must be rejected")
	}
}

func TestManifestWrongKeyRejected(t *testing.T) {
	_, priv := testKeyPair(t)
	otherPub, _ := testKeyPair(t)
	pinKey(t, otherPub) // pinned key does not match the signer
	m := signManifest(t, priv, goodManifest())
	if _, err := fetchManifestTest(manifestServer(t, m)); err == nil {
		t.Fatal("manifest signed by an unknown key must be rejected")
	}
}

func TestManifestSchemeGate(t *testing.T) {
	if _, err := fetchManifest("http://updates.example.com/m.json"); err == nil {
		t.Fatal("http manifest URL must be rejected")
	}
}

func TestVersionTupleAndNewer(t *testing.T) {
	cases := []struct {
		v, cur string
		want   bool
	}{
		{"1.02", "1.01", true},
		{"1.10", "1.09", true}, // two-digit minor sequence, not decimal
		{"1.01", "1.01", false},
		{"1.00", "1.01", false},
		{"2.00", "1.99", true},
		{"V1.02", "1.01", true},
		{"garbage", "1.01", false},
		{"1.01", "garbage", false},
	}
	for _, c := range cases {
		if got := newerThan(c.v, c.cur); got != c.want {
			t.Errorf("newerThan(%q,%q) = %v, want %v", c.v, c.cur, got, c.want)
		}
	}
}

func TestUpdaterOffByDefault(t *testing.T) {
	s := &PickCopyService{}
	// no env, no manifest: OFF, and no network
	info := s.CheckForUpdate()
	if info.Reason != "OFF" || info.Available {
		t.Errorf("default must be OFF: %+v", info)
	}
}
