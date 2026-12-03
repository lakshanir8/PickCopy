package main

// Updater: signed-manifest update check (closed provision).
//
// DEFAULT OFF: the check runs only when PICKCOPY_UPDATER=1 is set at startup
// AND a manifest URL is configured (PICKCOPY_UPDATE_MANIFEST env or the
// updateManifest setting). With it off, zero network traffic.
//
// The manifest is a small JSON document hosted on a free static feed,
// signed with Ed25519. The PUBLIC key is pinned below; the signing seed
// never ships. A manifest that fails signature verification is rejected
// before anything else is read from it.
//
// Manifest shape:
//   {"version":"1.02","url":"https://.../PickCopy-amd64-setup.exe",
//    "sha256":"<hex of the setup exe>","size":12345,"notes":"...",
//    "signature":"<base64 ed25519 over canonical bytes>"}
// Canonical bytes = the JSON of every field except "signature", marshalled
// with sorted keys by encoding/json (Go struct field order is fixed, so the
// signer and verifier produce identical bytes).
//
// Cross-verify license: when the license gate is on and locked, no update is
// offered - an update must never bypass a locked gate.

import (
	"crypto/ed25519"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"os"
	"strconv"
	"strings"
	"time"
)

// Pinned Ed25519 public key for update manifests (seed stored offline).
// updatePinnedKeyB64 is a var so tests can substitute their own key pair.
const updatePublicKeyB64 = "XVQhXwRFC99xA1vG1ZIWhmeAR7eAewBTtQBobpoYn6I="

var updatePinnedKeyB64 = updatePublicKeyB64

type updateManifest struct {
	Version   string `json:"version"`
	URL       string `json:"url"`
	SHA256    string `json:"sha256"`
	Size      int64  `json:"size"`
	Notes     string `json:"notes,omitempty"`
	Signature string `json:"signature"`
}

// canonicalBytes is what gets signed: every field except signature, in the
// struct's fixed field order.
func (m updateManifest) canonicalBytes() []byte {
	type bare struct {
		Version string `json:"version"`
		URL     string `json:"url"`
		SHA256  string `json:"sha256"`
		Size    int64  `json:"size"`
		Notes   string `json:"notes,omitempty"`
	}
	b, _ := json.Marshal(bare{m.Version, m.URL, m.SHA256, m.Size, m.Notes})
	return b
}

func (m updateManifest) verifySignature(pubB64 string) bool {
	pub, err := base64.StdEncoding.DecodeString(pubB64)
	if err != nil || len(pub) != ed25519.PublicKeySize {
		return false
	}
	sig, err := base64.StdEncoding.DecodeString(m.Signature)
	if err != nil {
		return false
	}
	return ed25519.Verify(ed25519.PublicKey(pub), m.canonicalBytes(), sig)
}

// versionTuple parses his V<major>.<minor> scheme ("1.01" -> 1,1; "1.10" ->
// 1,10). Minor is a two-digit sequence number, not a decimal fraction.
func versionTuple(v string) (int, int, error) {
	v = strings.TrimPrefix(strings.TrimSpace(v), "V")
	parts := strings.Split(v, ".")
	if len(parts) != 2 {
		return 0, 0, fmt.Errorf("version %q not major.minor", v)
	}
	maj, err1 := strconv.Atoi(parts[0])
	min, err2 := strconv.Atoi(parts[1])
	if err1 != nil || err2 != nil || maj < 0 || min < 0 {
		return 0, 0, fmt.Errorf("version %q not numeric", v)
	}
	return maj, min, nil
}

// newerThan reports whether v is strictly newer than cur.
func newerThan(v, cur string) bool {
	vm, vn, err1 := versionTuple(v)
	cm, cn, err2 := versionTuple(cur)
	if err1 != nil || err2 != nil {
		return false
	}
	return vm > cm || (vm == cm && vn > cn)
}

type UpdateInfo struct {
	Available bool   `json:"available"`
	Version   string `json:"version,omitempty"`
	URL       string `json:"url,omitempty"`
	SHA256    string `json:"sha256,omitempty"`
	Size      int64  `json:"size,omitempty"`
	Notes     string `json:"notes,omitempty"`
	Reason    string `json:"reason"` // OFF, NO_MANIFEST, BAD_SIGNATURE, UP_TO_DATE, UPDATE_AVAILABLE, LICENSE_LOCKED, ERROR
}

var updateHTTP = &http.Client{Timeout: 10 * time.Second}

// fetchManifest downloads and signature-verifies the manifest.
func fetchManifest(manifestURL string) (updateManifest, error) {
	var m updateManifest
	if !strings.HasPrefix(manifestURL, "https://") {
		return m, errors.New("manifest URL must be https")
	}
	resp, err := updateHTTP.Get(manifestURL)
	if err != nil {
		return m, err
	}
	defer resp.Body.Close()
	if resp.StatusCode != 200 {
		return m, fmt.Errorf("manifest answered %s", resp.Status)
	}
	body, err := io.ReadAll(io.LimitReader(resp.Body, 64*1024))
	if err != nil {
		return m, err
	}
	if err := json.Unmarshal(body, &m); err != nil {
		return m, fmt.Errorf("manifest is not valid JSON: %w", err)
	}
	if !m.verifySignature(updatePinnedKeyB64) {
		return m, errors.New("manifest signature invalid")
	}
	if m.Version == "" || m.URL == "" || m.SHA256 == "" {
		return m, errors.New("manifest missing required fields")
	}
	if !strings.HasPrefix(m.URL, "https://") {
		return m, errors.New("update URL must be https")
	}
	if _, err := hex.DecodeString(m.SHA256); err != nil || len(m.SHA256) != 64 {
		return m, errors.New("manifest sha256 malformed")
	}
	return m, nil
}

// CheckForUpdate is the service entry point. Inert unless the updater is
// armed by env; refuses when the license gate is on and locked.
func (s *PickCopyService) CheckForUpdate() UpdateInfo {
	manifestURL := os.Getenv("PICKCOPY_UPDATE_MANIFEST")
	if manifestURL == "" {
		manifestURL = s.settings.UpdateManifest
	}
	if os.Getenv("PICKCOPY_UPDATER") != "1" || manifestURL == "" {
		return UpdateInfo{Reason: "OFF"}
	}
	if licenseGateOn() {
		st := loadGateState()
		if st.Key != "" {
			// a saved key that last validated long ago may be locked; check cheaply
			status := decide(st, OnUnreachable, timeNowUnix())
			if status.Locked {
				return UpdateInfo{Reason: "LICENSE_LOCKED"}
			}
		}
	}
	m, err := fetchManifest(manifestURL)
	if err != nil {
		s.logf("update check failed: %v", err)
		return UpdateInfo{Reason: "ERROR", Notes: err.Error()}
	}
	if !newerThan(m.Version, appVersion) {
		return UpdateInfo{Reason: "UP_TO_DATE"}
	}
	s.logf("update available: %s -> %s", appVersion, m.Version)
	return UpdateInfo{
		Available: true, Reason: "UPDATE_AVAILABLE",
		Version: m.Version, URL: m.URL, SHA256: m.SHA256, Size: m.Size, Notes: m.Notes,
	}
}

func timeNowUnix() int64 { return time.Now().Unix() }
